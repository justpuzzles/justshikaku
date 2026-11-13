# Just Shikaku 1.2 (10): Mac, Apple TV, Vision Pro — first release

Branch `multiplatform` (local, not pushed). Staged 2026-11-13 with
`AppStore/stage_platforms.py`. iOS is separate: 1.1 (7) is in App Review.

| Platform | Version id | Build 1.2 (10) | Draft review submission | Gate |
|---|---|---|---|---|
| MAC_OS | c391f123-29de-46bd-b138-88bf81215aec | 0d23a46e-4227-4ebf-878f-5f86e9c883c5 | facffb9b-f554-4ce3-930f-2c64e7d150ec | passed |
| TV_OS | da14a572-78f4-49e2-9e7a-a995c58fbe0c | a9adf174-8f11-48fc-a167-5efd77d4a848 | d9efdb1d-d384-4c42-b70f-abaa470e79c3 | passed |
| VISION_OS | a92845ba-010c-4ced-bc45-030e43e1eb82 | d4d6daca-9ead-4594-80c8-9a2d21547862 | cb84e917-1ea3-40f8-80ae-5663104cb712 (empty) | **blocked**: `hasHighMotionLabel` |

## Done
- The 1.0 placeholders renamed to 1.2, AFTER_APPROVAL, copyright.
- Listing per platform (`metadata/description-{mac,tv,vision}.txt`), review notes
  per platform (`metadata/review-notes-*.txt`), four screenshots each
  (`screenshots/{mac,tv,vision}/`, from `-ShikakuScreenshotScene`).
- Builds 8 and 9 were uploaded first and superseded: 10 adds the TV tint fix,
  `.tile` = `.plain` on iOS and Kakuro's purchase-refresh ticket.
- Archive script `build/archive-1.2-10.sh` (ignored; key ids from
  studio/appstoreconnect/credentials.txt). Packages inspected, validated, VALID.
- IAP `de.kaikunze.shikaku.full` is APPROVED from iOS.

## Left for Kai
1. Vision Pro: answer the high-motion question on the web ("No"), then add the
   version to draft cb84e917 (or submit from the version page).
2. Submit the three drafts.
3. Merge `multiplatform` into `main` after 1.1 is through review; push.
