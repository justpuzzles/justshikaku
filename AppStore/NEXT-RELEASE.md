# Next release: move the web addresses

On 2026-11-10 the code moved to **github.com/justpuzzles/justshikaku**. The old
repo **kkai/justshikaku** stays, only to serve the pages the live app and its App
Store listing point at. Don't delete it: that would take
kaikunze.de/justshikaku/ offline.

In the next release, once the app's page exists at justpuzzles.app/shikaku/
(see "Websites" in the workspace README):

- [ ] ASC version: Support URL and Marketing URL
      kaikunze.de/justshikaku/ → https://justpuzzles.app/shikaku/
- [ ] ASC App Information: Privacy Policy URL
      kaikunze.de/justshikaku/justshikaku-privacy.html → https://justpuzzles.app/shikaku/privacy/
- [ ] In-app links (Settings / About) that still say kaikunze.de/justshikaku/
- [ ] After that release is live: turn kkai/justshikaku's gh-pages into
      redirects to the new pages (old binaries keep their links), then
      archive kkai/justshikaku.

Local clones have two remotes: `origin` (justpuzzles, code) and `kaikunze`
(kkai, the old pages). Push code to `origin` only.

# 1.3: iPhone Duo (branch `duo`, draft 2026-11-21; folded into release-1.3, see SUBMISSION-1.3.md)

Version 1.3 (build 11) on iPhone and iPad. Not uploaded.
Screenshots: `AppStore/screenshots/duo-upload/`, numbered in display order (inner portrait + landscape, outer game, outer hint; dark like the listing, seeded session card). Upload: `studio/appstoreconnect/tools/duo_record.py shikaku` (see `studio/appstoreconnect/screenshots/DUO-MANIFEST.md`).

What's New (draft):

> Made for iPhone Duo. Open it and the room spreads out: a note under the board shows the mat you're drawing ("6 = 2 × 3, also fits as 6 × 1"), with Undo and Hint as wide buttons under your thumbs. Turned sideways, the room sits beside its talk and your seal path. Fold it and the room keeps clear of the fold. The 15 × 15 room, once iPad-only, is there whenever the screen is big enough. Close it mid-room and carry on outside.

