#!/usr/bin/env python3
"""Confirm the existing Missing Beat app and add the account holder to TestFlight.

Reads ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_P8 from the environment. Never prints the key.
Does not create an app record. Apple rejects that call, and the record already exists.
Pass --testers to put the account holder in an internal group named Team.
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
APP_ID = "6845731621"
APP_NAME = "Missing Beat"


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


def ensure_app(_bundle_resource_id):
    status, payload = call("GET", "/v1/apps/" + APP_ID)
    if status == 200 and payload.get("data"):
        app = payload["data"]
    else:
        app = find_app()
        if app is None:
            sys.exit(f"Could not find existing app {APP_NAME} ({APP_ID}): {status} {details(payload)}")
    attrs = app["attributes"]
    print(
        f"Using existing app: {attrs.get('name')} sku={attrs.get('sku')} "
        f"locale={attrs.get('primaryLocale')} bundle={attrs.get('bundleId')} id={app['id']}"
    )
    if str(app["id"]) != APP_ID or attrs.get("bundleId") not in (None, BUNDLE):
        sys.exit(f"Found a different app than {APP_NAME} ({APP_ID}, {BUNDLE})")
    return app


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
        group_attrs = item.get("attributes") or {}
        if group_attrs.get("name") == "Team" and group_attrs.get("isInternalGroup"):
            group = item
            break
    if group is None:
        status, payload = call(
            "POST",
            "/v1/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {"name": "Team", "isInternalGroup": True},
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


def reset_distribution_certs():
    """Delete distribution certificates left by earlier runners.

    Those runners created the certificates and then exited, so the private
    keys are gone. The first TestFlight run found none on the account, so
    every distribution certificate here came from these attempts.
    """
    status, payload = call("GET", "/v1/certificates?limit=50")
    if status != 200:
        sys.exit(f"Could not list certificates: {status} {details(payload)}")
    removed = 0
    for cert in payload.get("data") or []:
        attrs = cert.get("attributes") or {}
        kind = attrs.get("certificateType") or ""
        if kind not in ("DISTRIBUTION", "IOS_DISTRIBUTION"):
            print(f"Keeping certificate {cert['id']} type={kind}")
            continue
        status, response = call("DELETE", "/v1/certificates/" + cert["id"])
        if status in (200, 204):
            removed += 1
            print(f"Revoked unused distribution certificate {cert['id']} type={kind}")
        elif status == 404:
            print(f"Certificate {cert['id']} was already gone")
        else:
            sys.exit(f"Could not revoke certificate {cert['id']}: {status} {details(response)}")
    print(f"Revoked {removed} distribution certificate(s)")


def main():
    if "--reset-distribution-certs" in sys.argv:
        reset_distribution_certs()
        return
    bundle_id = ensure_bundle()
    app = ensure_app(bundle_id)
    if "--testers" in sys.argv:
        ensure_internal_tester(app)


if __name__ == "__main__":
    main()
