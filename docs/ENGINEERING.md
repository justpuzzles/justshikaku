# Engineering notes

Working notes: invariants and things that have already gone wrong once —
here or in a sibling. Inherits `../../numeriqo/docs/ENGINEERING.md` and
`../../kakuro/docs/ENGINEERING.md`; the sections below repeat only what is
load-bearing or Shikaku-specific.

## Build & test

Two independent verification paths. **Both must pass.**

```bash
# 1. Engine harness — pure Swift, no simulator, seconds.
swiftc -O -o /tmp/enginecheck Shikaku/Engine/*.swift "$(Tools/puzzlekit-sources.sh)"/*.swift Tools/EngineCheck/*.swift
/tmp/enginecheck; echo "exit=$?"

# 2. App + play layer.
xcodebuild -project Shikaku.xcodeproj -scheme Shikaku \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.5' build
xcodebuild test -project Shikaku.xcodeproj -scheme Shikaku \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.5'
```

**Always pin `OS=`.** This machine has many iOS runtimes and an unpinned
device name matches several. iPhone 15 Pro's local runtime is iOS 17.0 —
below our floor; use iPhone 16 Pro at 18.5. If simulator cloning fails
("stuck in creation state"): `-destination 'id=<udid>' -parallel-testing-enabled NO`.

Resolve a built `.app` with `-showBuildSettings BUILT_PRODUCTS_DIR`, never
`find` — the family has installed a stale sibling `.app` that way.

Difficulty recalibration: `SHIKAKU_CALIBRATE=1 /tmp/enginecheck` prints the
threshold table to paste into `DifficultyRater.thresholds`. Re-run whenever
generation, the technique set, or the weights change.

### Why two suites

The harness compiles **without** `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`,
so it cannot see the concurrency errors the app target sees (Numeriqo's first
xcodebuild of a fully green engine surfaced two real ones — a mutable static
and a MainActor-isolated extension the nonisolated solver couldn't call).
Engine **extensions** need `nonisolated` too, not just types.

## Project

`objectVersion 77`, `PBXFileSystemSynchronizedRootGroup` — files under
`Shikaku/` and `ShikakuTests/` join the build automatically; **never edit
`project.pbxproj` to add files**. `Tools/`, `docs/`, `StoreKit/`, `AppStore/`
sit **outside** `Shikaku/` deliberately: the synchronized group would ship
them inside the app bundle, and `Tools/EngineCheck/main.swift` holds
top-level code that cannot be in an app target at all.

## Actor isolation in `Design/`

`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` makes every unannotated type
`@MainActor` — including closures handed to UIKit.

- `Theme` and `Motion` are **`nonisolated`** — load-bearing.
  `UIColor.init(dynamicProvider:)` is imported without `NS_SWIFT_SENDABLE`;
  a closure literal inheriting MainActor gets an executor assertion that
  UIKit's `com.apple.SwiftUI.AsyncRenderer` thread trips —
  **EXC_BREAKPOINT, intermittent, anywhere, including idle on Home.** It
  shipped in Just Kakuro.
- `ThemeRGBA` holds plain components so the provider closure captures only
  `Sendable` values; the closure is *also* explicitly `@Sendable`
  (belt-and-braces: either annotation alone prevents the trap).
- `Haptics` is `@MainActor` and must stay so.
- Guarded three ways by `ThemeIsolationTests` (compile-time, runtime off-main
  resolve of every token, source scan for dynamic providers outside
  Theme.swift). Ported before any Design code was written. Do not "fix".

## SwiftUI type-checker budget

Sibling views failed with "unable to type-check this expression in reasonable
time" three separate times (outline arithmetic, cell placement, cell body).
`BoardView`, the drag preview, and `ArgumentOverlay` are split into small
`@ViewBuilder` pieces with explicitly-typed intermediates **from the start**
and say so in comments. Do not re-inline.

## Board layout

One absolutely-positioned layer; `BoardGeometry` is the single source of
truth for every cell rect — cells, hairlines, outlines, numerals, preview,
and the drawn argument all position against it. Cell size **floored to a
whole point** (fractional sizes seam at some scales and read as a rendering
bug). Font sizes derive from cellSize.

## Engine determinism

- No `Dictionary` iteration or `.first(where:)` anywhere order matters —
  candidate lists, region walks, and outline seeds use deterministic order
  (the family's animated stroke used to start at a random corner per launch).
- Generation bounded by a **deterministic node budget**, never wall-clock and
  never attempt counts alone; `Task.isCancelled` at budget checkpoints; baked
  fallbacks on exhaustion, re-proven by a harness test.
- `SeededRandomNumberGenerator` pinned by known-seed → known-board tests.

## Play layer invariants

- Wrong-area rects **commit and display as conflicts** (red `have/need`
  badge); zero/2+-clue rects never commit. Rationale in ARCHITECTURE.md §5 —
  the free tier's errors-only hints need errors to exist.
- Errors compare against **the solution, not the rules** — a locally-legal
  rect can still be wrong, and those are the mistakes that let a player drift
  twenty moves.
- Apply must visibly do something: elimination-only steps materialise claim
  marks via `applyStep`.
- Tap does **not** toggle selection (there is no selection state) — a UI
  driver re-tapping must never look like ignored input.
- `creditedClues` survives undo (anti-farming).

## Persistence

- Save on board change + scene backgrounding + disappear — never
  phase-change-only (a game started and never paused never changes phase).
- `savedGame` is observable state, not a defaults read in a view body.
- `ResumeGameView` resolves the snapshot once, on appear (winning clears the
  save and would otherwise swap the game out mid-celebration).
- `recordSolve` returns whether it was a record.

## Store

- `isOwned: Bool?` — `nil` never downgrades.
- No gated control `.disabled()`; Restore in Settings unconditionally;
  every `PaidFeature` has a `paywall.present` (source-scan test).

## Accessibility

The audit, its findings and what was accepted are in `docs/ACCESSIBILITY.md`.

- **The board without dragging.** `Game/BoardAccessibility.swift` puts one
  element per cell under the board (`accessibilityChildren`, a `SwiftUI.Grid`).
  Double-tap sets a first corner, a second double-tap places the rectangle
  between. Both go through `ShikakuGame.assistiveCorner`, which shares
  `place(_:)` with the drag. Custom actions remove a rectangle, place a clue's
  only fit, or cancel. `AssistiveInputTests` solves whole rooms this way.
- **Speech.** `BoardSpeech` holds every spoken string for the board. Each
  assistive action, each hint rung (`HintButton`, `onChange`) and the win
  post an `AccessibilityNotification.Announcement`. Hint announcements add
  the row and column of whatever the hint marks, since the hint text refers to
  drawn marks.
- **`ShikakuUITests`** runs `performAccessibilityAudit()` once per screen,
  launched with `-uiTestResetState` (DEBUG-guarded; without it, audits inherit
  prior state and time out on stray alerts). Filters name exactly what they
  accept (fixed glyphs by label, List screens, one unattributed issue on the
  sheet). Never widen them to make a run pass. The target was added with the
  `xcodeproj` gem plus a patched-in synchronized group, the one sanctioned
  `project.pbxproj` edit. Files under `ShikakuUITests/` join it automatically.
  It is `nonisolated` by default; the test class is `@MainActor`.
- **Text size.** Counters use `.numberFont(_:)` (`Design/ScaledType.swift`,
  `@ScaledMetric`). Cards use `CardRow`, which stacks at accessibility sizes.
  Digits sized to cells and seals stay fixed.

## Driving the simulator

fb-idb from **a single Python process** (chained `idb ui tap` in a shell loop
drops taps): `/Users/kai/work/areas/ios/studio/idb-venv/bin/idb`. Check liveness
separately (`xcrun simctl spawn <udid> launchctl list | grep -i shikaku`) — a
dropped tap and a dead app look identical. Coordinates are points; iPhone 16
Pro is 402×874 @3x.

## iPhone Duo (1.3, branch `duo`, 2026-11-21)

- **Layout by the window's shape, never the device or orientation.** `Game/DuoLayout.swift`
  is one custom `Layout` (`DuoGameLayout`) for every shape: stacked (header, board, then
  the panel and the tools docked to the bottom edge), side by side when the window is
  regular width and wider than tall (board leading, a column with header, panel, session
  card and the tools at the bottom), and split around an active fold (tabletop: board
  above, everything else below; book: board leading, column trailing). Children are tagged
  with `.duoRole(_)`. One layout instead of an HStack/VStack switch keeps the board and the
  panel the same views through a turn, an open, a close or a fold, so a gesture in
  progress, the hint and every `@State` survive; nothing that matters lives in a branch.
- **The fold** comes from iOS 27.1's `GeometryProxy.reservedRegions(kind: .division)`
  (active regions only; it is zero-width and inactive while flat), behind
  `#if os(iOS)` + `if #available(iOS 27.1, *)` in `DuoFold.active(in:)`. The Mac, TV and
  Vision SDKs here are 27.0 and lack the API. Older systems get no fold and the same
  layouts. `ArrangementView` was not used: the custom layout already places the board in
  the right region from the reported frame, and it is what keeps the board's identity
  across shapes. DEBUG: `-DuoFold tabletop|book` fakes a 34pt fold at Apple's position.
- **Measured on the iPhone Duo simulator (iOS 27.1):** a portrait-only iPhone app gets a
  real 951 × 669 landscape window on the inner display (regular × regular) and 669 × 951 in
  portrait; the outer display is 466 × 678 compact. A partial fold (~100°) reports an active
  division region about where the mockups put it. Pose the simulator with
  `../../studio/duo/tools/duo-pose.sh <udid> close|portrait|landscape|tabletop|book`
  (Device Hub opens no window from the command line); shoot the inner display with
  `simctl io <udid> screenshot --display=LCD-1`, the outer with `--display=LCD`.
- Screenshots: `python3 AppStore/capture_screenshots.py --duo <udid>` writes
  `AppStore/screenshots/duo-upload/` (numbered in display order) through
  `studio/duo/tools/duo_capture.py`.
- Trap: a project type called `Layout` (Shikaku's spacing tokens) shadows SwiftUI's
  protocol, so the layout conforms to `SwiftUI.Layout` and takes `LayoutSubviews`.
- Shikaku: iOS now uses the room-beside-its-talk arrangement on wide regular windows
  (the `#if !os(iOS)` HStack stays for Mac, TV and Vision). Regular width adds `RoomNote`
  (the mat being drawn: "6 = 2 × 3, also fits as …", or rooms laid) above two 66pt tiles
  (`ToolTile`); not on a phone, where a note that came and went per drag would move the
  room under the finger. `RoomSessionCard`: best time, seal path, today's room. 15×15 is
  offered when a foreground window is ≥ 600pt on its short side (`BoardSizeOffer`), so an
  open iPhone Duo gets it. Scene `duo` = a 10×10 with a room half drawn through the corner
  input (pending corner + preview).

## Hardware keys on iPhone and iPad (branch `keyboard-ipad`, 2026-11-28)

The Mac has had board keys since the multiplatform work (`BoardKeyMonitor`, an
`NSEvent` monitor). The iPad had none. `boardKeys(enabled:)` (was
`macBoardKeys`) now adds a first-responder `BoardKeyCatcherView` on iOS that
reads `pressesBegan`, maps each key to the Mac key code and goes through the
same tested `BoardKey.from(keyCode:)`. It re-claims first responder on scene
activation, window-key and `GCKeyboardDidConnect`, stands down under a sheet,
and only an interactive board holds it (`enabled`). The cursor, its ring and
the pointer hover ring are compiled for iOS too. ⌘Z and ⇧⌘H, which the
Mac's menu bar owns, come to the board on iOS as `BoardKey.undo` and
`.hint`. The board does them itself: ⌘Z calls `game.undo()`, and ⇧⌘H bumps
`game.hintRequests`, which `HintButton` answers by climbing the ladder.
SwiftUI focus (`.focusable()` + `.onKeyPress`) is not an option: Just Kakuro's
iPad dropped every key with it, and no simulator showed it. Tests:
`iPadKeyboardTests` (mapping), `KeyboardUITests` (keys and ⌘Z in a running
app; XCUITest on iOS cannot send Escape or Backspace). Check on a real iPad.


## 1.3: trial mode, whole-position undo, saves that keep history (2026-12-02)

- **Undo was a delta log and lost things.** `.commit(added:removed:)` restored the displaced
  mats to the board but not their history entries (the replay then missed a mat and never
  reached the solved board), never restored hint claims under a new mat, and a lifted mat came
  back as `hinted: true`. Undo is now a stack of whole positions (board + history). A 15×15
  board with 60 entries is still a small JSON blob; only the last `savedUndoLimit` go into a save.
- **Saves carried only the board.** A resumed room had no undo, an empty replay start, and lost
  `creditedClues` (leave, resume, relay = credit again). The new fields are optionals so a 1.2
  save decodes; never make them non-optional.
- **One daily slot for every day.** A mat on Monday's room replaced today's half-finished board,
  and any daily win cleared whichever day the slot held. Slots are per day now.
- **Stale drag corner.** SwiftUI drops `onEnded` when a drag is interrupted (Control Center, a
  call). `dragChanged` now treats a different start cell as a new drag; GameView also cancels on
  scene inactivity.
- **Clock.** It ran while inactive (and on the Mac in the background); `isTimerRunning` follows
  `scenePhase` and `NSApplication` (de)activation.
- **Share card.** `ImageRenderer` has no colour scheme of its own: the card rendered light in a
  dark-only app. It gets `.environment(\.colorScheme, .dark)`.
- **Trial mode.** Generic `TrialSession<Position>` = base position + undo depth. Discard restores
  the base and truncates undo; Keep forgets the session. A trial whose start falls off the saved
  undo is saved as kept (it could not be discarded faithfully after a resume).
