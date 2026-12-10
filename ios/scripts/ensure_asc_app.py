#!/usr/bin/env python3
"""Register the Missing Beat bundle id and app record with the App Store Connect API.

Reads ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_P8 from the environment. Never prints the key.
Pass --testers to add the account holder to an internal TestFlight group.
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

BUNDLE = "uk.co.teexpress.missingbeat"
SKU = "missingbeat001"
NAMES = ("Missing Beat", "Missing Beat: Music Quiz")
LOCALE = "en-GB"


def pem_text():
    raw = os.environ.get("ASC_KEY_P8", "").strip()
    if not raw:
        sys.exit("ASC_KEY_P8 is empty")
    if "PRIVATE KEY" not in raw:
        try:
            raw = base64.b64decode(raw).decode()
        except Exception:
            sys.exit("ASC_KEY_P8 is not a PEM private key")
    if not raw.endswith("\n"):
        raw += "\n"
    if "PRIVATE KEY" not in raw:
        sys.exit("ASC_KEY_P8 is not a PEM private key")
    return raw


def bearer():
    key_id = os.environ.get("ASC_KEY_ID", "").strip()
    issuer = os.environ.get("ASC_ISSUER_ID", "").strip()
    if not key_id or not issuer:
        sys.exit("ASC_KEY_ID or ASC_ISSUER_ID is empty")
    now = int(time.time())
    try:
        token = jwt.encode(
            {"iss": issuer, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
            pem_text().encode(),
            algorithm="ES256",
            headers={"kid": key_id, "typ": "JWT"},
        )
    except Exception as error:
        sys.exit(f"Could not sign the App Store Connect token ({type(error).__name__})")
    return token if isinstance(token, str) else token.decode()


def call(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(
        "https://api.appstoreconnect.apple.com" + path,
        data=data,
        method=method,
        headers={
            "Authorization": "Bearer " + bearer(),
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request) as response:
            raw = response.read().decode()
            return response.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as error:
        raw = error.read().decode()
        try:
            payload = json.loads(raw)
        except Exception:
            payload = {"errors": [{"status": str(error.code), "detail": "non-JSON response"}]}
        return error.code, payload


def details(payload):
    parts = []
    for err in (payload or {}).get("errors") or []:
        parts.append(
            " ".join(
                bit
                for bit in (
                    str(err.get("status") or ""),
                    err.get("code") or "",
                    err.get("title") or "",
                    err.get("detail") or "",
                )
                if bit
            )
        )
    return "; ".join(parts) or "no error detail"


def ensure_bundle():
    status, payload = call("GET", "/v1/bundleIds?filter[identifier]=" + urllib.parse.quote(BUNDLE) + "&limit=5")
    if status != 200:
        sys.exit(f"Could not list bundle ids: {status} {details(payload)}")
    if payload.get("data"):
        item = payload["data"][0]
        print(f"Bundle id already registered: {item['attributes'].get('identifier')} ({item['id']})")
        return item["id"]
    status, payload = call(
        "POST",
        "/v1/bundleIds",
        {
            "data": {
                "type": "bundleIds",
                "attributes": {"identifier": BUNDLE, "name": "Missing Beat", "platform": "IOS"},
            }
        },
    )
    if status not in (200, 201) or not payload.get("data"):
        sys.exit(f"Could not register bundle id {BUNDLE}: {status} {details(payload)}")
    item = payload["data"]
    print(f"Registered bundle id {item['attributes'].get('identifier')} ({item['id']})")
    return item["id"]


def find_app():
    status, payload = call("GET", "/v1/apps?filter[bundleId]=" + urllib.parse.quote(BUNDLE) + "&limit=5")
    if status != 200:
        sys.exit(f"Could not list apps: {status} {details(payload)}")
    if payload.get("data"):
        return payload["data"][0]
    return None


def ensure_app(bundle_resource_id):
    existing = find_app()
    if existing:
        attrs = existing["attributes"]
        print(f"App record exists: {attrs.get('name')} sku={attrs.get('sku')} locale={attrs.get('primaryLocale')} id={existing['id']}")
        return existing
    last = ""
    for name in NAMES:
        status, payload = call(
            "POST",
            "/v1/apps",
            {
                "data": {
                    "type": "apps",
                    "attributes": {"name": name, "primaryLocale": LOCALE, "sku": SKU},
                    "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle_resource_id}}},
                }
            },
        )
        if status in (200, 201) and payload.get("data"):
            attrs = payload["data"]["attributes"]
            print(f"Created app record: {attrs.get('name')} sku={attrs.get('sku')} locale={attrs.get('primaryLocale')} id={payload['data']['id']}")
            return payload["data"]
        last = f"{status} {details(payload)}"
        print(f"Could not create '{name}': {last}")
        if status == 409:
            continue
        break
    existing = find_app()
    if existing:
        attrs = existing["attributes"]
        print(f"App record exists: {attrs.get('name')} id={existing['id']}")
        return existing
    sys.exit(
        "Apple's App Store Connect API will not create the app record "
        f"({last}). The bundle id {BUNDLE} is registered. "
        "The account holder has to create it once in App Store Connect: "
        "Apps, New App, iOS, name Missing Beat, language English (UK), "
        f"bundle id {BUNDLE}, SKU {SKU}. "
        "If that name is taken, use Missing Beat: Music Quiz."
    )


def account_holder():
    status, payload = call("GET", "/v1/users?limit=50")
    if status != 200:
        sys.exit(f"Could not list users: {status} {details(payload)}")
    for user in payload.get("data") or []:
        roles = (user.get("attributes") or {}).get("roles") or []
        if "ACCOUNT_HOLDER" in roles:
            return user
    sys.exit("No account holder user was returned by the API")


def ensure_internal_tester(app):
    app_id = app["id"]
    holder = account_holder()
    attrs = holder.get("attributes") or {}
    email = attrs.get("username") or ""
    print(f"Account holder: {attrs.get('firstName') or ''} {attrs.get('lastName') or ''} <{email}>")
    status, payload = call("GET", f"/v1/apps/{app_id}/betaGroups?limit=20")
    if status != 200:
        sys.exit(f"Could not list TestFlight groups: {status} {details(payload)}")
    group = None
    for item in payload.get("data") or []:
        if (item.get("attributes") or {}).get("isInternalGroup"):
            group = item
            break
    if group is None:
        status, payload = call(
            "POST",
            "/v1/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {"name": "Internal", "isInternalGroup": True},
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            },
        )
        if status not in (200, 201) or not payload.get("data"):
            print(f"Could not create an internal group: {status} {details(payload)}")
            print("The account holder can still open TestFlight; that role already sees internal builds.")
            return
        group = payload["data"]
        print(f"Created internal group {group['attributes'].get('name')} ({group['id']})")
    else:
        print(f"Internal group: {group['attributes'].get('name')} ({group['id']})")
    status, payload = call(
        "POST",
        "/v1/betaTesters",
        {
            "data": {
                "type": "betaTesters",
                "attributes": {
                    "email": email,
                    "firstName": attrs.get("firstName") or "Kapil",
                    "lastName": attrs.get("lastName") or "Account",
                },
                "relationships": {
                    "betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}
                },
            }
        },
    )
    if status in (200, 201):
        print("Account holder is an internal tester")
        return
    text = details(payload).lower()
    if status in (409, 422) or "already" in text or "exist" in text:
        print(f"Account holder is already on TestFlight ({status})")
        return
    print(f"Could not add the account holder as a tester: {status} {details(payload)}")
    print("The account holder can still open TestFlight; that role already sees internal builds.")


def main():
    bundle_id = ensure_bundle()
    app = ensure_app(bundle_id)
    if "--testers" in sys.argv:
        ensure_internal_tester(app)


if __name__ == "__main__":
    main()
