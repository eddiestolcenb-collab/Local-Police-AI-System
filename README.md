# Local-Police-AI-System
Uses local processing power to run AI models that control police NPCs in a Roblox e-bike game.

- `game/`: a starter game (city, e-bike, cop bikes). Put your router address in `router_url.txt`, run
  `python game/build.py`, then open `game/EBikeChase.rbxlx` in Roblox Studio. Not yet tested in Studio.
- `roblox/`: the cop AI scripts, usable in any game.
- `router/`: the web service between Roblox and the models.

Without a router or secret key, cops use simple built-in rules.

## Measured speed (Qwen3-0.6B Q4_K_M, cop tactic requests)
| Machine | 1 at a time | 4 at once | 16 at once |
|---|---|---|---|
| Gaming PC (RX 6600) | 3.2 req/s, 0.23 s | 4.6 req/s, 0.59 s | 5.8 req/s, 2.7 s |
| Laptop A (processor only) | 1.2 req/s, 0.78 s | 1.9 req/s, 1.9 s | not tested |
| Laptop B (processor only) | 1.2 req/s, 0.79 s | 1.8 req/s, 2.0 s | not tested |

Times are the median wait for one answer. The laptops' built-in graphics were not picked up by llama.cpp.
Laptop C was not tested. Keep `slots` at 4 on the laptops.

A chase every 2 minutes with a check every 10 s is 3 requests per player per 2 minutes, so 100 players
average 2.5 req/s, against about 7 req/s for the 1.7B model on the PC. 300 players would average
7.5 req/s, which is too many.

## Qwen3-1.7B on the gaming PC
With example chases in the prompt (now built into `core.py`): 4.4 req/s one at a time (0.23 s),
7.1 req/s with 4 at once (0.57 s). Not tested on the laptops. The 0.6B speeds above were measured
before the examples were added.

## Neither model chooses tactics reliably
Matches with simple chase rules, on 60 sample chases (all replies were valid JSON):

| Prompt | 0.6B | 1.7B |
|---|---|---|
| Original | 8 | 22 |
| With example chases (used now) | 7 | 34 |

The 1.7B radio lines are sensible but mostly repeat the examples. All tactic calls go to the
coordinator (1.7B on the PC). The laptops (0.6B) are backups: they take tactics and chat only if the PC is down.
`ruleTactic` in `CopDirector` steps in when the AI is busy or too slow. To use the rules for every
chase instead, change `reply and reply.tactic or ruleTactic(own)` to `ruleTactic(own)`.

## Street lines (barks)
The game sends a speaker and a situation, such as `cop:crashed`. `router/lines.json` lists them all, with
hand-written lines that show the 1.7B model the style. If the model is busy or down, one of those lines is
used instead. Add your own situations there. The 0.6B model was too unreliable for this.
```lua
AIClient.request("bark", player, { text = "cop:crashed" }, function(reply) ... end)
```

## 1. Each worker (llama.cpp)
```bash
./llama-server -m Qwen3-0.6B-Q4_K_M.gguf --host 0.0.0.0 --port 8081 --api-key "$WORKER_KEY" \
  --jinja -ngl 99 -fa on -ctk q8_0 -ctv q8_0 --kv-unified -np 4 -c 4096 --cache-prompt
```
Use `Qwen3-1.7B-Q4_K_M.gguf` on the coordinator (the gaming PC in `workers.json`).
`--api-key` stops other devices on your network using the worker.
On the PC, 8 slots was slower than 4.
Raise `-np` and `-c` together (about 1024 per slot), and match `slots` in `router/workers.json`.

## 2. Router (on the PC)
```powershell
pip install -r router/requirements.txt
```
```powershell
$env:GAME_KEY = "<long random secret>"; $env:WORKER_KEY = "<same as the workers>"; cd router; uvicorn router:app --host 127.0.0.1 --port 8000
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
