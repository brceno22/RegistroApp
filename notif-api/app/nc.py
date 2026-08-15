from __future__ import annotations

import plistlib
import sqlite3
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from uuid import UUID

COCOA_EPOCH = datetime(2001, 1, 1, tzinfo=timezone.utc)

GROUP_DB = Path.home() / "Library/Group Containers/group.com.apple.usernoted/db2/db"

FDA_HELP = (
    "No se puede leer el Centro de notificaciones. "
    "Ajustes del Sistema → Privacidad y seguridad → Acceso completo al disco → "
    "activa el Python de notif-api/.venv (y Registro si la app levantó la API). "
    "Si no instalaste el agent: cd notif-api && ./install.sh"
)


class NotificationCenterError(Exception):
    def __init__(self, message: str, *, fda_denied: bool = False) -> None:
        super().__init__(message)
        self.fda_denied = fda_denied


def darwin_user_db() -> Path | None:
    try:
        raw = subprocess.check_output(["getconf", "DARWIN_USER_DIR"], text=True).strip()
    except (OSError, subprocess.CalledProcessError):
        return None
    path = Path(raw) / "com.apple.notificationcenter/db2/db"
    return path if path.exists() else None


def locate_db() -> Path:
    for candidate in (GROUP_DB, darwin_user_db()):
        if candidate is not None and candidate.exists():
            return candidate
    raise NotificationCenterError(
        "No se encontró la base db2 del Centro de notificaciones.",
        fda_denied=not GROUP_DB.parent.parent.exists(),
    )


def can_read_db() -> tuple[bool, str | None, Path | None]:
    try:
        path = locate_db()
        path.read_bytes()[:16]
        return True, None, path
    except PermissionError:
        return False, FDA_HELP, None
    except NotificationCenterError as exc:
        return False, str(exc), None
    except OSError as exc:
        denied = getattr(exc, "errno", None) in {1, 13}
        return False, FDA_HELP if denied else str(exc), None


def cocoa_to_iso(value: float | None) -> str | None:
    if not value:
        return None
    dt = COCOA_EPOCH + timedelta(seconds=float(value))
    return dt.replace(microsecond=0).isoformat().replace("+00:00", "Z")


def _as_str(value: Any) -> str | None:
    if value is None:
        return None
    if isinstance(value, bytes):
        try:
            value = value.decode("utf-8")
        except UnicodeDecodeError:
            return None
    text = str(value).strip()
    return text or None


def _from_req(req: dict[str, Any]) -> tuple[str | None, str | None, str | None]:
    return _as_str(req.get("titl")), _as_str(req.get("subt")), _as_str(req.get("body"))


def decode_request(blob: bytes | None) -> tuple[str | None, str | None, str | None]:
    payload = decode_payload(blob)
    return payload["title"], payload["subtitle"], payload["body"]


def decode_payload(blob: bytes | None) -> dict[str, Any]:
    empty: dict[str, Any] = {
        "title": None,
        "subtitle": None,
        "body": None,
        "app": None,
        "iphone": False,
        "candidates": [],
    }
    if not blob:
        return empty
    try:
        parsed = plistlib.loads(blob)
    except Exception:
        return empty
    title, subtitle, body = _extract_fields(parsed)
    app = _extract_app(parsed)
    candidates = _bundle_candidates(parsed)
    if app and app not in candidates:
        candidates.insert(0, app)
    return {
        "title": title,
        "subtitle": subtitle,
        "body": body,
        "app": app,
        "iphone": _looks_iphone(parsed),
        "candidates": candidates,
    }


def _extract_app(obj: Any) -> str | None:
    if isinstance(obj, dict):
        for key in ("app", "appl"):
            value = _as_str(obj.get(key))
            if value and "." in value:
                return value
        req = obj.get("req")
        if isinstance(req, dict):
            nested = _extract_app(req)
            if nested:
                return nested
        for value in obj.values():
            nested = _extract_app(value)
            if nested:
                return nested
    elif isinstance(obj, list):
        for item in obj:
            nested = _extract_app(item)
            if nested:
                return nested
    return None


def _bundle_candidates(obj: Any) -> list[str]:
    found: list[str] = []
    seen: set[str] = set()

    def add(value: Any) -> None:
        text = _as_str(value)
        if not text:
            return
        key = text.lower()
        if key in seen:
            return
        if "." not in text:
            return
        if " " in text or len(text) > 180:
            return
        seen.add(key)
        found.append(text)

    def walk(node: Any) -> None:
        if isinstance(node, dict):
            for key, value in node.items():
                if str(key).lower() in {"app", "appl", "iden"}:
                    add(value)
                walk(value)
        elif isinstance(node, list):
            for item in node:
                walk(item)
        else:
            text = _as_str(node)
            if text and (
                text.startswith("com.burbn.")
                or text.startswith("com.zhiliaoapp.")
                or "whatsapp" in text.lower()
                or "instagram" in text.lower()
                or "musically" in text.lower()
            ):
                add(text)

    walk(obj)
    return found


def _looks_iphone(obj: Any) -> bool:
    tokens = ("iphone", "ios.bundle", "screencontinuity", "iphone mirroring")

    def walk(node: Any) -> bool:
        if isinstance(node, dict):
            for key, value in node.items():
                lowered = str(key).lower()
                if any(token in lowered for token in tokens):
                    return True
                if walk(value):
                    return True
        elif isinstance(node, list):
            for item in node:
                if walk(item):
                    return True
        elif isinstance(node, str):
            lowered = node.lower()
            return any(token in lowered for token in tokens)
        return False

    return walk(obj)


def _extract_fields(obj: Any) -> tuple[str | None, str | None, str | None]:
    if isinstance(obj, dict):
        req = obj.get("req")
        if isinstance(req, dict):
            title, subtitle, body = _from_req(req)
            if title or subtitle or body:
                return title, subtitle, body
        if any(key in obj for key in ("titl", "subt", "body")):
            title, subtitle, body = _from_req(obj)
            if title or subtitle or body:
                return title, subtitle, body
        for value in obj.values():
            found = _extract_fields(value)
            if any(found):
                return found
    elif isinstance(obj, list):
        for item in obj:
            found = _extract_fields(item)
            if any(found):
                return found
    return None, None, None


def _uuid_str(value: Any) -> str | None:
    if value is None:
        return None
    if isinstance(value, bytes) and len(value) == 16:
        try:
            return str(UUID(bytes=value))
        except ValueError:
            return value.hex()
    text = str(value).strip()
    return text or None


def _connect(db_path: Path) -> sqlite3.Connection:
    uri = f"file:{db_path}?mode=ro"
    conn = sqlite3.connect(uri, uri=True, timeout=5)
    conn.row_factory = sqlite3.Row
    return conn


def fetch_records(since_rec_id: int = 0) -> list[dict[str, Any]]:
    db_path = locate_db()
    try:
        conn = _connect(db_path)
    except PermissionError as exc:
        raise NotificationCenterError(FDA_HELP, fda_denied=True) from exc
    except sqlite3.OperationalError as exc:
        message = str(exc).lower()
        if "authorization" in message or "denied" in message or "unable to open" in message:
            raise NotificationCenterError(FDA_HELP, fda_denied=True) from exc
        raise NotificationCenterError(str(exc)) from exc

    try:
        rows = conn.execute(
            """
            SELECT r.rec_id, r.uuid, r.data, r.delivered_date, a.identifier
            FROM record r
            LEFT JOIN app a ON a.app_id = r.app_id
            WHERE r.rec_id > ?
            ORDER BY r.rec_id ASC
            """,
            (since_rec_id,),
        ).fetchall()
    finally:
        conn.close()

    records: list[dict[str, Any]] = []
    for row in rows:
        payload = decode_payload(row["data"])
        host_id = row["identifier"] or ""
        inner_app = payload.get("app") or ""
        bundle_id = inner_app or host_id
        records.append(
            {
                "rec_id": int(row["rec_id"]),
                "id": _uuid_str(row["uuid"]),
                "bundleId": bundle_id,
                "hostBundleId": host_id,
                "title": payload["title"],
                "subtitle": payload["subtitle"],
                "body": payload["body"],
                "receivedAt": cocoa_to_iso(row["delivered_date"]),
                "iphone": bool(payload.get("iphone")),
                "candidates": [host_id, inner_app, *payload.get("candidates", [])],
            }
        )
    return records


def list_apps() -> list[dict[str, Any]]:
    db_path = locate_db()
    try:
        conn = _connect(db_path)
    except PermissionError as exc:
        raise NotificationCenterError(FDA_HELP, fda_denied=True) from exc
    try:
        rows = conn.execute(
            """
            SELECT a.identifier AS identifier, COUNT(r.rec_id) AS count
            FROM app a
            LEFT JOIN record r ON r.app_id = a.app_id
            GROUP BY a.identifier
            ORDER BY count DESC, identifier ASC
            """
        ).fetchall()
    finally:
        conn.close()
    return [{"bundleId": row["identifier"], "count": int(row["count"])} for row in rows]
