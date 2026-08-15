from __future__ import annotations

import asyncio
import logging
from typing import Any

from . import filters, nc
from .settings import Settings
from .store import NotificationStore

log = logging.getLogger("notif-api.watcher")


class Watcher:
    def __init__(self, store: NotificationStore, settings: Settings, interval: float = 1.5) -> None:
        self.store = store
        self.settings = settings
        self.interval = interval
        self.last_rec_id = 0
        self.last_error: str | None = None
        self.fda_denied = False
        self.running = False

    def _pick_bundle(self, raw: dict[str, Any]) -> str | None:
        seen: list[str] = []
        for item in [
            raw.get("bundleId"),
            raw.get("hostBundleId"),
            *(raw.get("candidates") or []),
        ]:
            text = filters.canonical_bundle_id(item) or (item or "").strip()
            if text and text not in seen:
                seen.append(text)
        for candidate in seen:
            if self.settings.allows(candidate):
                return candidate
        return None

    def _ingest(self, raw: dict[str, Any]) -> bool:
        bundle_id = self._pick_bundle(raw)
        if not bundle_id:
            return False
        if not (raw.get("title") or raw.get("subtitle") or raw.get("body")):
            return False
        host_id = (raw.get("hostBundleId") or "").strip()
        iphone = (
            filters.is_iphone_app(bundle_id)
            or filters.is_iphone_host(host_id)
            or bool(raw.get("iphone"))
        )
        record = {
            "id": raw.get("id"),
            "receivedAt": raw.get("receivedAt"),
            "bundleId": bundle_id,
            "sourceApp": filters.display_name(bundle_id),
            "sourceDevice": "iphone" if iphone else "mac",
            "title": raw.get("title"),
            "subtitle": raw.get("subtitle"),
            "body": raw.get("body"),
            "origin": "iphone-mirror" if iphone else "notification-center",
        }
        if host_id and host_id.lower() != bundle_id.lower():
            record["hostBundleId"] = host_id
        return self.store.append(record)

    def poll_once(self) -> int:
        try:
            rows = nc.fetch_records(self.last_rec_id)
            self.last_error = None
            self.fda_denied = False
        except nc.NotificationCenterError as exc:
            self.last_error = str(exc)
            self.fda_denied = exc.fda_denied
            log.warning("notification center: %s", exc)
            return 0

        added = 0
        for row in rows:
            rec_id = int(row["rec_id"])
            if rec_id > self.last_rec_id:
                self.last_rec_id = rec_id
            if self._ingest(row):
                added += 1
        return added

    async def run(self) -> None:
        self.running = True
        log.info("watcher started")
        while self.running:
            await asyncio.to_thread(self.poll_once)
            await asyncio.sleep(self.interval)

    def stop(self) -> None:
        self.running = False
