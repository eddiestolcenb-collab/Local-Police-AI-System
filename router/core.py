"""Routing rules: validation, cooldowns, least-busy slots, fallback. Standard library only."""
import asyncio
import json
import os
import random
import re
import time
from pathlib import Path

GRAMMAR = (Path(__file__).with_name("cop.gbnf")).read_text(encoding="utf-8")
# A few hand-written street lines per speaker and situation: the situations that exist, and examples for the model.
LINES = json.loads(Path(__file__).with_name("lines.json").read_text(encoding="utf-8"))
# The full list, "cop:crashed" -> lines. Made from training/lines_*.txt by training/texts.py --write.
SHOUTS = json.loads(Path(__file__).with_name("shouts.json").read_text(encoding="utf-8"))
TACTICS = {"PURSUE", "FLANK", "ROADBLOCK", "FALL_BACK"}
ZONES = {"highway", "alley", "bike_lane", "sidewalk", "plaza", "street"}
NUMBERS = {"heat": (0, 5), "suspectSpeed": (0, 300), "distance": (0, 5000),
           "copsNearby": (0, 50), "battery": (0, 100), "riders": (1, 50)}

# kind -> which worker role answers it, and how long a reply may be
KINDS = {"tactic": ("coordinator", 48), "bark": ("coordinator", 32),
         "squad": ("coordinator", 48), "chat": ("coordinator", 96)}

PROMPTS = {
    "tactic": "You are police dispatch in a video game. Pick one tactic for the cops chasing an "
              "e-bike rider and give a short radio callout. FALL_BACK if the rider is far away, "
              "ROADBLOCK if they are fast and several cops are near, FLANK in alleys or plazas, "
              "otherwise PURSUE. Reply with JSON only. /no_think",
    "bark": "You are a {who} in a family-friendly video game, shouting at an e-bike rider. "
            "Say one new short line that fits the situation. Under 10 words. /no_think",
    "chat": "You are a shopkeeper or quest giver in a family-friendly e-bike game. Stay in "
            "character and answer in one or two short sentences. /no_think",
}
PROMPTS["squad"] = PROMPTS["tactic"]

# Example chases. They made the 1.7B model noticeably better in testing (see README).
EXAMPLES = []
for _state, _tactic, _radio in [
    ((3, 95, "highway", 100, 4), "ROADBLOCK", "Block the next exit."),
    ((1, 20, "alley", 30, 2), "FLANK", "Take the other end."),
    ((2, 50, "street", 600, 1), "FALL_BACK", "Lost visual, easing off."),
    ((2, 45, "street", 60, 1), "PURSUE", "Staying right behind them."),
]:
    _keys = ("heat", "suspectSpeed", "zone", "distance", "copsNearby")
    EXAMPLES += [{"role": "user", "content": json.dumps(dict(zip(_keys, _state)))},
                 {"role": "assistant", "content": json.dumps({"tactic": _tactic, "radio": _radio})}]


# The trained model (see training/) needs no examples and only these short prompts.
# Set COP_AI_TRAINED=1 only when every worker runs that model. It only picks cop moves: street
# lines then always come from SHOUTS (its own were often nonsense), and "chat" is turned off.
TRAINED = os.environ.get("COP_AI_TRAINED") == "1"
SHORT = {"tactic": "Police dispatch: tactic and radio as JSON.", "bark": "Street shout by a {who}."}


def clean_state(state):
    """Keep only known fields with sane values, so game data cannot inject prompt text."""
    out = {}
    if not isinstance(state, dict):
        return out
    for key, (low, high) in NUMBERS.items():
        value = state.get(key)
        if isinstance(value, (int, float)) and not isinstance(value, bool) and value == value:
            out[key] = round(min(high, max(low, value)))
    if state.get("zone") in ZONES:
        out["zone"] = state["zone"]
    return out


def bark_lines(text):
    """"cop:crashed" -> its hand-written lines, or None for an unknown situation."""
    who, _, what = (text or "").strip().partition(":")
    return LINES.get(who, {}).get(what)


def bark_messages(text):
    who, _, what = text.strip().partition(":")
    if TRAINED:
        return [{"role": "system", "content": SHORT["bark"].format(who=who)},
                {"role": "user", "content": what.replace("_", " ")}]
    situation = "Situation: " + what.replace("_", " ")
    messages = [{"role": "system", "content": PROMPTS["bark"].format(who=who)}]
    for line in random.sample(LINES[who][what], len(LINES[who][what])):
        messages += [{"role": "user", "content": situation}, {"role": "assistant", "content": line}]
    return messages + [{"role": "user", "content": situation + ". Say something new."}]


def build_payload(kind, state, text):
    """Return a llama-server chat request, or None if there is nothing to ask."""
    if kind in ("tactic", "squad"):
        state = clean_state(state)
        if not state:
            return None
        user = json.dumps(state)
    elif kind == "bark":
        if not bark_lines(text):
            return None
        user = ""
    else:
        user = (text or "").strip()[:300]
        if not user or TRAINED:
            return None
    payload = {
        "messages": bark_messages(text) if kind == "bark" else [
                     {"role": "system", "content": SHORT["tactic"] if TRAINED and kind != "chat" else PROMPTS[kind]},
                     *(EXAMPLES if kind in ("tactic", "squad") and not TRAINED else []),
                     {"role": "user", "content": user}],
        "max_tokens": KINDS[kind][1],
        "temperature": 0 if kind in ("tactic", "squad") else 0.7,
        "cache_prompt": True,
        "chat_template_kwargs": {"enable_thinking": False},
    }
    if kind in ("tactic", "squad"):
        payload["grammar"] = GRAMMAR
    return payload


def parse_reply(kind, content):
    content = re.sub(r"<think>.*?(</think>|$)", "", content or "", flags=re.S).strip()
    if kind == "bark":
        content = re.sub(r"\s*[\u2013\u2014]\s*", ", ", content)
        content = " ".join(re.sub(r"[^\w\s'’.,!?-]", "", content).split())  # no emoji or symbols
        return content if 0 < len(content.split()) <= 12 else None
    if kind not in ("tactic", "squad"):
        return content or None
    try:
        data = json.loads(content)
        if data["tactic"] in TACTICS and isinstance(data["radio"], str):
            return {"tactic": data["tactic"], "radio": data["radio"]}
    except (ValueError, KeyError, TypeError):
        pass
    return None


class Worker:
    def __init__(self, url, slots, role="bark"):
        self.url, self.slots, self.role = url.rstrip("/"), int(slots), role
        self.busy = 0
        self.down_until = 0.0


class Router:
    def __init__(self, workers, send, queue_wait=0.4, deadline=3.0, cooldown=4.0,
                 clock=time.monotonic):
        self.workers, self.send = workers, send
        self.queue_wait, self.deadline, self.cooldown = queue_wait, deadline, cooldown
        self.clock = clock
        self.last = {}
        self.freed = asyncio.Condition()

    def cooling(self, player_id, kind):
        now = self.clock()
        if len(self.last) > 20000:
            self.last = {k: t for k, t in self.last.items() if now - t < self.cooldown}
        key = (player_id, kind)
        if now - self.last.get(key, -1e9) < self.cooldown:
            return True
        self.last[key] = now
        return False

    def pick(self, role, borrow=True):
        now = self.clock()
        alive = [w for w in self.workers if now >= w.down_until]
        # Prefer the right model; borrow the other one only if that role has no live worker.
        pool = [w for w in alive if w.role == role] or (alive if borrow else [])
        free = [w for w in pool if w.busy < w.slots]
        return min(free, key=lambda w: (w.busy, -w.slots), default=None)

    async def acquire(self, role, borrow):
        async with self.freed:
            while True:
                worker = self.pick(role, borrow)
                if worker:
                    worker.busy += 1
                    return worker
                await self.freed.wait()

    async def release(self, worker):
        worker.busy -= 1
        async with self.freed:
            self.freed.notify_all()

    async def handle(self, event):
        result = {"id": event["id"], "source": "fallback", "reply": None}
        kind = event.get("kind")
        payload = build_payload(kind, event.get("state"), event.get("text")) if kind in KINDS else None
        if payload is None or self.cooling(event.get("player_id"), kind):
            result["source"] = "skipped"
            return result
        if kind == "bark":  # the answer, or with the untrained model the backup if it is busy, slow or down
            result.update(source="lines", reply=random.choice(SHOUTS[event["text"].strip()]))
            if TRAINED:
                return result
        try:
            worker = await asyncio.wait_for(self.acquire(KINDS[kind][0], kind != "bark"), self.queue_wait)
        except asyncio.TimeoutError:
            return result
        try:
            content = await asyncio.wait_for(self.send(worker, payload), self.deadline)
            reply = parse_reply(kind, content)
            if reply is not None:
                result.update(source="llm", reply=reply)
        except asyncio.TimeoutError:
            pass
        except Exception:
            worker.down_until = self.clock() + 10  # stop sending to a broken laptop for a bit
        finally:
            await self.release(worker)
        return result

    async def handle_batch(self, events):
        return await asyncio.gather(*(self.handle(e) for e in events))
