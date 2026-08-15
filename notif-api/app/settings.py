from __future__ import annotations

import json
import threading
from pathlib import Path
from typing import Any

from .store import DATA_DIR

SETTINGS_PATH = DATA_DIR / "settings.json"

DEFAULT_SETTINGS: dict[str, Any] = {
    "bundleIds": [
        "net.whatsapp.WhatsApp",
        "net.whatsapp.whatsapp",
        "net.whatsapp.WhatsApp.Mac",
        "net.whatsapp.WhatsAppDesktop",
        "_web_center_:web.web.whatsapp.com",
        "com.burbn.instagram",
        "com.zhiliaoapp.musically",
    ],
    "patterns": ["whatsapp"],
}


class Settings:
    def __init__(self, path: Path = SETTINGS_PATH) -> None:
        self.path = path
        self._lock = threading.Lock()
        self.path.parent.mkdir(parents=True, exist_ok=True)
        if not self.path.exists():
            self.save(DEFAULT_SETTINGS)

    def load(self) -> dict[str, Any]:
        with self._lock:
            try:
                raw = json.loads(self.path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError):
                raw = {}
        bundle_ids = [
            str(item).strip()
            for item in raw.get("bundleIds", DEFAULT_SETTINGS["bundleIds"])
            if str(item).strip()
        ]
        patterns = [
            str(item).strip().lower()
            for item in raw.get("patterns", DEFAULT_SETTINGS["patterns"])
            if str(item).strip()
        ]
        return {"bundleIds": bundle_ids, "patterns": patterns}

    def save(self, payload: dict[str, Any]) -> dict[str, Any]:
        bundle_ids: list[str] = []
        seen: set[str] = set()
        for item in payload.get("bundleIds") or []:
            value = str(item).strip()
            key = value.lower()
            if not value or key in seen:
                continue
            seen.add(key)
            bundle_ids.append(value)
        patterns = []
        seen_pat: set[str] = set()
        for item in payload.get("patterns") or []:
            value = str(item).strip().lower()
            if not value or value in seen_pat:
                continue
            seen_pat.add(value)
            patterns.append(value)
        data = {"bundleIds": bundle_ids, "patterns": patterns}
        with self._lock:
            self.path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        return data

    def allows(self, bundle_id: str | None) -> bool:
        identifier = (bundle_id or "").strip()
        if not identifier:
            return False
        from .filters import canonical_bundle_id

        cfg = self.load()
        candidates = {identifier.lower(), canonical_bundle_id(identifier).lower()}
        allowed = [item.lower() for item in cfg["bundleIds"]]
        for candidate in candidates:
            if not candidate:
                continue
            if candidate.startswith("_web_center_:") and any(
                token in candidate for token in ("instagram", "tiktok")
            ):
                continue
            if candidate in allowed:
                return True
            if any(candidate == item or candidate.startswith(item + ".") for item in allowed):
                return True
        lowered = identifier.lower()
        if lowered.startswith("_web_center_:") and any(
            token in lowered for token in ("instagram", "tiktok")
        ):
            return False
        return any(pattern in lowered for pattern in cfg["patterns"] if pattern)
