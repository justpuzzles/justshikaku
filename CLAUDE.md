# CLAUDE.md — Just Shikaku

iPhone and iPad puzzle game (iOS 18.5+; Mac, Apple TV and Vision Pro on branch `multiplatform`) teaching Shikaku (rectangle partition), modeled on Good Sudoku. Clone #4 of the family `../kakuro` → `../hashi` → `../numeriqo` — same architecture, same invariants. Deep engineering notes: `docs/ENGINEERING.md` (and `../numeriqo/docs/ENGINEERING.md` + `../kakuro/docs/ENGINEERING.md` for the lessons this project inherits).

## Critical invariants

- **Never edit project.pbxproj to add files.** `objectVersion 77` + `PBXFileSystemSynchronizedRootGroup`: every `.swift` file under `Shikaku/` and `ShikakuTests/` joins the build automatically.
- **`Shikaku/Engine/` is pure**: no SwiftUI/UIKit imports, every type `nonisolated` + `Sendable`. It must compile as a CLI: `swiftc -O -o /tmp/enginecheck Shikaku/Engine/*.swift "$(Tools/puzzlekit-sources.sh)"/*.swift Tools/EngineCheck/*.swift` (harness output to stderr).
- **PuzzleKit (since 1.2)** is a Swift package from github.com/justpuzzles/PuzzleKit, pinned to a revision in the project (`Package.resolved`); a plain clone builds. To work on the kit, drag a local `../PuzzleKit` into the project (Xcode overrides the remote one) or set `PUZZLEKIT=../PuzzleKit` for the engine build; bump the pinned revision when the kit changes. It owns `DayKey`/`DaySeed`, the streak record (`DailyRecord`, still under `shikaku.daily.v1`; 1.1's whole seconds read and write unchanged), `TodayClock` and the share text. The save slots stay Shikaku's own (`saveGame.v1` + the day-keyed `dailySave.v1`), with PuzzleKit's rule: an untouched board never overwrites a save. `App/PuzzleKitExports.swift` re-exports the kit; engine files import it behind `#if canImport(PuzzleKit)`. Never change the seed prefix, the hash or `isoString`.
- **`Theme` and `Motion` are `nonisolated` — load-bearing.** `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` project-wide; a `UIColor(dynamicProvider:)` closure that inherits MainActor traps off-main (`EXC_BREAKPOINT`, intermittent, shipped in kakuro once). Guarded by `ThemeIsolationTests`; do not "fix".
- **No ViewModels.** `@Observable` (never ObservableObject), `@Environment` for services, view state as enums, `.task(id:)` for async effects.
- Every shipped puzzle is unique-solution AND fully solvable by `LogicalSolver` — enforced inside `ShikakuGenerator.generate`, not by convention. Deterministic node budget, seeded RNG, baked fallbacks.
- `LogicalSolver` applies the **lowest-tier applicable technique**; `BacktrackingSolver` is uniqueness proof only, never a hint source, hot path allocation-free.
- **All paid-tier gating lives in `FeatureGate`**, as pure `nonisolated` functions taking `unlocked:` explicitly. Never scatter `isUnlocked` through views.
- `EntitlementSource.isOwned` returns `Bool?` — `nil` means "couldn't determine" and **must never downgrade** a cached entitlement. The `Transaction.updates` listener starts in `EntitlementStore.init`, not a view's `.task`.
- Paywalled rows stay **tappable** (they present the paywall); only mastery-locked rows are `.disabled`. No gated control is ever `.disabled()`.
- `Technique` enum declaration order is the source of truth for the solver loop, difficulty weights, hint escalation, tutorial sequence, and practice menu.
- Persistence: save on board change + scene backgrounding + disappear (never phase-change-only); `savedGame` is observable state, not a defaults read in a view body.
- Anti-farming: `creditedCells` survives undo (place/undo/place is indistinguishable from a fresh deduction).
- The engine never holds a string: `LogicalSolver` emits structured `ExplanationData`; `TechniqueContent.swift` is the only place it becomes English.

- **Mac, Apple TV and Vision Pro (branch `multiplatform`, 2026-11-13).** One
  target, `SDKROOT = auto`, as in Hashi and Nurikabe. Platform differences go
  through `Design/PlatformSeams.swift` (inline titles, list backgrounds,
  `.tile`/`focusLift`, `chipButton`, `toolLabel`, `boardColumn`, `bareButton`,
  `Metrics` incl. the board's `maxCellSize`, `InputVerb`), never scattered
  `#if`s in views. The game screen puts the room beside its talk on all three
  (`GameView`, `#if !os(iOS)`); lessons, drills and the Climb keep a column.
  - *Corner input* (`ShikakuGame.pressCorner`/`cornerCursor`/`cancelCorner`):
    with no drag, a press sets a corner, the preview follows the cursor, a
    press elsewhere lays the rectangle; the same cell twice is a tap (lifts a
    mat, places a 1 or a clue's only fit). Tested in `PlatformInputTests`.
  - *Apple TV*: one focus stop per cell, laid out as a grid; a right press
    from the last column reaches the sidebar (verified by remote). Back drops a pending corner (`onExitCommand` with a nil action otherwise).
    No toolbar (focus trap): Stats/Settings are Home buttons, the mode guide
    is skipped. Sidebar is a `.focusSection()` with a remote guide. Cells up to
    220pt. No share. Remote keys for idb: 79 right, 80 left, 81 down, 82 up,
    40 select, 41 back (not the Mac's 123-126).
  - *Mac*: click-drag as on iPad, a hover ring, keys from an `NSEvent` monitor
    (`Game/BoardKeys.swift`): arrows, Return/Space corner, Delete lift, Escape
    drop. Edit › Undo Mat (⌘Z) and Game › Hint (⇧⌘H) via `GameCommands` +
    `focusedSceneValue` (`BoardAction`, compared by its flag). Window
    1080×800, min 760×600, sandboxed (`Shikaku-macOS.entitlements`).
  - *Vision Pro*: gaze stops per cell before the drag gesture; the window
    stays opaque (rule 3 above); no app tint there (it blanks toolbar pills).
  - Icons: `Tools/AppIcon/make_platform_icons.py` (lacquered room as the back
    layer, the mat cut from the iOS icon as the front; Mac rounded tiles).
  - Screenshot scenes: `-ShikakuScreenshotScene <home|game|hint|lesson|win>`
    (`App/ScreenshotScene.swift`, DEBUG only), laid through the corner input.

- **1.3 (branch `release-1.3`, 2026-12-02).** Trial mode: `ShikakuGame.beginTrial/keepTrial/discardTrial`
  over `Engine/TrialSession.swift` (Hashi 1.3's type, PuzzleKit candidate); loose mats are
  `board.mats(notIn: trial.base.board)`, drawn half-colour with a dashed `inkLine` edge (no new
  hue); undo stops at the trial's start; no mastery credit inside a trial; a solving trial is kept.
  Undo is a stack of whole `Position`s (board + history), not deltas. `GameSnapshot` carries
  optional `history`/`undo` (last `savedUndoLimit`)/`creditedClues`/`trial`, so 1.2 saves still
  decode. Dailies save per day (`shikaku.dailySaves.v2`, migrated from the single v1 slot, at most
  `dailySaveLimit`). Past dailies (`App/DailyArchiveView.swift`): this week free, older days
  `FeatureGate.isDailyArchiveAvailable`. `ReviewPrompt` after the win card (not on tvOS).
  Debug scenes `trial`, `archive`.

- **1.4 (branch `release-1.4`, 2026-12-13).** PuzzleKit pinned to 0.2 (f0c3e5a): `DailyRecord.record`
  gets `today` from `TodayClock`, so a daily older than yesterday keeps its time but never moves the
  streak (audit SK3); the kit's `TrialSession` replaces `Engine/TrialSession.swift` (`mats(notIn:)` is in
  `Engine/BoardState+Trial.swift`). "Reading the room" (`Teaching/StrategyLessons.swift`,
  `StrategyLessonView`): five free lessons on generated 5×5 boards, every count in their text pinned by
  `StrategyLessonTests`; change a board only with the harness that found it (recorded in each case's
  comment) and re-run the tests. Coach line on the win card (`SolveCoach` in `App/ProofView.swift`;
  drill sheet, paid). iCloud sync, opt-in (`Persistence/CloudSync.swift`, `SyncPayload` merge per
  field; `Settings.iCloudSync` is optional so older settings decode; entitlement
  `com.apple.developer.ubiquity-kvstore-identifier` in `Shikaku.entitlements` and the macOS file).
  At accessibility sizes the board keeps 70% of the width under a hint (`boardFloorShare`) and lessons
  scroll (`LessonColumn`). `Tools/AdvancedCheck` measures candidate advanced techniques.

## Build & test

```bash
# Fast engine iteration — no simulator, seconds:
swiftc -O -o /tmp/enginecheck Shikaku/Engine/*.swift "$(Tools/puzzlekit-sources.sh)"/*.swift Tools/EngineCheck/*.swift && /tmp/enginecheck
SHIKAKU_CALIBRATE=1 /tmp/enginecheck     # difficulty threshold table for DifficultyRater

# App + tests (ALWAYS pin OS= — this machine has many runtimes):
xcodebuild -project Shikaku.xcodeproj -scheme Shikaku -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.5' build
xcodebuild test -project Shikaku.xcodeproj -scheme Shikaku -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.5'
```

Both suites are required: the harness compiles without `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, so it cannot see the app target's concurrency errors. If simulator cloning fails ("stuck in creation state"): `-destination 'id=<udid>' -parallel-testing-enabled NO`. Resolve a built `.app` via `-showBuildSettings BUILT_PRODUCTS_DIR`, never `find`.

## Layout

- `Shikaku/App/` — @main, ContentView, `Route` navigation, HomeView, StatsView, SettingsView
- `Shikaku/Engine/` — Models, candidate enumeration, LogicalSolver (powers hints), BacktrackingSolver (uniqueness only), ShikakuGenerator, Difficulty, SeededRandomNumberGenerator
- `Shikaku/Game/` — ShikakuGame (@Observable @MainActor service, not a ViewModel), BoardView/BoardGeometry/RectGesture, MatOutline, PuzzleCache
- `Shikaku/Teaching/` — HintEngine (nudge → technique → highlight → resolution), ArgumentOverlay, tutorial DSL + baked lesson boards, PracticeDrills, MasteryTracker, TechniqueContent (all prose)
- `Shikaku/Design/` — Theme ("tatami room" palette), Motion (named tokens only — no inline animation values in views), Haptics
- `Shikaku/Persistence/` — ProgressStore (UserDefaults + Codable, versioned keys `shikaku.*.v1`, `init(userDefaults:)` test seam)
- `Shikaku/Store/` — one-time unlock: FeatureGate, EntitlementStore, PaywallPresenter + PaywallView + LockedFeaturePanel
- `Tools/EngineCheck/`, `StoreKit/Shikaku.storekit`, `docs/` — repo root, **outside `Shikaku/`**, because the synchronized root group ships anything under it inside the app bundle

## Conventions

Swift 6, Swift Testing (`@Suite`/`@Test`/`#expect`) in `ShikakuTests` hosted by the app. `struct` over `class`, classes `final`, no force unwraps. Team `8H42EZRCCP`, bundle `de.kaikunze.shikaku`, display name "Just Shikaku".
