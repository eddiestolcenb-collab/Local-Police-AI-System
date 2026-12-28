"""Reads the hand-written lines and checks them:  python training/texts.py [--write]

--write also updates router/shouts.json, the list the game's shouts are picked from.
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
GRAMMAR_WORD = re.compile(r"[A-Za-z0-9'-]{1,10}[.,!?]?")


def read(name):
    groups, current = {}, None
    for line in (HERE / name).read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("["):
            current = groups.setdefault(line[1:-1], [])
        elif line:
            current.append(line)
    return groups


STREET = {**read("lines_cop.txt"), **read("lines_town.txt")}
CALLOUTS = read("callouts.txt")
SHOUTS = HERE.parent / "router" / "shouts.json"


def check():
    problems, seen = [], {}
    game = json.loads((HERE.parent / "router" / "lines.json").read_text(encoding="utf-8"))
    wanted = {f"{who}:{what}" for who, group in game.items() for what in group}
    if wanted != set(STREET):
        problems.append(f"situations differ: {wanted ^ set(STREET)}")
    for key, lines in STREET.items():
        for line in lines:
            if len(line.split()) > 10 or not re.fullmatch(r"[A-Za-z0-9 ',.!?-]+", line):
                problems.append(f"{key}: too long or odd characters: {line}")
            if line.lower() in seen:
                problems.append(f"{key}: also in {seen[line.lower()]}: {line}")
            seen[line.lower()] = key
    for key, lines in CALLOUTS.items():
        for line in lines:
            words = line.split()
            if len(words) > 9 or not all(GRAMMAR_WORD.fullmatch(w) for w in words):
                problems.append(f"{key}: does not fit the reply format: {line}")
    return problems


if __name__ == "__main__":
    for key, lines in {**STREET, **CALLOUTS}.items():
        print(f"{len(lines):3} {key}")
    print(sum(map(len, STREET.values())), "street lines,", sum(map(len, CALLOUTS.values())), "callouts")
    print("\n".join(check()) or "no problems")
    if "--write" in sys.argv and not check():
        SHOUTS.write_text(json.dumps(STREET, indent=1), encoding="utf-8", newline="\n")
