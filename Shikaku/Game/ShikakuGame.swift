//
//  ShikakuGame.swift
//  Shikaku
//
//  The live game: board state, the drag-to-draw gesture's state machine,
//  undo, errors, and win detection. A service the views read — not a
//  ViewModel; views own their own presentation state.
//

import SwiftUI

@Observable @MainActor
final class ShikakuGame {

    // MARK: - Identity

    let puzzle: Puzzle
    let size: BoardSize
    let difficulty: Difficulty
    /// Set when this game is the daily room. A daily never touches the
    /// single save slot and records into the streak instead of best times.
    let dailyDay: DayKey?
    /// Set when this room was generated to exercise one technique ("a room
    /// that needs it"). Header copy only; play is a normal game.
    let featuring: Technique?

    private(set) var board = BoardState()
    private(set) var elapsedSeconds: Int
    private(set) var hintsUsed: Int
    var isTimerRunning = true

    /// One committed mat, in commit order, with its provenance — the raw
    /// material of the post-win replay ("the proof"). Redraw-over removes
    /// the displaced clues' earlier moves; undo pops the last.
    nonisolated struct SolveMove: Codable, Sendable, Equatable {
        let clueIndex: Int
        let rect: GridRect
        let hinted: Bool
    }

    private(set) var history: [SolveMove] = []

    /// Clues credited toward mastery. Survives undo deliberately —
    /// place/undo/place is indistinguishable from a fresh deduction, so
    /// clearing this would let a technique be farmed to Learned.
    private(set) var creditedClues: Set<Int> = []

    /// Whether anything has been laid. A pristine board is not worth a save
    /// slot; see `GameView.persist`.
    var hasMoves: Bool { board != BoardState() }

    init(puzzle: Puzzle, size: BoardSize, difficulty: Difficulty,
         board: BoardState = BoardState(), elapsedSeconds: Int = 0, hintsUsed: Int = 0,
         dailyDay: DayKey? = nil, featuring: Technique? = nil) {
        self.puzzle = puzzle
        self.size = size
        self.difficulty = difficulty
        self.board = board
        self.elapsedSeconds = elapsedSeconds
        self.hintsUsed = hintsUsed
        self.dailyDay = dailyDay
        self.featuring = featuring
    }

    /// A saved game, with its history, undo, credits and any open trial
    /// (1.3). A 1.2 save carries only the board: its earlier mats are not in
    /// the replay and cannot be undone, as before.
    convenience init(snapshot: GameSnapshot, dailyDay: DayKey? = nil) {
        self.init(puzzle: snapshot.puzzle,
                  size: BoardSize(rawValue: snapshot.sizeRaw) ?? .five,
                  difficulty: Difficulty(rawValue: snapshot.difficultyRaw) ?? .gentle,
                  board: snapshot.board, elapsedSeconds: snapshot.elapsedSeconds,
                  hintsUsed: snapshot.hintsUsed, dailyDay: dailyDay)
        history = snapshot.history ?? []
        creditedClues = Set(snapshot.creditedClues ?? [])
        undoStack = snapshot.undo ?? []
        // A trial deeper than the undo it came with cannot be discarded
        // faithfully; keep its mats as ordinary ones.
        if let trial = snapshot.trial, trial.undoDepth <= undoStack.count {
            self.trial = trial
        }
    }

    // MARK: - Drag state

    /// The sumitsubo line while the finger is down.
    struct DragPreview: Equatable {
        var rect: GridRect
        /// The single clue inside, when there is exactly one.
        var clueIndex: Int?
        /// Number of clues swept — 0 or 2+ means the release will reject.
        var clueCount: Int
        /// Cells that would collide with an existing mat (shown hatched;
        /// commit removes those mats — redraw-over is the standard fluid
        /// Shikaku interaction and doubles as resize).
        var conflictCells: [Cell]
    }

    private(set) var dragAnchor: Cell?
    private(set) var preview: DragPreview?
    /// Set for one animation beat when a drag is rejected.
    private(set) var rejectedPreview: GridRect?

    /// The mastery tracker, injected by the hosting view (services come via
    /// @Environment and views hand them down; the game never looks one up).
    /// nil in lessons and previews, where no credit should accrue.
    var mastery: MasteryTracker?
    /// Set for the duration of a hint-applied placement, so applied moves
    /// can never claim unaided credit.
    private var applyingHint = false

    /// The live hint, if the player asked for one. Lives here rather than in
    /// a view because the board's ArgumentOverlay draws it against
    /// BoardGeometry. Any committed mat dismisses it — the board moved on.
    var activeHint: Hint?
    /// Bumped by ⇧⌘H on an iPad keyboard; `HintButton` climbs the ladder on
    /// each change (the Mac's Game ▸ Hint calls it directly).
    var hintRequests = 0
    /// Bumped by ⌘T on an iPad keyboard; GameView answers it (the unlock
    /// check lives there).
    var trialRequests = 0

    func dragChanged(anchor: Cell, current cell: Cell) {
        // The anchor comes from the gesture's start, so it is constant for
        // one drag. A different one means a new drag: the last one was cut
        // off (Control Center, a call) without an end, and its corner must
        // not carry over (1.2 kept it, so the next mat began at the old one).
        if dragAnchor != anchor {
            dragAnchor = anchor
            preview = nil
        }
        let rect = GridRect(
            minRow: min(anchor.row, cell.row), minCol: min(anchor.col, cell.col),
            maxRow: max(anchor.row, cell.row), maxCol: max(anchor.col, cell.col))
        if rect == preview?.rect { return }

        let previousArea = preview?.rect.area
        let inside = puzzle.clues.enumerated().filter { rect.contains($0.element.cell) }
        let conflicts = board.placed
            .filter { $0.rect.overlaps(rect) }
            .flatMap { placed in placed.rect.cells.filter { rect.contains($0) } }
        preview = DragPreview(
            rect: rect,
            clueIndex: inside.count == 1 ? inside[0].offset : nil,
            clueCount: inside.count,
            conflictCells: conflicts)
        if let previousArea, previousArea != rect.area {
            Haptics.previewTick()
        }
    }

    func dragEnded() {
        defer { dragAnchor = nil; preview = nil }
        guard let anchor = dragAnchor, let preview else { return }

        // Tap semantics: the finger never left its cell.
        if preview.rect.area == 1 {
            tap(at: anchor)
            return
        }
        _ = place(preview.rect)
    }

    /// Commit semantics, shared by the drag and by assistive input: exactly
    /// one clue makes a meaningful mat — wrong AREA still commits and shows
    /// as a conflict (the error hint tier needs something to point at); zero
    /// or 2+ clues never means anything and is rejected outright.
    private func place(_ rect: GridRect) -> AssistiveOutcome {
        let inside = puzzle.clues.indices.filter { rect.contains(puzzle.clues[$0].cell) }
        guard inside.count == 1 else {
            rejectedPreview = rect
            Haptics.reject()
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                self?.rejectedPreview = nil
            }
            return .rejected(rect, clueCount: inside.count)
        }
        let placed = PlacedRect(rect: rect, clueIndex: inside[0])
        commit(placed)
        return .placed(rect, value: puzzle.clues[inside[0]].value, conflict: areaConflict(placed))
    }

    // MARK: - Assistive input (VoiceOver, Switch Control, Voice Control)

    /// What an assistive action did, for the spoken confirmation.
    enum AssistiveOutcome: Equatable {
        case cornerSet(Cell)
        case placed(GridRect, value: Int, conflict: Bool)
        case rejected(GridRect, clueCount: Int)
        case removed(GridRect, value: Int)
        case cancelled
        case nothing
    }

    /// The first corner of a rectangle chosen without dragging; the next
    /// corner finishes it. Drawn on the board as an outlined cell.
    private(set) var pendingCorner: Cell?

    /// Choose a corner: the first call remembers it, the second places the
    /// rectangle between the two through the same rules as a drag. The same
    /// cell twice means a one-cell rectangle.
    func assistiveCorner(_ cell: Cell) -> AssistiveOutcome {
        guard let first = pendingCorner else {
            pendingCorner = cell
            return .cornerSet(cell)
        }
        pendingCorner = nil
        let rect = GridRect(minRow: min(first.row, cell.row), minCol: min(first.col, cell.col),
                            maxRow: max(first.row, cell.row), maxCol: max(first.col, cell.col))
        return place(rect)
    }

    func assistiveCancel() -> AssistiveOutcome {
        guard pendingCorner != nil else { return .nothing }
        pendingCorner = nil
        return .cancelled
    }

    /// Lift the mat covering `cell`, as a tap inside it does.
    func assistiveRemove(at cell: Cell) -> AssistiveOutcome {
        guard let covering = board.coveringRect(of: cell) else { return .nothing }
        remove(covering)
        return .removed(covering.rect, value: puzzle.clues[covering.clueIndex].value)
    }

    /// The only rectangle that still fits the clue at `cell`, if exactly one
    /// does — the same geometric auto-place a tap on the clue performs.
    func onlyFit(forClueAt cell: Cell) -> GridRect? {
        guard let index = puzzle.clueIndex(at: cell), board.coveringRect(of: cell) == nil else { return nil }
        let fits = geometricFits(forClue: index)
        return fits.count == 1 ? fits[0] : nil
    }

    func assistivePlaceOnlyFit(at cell: Cell) -> AssistiveOutcome {
        guard let rect = onlyFit(forClueAt: cell) else { return .nothing }
        return place(rect)
    }

    // MARK: - Corner input (Apple TV remote, Mac keyboard)

    /// Select on a cell with no pointer to drag: the first press sets a
    /// corner and the preview follows the cursor from there; a press on
    /// another cell lays the rectangle between them. A second press on the
    /// same cell is a tap — it lifts the mat under it, or places a clue's only
    /// fit — so a one-cell rectangle (a 1) is a double press, as in a drag.
    @discardableResult
    func pressCorner(_ cell: Cell) -> AssistiveOutcome {
        if pendingCorner == cell {
            pendingCorner = nil
            preview = nil
            tap(at: cell)
            return .nothing
        }
        preview = nil
        let outcome = assistiveCorner(cell)
        if case .cornerSet = outcome { cornerCursor(at: cell) }
        return outcome
    }

    /// The cursor moved: stretch the preview from the pending corner to it.
    func cornerCursor(at cell: Cell) {
        guard let first = pendingCorner else { return }
        dragAnchor = nil
        dragChanged(anchor: first, current: cell)
        dragAnchor = nil
    }

    /// Back on the remote, Escape on the Mac: drop the pending corner.
    @discardableResult
    func cancelCorner() -> AssistiveOutcome {
        preview = nil
        return assistiveCancel()
    }

    func dragCancelled() {
        dragAnchor = nil
        preview = nil
    }

    private func tap(at cell: Cell) {
        // Inside a committed mat → lift it off the board.
        if let covering = board.coveringRect(of: cell) {
            remove(covering)
            return
        }
        // On a bare clue with exactly one geometric fit left → auto-place.
        // This is the remove-busywork move: pure geometry against committed
        // mats, never solver eliminations — those must be earned or hinted.
        if let clueIndex = puzzle.clueIndex(at: cell) {
            let fits = geometricFits(forClue: clueIndex)
            if fits.count == 1 {
                commit(PlacedRect(rect: fits[0], clueIndex: clueIndex))
            }
        }
    }

    /// Candidates for a clue that don't cross an existing mat.
    func geometricFits(forClue index: Int) -> [GridRect] {
        Candidates.rects(forClue: index, in: puzzle).filter { rect in
            !board.placed.contains { $0.rect.overlaps(rect) }
        }
    }

    // MARK: - Mutation + undo

    /// What one undo step restores: the board and the solve history as they
    /// were. Whole positions rather than deltas, because a commit touches
    /// mats, claims and history at once; the 1.2 deltas forgot the claims and
    /// the displaced mats' history, which broke the replay.
    nonisolated struct Position: Codable, Sendable, Equatable {
        var board: BoardState
        var history: [SolveMove]
    }

    private var undoStack: [Position] = []
    /// At most this many steps are saved with a game; undo in the live game
    /// is unbounded. Each step is a whole position, so a 15×15 step is about
    /// 5 KB of JSON. 1.3 (11) saved 80 (413 KB for one 15×15 game, plus up to
    /// eight dailies under one key): tvOS warns at 512 KB of defaults and
    /// kills the app at 1 MB, so the television keeps far fewer, and a daily
    /// (one of eight saved at once) fewer again. `SaveBudgetTests` holds the
    /// worst case under 400 KB on tvOS.
    static let savedUndoLimitTV = 12
    static let dailySavedUndoLimitTV = 6
    #if os(tvOS)
    static let savedUndoLimit = savedUndoLimitTV
    static let dailySavedUndoLimit = dailySavedUndoLimitTV
    #else
    static let savedUndoLimit = 40
    static let dailySavedUndoLimit = 20
    #endif

    var canUndo: Bool {
        guard !undoStack.isEmpty else { return false }
        return trial?.canUndo(stackDepth: undoStack.count) ?? true
    }

    private var position: Position { Position(board: board, history: history) }

    private func pushUndo() {
        undoStack.append(position)
    }

    // MARK: - Trial mode (1.3)

    /// The open trial: mats laid since it began are loose until kept.
    private(set) var trial: TrialSession<Position>?
    var isTrying: Bool { trial != nil }

    func beginTrial() {
        guard trial == nil, !didWin else { return }
        trial = TrialSession(base: position, undoDepth: undoStack.count)
        activeHint = nil
        pendingCorner = nil
        // Here rather than in TrialBar's onAppear, which also fired on a
        // resumed trial and whenever a layout change rebuilt the bar.
        Self.announce("Trying an idea. Mats you lay now are loose until you keep or discard them.")
    }

    /// The loose mats become ordinary ones; each stays undoable.
    func keepTrial() {
        guard trial != nil else { return }
        trial = nil
        Self.announce("Kept. The loose mats are ordinary mats now.")
    }

    /// Back to the position the trial began from, as if it never happened.
    func discardTrial() {
        guard let trial else { return }
        board = trial.base.board
        history = trial.base.history
        if undoStack.count > trial.undoDepth {
            undoStack.removeLast(undoStack.count - trial.undoDepth)
        }
        self.trial = nil
        activeHint = nil
        pendingCorner = nil
        Haptics.matRemove()
        Self.announce("Discarded. The room is back where the idea began.")
    }

    /// Keep and Discard change the board without a word otherwise
    /// (VoiceOver, Switch Control).
    private static func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    /// Mats laid inside the open trial, drawn loose.
    var looseMats: [PlacedRect] {
        guard let trial else { return [] }
        return board.mats(notIn: trial.base.board)
    }

    /// Mats that were down when the trial began and were lifted inside it,
    /// where nothing new covers them: drawn as a faint outline, so the board
    /// shows what Discard would bring back (audit C1).
    var liftedMats: [PlacedRect] {
        guard let trial else { return [] }
        return trial.base.board.mats(notIn: board).filter { lifted in
            !board.placed.contains { $0.rect.overlaps(lifted.rect) }
        }
    }

    func isLoose(_ placed: PlacedRect) -> Bool {
        guard let trial else { return false }
        return !trial.base.board.placed.contains(placed)
    }

    private func commit(_ placed: PlacedRect) {
        // The deduction is judged against the board BEFORE this mat lands.
        let priorBoard = board
        pushUndo()
        // Redraw-over: mats the new one overlaps come off first. A second mat
        // for the same clue also replaces the old one.
        let displaced = board.placed.filter {
            $0.rect.overlaps(placed.rect) || $0.clueIndex == placed.clueIndex
        }
        board.placed.removeAll {
            $0.rect.overlaps(placed.rect) || $0.clueIndex == placed.clueIndex
        }
        board.placed.append(placed)
        // A mat supersedes any claim marks under it.
        board.claims = board.claims.filter { !placed.rect.contains($0.key) }
        // History mirrors the board: displaced mats leave it, the newcomer
        // joins with its provenance.
        let displacedClues = Set(displaced.map(\.clueIndex))
        history.removeAll { displacedClues.contains($0.clueIndex) }
        history.append(SolveMove(clueIndex: placed.clueIndex, rect: placed.rect,
                                 hinted: applyingHint))
        activeHint = nil
        pendingCorner = nil
        Haptics.matSettle()
        creditIfDeduced(placed, priorBoard: priorBoard)
        if isSolved { finishIfSolved() }
    }

    /// The unaided-mastery contract, finally wired: a correct placement the
    /// player laid without a hint, which the solver can independently derive
    /// from the position it was laid in, credits the hardest technique in
    /// that derivation. `creditedClues` survives undo (anti-farming), and
    /// hint-applied placements are excluded at the source.
    private func creditIfDeduced(_ placed: PlacedRect, priorBoard: BoardState) {
        // A trial is a guess played out, not a deduction.
        guard let mastery, !applyingHint, trial == nil else { return }
        guard !areaConflict(placed), !isWrong(placed) else { return }
        guard claimMasteryCredit(forClue: placed.clueIndex) else { return }
        let state = SolverState(puzzle: puzzle, board: priorBoard)
        guard let chain = LogicalSolver.chain(
            toPlace: placed.clueIndex, puzzle: puzzle, state: state) else { return }
        mastery.recordUnaidedPlacement(chain: chain)
    }

    private func remove(_ placed: PlacedRect) {
        pushUndo()
        board.placed.removeAll { $0 == placed }
        history.removeAll { $0.clueIndex == placed.clueIndex }
        Haptics.matRemove()
    }

    /// Error-hint resolutions lift the wrong mat through the same undoable
    /// path a tap uses.
    func undoableRemove(_ placed: PlacedRect) {
        remove(placed)
    }

    /// Hint resolutions come through here so claims materialise visibly.
    func applyHintClaim(cell: Cell, clueIndex: Int) {
        pushUndo()
        board.claims[cell] = clueIndex
    }

    func applyHintPlacement(_ placement: Placement) {
        applyingHint = true
        defer { applyingHint = false }
        // Applied placements still burn the clue's credit: place-by-hint,
        // undo, place-by-hand must not read as a fresh deduction.
        if trial == nil { _ = claimMasteryCredit(forClue: placement.clueIndex) }
        commit(PlacedRect(rect: placement.rect, clueIndex: placement.clueIndex))
    }

    func undo() {
        guard canUndo, let previous = undoStack.popLast() else { return }
        board = previous.board
        history = previous.history
        activeHint = nil
    }

    // MARK: - Judgement

    /// Rule-level conflict: the mat's area disagrees with its clue. Always
    /// visible (hatched, with a have/need badge) regardless of the error
    /// setting.
    func areaConflict(_ placed: PlacedRect) -> Bool {
        placed.rect.area != puzzle.clues[placed.clueIndex].value
    }

    /// Solution-level error: locally legal but wrong. These are the mistakes
    /// that let a player drift twenty moves — surfaced only when the error
    /// feedback setting is on, and always to the hint engine.
    func isWrong(_ placed: PlacedRect) -> Bool {
        placed.rect != puzzle.solution[placed.clueIndex]
    }

    var wrongPlacements: [PlacedRect] {
        board.placed.filter { isWrong($0) }
    }

    /// Solved = every clue housed in a mat of its exact area, no overlaps,
    /// no gaps. With a unique solution this is equality with it.
    var isSolved: Bool {
        guard board.placed.count == puzzle.clues.count else { return false }
        return board.placed.allSatisfy { $0.rect == puzzle.solution[$0.clueIndex] }
    }

    var isClueSatisfied: [Bool] {
        var satisfied = [Bool](repeating: false, count: puzzle.clues.count)
        for placed in board.placed where !areaConflict(placed) {
            satisfied[placed.clueIndex] = true
        }
        return satisfied
    }

    private(set) var didWin = false

    private func finishIfSolved() {
        guard !didWin else { return }
        didWin = true
        // A trial that finishes the room was right: it is kept.
        trial = nil
        isTimerRunning = false
        Haptics.win()
    }

    // MARK: - Mastery

    /// The caller declares `unaided` — a placement applied from a hint is
    /// indistinguishable from a reasoned one once it is on the board, so
    /// GameView combines `!appliedHint && claimMasteryCredit(...)`.
    func claimMasteryCredit(forClue index: Int) -> Bool {
        guard !creditedClues.contains(index) else { return false }
        creditedClues.insert(index)
        return true
    }

    func recordHintUsed() {
        hintsUsed += 1
    }

    #if DEBUG
    /// Screenshot scenes only (`ScreenshotScene`).
    func resumeClockForScreenshot(seconds: Int) { elapsedSeconds = seconds }
    #endif

    func tickSecond() {
        if isTimerRunning && !didWin { elapsedSeconds += 1 }
    }

    // MARK: - Snapshot

    var snapshot: GameSnapshot { snapshot(undoLimit: Self.savedUndoLimit) }

    /// The save, keeping at most `undoLimit` undo steps.
    func snapshot(undoLimit: Int) -> GameSnapshot {
        let undo = Array(undoStack.suffix(undoLimit))
        let dropped = undoStack.count - undo.count
        // A trial whose start fell off the saved undo cannot be discarded
        // after a resume; it is saved as kept.
        let savedTrial = trial.flatMap { $0.undoDepth >= dropped
            ? TrialSession(base: $0.base, undoDepth: $0.undoDepth - dropped) : nil }
        return GameSnapshot(puzzle: puzzle, board: board,
                            elapsedSeconds: elapsedSeconds,
                            sizeRaw: size.rawValue, difficultyRaw: difficulty.rawValue,
                            hintsUsed: hintsUsed,
                            history: history, undo: undo,
                            creditedClues: creditedClues.sorted(), trial: savedTrial)
    }
}
