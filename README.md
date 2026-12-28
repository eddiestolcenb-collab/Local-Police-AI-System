# Local-Police-AI-System
Uses local processing power to run AI models that control police NPCs in a Roblox e-bike game.

- `game/`: a starter game (city, e-bike, cop bikes). Put your router address in `router_url.txt`, run
  `python game/build.py`, then open `game/EBikeChase.rbxlx` in Roblox Studio. Tested in Studio with the
  built-in rules on 28 December 2026. Not yet tested with the live AI, which needs the secret key in Roblox.
- `roblox/`: the cop AI scripts, usable in any game.
- `router/`: the web service between Roblox and the models.

Without a router or secret key, cops use simple built-in rules.

## The trained cop AI (in use)
A Qwen3-0.6B model trained on the game's own chase rules picks the cop moves. See `training/README.md`.
On 300 test chases it picks the right move 95% of the time, against 47% for the untrained Qwen3-1.7B used before.

| Machine | 1 at a time | 4 at once |
|---|---|---|
| Gaming PC (RX 6600), through the router | not measured | 0.30 s |
| Laptops A and B (processor only) | 0.61 s | 1.3 s |

Times are the median wait for one answer. All moves go to the PC. The laptops run the same model as backups
and only take over if the PC's model is down. Keep `slots` at 4.

The model file (397 MB) is not in this repo. Without it, set `TRAINED = False` in `router/run.py`, or leave
`COP_AI_TRAINED` unset, and use the untrained models: 1.7B on the PC and 0.6B on the laptops.

`ruleTactic` in `CopDirector` follows the same rules and steps in when the AI is busy or too slow.

## Smarter cops
Clues and disguises, a dispatcher that learns how riders hide, and cops you can talk to. How it works: `SMART-COPS.md`.
Numbers to change: `game/SmartConfig.lua`. A map needs `Zone` = `alley` or `plaza` on its zones, garages and workshops for hiding places.
Before publishing, answer the AI questions in Roblox's Maturity & Compliance questionnaire: limited interactions, no memory between visits.

## Street lines (barks)
The game sends a speaker and a situation, such as `cop:crashed`. The router answers with one of
1,495 hand-written lines (about 60 for each situation), so shouts use no AI. To change them, edit `training/lines_cop.txt` or
`training/lines_town.txt`, then run `python training/texts.py --write`. A new situation also needs a few lines in
`router/lines.json`, which the untrained 1.7B model uses as examples.
```lua
AIClient.request("bark", player, { text = "cop:crashed" }, function(reply) ... end)
```

## 1. Each worker (llama.cpp)
```bash
./llama-server -m cop-0.6b.gguf --host 0.0.0.0 --port 8081 --api-key "$WORKER_KEY" \
  --jinja -ngl 99 -fa on -ctk q8_0 -ctv q8_0 --kv-unified -np 4 -c 4096 --cache-prompt
```
Every worker must run the same trained model.
`--api-key` stops other devices on your network using the worker.
On the PC, 8 slots was slower than 4.
Raise `-np` and `-c` together (about 1024 per slot), and match `slots` in `router/workers.json`.

## 2. Router (on the PC)
```powershell
pip install -r router/requirements.txt
```
```powershell
$env:GAME_KEY = "<long random secret>"; $env:WORKER_KEY = "<same as the workers>"; $env:COP_AI_TRAINED = "1"; cd router; uvicorn router:app --host 127.0.0.1 --port 8000
```
Then make it public with Tailscale Funnel (free, no domain, the address stays the same):
```powershell
tailscale funnel --bg --https=443 http://127.0.0.1:8000
```
To make it private again:
```powershell
tailscale funnel --https=443 off
```

Settings (environment variables): `QUEUE_WAIT` 0.4 s (wait for a free slot), `DEADLINE` 3 s
(wait for the answer), `COOLDOWN` 4 s (per player, per message kind).

Speed test: `python bench.py http://127.0.0.1:8081 --parallel 4 --total 40`

## 3. Roblox Studio
1. Game Settings > Security > Allow HTTP Requests.
2. Creator Dashboard > Secrets: add `COP_AI_KEY` with the same value as `GAME_KEY`, limited to your router's domain.
3. Make a folder `ServerScriptService/CopAI`. Add `Config`, `Barks`, `Filter`, `AIClient`, `GameHooks`
   as ModuleScripts and `CopDirector` as a Script.
4. Add `CopRadio` as a LocalScript in `StarterPlayerScripts`.
5. Connect `GameHooks` to your cop driving code.

Shopkeeper or quest chat, from another server script:
```lua
AIClient.request("chat", player, { text = message }, function(reply)
	local safe = Filter(reply or Barks("chat"), player)
	-- show `safe` if it is not nil
end)
```

## Not included
The optional DistilBERT pre-filter and LoRA adapters. Cop driving and pathfinding stay in your game.

## Tested
`python tests/test_core.py` checks validation, cooldowns, least-busy choice, slot limits and fallbacks
with fake workers. On the PC the grammar, the model and the FastAPI router were also run (wrong key rejected,
extra requests fall back). Not yet run: the Roblox scripts.

## Starter game: criminal profile and map markers

`game/PowerModeConfig.lua` holds tiers, crimes, fading, prices and jail; `game/PoliceConfig.lua` holds backup and other police
numbers. `python tests/test_profile.py` checks the rules (it needs a Lua 5.1 DLL).

The scripts find places through a `Workspace.Markers` folder, so a new map only needs its own. Markers are Parts, normally
invisible with CanCollide and CanQuery off. If one is missing, that feature stays off and the output shows one warning.

| In `Markers` | What to add | Used for |
|---|---|---|
| `RoadNodes` | A part on the ground at every junction and road end, under 200 studs apart (needed for chases) | Where cops appear and turn |
| `Roads` | A box covering each road, long side along the road, middle on the centre line. Attribute `Zone`: `street` or `highway` | Wrong side, highway limits |
| `Zones` | A box on each area. Attribute `Zone`: `sidewalk`, `alley`, `plaza` or `bike_lane`. The smallest box wins | Cop tactics |
| `PatrolPoints` | A part per parked cop, front facing where it looks | Cops who spot riders |
| `WalkPaths` | A folder per block, with parts named 1, 2, 3... in a loop (at least 2) | Townspeople, 911 calls |
| `Garages`, `Workshops`, `Chargers` | One or more pads each | Fading, bike changes and paying, battery |
| `Breakers` | Parts as wide as the road, facing along it | Scaffolds to drop on cops |
| `Cameras` | A part beside the road for each | Speed cameras |
| `Jail` | A floor part `Yard`, and a folder `Chores` with any number of parts | Jail time |

The map also needs a `SpawnLocation`, and walls around the jail yard.
