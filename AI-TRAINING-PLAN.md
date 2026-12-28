# Plan: train a smaller cop AI

Status: trained for $0.08, and the rented machine is deleted. Cop moves pass (95%), street lines don't.
In use since 28 December 2026 for moves; street lines are picked from the hand-written ones. Results are in training/README.md.

## Goal
Replace the 1.7B model with a trained 0.6B model that is better at cop moves and street lines and does less work per answer.
We switch only if it wins the test below.

## Before training
1. Finish and Studio-test the criminal profile, so the information the AI gets stops changing.
2. Measure the current model: matching moves, line quality, speed, and graphics card use for the same 200 requests.

## Training examples
| Set | Amount | Where they come from |
|---|---|---|
| Cop moves | about 3,000 | Made-up chases covering stars, speed, zone, distance and number of cops |
| Street lines | about 1,500 | Cop and bystander lines for each situation, family friendly |
| Kept back for the test | 300 moves, 100 lines | Never used in training |

You choose the best move in about 40 tricky chases. Those choices decide how the rest are marked, so the AI learns your
judgement and not only the game's current rules. No player chat or player data is used.

## Training
- Start from Qwen3-0.6B. Train a small add-on (LoRA), merge it, and convert it to the same file type used now (GGUF, Q4_K_M).
- Rent one RTX A5000 on RunPod. The gaming PC has an AMD RX 6600, which most training tools don't support well on Windows.
- Only the made-up examples and the public model go to RunPod. No keys, addresses or player data.
- The prompt can drop its worked examples after training, which also means less work per answer.

## Cost
Prices from runpod.io/pricing, checked 27 December 2026. An RTX A5000 has the same 24 GB as an RTX 4090, which is plenty for a model this small.

| Item | Estimate |
|---|---|
| RTX A5000, $0.27 per hour, up to 3 hours | $0.81 |
| 40 GB of temporary disk for 3 hours | about $0.02 |
| **Most it should cost** | **about $0.85** |
| If no A5000 is free: RTX 4090, $0.89 per hour, up to 3 hours | $2.69 |
| **Hard stop** | **$5** |

The machine is deleted right after the model file is copied back, because rented machines keep charging until then.

## Pass or fail
The trained model replaces the current one only if all of these hold on the kept-back test:
- Cop moves: at least 90% right, and better than the current model.
- Lines: none unsafe or off-topic, and you like them at least as much in a blind side-by-side.
- Less graphics card time per answer than the 1.7B model. A plug-in watt meter would give the true power number.
- Every reply still fits the game's format, and speed is no worse.

If it fails, the current model stays. The old model file is kept either way, so switching back is quick.

## Who does what
- Owner: sign in to RunPod, approve the spend, choose the 40 moves, pick favourite lines.
- Claude: examples, training script, tests, installing the winner.
