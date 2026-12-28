"""How many saved answers match the owner's rules:  python training/score.py result.json [more.json]"""
import collections
import json
import sys
from pathlib import Path

from chases import decide

for name in sys.argv[1:]:
    data = json.loads(Path(name).read_text(encoding="utf-8"))
    right, total = collections.Counter(), collections.Counter()
    for a in data["answers"]:
        best = decide(a["state"])
        total[best] += 1
        right[best] += bool(a["reply"]) and a["reply"]["tactic"] == best
    count = sum(total.values())
    print(f"{Path(name).stem}: {sum(right.values())}/{count} = {sum(right.values()) / count:.0%} |",
          ", ".join(f"{t} {right[t]}/{total[t]}" for t in total), "| gpu ms per answer: moves",
          data["moves"]["gpu_ms_per_answer"], "lines", data["lines"]["gpu_ms_per_answer"])
