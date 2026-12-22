#!/usr/bin/env python3
"""Upload Stikio App Store screenshots via App Store Connect API."""

from __future__ import annotations

import hashlib
import json
import os
import time
from pathlib import Path

import jwt
import requests

KEY_ID = "ZNYSM37U59"
ISSUER_ID = "3ee4ebf8-0654-4ec0-a3bf-2176c6362823"
P8_PATH = Path.home() / "Downloads" / "AuthKey_ZNYSM37U59.p8"
APP_ID = "6847040111"
BASE = "https://api.appstoreconnect.apple.com"
ROOT = Path(__file__).resolve().parent / "ios_screenshots"

# Primary ASC locale is en-US. FR needs a separate localization.
UPLOADS = [
    ("en", "en-US", "APP_IPHONE_61", ROOT / "en" / "iphone_1179x2556"),
    ("en", "en-US", "APP_IPAD_PRO_3GEN_129", ROOT / "en" / "ipad_2048x2732"),
    ("fr", "fr-FR", "APP_IPHONE_61", ROOT / "fr" / "iphone_1179x2556"),
    ("fr", "fr-FR", "APP_IPAD_PRO_3GEN_129", ROOT / "fr" / "ipad_2048x2732"),
]


def token() -> str:
    now = int(time.time())
    payload = {
        "iss": ISSUER_ID,
        "iat": now,
        "exp": now + 20 * 60,
        "aud": "appstoreconnect-v1",
    }
    key = P8_PATH.read_text(encoding="utf-8")
    return jwt.encode(payload, key, algorithm="ES256", headers={"kid": KEY_ID})


def api(method: str, path: str, tok: str, **kwargs):
    headers = kwargs.pop("headers", {})
    headers.setdefault("Authorization", f"Bearer {tok}")
    headers.setdefault("Accept", "application/json")
    if "json" in kwargs:
        headers.setdefault("Content-Type", "application/json")
    r = requests.request(method, f"{BASE}{path}", headers=headers, timeout=120, **kwargs)
    if r.status_code >= 400:
        raise RuntimeError(f"{method} {path} -> {r.status_code}: {r.text[:800]}")
    return r.json() if r.content else {}


def get_version_and_localization(tok: str, locale: str) -> tuple[str, str]:
    data = api(
        "GET",
        f"/v1/apps/{APP_ID}/appStoreVersions?filter[platform]=IOS&limit=5",
        tok,
    )
    versions = data.get("data") or []
    if not versions:
        raise RuntimeError("No iOS appStoreVersion found")
    version_id = versions[0]["id"]

    locs = api(
        "GET",
        f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations",
        tok,
    ).get("data") or []
    for loc in locs:
        if loc["attributes"]["locale"] == locale:
            return version_id, loc["id"]

    # Create localization if missing
    created = api(
        "POST",
        "/v1/appStoreVersionLocalizations",
        tok,
        json={
            "data": {
                "type": "appStoreVersionLocalizations",
                "attributes": {"locale": locale},
                "relationships": {
                    "appStoreVersion": {
                        "data": {"type": "appStoreVersions", "id": version_id}
                    }
                },
            }
        },
    )
    return version_id, created["data"]["id"]


def get_or_create_set(tok: str, loc_id: str, display_type: str) -> str:
    sets = api(
        "GET",
        f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets",
        tok,
    ).get("data") or []
    for s in sets:
        if s["attributes"]["screenshotDisplayType"] == display_type:
            return s["id"]
    created = api(
        "POST",
        "/v1/appScreenshotSets",
        tok,
        json={
            "data": {
                "type": "appScreenshotSets",
                "attributes": {"screenshotDisplayType": display_type},
                "relationships": {
                    "appStoreVersionLocalization": {
                        "data": {
                            "type": "appStoreVersionLocalizations",
                            "id": loc_id,
                        }
                    }
                },
            }
        },
    )
    return created["data"]["id"]


def upload_file(tok: str, set_id: str, path: Path, position: int) -> None:
    file_size = path.stat().st_size
    reserved = api(
        "POST",
        "/v1/appScreenshots",
        tok,
        json={
            "data": {
                "type": "appScreenshots",
                "attributes": {
                    "fileName": path.name,
                    "fileSize": file_size,
                },
                "relationships": {
                    "appScreenshotSet": {
                        "data": {"type": "appScreenshotSets", "id": set_id}
                    }
                },
            }
        },
    )
    shot = reserved["data"]
    shot_id = shot["id"]
    ops = shot["attributes"].get("uploadOperations") or []
    raw = path.read_bytes()

    for op in ops:
        offset = op["offset"]
        length = op["length"]
        chunk = raw[offset : offset + length]
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders") or []}
        method = op["method"]
        url = op["url"]
        resp = requests.request(method, url, data=chunk, headers=headers, timeout=180)
        if resp.status_code >= 400:
            raise RuntimeError(
                f"Upload chunk failed {resp.status_code}: {resp.text[:400]}"
            )

    md5 = hashlib.md5(raw).hexdigest()
    api(
        "PATCH",
        f"/v1/appScreenshots/{shot_id}",
        tok,
        json={
            "data": {
                "type": "appScreenshots",
                "id": shot_id,
                "attributes": {
                    "uploaded": True,
                    "sourceFileChecksum": md5,
                },
            }
        },
    )
    print(f"  OK [{position}] {path.name} ({file_size} bytes) -> {shot_id}")


def main() -> None:
    if not P8_PATH.exists():
        raise SystemExit(f"Missing API key: {P8_PATH}")

    tok = token()
    print("Authenticated with App Store Connect API")

    for lang, locale, display_type, folder in UPLOADS:
        if not folder.is_dir():
            print(f"SKIP missing folder {folder}")
            continue
        files = sorted(folder.glob("*.png"))
        if not files:
            print(f"SKIP empty {folder}")
            continue
        print(f"\n== {locale} / {display_type} ==")
        _, loc_id = get_version_and_localization(tok, locale)
        set_id = get_or_create_set(tok, loc_id, display_type)
        print(f"screenshot set {set_id}")
        for i, f in enumerate(files, start=1):
            upload_file(tok, set_id, f, i)

    print("\nDone.")


if __name__ == "__main__":
    main()
