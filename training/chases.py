"""Made-up chases that look like the ones the game sends, and the rules that mark the best move for each.

python training/chases.py test 300   prints that many test chases as JSON
"""
import json
import random
import sys

STUDS_PER_MPH = 0.44704 * 3.5  # same as PowerModeConfig in the game
ZONES = ["street", "highway", "alley", "plaza", "sidewalk", "bike_lane"]
ZONE_WEIGHTS = [38, 18, 14, 8, 13, 9]
TACTICS = ["PURSUE", "FLANK", "ROADBLOCK", "FALL_BACK"]



def game_move(s):
    """The first version of the game's rules, kept to compare with."""
    if s["distance"] > 250:
        return "FALL_BACK"
    if s["copsNearby"] >= 3 and s["suspectSpeed"] > 80:
        return "ROADBLOCK"
    if s["copsNearby"] >= 2 and s["zone"] in ("alley", "plaza"):
        return "FLANK"
    return "PURSUE"


def decide(s):
    """The best move, read from the owner's 40 picks (picks.json). picks.py lists the ones it does not explain.
    ruleTactic in roblox/CopDirector.server.lua says the same: change both together.
    Speed is in studs a second: 44 is 28 mph, 47 is 30 and 78 is 50."""
    speed, cops, stars, zone = s["suspectSpeed"], s["copsNearby"], s["heat"], s["zone"]
    if s.get("riders", 1) > 1:
        return "PURSUE"
    if cops == 0:  # far behind: only a one-star rider is let go
        return "FALL_BACK" if stars == 1 and s["distance"] > 150 else "PURSUE"
    if zone == "plaza":  # people about: box in a slow rider, leave a fast one
        return "FALL_BACK" if speed > 44 else "FLANK" if cops >= 2 else "PURSUE"
    if zone not in ("street", "highway"):
        return "PURSUE"
    if cops >= 3:
        if stars <= 2:
            return "ROADBLOCK"
        return "PURSUE" if s["distance"] < 20 and speed > 47 else "FLANK"
    return "FALL_BACK" if stars <= 2 and speed > 78 else "PURSUE"


def chase(rng):
    """One chase, in the same field order as GameHooks.state in the game."""
    stars = rng.choices([1, 2, 3, 4], [32, 30, 24, 14])[0]
    zone = rng.choices(ZONES, ZONE_WEIGHTS)[0]
    mph = rng.choice([0, rng.uniform(5, 30), rng.uniform(20, 45), rng.uniform(30, 62), rng.uniform(40, 65)])
    if zone in ("alley", "plaza", "sidewalk"):
        mph *= rng.uniform(0.5, 1)
    distance = rng.choice([rng.uniform(4, 40), rng.uniform(15, 110), rng.uniform(60, 180), rng.uniform(150, 420)])
    most = stars + rng.choice([0, 0, 2, 4, 9])  # stars bring this many units, the tier brings more
    cops = 0 if distance > 120 else rng.randint(1, most)
    s = {"heat": stars, "suspectSpeed": round(mph * STUDS_PER_MPH), "zone": zone, "distance": round(distance),
         "copsNearby": cops, "battery": rng.choice([rng.randint(0, 25), rng.randint(20, 100), rng.randint(60, 100)])}
    if rng.random() < 0.12:
        s["riders"] = rng.randint(2, 5)
    return s


def distinct(count, seed, taken=()):
    rng, seen, out = random.Random(seed), {json.dumps(s, sort_keys=True) for s in taken}, []
    while len(out) < count:
        s = chase(rng)
        key = json.dumps(s, sort_keys=True)
        if key not in seen:
            seen.add(key)
            out.append(s)
    return out


def balanced(count, seed, taken=()):
    """Like distinct, but every move turns up often enough to learn it."""
    pool = distinct(count * 6, seed, taken)
    groups = {t: [s for s in pool if decide(s) == t] for t in TACTICS}
    out, share = [], count // 5
    for group in groups.values():
        out += group[:share]
        del group[:share]
    rest = [s for group in groups.values() for s in group]
    random.Random(seed).shuffle(rest)
    out += rest[:count - len(out)]
    random.Random(seed + 1).shuffle(out)
    return out


if __name__ == "__main__":
    for s in distinct(int(sys.argv[2]), 20261227):
        print(json.dumps(s))
