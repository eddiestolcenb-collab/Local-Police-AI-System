# Training the small cop AI

| File | What it does |
|---|---|
| `lines_cop.txt`, `lines_town.txt`, `callouts.txt` | 1,495 street lines and 180 radio callouts, written by hand. `texts.py` checks them |
| `chases.py` | Makes realistic chases and marks the best move, by rules read from the owner's picks |
| `picks.py`, `picks.json` | The 40 tricky chases, the owner's picks, and a check of the rules against them |
| `page/index.html` | The tap-to-pick page |
| `make_data.py` | Writes `train.jsonl` and `test.jsonl` |
| `train.py` | The training itself, for the rented machine |
| `measure.py`, `score.py` | The test: right moves, speed, graphics card time |

## Results before training
300 kept-back chases marked with the owner's rules, 4 requests at a time on an RX 6600:

| Model | Right moves | Card time per move | Card time per line |
|---|---|---|---|
| Qwen3-1.7B, in use then | 47% | 134 ms | 103 ms |
| Qwen3-0.6B, not trained | 39% | 93 ms | 69 ms |
| Qwen3-0.6B with the short prompts (speed preview only) | not trained for them | 54 ms | 46 ms |

Always answering PURSUE would score 75%, so look at the score for each move too.

## Results after training (27 December 2026)
| Model | Right moves | Card time per move | Card time per line |
|---|---|---|---|
| Trained Qwen3-0.6B, Q4_K_M | 95% | 57 ms | 17 ms |

By move: PURSUE 217/226, FALL_BACK 20/27, FLANK 26/26, ROADBLOCK 21/21. No replies in the wrong format.
Street lines do **not** pass: about half are new, and many of those make no sense, at temperature 0.7, 0.5 and 0.3.
In use since 28 December 2026 for cop moves only. Shouts are picked from the hand-written lines instead
(`router/shouts.json`, made by `python texts.py --write`). Training took 8 minutes on an RTX A4000, and the rental cost $0.08.

## Steps
1. `python picks.py check` shows how well the rules in `chases.py` explain the picks in `picks.json`.
2. `python make_data.py out` and `python ../tests/test_training.py`.
3. Rent one RTX A5000 pod (or RTX 4090): official RunPod PyTorch image, 40 GB container disk, no network volume. Confirm the price first.
4. Copy `out/*.jsonl` and `train.py` over, then:
   ```
   python -m venv --system-site-packages tr && tr/bin/pip install transformers peft
   tr/bin/python train.py --smoke
   HF_HUB_OFFLINE=1 USE_HUB_KERNELS=NO tr/bin/python train.py
   # put the base model's own tokenizer files back in merged/, or the converter fails
   git clone --depth 1 -b b13741 https://github.com/ggml-org/llama.cpp
   python -m venv conv && conv/bin/pip install -r llama.cpp/requirements/requirements-convert_hf_to_gguf.txt
   conv/bin/python llama.cpp/convert_hf_to_gguf.py merged --outfile cop-f16.gguf --outtype f16
   ```
5. Copy `cop-f16.gguf` and `report.json` back, then delete the pod.
6. `llama-quantize cop-f16.gguf cop-0.6b.gguf Q4_K_M`, then `measure.py ... --trained` and `score.py`.
7. Only if it passes: put it on every worker and set `COP_AI_TRAINED=1` for the router.
