"""Checks the training examples:  python tests/test_training.py [llama-server address]

With the address of a running model it also checks that the examples look exactly like what the server sends.
"""
import json
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).parent.parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(ROOT / "training"), str(ROOT / "router")]
import core  # noqa: E402
from make_data import build, prompt  # noqa: E402
from picks import STATES  # noqa: E402
from texts import STREET, check  # noqa: E402

assert not check(), check()
assert core.SHOUTS == STREET, "run python training/texts.py --write"
rows, test = build()
prompts = {r["prompt"] for r in rows}
for s in test:
    assert prompt(core.build_payload("tactic", s, None)["messages"]) not in prompts, "a test chase is in the training set"
for r in rows:
    kind = "tactic" if r["kind"] == "move" else "bark"
    assert core.parse_reply(kind, r["reply"]), r
    if kind == "bark":
        assert core.parse_reply(kind, r["reply"]) == r["reply"], r
assert len(STATES) == 40 and len({json.dumps(s) for s in STATES.values()}) == 40
state = {**test[0], "riders": 3}
order = ("heat", "suspectSpeed", "distance", "copsNearby", "battery", "riders", "zone")  # train.py uses this order
assert list(core.clean_state(state)) == [k for k in order if k in state]

core.TRAINED = False  # the normal prompts must not change while the switch is off
assert len(core.build_payload("tactic", test[0], None)["messages"]) == 2 + len(core.EXAMPLES)
assert core.build_payload("tactic", test[0], None)["messages"][0]["content"] == core.PROMPTS["tactic"]
core.TRAINED = True
print(len(rows), "examples are fine")

if len(sys.argv) > 1:
    for payload in (core.build_payload("tactic", test[0], None), core.build_payload("bark", None, "cop:no_stamp")):
        body = {"messages": payload["messages"], "chat_template_kwargs": payload["chat_template_kwargs"]}
        request = urllib.request.Request(sys.argv[1] + "/apply-template", json.dumps(body).encode(), {"Content-Type": "application/json"})
        with urllib.request.urlopen(request, timeout=20) as response:
            sent = json.load(response)["prompt"]
        assert sent == prompt(payload["messages"]), (sent, prompt(payload["messages"]))
    print("they match what the server sends")
