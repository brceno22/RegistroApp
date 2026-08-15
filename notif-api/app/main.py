from __future__ import annotations

import asyncio
import json
import logging
from contextlib import asynccontextmanager
from datetime import datetime
from typing import Any

from fastapi import FastAPI, HTTPException, Query
from fastapi.responses import FileResponse, JSONResponse, PlainTextResponse
from pydantic import BaseModel, Field

from . import filters, nc
from .settings import Settings
from .store import NotificationStore
from .watcher import Watcher

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

store = NotificationStore()
settings = Settings()
watcher = Watcher(store, settings)


class SettingsIn(BaseModel):
    bundleIds: list[str] = Field(default_factory=list)
    patterns: list[str] = Field(default_factory=list)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    task = asyncio.create_task(watcher.run())
    try:
        yield
    finally:
        watcher.stop()
        task.cancel()
        try:
            await task
        except asyncio.CancelledError:
            pass


app = FastAPI(
    title="notif-api",
    description="API local que archiva avisos permitidos en un JSONL por app.",
    lifespan=lifespan,
)


def _require_db() -> None:
    readable, error, _path = nc.can_read_db()
    if not readable:
        raise HTTPException(status_code=403, detail=error or nc.FDA_HELP)


@app.get("/health")
def health() -> dict[str, Any]:
    readable, error, path = nc.can_read_db()
    cfg = settings.load()
    payload: dict[str, Any] = {
        "status": "ok" if readable else "blocked",
        "watcher": watcher.running,
        "dbReadable": readable,
        "dbPath": str(path) if path else None,
        "lastError": watcher.last_error or error,
        "fdaDenied": watcher.fda_denied or (not readable and error == nc.FDA_HELP),
        "stored": len(store.list_all()),
        "allowedApps": cfg["bundleIds"],
        "patterns": cfg["patterns"],
    }
    if not readable:
        payload["help"] = nc.FDA_HELP
    return payload


@app.get("/settings")
def get_settings() -> dict[str, Any]:
    return settings.load()


@app.put("/settings")
def put_settings(payload: SettingsIn) -> dict[str, Any]:
    return settings.save(payload.model_dump())


@app.get("/notifications")
def notifications(
    limit: int = Query(default=100, ge=1, le=1000),
    since: str | None = Query(default=None, description="ISO-8601 inclusive lower bound"),
    app: str | None = Query(default=None, description="bundleId exacto"),
) -> dict[str, Any]:
    _require_db()
    records = store.list_all(bundle_id=app)
    if since:
        try:
            datetime.fromisoformat(since.replace("Z", "+00:00"))
        except ValueError as exc:
            raise HTTPException(status_code=400, detail="since must be ISO-8601") from exc
        records = [item for item in records if (item.get("receivedAt") or "") >= since]
    return {"count": len(records[:limit]), "notifications": records[:limit]}


@app.get("/export.jsonl")
def export_jsonl(app: str | None = Query(default=None)) -> Any:
    if app:
        path = store.path_for(app)
        if not path.exists():
            return PlainTextResponse("", media_type="application/x-ndjson")
        return FileResponse(path, media_type="application/x-ndjson", filename=path.name)
    lines = [json.dumps(record, ensure_ascii=False, sort_keys=True) for record in store.list_all()]
    return PlainTextResponse("\n".join(lines) + ("\n" if lines else ""), media_type="application/x-ndjson")


@app.get("/apps")
def apps() -> Any:
    cfg = settings.load()
    allowed = {item.lower() for item in cfg["bundleIds"]}
    try:
        items = nc.list_apps()
    except nc.NotificationCenterError as exc:
        status = 403 if exc.fda_denied else 500
        return JSONResponse(status_code=status, content={"detail": str(exc)})
    enriched = []
    seen = set()
    for item in items:
        bundle_id = item.get("bundleId") or ""
        enabled = settings.allows(bundle_id)
        exact = bundle_id.lower() in allowed
        iphone = filters.is_iphone_app(bundle_id)
        enriched.append({**item, "enabled": enabled, "exact": exact, "iphone": iphone})
        if bundle_id:
            seen.add(bundle_id.lower())
    for bundle_id in cfg["bundleIds"]:
        if bundle_id.lower() in seen:
            continue
        enriched.append(
            {
                "bundleId": bundle_id,
                "count": 0,
                "enabled": True,
                "exact": True,
                "iphone": filters.is_iphone_app(bundle_id),
                "awaiting": True,
            }
        )
    return {
        "count": len(enriched),
        "settings": cfg,
        "stored": store.stored_apps(),
        "apps": enriched,
    }
