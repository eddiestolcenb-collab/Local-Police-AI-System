# Training the dispatcher
The dispatcher guesses where a hidden rider is. It learned from 24,000 made-up escapes, in about 25 seconds on a normal processor.

- `node train.cjs` trains it and writes `game/DispatcherBrain.lua`.
- `node search.cjs` measures how often cops find a hidden rider, on towns and riders it never trained on.
- `sim.cjs` makes the towns, riders and escapes. Its inputs must match `game/Dispatcher.lua`; `tests/test_smart.py` checks that.

## Results (28 December 2026, 6,000 simulated searches, before disguises)
| Searching | Found | By stars, 1 to 4 |
|---|---|---|
| Old random search | 64% | 52, 66, 66, 72 |
| A simple rule | 85% | 74, 84, 88, 93 |
| Dispatcher for every cop | 92% | 82, 91, 96, 98 |
| **In the game** (0, 1, 2 or 3 smart cops by stars) | 81% | 51, 85, 92, 97 |

After 8 past escapes the rider is in its top 3 guesses 34% of the time, against 24% if it ignores habits.
Habits add only about 1 point to actual catches. Simulated riders are not real players, so expect different numbers in the game.
