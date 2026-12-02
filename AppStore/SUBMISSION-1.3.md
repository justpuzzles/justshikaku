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

## State
(filled in as staged)
