"""HTTP front door.  Run:  uvicorn router:app --host 127.0.0.1 --port 8000"""
import hmac
import json
import os
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Literal

import httpx
from fastapi import FastAPI
from pydantic import BaseModel, Field

from core import Router, Worker

GAME_KEY = os.environ.get("GAME_KEY", "")
if len(GAME_KEY) < 24:
    raise SystemExit("Set GAME_KEY to a random secret of at least 24 characters.")
WORKER_KEY = os.environ.get("WORKER_KEY", "")  # must match llama-server --api-key


class Event(BaseModel):
    id: str = Field(max_length=64)
    player_id: int
    kind: Literal["tactic", "squad", "bark", "chat"]
    state: dict | None = None
    text: str | None = Field(default=None, max_length=300)


class Batch(BaseModel):
    events: list[Event] = Field(max_length=100)


@asynccontextmanager
async def lifespan(app):
    config = json.loads(Path(__file__).with_name("workers.json").read_text(encoding="utf-8"))
    headers = {"Authorization": f"Bearer {WORKER_KEY}"} if WORKER_KEY else {}
    async with httpx.AsyncClient(headers=headers, timeout=10,
                                 limits=httpx.Limits(max_connections=200)) as client:
        async def send(worker, payload):
            response = await client.post(f"{worker.url}/v1/chat/completions", json=payload)
            response.raise_for_status()
            return response.json()["choices"][0]["message"]["content"]

        app.state.router = Router(
            [Worker(**w) for w in config], send,
            queue_wait=float(os.environ.get("QUEUE_WAIT", 0.4)),
            deadline=float(os.environ.get("DEADLINE", 3.0)),
            cooldown=float(os.environ.get("COOLDOWN", 4.0)))
        yield


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)


MAX_BODY = 256 * 1024


class Gate:
    """Turns away wrong keys and oversized requests before the body is read."""

    def __init__(self, inner):
        self.inner = inner

    async def __call__(self, scope, receive, send):
        if scope["type"] == "http":
            headers = dict(scope["headers"])
            status = None
            if not hmac.compare_digest(headers.get(b"x-game-key", b""), GAME_KEY.encode()):
                status = 401
            elif scope["method"] == "POST":
                length = headers.get(b"content-length", b"")
                if not length.isdigit():
                    status = 411
                elif int(length) > MAX_BODY:
                    status = 413
            if status:
                await send({"type": "http.response.start", "status": status,
                            "headers": [(b"content-length", b"0"), (b"connection", b"close")]})
                await send({"type": "http.response.body", "body": b""})
                return
        elif scope["type"] == "websocket":
            return
        await self.inner(scope, receive, send)


app.add_middleware(Gate)


@app.post("/v1/batch")
async def batch(body: Batch):
    results = await app.state.router.handle_batch([e.model_dump() for e in body.events])
    return {"results": results}


@app.get("/health")
async def health():
    r = app.state.router
    return {"workers": [{"url": w.url, "role": w.role, "busy": w.busy, "slots": w.slots,
                         "down": r.clock() < w.down_until} for w in r.workers]}
