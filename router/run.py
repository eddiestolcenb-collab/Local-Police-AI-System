"""Keeps the PC's model server and the router running. Started by the "Cop AI" scheduled task."""
import ctypes
import json
import os
import subprocess
import sys
import time
from ctypes import wintypes
from pathlib import Path

HERE = Path(__file__).parent
k32 = ctypes.WinDLL("kernel32", use_last_error=True)


class Limits(ctypes.Structure):  # JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    _fields_ = [("times", ctypes.c_int64 * 2), ("flags", wintypes.DWORD),
                ("sizes", ctypes.c_size_t * 2), ("active", wintypes.DWORD),
                ("affinity", ctypes.c_size_t), ("priority", wintypes.DWORD * 2),
                ("io", ctypes.c_uint64 * 6), ("memory", ctypes.c_size_t * 4)]


# Everything started below stops when this program stops.
k32.CreateJobObjectW.restype = wintypes.HANDLE
k32.GetCurrentProcess.restype = wintypes.HANDLE
k32.SetInformationJobObject.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD]
k32.AssignProcessToJobObject.argtypes = [wintypes.HANDLE, wintypes.HANDLE]
job = k32.CreateJobObjectW(None, None)
limits = Limits(flags=0x2000)
if not (k32.SetInformationJobObject(job, 9, ctypes.byref(limits), ctypes.sizeof(limits))
        and k32.AssignProcessToJobObject(job, k32.GetCurrentProcess())):
    sys.exit(f"job setup failed: {ctypes.get_last_error()}")

TRAINED = True  # False goes back to the 1.7B model; the laptops then need their old model file back too
MODEL = "cop-0.6b.gguf" if TRAINED else "Qwen3-1.7B-Q4_K_M.gguf"
keys = json.loads((HERE / "keys.json").read_text())
python = str(Path(sys.executable).with_name("python.exe"))
COMMANDS = {
    "model": ([str(HERE / "llama/llama-server.exe"), "-m", str(HERE / MODEL),
               "--host", "127.0.0.1", "--port", "8081", "--jinja", "-ngl", "99", "-fa", "on",
               "-ctk", "q8_0", "-ctv", "q8_0", "--kv-unified", "-np", "4", "-c", "4096",
               "--cache-prompt"], {"LLAMA_API_KEY": keys["WORKER_KEY"]}),
    "router": ([python, "-m", "uvicorn", "router:app", "--host", "127.0.0.1", "--port", "8000",
                "--no-access-log"], {"GAME_KEY": keys["GAME_KEY"], "WORKER_KEY": keys["WORKER_KEY"],
                                  "COP_AI_TRAINED": "1" if TRAINED else "0"}),
}
running = {}
while True:
    for name, (command, extra) in COMMANDS.items():
        if name not in running or running[name].poll() is not None:
            with open(HERE / f"{name}.log", "w") as log:
                running[name] = subprocess.Popen(command, cwd=HERE, env={**os.environ, **extra},
                                                 stdout=log, stderr=log, creationflags=0x08000000)
    time.sleep(10)
