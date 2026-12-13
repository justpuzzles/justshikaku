# Just Shikaku 1.3 (build 11): iOS, Mac, Apple TV, Vision Pro

Branch `release-1.3` (local): `duo` + `keyboard-ipad` (both on top of `multiplatform`) + the
1.3 work. Tag `pre-1.3-release` marks the keyboard commit the branch started from.

## What's in it
- Trial mode ("Try an idea", paid): loose mats, Keep / Discard; Mac Game menu ⌘T / ⌘Return / ⌘Delete.
- Past dailies (paid beyond this week), from "Past dailies" beside "This week".
- Review prompt after the win card (5 wins, 3 days, once per version; not on tvOS).
- "Next room" as the primary win-card button in free play.
- iPhone Duo layout and screenshots (from `duo`), iPad hardware keyboard (from `keyboard-ipad`).
- Fixes: whole-position undo, saves with history/undo/credits/trial, a save per daily, clock
  pauses in the background, dark share card, stale drag corner, win card scrolls at AX sizes.

## Listing
- `metadata/keywords.txt`: drops shikaku (in the name), nikoli (a publisher's name), technique/
  teach (subtitle), solver, calm, one purchase, area; adds logic puzzle, brain training, divide,
  number, offline, tutorial, relax.
- Descriptions: a loose-mats + past-dailies paragraph, FREE / WHOLE ROOM updated; all under 4000.
- `metadata/whatsnew-1.3-{ios,mac,tv,vision}.txt`, `metadata/review-notes-1.3-addendum.txt`
  (with the purchase taps per platform).
- New iPhone 6.5" shot `screenshots/iphone-65/dark-02b-trial.png`, second in the set.
- URLs stay on kaikunze.de: justpuzzles.app/shikaku/privacy/ is 404 (NEXT-RELEASE.md).

## Steps
1. `build/archive-1.3-11.sh` (gitignored; reads the key from credentials.txt).
2. `python3 AppStore/stage-1.3.py create text`, then `studio/appstoreconnect/tools/duo_record.py shikaku`,
   then `stage-1.3.py shots attach gate status`.
3. Kai: device check of the iPad keyboard; look at trial mode on Mac and TV; say "submit Shikaku".
4. After release: merge `release-1.3` into `main`, push to origin (justpuzzles).

## State (2026-12-02)

Build 1.3 (11) uploaded on all four, VALID, attached. Texts, Duo set and the trial shot staged.
Every draft passes the gate; nothing submitted. Release after approval.

| Platform | Version | Draft |
|---|---|---|
| iOS | 32eefbcb-5f36-4fa2-8e05-9e971a35002a | bdc3c6a8-bd74-497c-830c-036a486bf51d |
| Mac | f6057631-02d1-4718-ada8-c0b85f0f0395 | 586462e9-c7f6-499a-9c25-a21d083904ca |
| TV | 4970638d-91fb-440c-9900-6e279ebf9274 | fa37e158-089e-49e8-ba5d-6ad6c3ef9b4a |
| Vision | cdf71928-a898-404d-b6fe-cd58902a194e | ae52b17e-1466-479d-9219-be2ac513779c |

Review notes: the previous version's per platform, minus the 1.0 resubmission story, "first
release on this platform" and Vision's old purchase steps, plus the addendum with only that
platform's purchase taps (all under 4000; Mac 3881).

Tests: 105 unit tests on iPhone and iPad 18.5; 9 accessibility audits and the keyboard UI test on
iPad; engine harness 3760 checks; Mac, tvOS and visionOS build. Seen in the simulator: trial
mode, the archive (free and unlocked), Home's "Past dailies", the win card with Next room.
Not seen: trial mode by hand on Mac and Apple TV; the keyboard on a real iPad.

## Build 12 (2026-12-05): audit fixes, replaces build 11

Tag `v1.3-b11` marks build 11 as staged. Fixes from the 2026-12-05 audit
(`studio/research/2026-12-market/audit/hashi-shikaku.md`, report `shikaku-fixes.md`):
- S1: saved undo capped per platform: 40 steps (dailies 20) on iPhone/iPad/Mac/Vision, 12 (dailies 6)
  on Apple TV. Build 11 saved 80, up to ~1 MB of defaults on tvOS, where 1 MB kills the app.
  `SaveBudgetTests` holds the tvOS worst case under 400 KB.
- S2: replaying a finished daily writes no save (it took a slot and evicted a real open day).
- S3: Mac and Vision "More Just Puzzles" list Hashi; the Mac also lists Nurikabe.
- S4: VoiceOver says "Kept" / "Discarded"; "Trying an idea" is said once, from Try, not on every
  rebuild of the bar.
- C1: a pre-trial mat lifted inside a trial leaves a faint outline of what Discard brings back.
- C2: iPad keyboard ⌘T / ⌘Return / ⌘Delete = Try / Keep / Discard, as on the Mac.

To do: archive and upload build 12 on all four (copy `build/archive-1.3-11.sh` to `-12`),
attach it to the four drafts instead of 11, re-run the gate; device check of the iPad keys
(now including ⌘T / ⌘Return / ⌘Delete) and VoiceOver Keep/Discard.

Done (2026-12-08): build 1.3 (12) archived and uploaded on all four (`build/archive-1.3-12.sh`), VALID,
attached in place of 11 by exact build id (`stage-1.3.py attach` now pins `BUILD`), read back as 12.
The four drafts above still hold their version, items READY_FOR_REVIEW; nothing submitted. Tag `v1.3-b12`.
Builds: iOS a0415c64-6042-4b57-b457-b19dfb66e724, Mac 53d6afac-4c03-46fb-93f6-e18b34140e36,
TV 1db61c8f-a0bd-49ba-83fe-356966c17205, Vision 4211386d-2f53-4b5b-9d3e-0c459ba48e50.
Still open: the iPad key and VoiceOver Keep/Discard device check, then Kai's "submit Shikaku".

## Build 13 (2026-12-12): SK1, SK2, replaces build 12

Fixes from the 2026-12-10 audit (`studio/research/2026-12-10-audit/ios-hashi-nurikabe-shikaku.md`,
short follow-up `shikaku-1-3.md`):
- SK1: winning a technique room no longer clears the Continue game; a win clears the slot only when
  it holds that room (`ProgressStore.clearSavedGame(afterWinning:featuring:)`). Live since 1.0.
- SK2: a hint always checks for wrong mats first; "Show mistakes" only hides the hatching. With it
  off, paid hints reasoned from wrong mats and Apply laid wrong ones.

Tests on build 13: 112 unit tests and 10 UI tests (accessibility audit per screen) pass on the iOS
18.5 simulator; Mac, tvOS and visionOS build. `release-1.3` and tags `v1.3-b11`..`v1.3-b13` pushed to
`origin` (justpuzzles/justshikaku) 2026-12-12. Archived and exported on all four with
`build/archive-1.3-13.sh` (no upload step). Not uploaded, not attached: build 12 is still on the
four drafts.

To do, needs Kai's go: upload build 13 on all four (`xcrun altool --upload-app` per export, as in
`archive-1.3-12.sh`), attach it in place of 12 (`stage-1.3.py attach`), re-run the gate, submit.

**Submitted 2026-12-13** (Kai's go): build 13 uploaded on all four (VALID), attached in place of 12 and
read back, gate passed, all four review submissions submitted: iOS, Mac, TV and Vision 1.3 (13)
WAITING_FOR_REVIEW, release after approval. Upload script `build/upload-1.3-13.sh` (gitignored).
