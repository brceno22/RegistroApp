from __future__ import annotations

# Avisos del iPhone (iPhone Mirroring). Apple los guarda con el bundle de iOS.
IPHONE_CANONICAL = {
    "com.burbn.instagram": "Instagram",
    "com.zhiliaoapp.musically": "TikTok",
}

IPHONE_HOST_MARKERS = (
    "screencontinuity",
    "iphone.mirroring",
    "sharingd.continuity",
)

WEB_PREFIX = "_web_center_:"


def _lower(bundle_id: str | None) -> str:
    return (bundle_id or "").strip().lower()


def canonical_bundle_id(bundle_id: str | None) -> str:
    identifier = (bundle_id or "").strip()
    lowered = identifier.lower()
    if not lowered:
        return ""
    if lowered.startswith(WEB_PREFIX):
        return identifier
    if lowered.startswith("com.burbn.instagram") or "burbn.instagram" in lowered:
        return "com.burbn.instagram"
    if lowered.startswith("com.zhiliaoapp.musically") or (
        "musically" in lowered and "lemon" not in lowered
    ):
        return "com.zhiliaoapp.musically"
    return identifier


def is_iphone_app(bundle_id: str | None) -> bool:
    return canonical_bundle_id(bundle_id) in IPHONE_CANONICAL


def is_iphone_host(bundle_id: str | None) -> bool:
    lowered = _lower(bundle_id)
    return any(marker in lowered for marker in IPHONE_HOST_MARKERS)


def display_name(bundle_id: str | None) -> str:
    identifier = (bundle_id or "").strip()
    lowered = identifier.lower()
    canonical = canonical_bundle_id(identifier)
    if canonical in IPHONE_CANONICAL:
        return IPHONE_CANONICAL[canonical]
    if "whatsapp" in lowered:
        return "WhatsApp"
    if "gmail" in lowered or "google.mail" in lowered:
        return "Gmail"
    if identifier.startswith(WEB_PREFIX):
        return identifier.split(":", 1)[-1]
    if "." in identifier:
        return identifier.rsplit(".", 1)[-1]
    return identifier or "Unknown"
