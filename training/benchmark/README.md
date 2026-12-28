# Testing the cops in the real game
Robot riders ride whole chases in Roblox Studio, with the real game scripts. Results from 28 December 2026.
Robots are not people: they never crash or panic, so real players will give different numbers.

## Whole chases, up to 90 seconds, no police record
| | Chases | Caught | Got away | Still going |
|---|---|---|---|---|
| Before the fix | 43 | 0% | 12% | 88% |
| **After the fix** | 63 | 46% | 48% | 6% |

| After the fix | 1 star | 2 stars | 3 stars | 4 stars |
|---|---|---|---|---|
| Got away | 94% | 60% | 31% | 0% |
| Caught | 6% | 27% | 69% | 87% |

By bike speed, 38, 48 and 60 mph riders got away 32%, 43% and 67% of the time.
With a police record (tier 2: a car, a motorcycle and a helicopter): 47 chases, 47% caught, 21% away, 32% still going after 90 seconds.

## Finding a rider who is out of sight
| | Found again |
|---|---|
| Dispatcher against random search, same game | 57% of 86 and 57% of 83: a tie |
| With the final, shorter escape times | 41% of 135 |
| The same, rider changes clothes and colour at once | 10% of 136 |

The first dispatcher lost to random search (37% against 52%). It now learns from riders who hide nearby too, and picks places with a view
of the likely spots. It is no better than random search against these robots. It stays because it does no harm and gives the game its
"this one loves alleys" behaviour.

## Talking cop
37 of 40 new typed answers judged right. Word checks alone: 10 of 40.

## Older numbers that were wrong
An earlier version of this page said cops caught back up in 85 of 92 chases with a head start. Those robots braked at every crossing, which made
them too easy to follow. The results above use fixed robots, for both versions.

## Running it
`python make.py <this folder> <repo> <name> '{ "D" }' 0 false` makes `fix-<name>.rbxlx`; build the game first. Open it in Studio, pick Server Only and press
play. Results are printed as `CHASE` lines. `R` is random search, `D` the dispatcher, `X` the dispatcher with a disguised rider; the number is
the rider's police points, and `true` tests only the hiding part. `talk.lua` is the talking test.
