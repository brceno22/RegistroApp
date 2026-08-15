from __future__ import annotations

import json
import re
import threading
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from uuid import uuid4

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
APPS_DIR = DATA_DIR / "apps"


def _now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def safe_filename(bundle_id: str | None) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", bundle_id or "unknown")
    cleaned = cleaned.strip("._") or "unknown"
    return cleaned[:180]


class NotificationStore:
    def __init__(self, apps_dir: Path = APPS_DIR, data_dir: Path = DATA_DIR) -> None:
        self.apps_dir = apps_dir
        self.data_dir = data_dir
        self._lock = threading.Lock()
        self.apps_dir.mkdir(parents=True, exist_ok=True)
        self._seen: set[str] = set()
        self._migrate_legacy()
        self._load_seen()

    def path_for(self, bundle_id: str | None) -> Path:
        return self.apps_dir / f"{safe_filename(bundle_id)}.jsonl"

    def _iter_files(self) -> list[Path]:
        if not self.apps_dir.exists():
            return []
        return sorted(self.apps_dir.glob("*.jsonl"))

    def _read_file(self, path: Path) -> list[dict[str, Any]]:
        if not path.exists():
            return []
        records: list[dict[str, Any]] = []
        with path.open("r", encoding="utf-8") as handle:
            for line in handle:
                line = line.strip()
                if not line:
                    continue
                try:
                    records.append(json.loads(line))
                except json.JSONDecodeError:
                    continue
        return records

    def _migrate_legacy(self) -> None:
        legacy = self.data_dir / "notifications.jsonl"
        bak = self.data_dir / "notifications.jsonl.bak"
        source = legacy if legacy.exists() else None
        if source is None and bak.exists() and not self._iter_files():
            source = bak
        if source is None:
            return
        records = self._read_file(source)
        if not records:
            return
        grouped: dict[str, list[dict[str, Any]]] = {}
        for record in records:
            grouped.setdefault(safe_filename(record.get("bundleId")), []).append(record)
        for name, items in grouped.items():
            path = self.apps_dir / f"{name}.jsonl"
            with path.open("a", encoding="utf-8") as handle:
                for record in items:
                    handle.write(json.dumps(record, ensure_ascii=False, sort_keys=True) + "\n")
        if source == legacy:
            source.rename(legacy.with_suffix(".jsonl.bak"))

    def _load_seen(self) -> None:
        for record in self.list_all():
            self._seen.add(self._id_key(record))
            self._seen.add(self._content_key(record))

    @staticmethod
    def _id_key(record: dict[str, Any]) -> str:
        return f"id:{record.get('id') or ''}"

    @staticmethod
    def _content_key(record: dict[str, Any]) -> str:
        return "|".join(
            [
                str(record.get("bundleId") or ""),
                str(record.get("receivedAt") or ""),
                str(record.get("title") or ""),
                str(record.get("body") or ""),
            ]
        )

    def list_all(self, bundle_id: str | None = None) -> list[dict[str, Any]]:
        if bundle_id:
            records = self._read_file(self.path_for(bundle_id))
        else:
            records = []
            for path in self._iter_files():
                records.extend(self._read_file(path))
        records.sort(key=lambda item: item.get("receivedAt") or "", reverse=True)
        return records

    def stored_apps(self) -> list[dict[str, Any]]:
        result = []
        for path in self._iter_files():
            records = self._read_file(path)
            if not records:
                continue
            bundle_id = records[0].get("bundleId") or path.stem
            result.append(
                {
                    "bundleId": bundle_id,
                    "file": path.name,
                    "count": len(records),
                }
            )
        result.sort(key=lambda item: item["count"], reverse=True)
        return result

    def append(self, record: dict[str, Any]) -> bool:
        if not record.get("id"):
            record["id"] = str(uuid4())
        if not record.get("receivedAt"):
            record["receivedAt"] = _now_iso()
        record.setdefault("origin", "notification-center")
        id_key = self._id_key(record)
        content_key = self._content_key(record)
        path = self.path_for(record.get("bundleId"))
        with self._lock:
            if id_key in self._seen or content_key in self._seen:
                return False
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("a", encoding="utf-8") as handle:
                handle.write(json.dumps(record, ensure_ascii=False, sort_keys=True) + "\n")
            self._seen.add(id_key)
            self._seen.add(content_key)
        return True

    def append_many(self, records: list[dict[str, Any]]) -> int:
        return sum(1 for record in records if self.append(record))
