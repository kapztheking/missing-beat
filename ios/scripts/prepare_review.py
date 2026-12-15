#!/usr/bin/env python3
"""Fill the Missing Beat App Store version. Does not submit for review."""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import jwt

APP_ID = "6845731621"
LOCALE = "en-GB"
VERSION = "1.0"
BUILD_VERSION = "15"
COPYRIGHT = "2026 Tee Xpress"
SUBTITLE = "Guess the missing song word"
PROMOTIONAL = "Rush the clock and fill the missing word. Solo, a local battle, Hangman, and a daily set of ten songs."
KEYWORDS = "music,quiz,songs,trivia,guess,hangman,rush,titles,artists,daily,puzzle,beat"
SUPPORT_URL = "https://missing-beat-play.deed.page/support"
PRIVACY_URL = "https://missing-beat-play.deed.page/privacy"
MARKETING_URL = "https://missing-beat-play.deed.page/"
DESCRIPTION = """Missing Beat is a music-title quiz. Each round shows a song title with one word missing. Guess the word before the clock runs out.

Rush is a 60-second blast and the way to start. You can also play a Solo round, a local two-player battle, or Hangman with a large on-screen keyboard. A daily set of ten songs is the same for everyone that day. Easy mode gives you choices. Hard mode asks you to type.

Scores, streaks, and your nickname stay on this iPhone. There is no account, no tracking, and no ads. The background music and sound effects are original, and you can switch them off."""
SHOT_DIR = Path(__file__).resolve().parents[2] / "release" / "app-store" / "screenshots"
SHOTS = {
    "APP_IPHONE_67": [
        "iphone-6.9-01-menu.png",
        "iphone-6.9-02-rush.png",
        "iphone-6.9-03-hangman.png",
        "iphone-6.9-04-results.png",
    ],
    "APP_IPHONE_65": [
        "iphone-6.5-01-menu.png",
        "iphone-6.5-02-rush.png",
        "iphone-6.5-03-hangman.png",
        "iphone-6.5-04-results.png",
    ],
}
AGE_SCALES = {
    "alcoholTobaccoOrDrugUseOrReferences": "INFREQUENT_OR_MILD",
    "contests": "NONE",
    "gamblingSimulated": "NONE",
    "gunsOrOtherWeapons": "NONE",
    "horrorOrFearThemes": "NONE",
    "matureOrSuggestiveThemes": "NONE",
    "medicalOrTreatmentInformation": "NONE",
    "profanityOrCrudeHumor": "INFREQUENT_OR_MILD",
    "sexualContentGraphicAndNudity": "NONE",
    "sexualContentOrNudity": "INFREQUENT_OR_MILD",
    "violenceCartoonOrFantasy": "NONE",
    "violenceRealistic": "NONE",
    "violenceRealisticProlongedGraphicOrSadistic": "NONE",
    "ageRatingOverride": "NONE",
}
AGE_FLAGS = {
    "advertising": False,
    "ageAssurance": False,
    "gambling": False,
    "healthOrWellnessTopics": False,
    "lootBox": False,
    "messagingAndChat": False,
    "parentalControls": False,
    "unrestrictedWebAccess": False,
    "userGeneratedContent": False,
}
BLOCKERS = []


def pem_text():
    raw = os.environ.get("ASC_KEY_P8", "").strip()
    if not raw:
        sys.exit("ASC_KEY_P8 is empty")
    if "PRIVATE KEY" not in raw:
        import base64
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
            {"iss": issuer, "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
            pem_text().encode(),
            algorithm="ES256",
            headers={"kid": key_id, "typ": "JWT"},
        )
    except Exception as error:
        sys.exit(f"Could not sign the App Store Connect token ({type(error).__name__})")
    return token if isinstance(token, str) else token.decode()


def call(method, path, body=None, raw_body=None, headers=None):
    data = raw_body if raw_body is not None else (None if body is None else json.dumps(body).encode())
    request_headers = {"Authorization": "Bearer " + bearer()}
    if body is not None:
        request_headers["Content-Type"] = "application/json"
    if headers:
        request_headers.update(headers)
    request = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, data=data, method=method, headers=request_headers)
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
        parts.append(" ".join(str(bit) for bit in (err.get("status"), err.get("code"), err.get("title"), err.get("detail")) if bit))
    return "; ".join(parts) or "no error detail"


def required_attributes(payload):
    names = []
    for err in (payload or {}).get("errors") or []:
        if err.get("code") == "ENTITY_ERROR.ATTRIBUTE.REQUIRED":
            pointer = ((err.get("source") or {}).get("pointer") or "")
            names.append(pointer.rsplit("/", 1)[-1])
    return names


def note(message):
    print(message, flush=True)


def ensure_version():
    status, payload = call("GET", f"/v1/apps/{APP_ID}/appStoreVersions?limit=20")
    if status != 200:
        sys.exit(f"Could not list versions: {status} {details(payload)}")
    for item in payload.get("data") or []:
        attrs = item.get("attributes") or {}
        if attrs.get("platform") == "IOS" and attrs.get("versionString") == VERSION:
            note(f"Using version {VERSION} state={attrs.get('appStoreState')} id={item['id']}")
            return item
    status, payload = call("POST", "/v1/appStoreVersions", {
        "data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": VERSION, "copyright": COPYRIGHT, "releaseType": "MANUAL"},
            "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}},
        }
    })
    if status not in (200, 201) or not payload.get("data"):
        sys.exit(f"Could not create version {VERSION}: {status} {details(payload)}")
    note(f"Created version {VERSION} id={payload['data']['id']}")
    return payload["data"]


def patch_version(version):
    status, payload = call("PATCH", f"/v1/appStoreVersions/{version['id']}", {
        "data": {
            "type": "appStoreVersions",
            "id": version["id"],
            "attributes": {"copyright": COPYRIGHT, "releaseType": "MANUAL"},
        }
    })
    if status not in (200, 201):
        note(f"Could not set copyright: {status} {details(payload)}")
        BLOCKERS.append(f"copyright: {details(payload)}")
    else:
        note("Set copyright and manual release")


def ensure_localization(version):
    status, payload = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=20")
    if status != 200:
        sys.exit(f"Could not list version localizations: {status} {details(payload)}")
    for item in payload.get("data") or []:
        if (item.get("attributes") or {}).get("locale") == LOCALE:
            note(f"Using {LOCALE} version localization {item['id']}")
            return item
    status, payload = call("POST", "/v1/appStoreVersionLocalizations", {
        "data": {
            "type": "appStoreVersionLocalizations",
            "attributes": {"locale": LOCALE},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}},
        }
    })
    if status not in (200, 201) or not payload.get("data"):
        sys.exit(f"Could not create {LOCALE} localization: {status} {details(payload)}")
    note(f"Created {LOCALE} version localization {payload['data']['id']}")
    return payload["data"]


def fill_localization(localization):
    if len(KEYWORDS) > 100:
        sys.exit(f"Keywords are {len(KEYWORDS)} characters")
    if len(PROMOTIONAL) > 170:
        sys.exit(f"Promotional text is {len(PROMOTIONAL)} characters")
    if len(SUBTITLE) > 30:
        sys.exit(f"Subtitle is {len(SUBTITLE)} characters")
    status, payload = call("PATCH", f"/v1/appStoreVersionLocalizations/{localization['id']}", {
        "data": {
            "type": "appStoreVersionLocalizations",
            "id": localization["id"],
            "attributes": {
                "description": DESCRIPTION,
                "keywords": KEYWORDS,
                "promotionalText": PROMOTIONAL,
                "supportUrl": SUPPORT_URL,
                "marketingUrl": MARKETING_URL,
            },
        }
    })
    if status not in (200, 201):
        sys.exit(f"Could not fill version text: {status} {details(payload)}")
    note(f"Filled description, keywords ({len(KEYWORDS)}), promotional text, support and marketing URLs")


def app_info():
    status, payload = call("GET", f"/v1/apps/{APP_ID}/appInfos?limit=10")
    if status != 200 or not payload.get("data"):
        sys.exit(f"Could not list app infos: {status} {details(payload)}")
    return payload["data"][0]


def fill_app_info(info):
    status, payload = call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=20")
    if status != 200:
        sys.exit(f"Could not list app info localizations: {status} {details(payload)}")
    localization = None
    for item in payload.get("data") or []:
        if (item.get("attributes") or {}).get("locale") == LOCALE:
            localization = item
            break
    attributes = {"name": "Missing Beat", "subtitle": SUBTITLE, "privacyPolicyUrl": PRIVACY_URL}
    if localization is None:
        status, payload = call("POST", "/v1/appInfoLocalizations", {
            "data": {
                "type": "appInfoLocalizations",
                "attributes": {"locale": LOCALE, **attributes},
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}},
            }
        })
        if status not in (200, 201):
            sys.exit(f"Could not create app info localization: {status} {details(payload)}")
        note("Created en-GB app info localization")
    else:
        status, payload = call("PATCH", f"/v1/appInfoLocalizations/{localization['id']}", {
            "data": {"type": "appInfoLocalizations", "id": localization["id"], "attributes": attributes}
        })
        if status not in (200, 201):
            sys.exit(f"Could not update app info localization: {status} {details(payload)}")
        note("Updated name, subtitle, and privacy policy URL")
    status, payload = call("PATCH", f"/v1/appInfos/{info['id']}", {
        "data": {
            "type": "appInfos",
            "id": info["id"],
            "relationships": {
                "primaryCategory": {"data": {"type": "appCategories", "id": "GAMES"}},
                "primarySubcategoryOne": {"data": {"type": "appCategories", "id": "GAMES_MUSIC"}},
                "primarySubcategoryTwo": {"data": {"type": "appCategories", "id": "GAMES_TRIVIA"}},
            },
        }
    })
    if status not in (200, 201):
        note(f"Could not set categories: {status} {details(payload)}")
        BLOCKERS.append(f"categories: {details(payload)}")
    else:
        note("Set category Games, subcategories Music and Trivia")


def content_rights():
    # Song titles and artist names are shown, so this is third-party content.
    status, payload = call("PATCH", f"/v1/apps/{APP_ID}", {
        "data": {
            "type": "apps",
            "id": APP_ID,
            "attributes": {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"},
        }
    })
    if status not in (200, 201):
        note(f"Could not set content rights on the app: {status} {details(payload)}")
        BLOCKERS.append(f"content rights: {details(payload)}")
    else:
        note("Set content rights to USES_THIRD_PARTY_CONTENT because the game shows song titles and artist names")


def age_rating(info):
    status, payload = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
    if status != 200 or not payload.get("data"):
        note(f"Could not read the age rating declaration: {status} {details(payload)}")
        BLOCKERS.append(f"age rating lookup: {details(payload)}")
        return
    declaration_id = payload["data"]["id"]
    attributes = {**AGE_SCALES, **AGE_FLAGS}
    for _ in range(6):
        status, payload = call("PATCH", f"/v1/ageRatingDeclarations/{declaration_id}", {
            "data": {"type": "ageRatingDeclarations", "id": declaration_id, "attributes": attributes}
        })
        if status in (200, 201):
            note("Set the age rating declaration")
            return
        missing = required_attributes(payload)
        unknown = []
        for err in (payload or {}).get("errors") or []:
            if err.get("code") == "ENTITY_ERROR.ATTRIBUTE.UNKNOWN":
                pointer = ((err.get("source") or {}).get("pointer") or "")
                unknown.append(pointer.rsplit("/", 1)[-1])
        if unknown:
            for name in unknown:
                attributes.pop(name, None)
            note(f"Dropped unknown age rating fields: {', '.join(unknown)}")
            continue
        if missing:
            for name in missing:
                if name not in attributes:
                    attributes[name] = False if name[:1].islower() else "NONE"
            note(f"Added required age rating fields: {', '.join(missing)}")
            continue
        note(f"Could not set the age rating: {status} {details(payload)}")
        BLOCKERS.append(f"age rating: {details(payload)}")
        return
    BLOCKERS.append("age rating still rejected after retries")


def all_territories():
    territories = []
    path = "/v1/territories?limit=200"
    while path:
        status, payload = call("GET", path)
        if status != 200:
            return status, payload, []
        territories.extend(item["id"] for item in payload.get("data") or [])
        path = ((payload.get("links") or {}).get("next") or "").replace("https://api.appstoreconnect.apple.com", "")
    return 200, {}, territories


def pricing(info_unused=None):
    status, payload = call("GET", f"/v1/apps/{APP_ID}/appPricePoints?filter[territory]=GBR&limit=200")
    if status != 200:
        status, payload = call("GET", "/v1/appPricePoints?filter[territory]=GBR&limit=200")
    if status != 200:
        note(f"Could not list price points: {status} {details(payload)}")
        BLOCKERS.append(f"pricing lookup: {details(payload)}")
        return
    free = None
    for item in payload.get("data") or []:
        price = str((item.get("attributes") or {}).get("customerPrice") or "")
        if price in {"0", "0.0", "0.00"}:
            free = item
            break
    if free is None:
        note("No free price point was returned")
        BLOCKERS.append("pricing: no tier 0 price point")
        return
    price_id = "${price0}"
    status, payload = call("POST", "/v1/appPriceSchedules", {
        "data": {
            "type": "appPriceSchedules",
            "relationships": {
                "app": {"data": {"type": "apps", "id": APP_ID}},
                "baseTerritory": {"data": {"type": "territories", "id": "GBR"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": price_id}]},
            },
        },
        "included": [{
            "type": "appPrices",
            "id": price_id,
            "attributes": {"startDate": None},
            "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}},
        }],
    })
    if status not in (200, 201):
        note(f"Could not set the free price: {status} {details(payload)}")
        BLOCKERS.append(f"pricing: {details(payload)}")
        return
    note("Set the price to free in the UK base territory")
    status, payload = call("GET", f"/v1/apps/{APP_ID}/appAvailabilityV2")
    if status == 200 and payload.get("data"):
        note("Availability is already set")
        return
    status, payload, territories = all_territories()
    if status != 200 or not territories:
        note(f"Could not list territories: {status} {details(payload)}")
        BLOCKERS.append("territories: could not list them")
        return
    included = []
    links = []
    for territory in territories:
        local_id = "${" + territory + "}"
        links.append({"type": "territoryAvailabilities", "id": local_id})
        included.append({
            "type": "territoryAvailabilities",
            "id": local_id,
            "attributes": {"available": True},
            "relationships": {"territory": {"data": {"type": "territories", "id": territory}}},
        })
    status, payload = call("POST", "/v2/appAvailabilities", {
        "data": {
            "type": "appAvailabilities",
            "attributes": {"availableInNewTerritories": True},
            "relationships": {
                "app": {"data": {"type": "apps", "id": APP_ID}},
                "territoryAvailabilities": {"data": links},
            },
        },
        "included": included,
    })
    if status not in (200, 201):
        note(f"Could not set availability: {status} {details(payload)}")
        BLOCKERS.append(f"availability: {details(payload)}")
    else:
        note(f"Made the app available in {len(territories)} territories, including future ones")


def build_record():
    status, payload = call("GET", f"/v1/builds?filter[app]={APP_ID}&filter[version]={BUILD_VERSION}&limit=5")
    if status != 200 or not payload.get("data"):
        sys.exit(f"Could not find build {BUILD_VERSION}: {status} {details(payload)}")
    valid = [item for item in payload["data"] if (item.get("attributes") or {}).get("processingState") == "VALID"]
    chosen = valid[0] if valid else payload["data"][0]
    attrs = chosen.get("attributes") or {}
    note(f"Found build {attrs.get('version')} state={attrs.get('processingState')} id={chosen['id']}")
    return chosen


def export_compliance(build):
    status, payload = call("PATCH", f"/v1/builds/{build['id']}", {
        "data": {
            "type": "builds",
            "id": build["id"],
            "attributes": {"usesNonExemptEncryption": False},
        }
    })
    text = details(payload)
    if status in (200, 201):
        note("Set usesNonExemptEncryption to false on build 15")
    elif "already set" in text.lower():
        note("Export compliance was already set, so it was left unchanged")
    else:
        note(f"Could not set export compliance: {status} {text}")
        BLOCKERS.append(f"export compliance: {text}")


def attach_build(version, build):
    status, payload = call("PATCH", f"/v1/appStoreVersions/{version['id']}", {
        "data": {
            "type": "appStoreVersions",
            "id": version["id"],
            "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}},
        }
    })
    if status not in (200, 201):
        note(f"Could not attach build 15: {status} {details(payload)}")
        BLOCKERS.append(f"attach build: {details(payload)}")
    else:
        note("Attached build 15 to version 1.0")


def review_details(version):
    attributes = {
        "contactFirstName": "Kapil",
        "contactLastName": "Vaghela",
        "contactEmail": "kapz_news_booze@hotmail.com",
        "demoAccountRequired": False,
        "notes": "No account is required. The game works offline. Scores stay on the device.",
    }
    status, payload = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")
    if status == 200 and payload.get("data"):
        detail_id = payload["data"]["id"]
        status, payload = call("PATCH", f"/v1/appStoreReviewDetails/{detail_id}", {
            "data": {"type": "appStoreReviewDetails", "id": detail_id, "attributes": attributes}
        })
    else:
        status, payload = call("POST", "/v1/appStoreReviewDetails", {
            "data": {
                "type": "appStoreReviewDetails",
                "attributes": attributes,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}},
            }
        })
    if status in (200, 201):
        note("Set the review contact without a phone number")
        return
    text = details(payload)
    if "phone" in text.lower():
        note(f"Review contact needs a phone number: {status} {text}")
        BLOCKERS.append("review phone number is required and was left blank")
        return
    note(f"Could not set review details: {status} {text}")
    BLOCKERS.append(f"review details: {text}")


def upload_bytes(operations, data):
    for operation in operations:
        url = operation.get("url")
        offset = int(operation.get("offset") or 0)
        length = int(operation.get("length") or len(data))
        headers = {item["name"]: item["value"] for item in operation.get("requestHeaders") or []}
        request = urllib.request.Request(url, data=data[offset:offset + length], method=operation.get("method") or "PUT", headers=headers)
        try:
            with urllib.request.urlopen(request) as response:
                response.read()
        except urllib.error.HTTPError as error:
            error.read()
            raise SystemExit(f"Screenshot upload failed with HTTP {error.code}")


def upload_screenshots(localization):
    status, payload = call("GET", f"/v1/appStoreVersionLocalizations/{localization['id']}/appScreenshotSets?limit=20")
    if status != 200:
        sys.exit(f"Could not list screenshot sets: {status} {details(payload)}")
    existing = {(item.get("attributes") or {}).get("screenshotDisplayType"): item for item in payload.get("data") or []}
    for display, names in SHOTS.items():
        screenshot_set = existing.get(display)
        if screenshot_set is None:
            status, payload = call("POST", "/v1/appScreenshotSets", {
                "data": {
                    "type": "appScreenshotSets",
                    "attributes": {"screenshotDisplayType": display},
                    "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": localization["id"]}}},
                }
            })
            if status not in (200, 201) or not payload.get("data"):
                note(f"Could not create {display} screenshot set: {status} {details(payload)}")
                BLOCKERS.append(f"screenshot set {display}: {details(payload)}")
                continue
            screenshot_set = payload["data"]
            note(f"Created screenshot set {display}")
        status, payload = call("GET", f"/v1/appScreenshotSets/{screenshot_set['id']}/appScreenshots?limit=20")
        if status == 200:
            for item in payload.get("data") or []:
                call("DELETE", f"/v1/appScreenshots/{item['id']}")
        for name in names:
            path = SHOT_DIR / name
            data = path.read_bytes()
            status, payload = call("POST", "/v1/appScreenshots", {
                "data": {
                    "type": "appScreenshots",
                    "attributes": {"fileName": name, "fileSize": len(data)},
                    "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": screenshot_set["id"]}}},
                }
            })
            if status not in (200, 201) or not payload.get("data"):
                note(f"Could not reserve {name}: {status} {details(payload)}")
                BLOCKERS.append(f"screenshot {name}: {details(payload)}")
                continue
            reserved = payload["data"]
            upload_bytes((reserved.get("attributes") or {}).get("uploadOperations") or [], data)
            checksum = hashlib.md5(data).hexdigest()
            status, payload = call("PATCH", f"/v1/appScreenshots/{reserved['id']}", {
                "data": {
                    "type": "appScreenshots",
                    "id": reserved["id"],
                    "attributes": {"uploaded": True, "sourceFileChecksum": checksum},
                }
            })
            if status not in (200, 201):
                note(f"Could not commit {name}: {status} {details(payload)}")
                BLOCKERS.append(f"screenshot commit {name}: {details(payload)}")
            else:
                note(f"Uploaded {name}")


def main():
    version = ensure_version()
    patch_version(version)
    localization = ensure_localization(version)
    fill_localization(localization)
    info = app_info()
    fill_app_info(info)
    content_rights()
    age_rating(info)
    pricing()
    build = build_record()
    export_compliance(build)
    attach_build(version, build)
    review_details(version)
    upload_screenshots(localization)
    note("BLOCKERS " + ("; ".join(BLOCKERS) if BLOCKERS else "none"))
    serious = [item for item in BLOCKERS if not item.startswith("review phone")]
    if serious:
        sys.exit(1)


if __name__ == "__main__":
    main()
