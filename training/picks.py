"""The 40 tricky chases, and how well the rules in chases.py explain the owner's picks.

python training/picks.py page     prints the chases as JSON for the picking page
python training/picks.py check    lists the picks the rules do not explain
"""
import json
import sys
from pathlib import Path

from chases import STUDS_PER_MPH, TACTICS, decide, game_move

HERE = Path(__file__).parent
# stars, mph, zone, distance, cops nearby, battery, riders
CHASES = [
    (1, 30, "street", 130, 0), (1, 30, "street", 170, 0), (4, 30, "street", 170, 0), (1, 55, "highway", 130, 0),
    (3, 55, "highway", 170, 0), (2, 45, "street", 250, 0), (4, 45, "street", 250, 0), (4, 60, "highway", 350, 0),
    (1, 60, "highway", 90, 1), (2, 55, "street", 90, 1),
    (2, 60, "highway", 60, 2), (3, 60, "highway", 60, 3), (4, 60, "highway", 60, 6), (3, 45, "highway", 60, 3),
    (3, 35, "highway", 60, 5), (2, 55, "street", 50, 2), (3, 55, "street", 50, 3), (3, 45, "street", 50, 4),
    (4, 35, "street", 50, 5), (4, 25, "street", 40, 6), (3, 50, "bike_lane", 60, 4), (1, 55, "street", 50, 4),
    (3, 55, "street", 15, 4),
    (1, 20, "alley", 40, 1), (2, 20, "alley", 40, 2), (3, 35, "alley", 40, 4), (3, 45, "alley", 60, 3),
    (2, 20, "plaza", 40, 2), (3, 35, "plaza", 50, 3), (2, 25, "sidewalk", 40, 2), (3, 40, "sidewalk", 50, 3),
    (2, 25, "bike_lane", 40, 3), (2, 20, "street", 30, 2), (2, 30, "street", 60, 3), (3, 10, "street", 15, 3),
    (3, 20, "street", 60, 3, 4), (3, 45, "highway", 80, 4, 5), (3, 45, "street", 60, 4, 80, 3),
    (2, 25, "alley", 40, 3, 80, 3), (4, 60, "highway", 170, 0, 8),
]


def state(stars, mph, zone, distance, cops, battery=80, riders=1):
    s = {"heat": stars, "suspectSpeed": round(mph * STUDS_PER_MPH), "zone": zone, "distance": distance,
         "copsNearby": cops, "battery": battery}
    if riders > 1:
        s["riders"] = riders
    return s


STATES = {f"q{i:02}": state(*c) for i, c in enumerate(CHASES, 1)}
PICKS = {q: t for q, t in json.loads((HERE / "picks.json").read_text()).items() if t in TACTICS}

if __name__ == "__main__":
    if sys.argv[1] == "page":
        print(json.dumps([{"id": q, "stars": c[0], "mph": c[1], "zone": c[2], "feet": c[3], "cops": c[4],
                           "battery": c[5] if len(c) > 5 else 80, "riders": c[6] if len(c) > 6 else 1}
                          for q, c in zip(STATES, CHASES)]))
    else:
        for name, rule in (("first game rules", game_move), ("owner's rules", decide)):
            print(f"{name}: {sum(rule(STATES[q]) == t for q, t in PICKS.items())} of {len(PICKS)} picks")
        for q, t in PICKS.items():
            if decide(STATES[q]) != t:
                print(f"  {q} picked {t}, rules say {decide(STATES[q])}: {STATES[q]}")
