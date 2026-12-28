"""Writes the training examples:  python training/make_data.py <output folder>

Moves are marked with the owner's rules in chases.py, and the 40 picks are added as they are.
The 300 test chases are never in the training set.
"""
import collections
import json
import random
import sys
from pathlib import Path

HERE = Path(__file__).parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(HERE.parent / "router")]
import core  # noqa: E402
from chases import balanced, decide, distinct  # noqa: E402
from picks import PICKS, STATES  # noqa: E402
from texts import CALLOUTS, STREET  # noqa: E402

core.TRAINED = True


def prompt(messages):
    """Exactly what llama-server makes of these messages with thinking off (tests/test_training.py checks it)."""
    text = "".join(f"<|im_start|>{m['role']}\n{m['content']}<|im_end|>\n" for m in messages)
    return text + "<|im_start|>assistant\n<think>\n\n</think>\n\n"


def callout(rng, state, tactic):
    special = CALLOUTS.get(f"{tactic}:{state['zone']}", [])
    if tactic == "PURSUE" and state["battery"] <= 12:
        special = CALLOUTS["PURSUE:dry"]
    return rng.choice(special if special and rng.random() < 0.4 else CALLOUTS[tactic])


def build(moves=3000, seed=11):
    rng, test = random.Random(seed), distinct(300, 20261227)
    marked = [(s, decide(s)) for s in balanced(moves, seed, test)]
    marked += [(STATES[q], t) for q, t in PICKS.items()] * 3  # the owner's own words count most
    rows = []
    for s, tactic in marked:
        payload = core.build_payload("tactic", s, None)
        reply = json.dumps({"tactic": tactic, "radio": callout(rng, s, tactic)})
        rows.append({"kind": "move", "prompt": prompt(payload["messages"]), "reply": reply})
    for key, lines in STREET.items():
        messages = core.build_payload("bark", None, key)["messages"]
        rows += [{"kind": "line", "prompt": prompt(messages), "reply": line} for line in lines]
    rng.shuffle(rows)
    return rows, test


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    rows, test = build()
    (out / "train.jsonl").write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
    (out / "test.jsonl").write_text("".join(json.dumps({"state": s, "tactic": decide(s)}) + "\n" for s in test), encoding="utf-8")
    print(collections.Counter(r["kind"] for r in rows))
    print("training", collections.Counter(json.loads(r["reply"])["tactic"] for r in rows if r["kind"] == "move"))
    print("test", collections.Counter(decide(s) for s in test))
    print(rows[0], "\n", next(r for r in rows if r["kind"] == "line"))
