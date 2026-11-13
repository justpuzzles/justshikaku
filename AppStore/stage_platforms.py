#!/usr/bin/env python3
"""Stage Just Shikaku for Mac, Apple TV and Vision Pro in App Store Connect.
Never submits.

    python3 AppStore/stage_platforms.py <step> [<step> ...]

Steps (each prints what it did):

  versions     rename the 1.0 placeholders to VERSION, copyright, AFTER_APPROVAL
  listing      per-platform description (metadata/description-<p>.txt), keywords,
               promo text, support/marketing URLs
  review       review contact and per-platform notes (metadata/review-notes-<p>.txt)
  screenshots  replace the platform's set from screenshots/<p>/
  attach       attach the newest VALID build of VERSION for each platform
  gate         Apple's readiness check: a draft reviewSubmission per platform with
               the version as its item. Not submitted; Kai submits.
  status       read everything back

Credentials come from studio/appstoreconnect (asc.py); no ids or keys live here.
"""
import hashlib, importlib.util, json, os, sys, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ASC = os.path.join(ROOT, "..", "..", "studio", "appstoreconnect", "asc.py")
spec = importlib.util.spec_from_file_location("asc", ASC)
asc = importlib.util.module_from_spec(spec)
sys.argv, _argv = sys.argv[:1], sys.argv          # asc.py only parses argv under __main__
spec.loader.exec_module(asc)
sys.argv = _argv

APP = "6801529551"
VERSION = "1.2"
SITE = "https://kaikunze.de/justshikaku/"
META = os.path.join(HERE, "metadata")
# platform -> (metadata suffix, screenshot folder, display type, build platform)
PLATFORMS = {
    "MAC_OS": ("mac", "mac", "APP_DESKTOP", "MAC_OS"),
    "TV_OS": ("tv", "tv", "APP_APPLE_TV", "TV_OS"),
    "VISION_OS": ("vision", "vision", "APP_APPLE_VISION_PRO", "VISION_OS"),
}
LIVE = {"READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE"}


def call(method, path, params=None, body=None, ok=True):
    r = asc.call(method, path, params=params, body=body)
    if ok and isinstance(r, dict) and "HTTP_ERROR" in r:
        raise SystemExit(f"{method} {path} failed: {json.dumps(r, indent=1)[:2000]}")
    return r


def text(name):
    return open(os.path.join(META, name), encoding="utf-8").read().strip()


def version(platform):
    r = call("GET", f"apps/{APP}/appStoreVersions", {"filter[platform]": platform})
    open_ = [v for v in r["data"] if v["attributes"]["appStoreState"] not in LIVE]
    assert open_, f"no open {platform} version"
    return open_[0]


def vloc(vid):
    return call("GET", f"appStoreVersions/{vid}/appStoreVersionLocalizations")["data"][0]["id"]


def step_versions():
    for p in PLATFORMS:
        v = version(p)
        call("PATCH", f"appStoreVersions/{v['id']}", body={"data": {"type": "appStoreVersions", "id": v["id"],
             "attributes": {"versionString": VERSION, "copyright": "2026 Kai Kunze", "releaseType": "AFTER_APPROVAL"}}})
        print(p, v["id"], "->", VERSION)


def step_listing():
    for url in (SITE,):
        with urllib.request.urlopen(url) as r:
            assert r.status == 200, url
    for p, (suffix, *_rest) in PLATFORMS.items():
        attrs = {"description": text(f"description-{suffix}.txt"), "keywords": text("keywords.txt"),
                 "promotionalText": text("promo.txt"), "supportUrl": SITE, "marketingUrl": SITE}
        assert len(attrs["description"]) <= 4000
        loc = vloc(version(p)["id"])
        call("PATCH", f"appStoreVersionLocalizations/{loc}", body={"data": {
            "type": "appStoreVersionLocalizations", "id": loc, "attributes": attrs}})
        print(p, "listing", len(attrs["description"]), "chars")


def step_review():
    for p, (suffix, *_rest) in PLATFORMS.items():
        vid = version(p)["id"]
        review = {"contactFirstName": "Kai", "contactLastName": "Kunze", "contactPhone": "+4972544577",
                  "contactEmail": "kai.kunze@gmail.com", "demoAccountRequired": False,
                  "notes": text(f"review-notes-{suffix}.txt")}
        assert len(review["notes"]) <= 4000
        existing = call("GET", f"appStoreVersions/{vid}/appStoreReviewDetail", ok=False)
        if existing.get("data"):
            rid = existing["data"]["id"]
            call("PATCH", f"appStoreReviewDetails/{rid}", body={"data": {
                "type": "appStoreReviewDetails", "id": rid, "attributes": review}})
        else:
            call("POST", "appStoreReviewDetails", body={"data": {
                "type": "appStoreReviewDetails", "attributes": review,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        print(p, "review notes", len(review["notes"]), "chars")


def upload(set_id, path):
    data = open(path, "rb").read()
    r = call("POST", "appScreenshots", body={"data": {
        "type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})
    rid = r["data"]["id"]
    for op in r["data"]["attributes"]["uploadOperations"]:
        req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"])
        for h in op["requestHeaders"]:
            req.add_header(h["name"], h["value"])
        urllib.request.urlopen(req).read()
    call("PATCH", f"appScreenshots/{rid}", body={"data": {"type": "appScreenshots", "id": rid,
         "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})


def step_screenshots():
    for p, (_s, folder, display, _b) in PLATFORMS.items():
        loc = vloc(version(p)["id"])
        for s in call("GET", f"appStoreVersionLocalizations/{loc}/appScreenshotSets")["data"]:
            if s["attributes"]["screenshotDisplayType"] == display:
                call("DELETE", f"appScreenshotSets/{s['id']}")
        sid = call("POST", "appScreenshotSets", body={"data": {"type": "appScreenshotSets",
              "attributes": {"screenshotDisplayType": display},
              "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc}}}}})["data"]["id"]
        files = sorted(f for f in os.listdir(os.path.join(HERE, "screenshots", folder)) if f.endswith(".png"))
        for f in files:
            upload(sid, os.path.join(HERE, "screenshots", folder, f))
        print(p, display, len(files), "uploaded")


def step_attach():
    for p, (*_r, build_platform) in PLATFORMS.items():
        vid = version(p)["id"]
        r = call("GET", "builds", {"filter[app]": APP, "filter[processingState]": "VALID",
                                   "filter[preReleaseVersion.version]": VERSION,
                                   "filter[preReleaseVersion.platform]": build_platform,
                                   "sort": "-uploadedDate", "limit": 1})
        if not r["data"]:
            print(p, "no VALID build yet")
            continue
        b = r["data"][0]
        call("PATCH", f"appStoreVersions/{vid}/relationships/build", body={"data": {"type": "builds", "id": b["id"]}})
        print(p, "attached build", b["attributes"]["version"], b["id"])


def step_gate():
    for p in PLATFORMS:
        vid = version(p)["id"]
        subs = call("GET", "reviewSubmissions", {"filter[app]": APP, "filter[platform]": p})["data"]
        draft = next((x for x in subs if x["attributes"]["state"] in ("READY_FOR_REVIEW",)), None)
        sid = draft["id"] if draft else call("POST", "reviewSubmissions", body={"data": {
            "type": "reviewSubmissions", "attributes": {"platform": p},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]["id"]
        if not call("GET", f"reviewSubmissions/{sid}/items")["data"]:
            r = call("POST", "reviewSubmissionItems", ok=False, body={"data": {
                "type": "reviewSubmissionItems", "relationships": {
                    "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
                    "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
            if "HTTP_ERROR" in r:
                errs = [e.get("detail") or e.get("title") for e in r.get("errors", [])]
                print(p, "gate refused, draft", sid, "kept empty:", json.dumps(r)[:1500])
                continue
        print(p, "gate passed; draft submission", sid, "(not submitted)")


def step_status():
    for p, (_s, _f, display, _b) in PLATFORMS.items():
        v = version(p)
        va = call("GET", f"appStoreVersions/{v['id']}", {"include": "build"})
        a = va["data"]["attributes"]
        builds = [b["attributes"]["version"] for b in va.get("included", [])]
        loc = vloc(v["id"])
        sets = call("GET", f"appStoreVersionLocalizations/{loc}/appScreenshotSets")["data"]
        shots = []
        for s in sets:
            got = call("GET", f"appScreenshotSets/{s['id']}/appScreenshots", {"limit": 20})["data"]
            shots.append((s["attributes"]["screenshotDisplayType"], len(got),
                          sorted({x["attributes"]["assetDeliveryState"]["state"] for x in got})))
        print(p, v["id"], a["versionString"], a["appStoreState"], a["releaseType"], "build", builds, shots)
    subs = call("GET", "reviewSubmissions", {"filter[app]": APP}, ok=False)
    print("review submissions:", [(s["id"], s["attributes"].get("platform"), s["attributes"].get("state"))
                                  for s in subs.get("data", [])])


STEPS = {"versions": step_versions, "listing": step_listing, "review": step_review,
         "screenshots": step_screenshots, "attach": step_attach, "gate": step_gate, "status": step_status}

if __name__ == "__main__":
    for name in sys.argv[1:] or ["status"]:
        STEPS[name]()
