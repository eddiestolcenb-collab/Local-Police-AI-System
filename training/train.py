"""Trains the small cop AI. Runs on the rented machine, inside a folder with train.jsonl and test.jsonl:

pip install transformers peft && python train.py
It writes merged/ (the finished model) and report.json. `--smoke` does 4 steps to prove the machine works.
"""
import argparse
import json
import math
import random
import time

import torch
from peft import LoraConfig, get_peft_model
from transformers import AutoModelForCausalLM, AutoTokenizer

ap = argparse.ArgumentParser()
ap.add_argument("--base", default="Qwen/Qwen3-0.6B")
ap.add_argument("--epochs", type=int, default=4)
ap.add_argument("--batch", type=int, default=16)
ap.add_argument("--rate", type=float, default=2e-4)
ap.add_argument("--smoke", action="store_true")
args = ap.parse_args()
random.seed(1)
torch.manual_seed(1)
started = time.time()


def read(name):
    with open(name, encoding="utf-8") as file:
        return [json.loads(line) for line in file]


tokenizer = AutoTokenizer.from_pretrained(args.base)
END = tokenizer.convert_tokens_to_ids("<|im_end|>")
PAD = tokenizer.convert_tokens_to_ids("<|endoftext|>")


def encode(row):
    """The prompt is text exactly as the server sends it, so no chat template is used here."""
    prompt = tokenizer(row["prompt"], add_special_tokens=False)["input_ids"]
    reply = tokenizer(row["reply"], add_special_tokens=False)["input_ids"] + [END]
    return prompt + reply, [-100] * len(prompt) + reply  # only the reply is learned


def batch_of(rows):
    width = max(len(ids) for ids, _ in rows)
    ids = torch.tensor([i + [PAD] * (width - len(i)) for i, _ in rows])
    labels = torch.tensor([t + [-100] * (width - len(t)) for _, t in rows])
    mask = torch.tensor([[1] * len(i) + [0] * (width - len(i)) for i, _ in rows])
    return {"input_ids": ids.cuda(), "attention_mask": mask.cuda(), "labels": labels.cuda()}


@torch.no_grad()
def move_accuracy(model, rows, prompt_for):
    """Share of kept-back chases where the first choice is the right move."""
    model.eval()
    right, by_move = 0, {}
    tokenizer.padding_side, tokenizer.pad_token = "left", "<|endoftext|>"
    for start in range(0, len(rows), 50):
        part = rows[start:start + 50]
        inputs = tokenizer([prompt_for(r["state"]) + '{"tactic": "' for r in part], return_tensors="pt", padding=True,
                           add_special_tokens=False).to("cuda")
        out = model.generate(**inputs, max_new_tokens=6, do_sample=False, pad_token_id=PAD, eos_token_id=END)
        for row, text in zip(part, tokenizer.batch_decode(out[:, inputs["input_ids"].shape[1]:])):
            good = text.split('"')[0] == row["tactic"]
            right += good
            seen = by_move.setdefault(row["tactic"], [0, 0])
            seen[0] += good
            seen[1] += 1
    model.train()
    return right / len(rows), by_move


train, test = read("train.jsonl"), read("test.jsonl")
example = next(r["prompt"] for r in train if r["kind"] == "move")
before, after = example.split('{"heat"')[0], example[example.index("}") + 1:]


def prompt_for(state):
    order = ("heat", "suspectSpeed", "distance", "copsNearby", "battery", "riders", "zone")  # core.clean_state's order
    return before + json.dumps({k: state[k] for k in order if k in state}) + after


data = [encode(r) for r in train]
print(len(data), "examples, longest", max(len(i) for i, _ in data), "tokens", flush=True)
model = AutoModelForCausalLM.from_pretrained(args.base, dtype=torch.bfloat16).cuda()
model.config.use_cache = False
model = get_peft_model(model, LoraConfig(r=32, lora_alpha=64, lora_dropout=0.05, task_type="CAUSAL_LM", target_modules=[
    "q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"]))
for p in model.parameters():
    if p.requires_grad:
        p.data = p.data.float()
model.print_trainable_parameters()

steps = 4 if args.smoke else args.epochs * math.ceil(len(data) / args.batch)
optimizer = torch.optim.AdamW([p for p in model.parameters() if p.requires_grad], lr=args.rate, weight_decay=0.01)
warmup = max(1, steps // 20)
schedule = torch.optim.lr_scheduler.LambdaLR(optimizer, lambda n: min(1, (n + 1) / warmup) * 0.5 * (
    1 + math.cos(math.pi * min(1, n / steps))))
report, step = {"base": args.base, "examples": len(data), "checks": []}, 0
model.train()
while step < steps:
    random.shuffle(data)
    for start in range(0, len(data), args.batch):
        if step >= steps:
            break
        with torch.autocast("cuda", dtype=torch.bfloat16):
            loss = model(**batch_of(data[start:start + args.batch])).loss
        loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        optimizer.step()
        schedule.step()
        optimizer.zero_grad(set_to_none=True)
        step += 1
        if step % 25 == 0 or args.smoke:
            print(f"step {step}/{steps} loss {loss.item():.3f} time {time.time() - started:.0f}s", flush=True)
    score, by_move = move_accuracy(model, test[:50] if args.smoke else test, prompt_for)
    report["checks"].append({"step": step, "moves_right": score, "by_move": by_move})
    print(f"check at step {step}: {score:.1%} of kept-back moves right {by_move}", flush=True)

merged = model.merge_and_unload().to(torch.bfloat16)
merged.config.use_cache = True
merged.save_pretrained("merged")
tokenizer.save_pretrained("merged")
report["seconds"] = round(time.time() - started)
with open("report.json", "w") as file:
    json.dump(report, file, indent=1)
print("finished", report["checks"][-1], report["seconds"], "seconds")
