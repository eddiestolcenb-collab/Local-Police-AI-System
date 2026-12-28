# Training the dispatcher
The dispatcher guesses where a hidden rider is. It learned from 24,000 made-up escapes, in about 25 seconds on a normal processor.

- `node train.cjs` trains it and writes `game/DispatcherBrain.lua`.
- `node search.cjs` measures how often cops find a hidden rider, on towns and riders it never trained on.
- `sim.cjs` makes the towns, riders and escapes. Its inputs must match `game/Dispatcher.lua`; `tests/test_smart.py` checks that.

`search.cjs` scores are simulated and too kind: they said 92% when the real game said 37%. Only trust `../benchmark/README.md`,
where the dispatcher ties with a random search.
