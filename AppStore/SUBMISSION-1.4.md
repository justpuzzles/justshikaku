# Just Shikaku 1.4: runbook

Branch `release-1.4`, version 1.4 (14). Nothing staged in App Store Connect yet.

## In this build
- PuzzleKit 0.2: late dailies keep their time, never the streak (audit SK3).
- Reading the room: five free strategy lessons in Learn.
- Coach line on the win card, opening the technique's drill (drills stay paid).
- iCloud sync of progress, opt-in in Settings.
- Accessibility sizes: board keeps 70% of the width under a hint; lessons scroll (UI audit U1, U2).
- Listing: "Hints only when you ask. Nothing solves the room for you." leads the promo and the four
  descriptions (all under 4000); `metadata/whatsnew-1.4.txt`.

Tests 2026-12-13: 122 unit tests, 11 UI tests (accessibility audit per screen, incl. a strategy lesson)
pass on iOS 18.5; Mac, tvOS and visionOS build; EngineCheck 3760 checks, 0 failures. A Release
archive for iOS signs with the iCloud key-value entitlement.

## Left
1. Device check: turn sync on on two devices with one Apple Account, solve on one, open the other
   (streak, best time, a strategy lesson tick should arrive). Simulators can't show KVS sync.
2. Wait for 1.3 (13) to be approved and released before submitting 1.4.
3. App Privacy: iCloud KVS is Apple's storage for the user; "Data Not Collected" still holds
   (nothing reaches the developer). Re-read the label before submitting.
4. Create 1.4 on four platforms (copy `stage-1.3.py` to `stage-1.4.py`: VERSION, BUILD 14, What's New
   from `whatsnew-1.4.txt` for every platform), upload, attach, gate, submit: needs Kai's go.
5. Screenshots: optional new shot of Reading the room.
