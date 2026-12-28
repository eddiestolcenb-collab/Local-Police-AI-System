"""Ask one model the kept-back questions and save its answers, speed and graphics card time.

python training/measure.py <llama folder> <model.gguf> <result.json> [--trained] [--parallel 4]
Starts its own copy of the model on port 8181, so the live cop AI is left alone.
"""
import argparse
import json
import random
import re
import subprocess
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(HERE.parent / "router")]
import core  # noqa: E402
from chases import distinct  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("llama")
ap.add_argument("model")
ap.add_argument("out")
ap.add_argument("--trained", action="store_true", help="use the short prompts the trained model learns")
ap.add_argument("--parallel", type=int, default=4)
ap.add_argument("--moves", type=int, default=300)
ap.add_argument("--lines", type=int, default=100)
args = ap.parse_args()
URL = "http://127.0.0.1:8181"


def gpu_seconds(pid):
    """Graphics card time this program has used since it started."""
    script = ("(Get-CimInstance Win32_PerfRawData_GPUPerformanceCounters_GPUEngine -Filter \"Name like 'pid[_]%d[_]%%'\""
              " | Measure-Object RunningTime -Sum).Sum" % pid)
    raw = subprocess.run(["powershell.exe", "-NoProfile", "-Command", script], capture_output=True, text=True).stdout.strip()
    return float(raw or 0) / 1e7


def ask(payload):
    request = urllib.request.Request(URL + "/v1/chat/completions", json.dumps(payload).encode(),
                                     {"Content-Type": "application/json"})
    start = time.perf_counter()
    with urllib.request.urlopen(request, timeout=60) as response:
        data = json.load(response)
    return data["choices"][0]["message"]["content"], time.perf_counter() - start, data["usage"]


def run(kind, payloads):
    before, start = gpu_seconds(server.pid), time.perf_counter()
    with ThreadPoolExecutor(args.parallel) as pool:
        answers = list(pool.map(ask, payloads))
    wall = time.perf_counter() - start
    gpu = gpu_seconds(server.pid) - before
    times = sorted(t for _, t, _ in answers)
    n = len(answers)
    stats = {"answers_per_second": round(n / wall, 2), "median_seconds": round(times[n // 2], 2),
             "slowest_5_percent": round(times[int(n * 0.95) - 1], 2), "gpu_ms_per_answer": round(1000 * gpu / n, 1),
             "prompt_tokens": round(sum(u["prompt_tokens"] for *_, u in answers) / n),
             "reply_tokens": round(sum(u["completion_tokens"] for *_, u in answers) / n)}
    print(kind, stats, flush=True)
    return [text for text, *_ in answers], stats


random.seed(5)
states = distinct(args.moves, 20261227)
situations = [f"{who}:{what}" for who, group in core.LINES.items() for what in group]
asked = [situations[i % len(situations)] for i in range(args.lines)]
if args.trained:
    core.TRAINED = True
server = subprocess.Popen([str(Path(args.llama) / "llama-server.exe"), "-m", args.model, "--host", "127.0.0.1", "--port", "8181",
                           "--jinja", "-ngl", "99", "-fa", "on", "-ctk", "q8_0", "-ctv", "q8_0", "--kv-unified", "-np", "4",
                           "-c", "4096", "--cache-prompt"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    for _ in range(120):
        try:
            urllib.request.urlopen(URL + "/health", timeout=2)
            break
        except OSError:
            time.sleep(0.5)
    move_payloads = [core.build_payload("tactic", s, None) for s in states]
    line_payloads = [core.build_payload("bark", None, a) for a in asked]
    for p in (move_payloads[0], line_payloads[0]):  # warm up
        ask(p)
    moves, move_stats = run("moves", move_payloads)
    lines, line_stats = run("lines", line_payloads)
finally:
    server.terminate()
    server.wait()

parsed = [core.parse_reply("tactic", m) for m in moves]
result = {"model": Path(args.model).name, "moves": move_stats, "lines": line_stats,
          "bad_format": sum(p is None for p in parsed),
          "bad_lines": sum(core.parse_reply("bark", text) is None for text in lines),
          "answers": [{"state": s, "reply": p} for s, p in zip(states, parsed)],
          "said": [{"situation": a, "line": re.sub(r"\s+", " ", core.parse_reply("bark", text) or "")} for a, text in zip(asked, lines)]}
Path(args.out).write_text(json.dumps(result, indent=1), encoding="utf-8")
print("bad format", result["bad_format"], "| bad lines", result["bad_lines"])
