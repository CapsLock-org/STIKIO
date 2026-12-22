#!/usr/bin/env python3
"""Fill FR metadata, attach build to version 1.0, optionally exclude China."""

import time
import jwt
import requests
from pathlib import Path

KEY_ID = "ZNYSM37U59"
ISSUER = "3ee4ebf8-0654-4ec0-a3bf-2176c6362823"
key = Path.home().joinpath("Downloads", "AuthKey_ZNYSM37U59.p8").read_text()
now = int(time.time())
tok = jwt.encode(
    {"iss": ISSUER, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
    key,
    algorithm="ES256",
    headers={"kid": KEY_ID},
)
H = {
    "Authorization": f"Bearer {tok}",
    "Accept": "application/json",
    "Content-Type": "application/json",
}
APP = "6847040111"
VER = "cbf60798-d1bb-40a0-872c-06f2f469fa8e"
BUILD = "5a28d39e-8286-4491-b2ba-d104f7035059"
FR_LOC = "f9ceffeb-34bd-4f54-9cae-516497430d41"


def api(method, path, **kwargs):
    r = requests.request(
        method,
        f"https://api.appstoreconnect.apple.com{path}",
        headers=H,
        timeout=90,
        **kwargs,
    )
    return r


# 1) Fill French localization
fr_body = {
    "data": {
        "type": "appStoreVersionLocalizations",
        "id": FR_LOC,
        "attributes": {
            "description": (
                "Stikio vous aide a creer des stickers WhatsApp a partir de photos, "
                "videos, de l'appareil photo ou de texte — avec un son optionnel.\n\n"
                "Creez des packs, personnalisez vos stickers et ajoutez-les a WhatsApp "
                "en un seul geste. Tout se passe sur votre appareil."
            ),
            "keywords": "sticker,whatsapp,emoji,creer,pack,photo,anime,son,WAStickerApps",
            "supportUrl": "https://paisible-cf0fa.web.app",
            "marketingUrl": "https://capslockdev.com",
            "promotionalText": (
                "Creez des stickers a partir de photos, videos, texte et son — "
                "puis ajoutez-les a WhatsApp en un tap."
            ),
        },
    }
}
r = api("PATCH", f"/v1/appStoreVersionLocalizations/{FR_LOC}", json=fr_body)
print("FR_META", r.status_code, r.text[:300] if r.status_code >= 400 else "OK")

# 2) Attach build to version
attach = {
    "data": {"type": "builds", "id": BUILD},
}
r = api("PATCH", f"/v1/appStoreVersions/{VER}/relationships/build", json=attach)
print("ATTACH_BUILD", r.status_code, r.text[:400] if r.text else "OK")

# Verify build
r = api("GET", f"/v1/appStoreVersions/{VER}/build")
data = r.json().get("data")
print(
    "VERSION_BUILD",
    data["id"] if data else None,
    data["attributes"].get("version") if data else None,
)

# 3) Check China territory availability ids
r = api(
    "GET",
    "/v2/appAvailabilities/6847040111/territoryAvailabilities?limit=200&include=territory",
)
print("TERRITORIES_STATUS", r.status_code)
included = {x["id"]: x for x in (r.json().get("included") or [])}
china = []
for t in r.json().get("data") or []:
    tid = (t.get("relationships") or {}).get("territory", {}).get("data", {}).get("id")
    if tid in ("CHN", "China"):
        china.append(t)
    # territory id is often the country code as id
    if tid == "CHN" or (included.get(tid) or {}).get("attributes", {}).get("currency") and tid == "CHN":
        china.append(t)

# Find CHN by scanning included + relationships
for t in r.json().get("data") or []:
    rel = ((t.get("relationships") or {}).get("territory") or {}).get("data") or {}
    if rel.get("id") == "CHN":
        print("CHINA_AVAIL", t["id"], t.get("attributes"))
        # Set available=false for China to clear compliance blockers for submission
        body = {
            "data": {
                "type": "territoryAvailabilities",
                "id": t["id"],
                "attributes": {"available": False},
            }
        }
        p = api("PATCH", f"/v2/territoryAvailabilities/{t['id']}", json=body)
        print("DISABLE_CHINA", p.status_code, p.text[:300] if p.text else "OK")

print("DONE")
