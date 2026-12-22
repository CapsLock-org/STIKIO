#!/usr/bin/env python3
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
GROUP = "2d892922-e5a9-4e6f-8544-f2815e089450"
KNOWN = "5a28d39e-8286-4491-b2ba-d104f7035059"


def get(path):
    return requests.get(f"https://api.appstoreconnect.apple.com{path}", headers=H, timeout=60)


def post(path, body):
    return requests.post(
        f"https://api.appstoreconnect.apple.com{path}", headers=H, json=body, timeout=60
    )


def patch(path, body):
    return requests.patch(
        f"https://api.appstoreconnect.apple.com{path}", headers=H, json=body, timeout=60
    )


# List builds
r = get(f"/v1/builds?filter[app]={APP}&limit=20")
print("LIST", r.status_code, "count", len(r.json().get("data") or []))
builds = r.json().get("data") or []
for x in builds:
    a = x["attributes"]
    print(
        " ",
        x["id"],
        "v",
        a.get("version"),
        a.get("processingState"),
        "expired=",
        a.get("expired"),
    )

if not builds:
    b = get(f"/v1/builds/{KNOWN}")
    print("KNOWN", b.status_code)
    if b.ok:
        builds = [b.json()["data"]]
        print(" ", KNOWN, builds[0]["attributes"].get("version"))

# Prefer latest non-expired VALID build
build_id = None
for x in builds:
    a = x["attributes"]
    if a.get("processingState") == "VALID" and not a.get("expired"):
        build_id = x["id"]
        break
if not build_id and builds:
    build_id = builds[0]["id"]
print("SELECTED", build_id)

if not build_id:
    raise SystemExit("No build found")

# Check beta review submission
sub = get(f"/v1/builds/{build_id}/betaAppReviewSubmission")
print("SUBMISSION", sub.status_code, sub.text[:400])

# If no submission, submit for beta review first (required for external groups)
if sub.status_code == 404 or not (sub.json().get("data")):
    body = {
        "data": {
            "type": "betaAppReviewSubmissions",
            "relationships": {
                "build": {"data": {"type": "builds", "id": build_id}}
            },
        }
    }
    s = post("/v1/betaAppReviewSubmissions", body)
    print("SUBMIT_REVIEW", s.status_code, s.text[:600])
else:
    print("ALREADY_SUBMITTED", sub.json()["data"]["attributes"])

# Add build to beta group
body = {
    "data": [{"type": "builds", "id": build_id}],
}
add = post(f"/v1/betaGroups/{GROUP}/relationships/builds", body)
print("ADD_TO_GROUP", add.status_code, add.text[:600])

# Verify
gb = get(f"/v1/betaGroups/{GROUP}/builds?limit=10")
print(
    "VERIFY",
    [
        (b["id"], b["attributes"].get("version"))
        for b in (gb.json().get("data") or [])
    ],
)
