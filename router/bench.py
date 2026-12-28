"""Measure one llama-server:  python bench.py http://127.0.0.1:8081 --parallel 4 --total 40"""
import argparse
import json
import os
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from core import build_payload, parse_reply

ap = argparse.ArgumentParser()
ap.add_argument("url")
ap.add_argument("--parallel", type=int, default=4)
ap.add_argument("--total", type=int, default=40)
args = ap.parse_args()


def one(i):
    payload = build_payload("tactic", {"heat": 1 + i % 5, "suspectSpeed": 40 + i % 70,
                                       "zone": "highway", "distance": 20 + i * 7 % 300,
                                       "copsNearby": i % 6}, None)
    headers = {"Content-Type": "application/json"}
    if os.environ.get("WORKER_KEY"):
        headers["Authorization"] = "Bearer " + os.environ["WORKER_KEY"]
    request = urllib.request.Request(args.url.rstrip("/") + "/v1/chat/completions",
                                     json.dumps(payload).encode(), headers)
    start = time.perf_counter()
    with urllib.request.urlopen(request, timeout=120) as response:
        content = json.load(response)["choices"][0]["message"]["content"]
    return time.perf_counter() - start, parse_reply("tactic", content) is not None


start = time.perf_counter()
with ThreadPoolExecutor(args.parallel) as pool:
    results = list(pool.map(one, range(args.total)))
wall = time.perf_counter() - start
times = sorted(t for t, _ in results)
print(f"{args.total / wall:.1f} req/s | median {times[len(times) // 2]:.2f}s | "
      f"95th {times[int(len(times) * 0.95) - 1]:.2f}s | valid JSON {sum(ok for _, ok in results)}/{args.total}")
