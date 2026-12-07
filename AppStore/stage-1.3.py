#!/usr/bin/env python3
"""Stage Just Shikaku 1.3 on iOS, Mac, Apple TV and Vision Pro. Never submits.

    python3 AppStore/stage-1.3.py <step> [...]

  create       the 1.3 version per platform (release after approval)
  text         description, keywords, What's New, review notes
  attach       attach 1.3 build BUILD per platform (exact build number, must be VALID)
  shots        add the trial-mode shot to the iOS iPhone 6.5" set, second place
  gate         Apple's readiness check: a draft reviewSubmission per platform (not submitted)
  status       read back

Review notes: each platform keeps the notes of the version before (they carry
that platform's controls); the "NEW IN 1.1" section is dropped and
metadata/review-notes-1.3-addendum.txt appended. Descriptions are per
platform (metadata/description[-mac|-tv|-vision].txt).
iPhone Duo screenshots go up with studio/appstoreconnect/tools/duo_record.py shikaku.

Credentials come from studio/appstoreconnect (asc.py); no ids or keys live here.
"""
import hashlib, importlib.util, json, os, re, sys, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
META = os.path.join(HERE, "metadata")
ASC = os.path.join(HERE, "..", "..", "..", "studio", "appstoreconnect", "asc.py")
spec = importlib.util.spec_from_file_location("asc", ASC)
asc = importlib.util.module_from_spec(spec)
sys.argv, _argv = sys.argv[:1], sys.argv
spec.loader.exec_module(asc)
sys.argv = _argv

APP = "6801529551"
VERSION = "1.3"
BUILD = "12"
PLATFORMS = {"IOS": "ios", "MAC_OS": "mac", "TV_OS": "tv", "VISION_OS": "vision"}
URL = "https://kaikunze.de/justshikaku/"   # justpuzzles.app/shikaku/privacy/ is still 404


def call(method, path, params=None, body=None, ok=True):
    r = asc.call(method, path, params=params, body=body)
    if ok and isinstance(r, dict) and "HTTP_ERROR" in r:
        raise SystemExit(f"{method} {path} failed: {json.dumps(r, indent=1)[:2000]}")
    return r


def text(name):
    return open(os.path.join(META, name), encoding="utf-8").read().strip()


def versions(platform):
    return call("GET", f"apps/{APP}/appStoreVersions", {"filter[platform]": platform, "limit": 20})["data"]


def version(platform):
    return next(v["id"] for v in versions(platform) if v["attributes"]["versionString"] == VERSION)


def previous(platform):
    """The live version before 1.3 on this platform."""
    live = [v for v in versions(platform) if v["attributes"]["appStoreState"] == "READY_FOR_SALE"]
    live.sort(key=lambda v: [int(x) for x in v["attributes"]["versionString"].split(".")], reverse=True)
    return live[0]["id"]


def loc(vid):
    return call("GET", f"appStoreVersions/{vid}/appStoreVersionLocalizations")["data"][0]["id"]


def description(platform):
    suffix = {"IOS": "", "MAC_OS": "-mac", "TV_OS": "-tv", "VISION_OS": "-vision"}[platform]
    return text(f"description{suffix}.txt")


def step_create():
    for p in PLATFORMS:
        if any(v["attributes"]["versionString"] == VERSION for v in versions(p)):
            print(p, "exists", version(p)); continue
        v = call("POST", "appStoreVersions", body={"data": {"type": "appStoreVersions",
            "attributes": {"platform": p, "versionString": VERSION, "releaseType": "AFTER_APPROVAL",
                           "copyright": "2026 Kai Kunze"},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})
        print(p, "created", v["data"]["id"])


def notes_for(platform):
    old = call("GET", f"appStoreVersions/{previous(platform)}/appStoreReviewDetail", ok=False)
    base = (old.get("data") or {}).get("attributes", {}).get("notes") or text("review-notes.txt")
    base = re.split(r"\n\s*NEW IN 1\.1\b", base)[0].rstrip()
    # Sections that 1.3 makes stale or repeats (and the notes must fit 4000):
    # the 1.0 resubmission story, "first release on this platform", and the
    # purchase steps the addendum now gives for every platform.
    for heading in ("WHAT CHANGED SINCE THE PREVIOUS SUBMISSION", "SAME APP, SAME PURCHASE",
                    "HOW TO REACH THE IN-APP PURCHASE ON APPLE VISION PRO"):
        base = re.sub(r"\n?" + re.escape(heading) + r"\n.*?(?=\n[A-Z][A-Z ,()0-9.-]+\n|\Z)", "",
                      base, flags=re.S)
    add = text("review-notes-1.3-addendum.txt")
    if platform == "TV_OS":
        # Apple TV never asks for a rating (no review prompt on tvOS).
        add = re.sub(r"\n\nA rating request.*?never during play\.", "", add, flags=re.S)
    # Only this platform's purchase steps.
    label = {"IOS": "iPhone and iPad:", "MAC_OS": "Mac:", "TV_OS": "Apple TV:",
             "VISION_OS": "Apple Vision Pro:"}[platform]
    head, steps = add.split("HOW TO REACH THE IN-APP PURCHASE\n\n")
    blocks = re.split(r"\n(?=(?:iPhone and iPad|Mac|Apple TV|Apple Vision Pro):)", steps)
    add = head + "HOW TO REACH THE IN-APP PURCHASE\n\n" + next(b for b in blocks if b.startswith(label))
    notes = base + "\n\n" + add
    if len(notes) > 4000:
        # The 1.0 feature list is the longest part and the listing says it all.
        notes = re.sub(r"WHAT THE APP IS\n.*?(?=\nPURCHASE MODEL)",
                       "WHAT THE APP IS\n\nA Shikaku app with a named-technique curriculum: seven lessons, "
                       "hints that draw the solver's argument, a technique-tied daily, mastery checked "
                       "against the solver, drills, The Climb and Spot It. Every board has exactly one "
                       "solution reachable by the taught techniques.\n", notes, flags=re.S)
    return notes


def step_text():
    for p, s in PLATFORMS.items():
        vid = version(p)
        attrs = {"description": description(p), "keywords": text("keywords.txt"),
                 "whatsNew": text(f"whatsnew-1.3-{s}.txt"), "supportUrl": URL, "marketingUrl": URL}
        lid = loc(vid)
        call("PATCH", f"appStoreVersionLocalizations/{lid}", body={"data": {
            "type": "appStoreVersionLocalizations", "id": lid, "attributes": attrs}})
        review = {"contactFirstName": "Kai", "contactLastName": "Kunze", "contactPhone": "+4972544577",
                  "contactEmail": "kai.kunze@gmail.com", "demoAccountRequired": False,
                  "notes": notes_for(p)}
        have = call("GET", f"appStoreVersions/{vid}/appStoreReviewDetail", ok=False)
        if have.get("data"):
            rid = have["data"]["id"]
            call("PATCH", f"appStoreReviewDetails/{rid}", body={"data": {
                "type": "appStoreReviewDetails", "id": rid, "attributes": review}})
        else:
            call("POST", "appStoreReviewDetails", body={"data": {
                "type": "appStoreReviewDetails", "attributes": review,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        print(p, "text staged, notes", len(review["notes"]), "chars")


def step_attach():
    """Attach build BUILD (exact build number, never "newest") per platform, then read it back."""
    for p in PLATFORMS:
        r = call("GET", "builds", {"filter[app]": APP, "filter[version]": BUILD,
                                   "filter[preReleaseVersion.version]": VERSION,
                                   "filter[preReleaseVersion.platform]": p, "limit": 5})
        if len(r["data"]) != 1:
            print(p, "expected one build", BUILD, "got", [(b["id"], b["attributes"]["processingState"])
                                                      for b in r["data"]]); continue
        b = r["data"][0]
        if b["attributes"]["processingState"] != "VALID":
            print(p, "build", BUILD, b["id"], b["attributes"]["processingState"], "- not attached"); continue
        vid = version(p)
        call("PATCH", f"appStoreVersions/{vid}/relationships/build",
             body={"data": {"type": "builds", "id": b["id"]}})
        got = call("GET", f"appStoreVersions/{vid}/build")["data"]
        print(p, "attached", b["id"], "read back", got and (got["id"], got["attributes"]["version"]),
              "OK" if got and got["id"] == b["id"] else "MISMATCH")


def upload(set_id, path):
    data = open(path, "rb").read()
    name = os.path.basename(path)
    shot = call("POST", "appScreenshots", body={"data": {"type": "appScreenshots",
        "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]],
                                     method=op["method"])
        for h in op["requestHeaders"]:
            req.add_header(h["name"], h["value"])
        urllib.request.urlopen(req).read()
    call("PATCH", f"appScreenshots/{shot['id']}", body={"data": {"type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return shot["id"]


def step_shots():
    """dark-02b-trial goes second in the iPhone 6.5" set."""
    lid = loc(version("IOS"))
    sets = call("GET", f"appStoreVersionLocalizations/{lid}/appScreenshotSets")["data"]
    s = next(x for x in sets if x["attributes"]["screenshotDisplayType"] == "APP_IPHONE_65")
    shots = call("GET", f"appScreenshotSets/{s['id']}/appScreenshots")["data"]
    if any(x["attributes"]["fileName"].endswith("02b-trial.png") for x in shots):
        print("trial shot already there"); return
    new = upload(s["id"], os.path.join(HERE, "screenshots", "iphone-65", "dark-02b-trial.png"))
    order = [x["id"] for x in shots]
    order.insert(1, new)
    call("PATCH", f"appScreenshotSets/{s['id']}/relationships/appScreenshots",
         body={"data": [{"type": "appScreenshots", "id": i} for i in order]})
    print("trial shot uploaded at position 2 of", len(order))


def step_gate():
    for p in PLATFORMS:
        vid = version(p)
        subs = call("GET", "reviewSubmissions", {"filter[app]": APP, "filter[platform]": p})["data"]
        draft = next((x for x in subs if x["attributes"]["state"] == "READY_FOR_REVIEW"), None)
        sid = draft["id"] if draft else call("POST", "reviewSubmissions", body={"data": {
            "type": "reviewSubmissions", "attributes": {"platform": p},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]["id"]
        items = call("GET", f"reviewSubmissions/{sid}/items")["data"]
        if items:
            states = [i["attributes"]["state"] for i in items]
            print(p, "draft", sid, "items", states, "(not submitted)"); continue
        else:
            r = call("POST", "reviewSubmissionItems", ok=False, body={"data": {
                "type": "reviewSubmissionItems", "relationships": {
                    "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
                    "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
            if "HTTP_ERROR" in r:
                print(p, "gate refused, draft", sid, json.dumps(r)[:1200]); continue
        print(p, "gate passed; draft", sid, "(not submitted)")


def step_status():
    for p in PLATFORMS:
        vid = version(p)
        v = call("GET", f"appStoreVersions/{vid}", {"include": "build"})
        a = v["data"]["attributes"]
        la = call("GET", f"appStoreVersionLocalizations/{loc(vid)}")["data"]["attributes"]
        print(p, vid, a["appStoreState"], "build", [b["attributes"]["version"] for b in v.get("included", [])],
              "desc", len(la.get("description") or ""), "whatsNew", bool(la.get("whatsNew")),
              "keywords", la.get("keywords"))


STEPS = {"create": step_create, "text": step_text, "attach": step_attach, "shots": step_shots,
         "gate": step_gate, "status": step_status}
if __name__ == "__main__":
    for s in sys.argv[1:] or ["status"]:
        STEPS[s]()
