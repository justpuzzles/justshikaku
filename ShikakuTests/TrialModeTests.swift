import Foundation
import Testing
@testable import Shikaku

/// 1.3: trial mode (loose mats), whole-position undo, and saves that keep
/// history, undo, credits and an open trial.
@Suite @MainActor struct TrialModeTests {

    private func game() -> ShikakuGame {
        ShikakuGame(puzzle: BakedPuzzles.puzzle(size: .seven), size: .seven, difficulty: .gentle)
    }

    /// Lays a rectangle through the corner path the assistive input uses.
    @discardableResult
    private func lay(_ rect: GridRect, in g: ShikakuGame) -> ShikakuGame.AssistiveOutcome {
        _ = g.assistiveCorner(Cell(row: rect.minRow, col: rect.minCol))
        return g.assistiveCorner(Cell(row: rect.maxRow, col: rect.maxCol))
    }

    private func solution(_ g: ShikakuGame) -> [GridRect] { g.puzzle.solution }

    // MARK: - Trial

    @Test func discardPutsTheRoomBackAsItWas() {
        let g = game()
        let rects = solution(g)
        lay(rects[0], in: g)
        let before = g.board
        let history = g.history
        g.beginTrial()
        lay(rects[1], in: g)
        lay(rects[2], in: g)
        #expect(g.looseMats.count == 2)
        #expect(g.isLoose(g.board.placed[1]))
        #expect(!g.isLoose(g.board.placed[0]))
        g.discardTrial()
        #expect(g.board == before)
        #expect(g.history == history)
        #expect(!g.isTrying)
        // The undo entries of the trial went with it: one undo empties the room.
        g.undo()
        #expect(g.board.placed.isEmpty)
        #expect(!g.canUndo)
    }

    @Test func discardBringsBackAMatLiftedInsideTheTrial() {
        let g = game()
        let rect = solution(g)[0]
        lay(rect, in: g)
        g.beginTrial()
        _ = g.assistiveRemove(at: Cell(row: rect.minRow, col: rect.minCol))
        #expect(g.board.placed.isEmpty)
        g.discardTrial()
        #expect(g.board.placed.map(\.rect) == [rect])
    }

    /// A mat from before the trial, lifted inside it, is listed as lifted
    /// (drawn as an outline) until something covers it or the trial ends.
    @Test func aMatLiftedInsideTheTrialIsShownAsLifted() {
        let g = game()
        let rect = solution(g)[0]
        lay(rect, in: g)
        #expect(g.liftedMats.isEmpty)
        g.beginTrial()
        _ = g.assistiveRemove(at: Cell(row: rect.minRow, col: rect.minCol))
        #expect(g.liftedMats.map(\.rect) == [rect])
        g.keepTrial()
        #expect(g.liftedMats.isEmpty, "a kept trial has nothing to bring back")
    }

    @Test func undoStopsAtTheStartOfATrial() {
        let g = game()
        let rects = solution(g)
        lay(rects[0], in: g)
        g.beginTrial()
        #expect(!g.canUndo)
        lay(rects[1], in: g)
        #expect(g.canUndo)
        g.undo()
        #expect(!g.canUndo)
        g.undo()
        #expect(g.board.placed.map(\.rect) == [rects[0]], "undo never reaches past the trial")
    }

    @Test func keepMakesLooseMatsOrdinaryAndUndoable() {
        let g = game()
        let rects = solution(g)
        g.beginTrial()
        lay(rects[0], in: g)
        g.keepTrial()
        #expect(!g.isTrying)
        #expect(g.looseMats.isEmpty)
        #expect(g.canUndo)
        g.undo()
        #expect(g.board.placed.isEmpty)
    }

    @Test func aTrialThatFinishesTheRoomIsKept() {
        let g = game()
        g.beginTrial()
        for rect in solution(g) { lay(rect, in: g) }
        #expect(g.didWin)
        #expect(!g.isTrying)
        #expect(g.history.count == solution(g).count)
    }

    @Test func looseMatsEarnNoMasteryCredit() {
        let defaults = UserDefaults(suiteName: "trial-\(UUID().uuidString)")!
        let g = game()
        g.mastery = MasteryTracker(store: ProgressStore(userDefaults: defaults))
        g.beginTrial()
        for rect in solution(g).prefix(3) { lay(rect, in: g) }
        #expect(g.snapshot.creditedClues == [], "a trial is a guess played out, not a deduction")
    }

    // MARK: - Undo (1.2 bugs)

    /// Redraw-over removed the displaced mat from the history and undo did
    /// not put it back, so the replay lost a mat.
    @Test func undoingARedrawRestoresTheHistory() throws {
        let g = game()
        let rect = try #require(solution(g).first { $0.area >= 2 && $0.width >= 2 })
        lay(rect, in: g)
        let history = g.history
        // A mat for the same clue, one column narrower: it displaces the first.
        let narrower = GridRect(minRow: rect.minRow, minCol: rect.minCol,
                                maxRow: rect.maxRow, maxCol: rect.maxCol - 1)
        let clue = try #require(g.puzzle.clues.firstIndex { rect.contains($0.cell) })
        if !narrower.contains(g.puzzle.clues[clue].cell) { return }
        lay(narrower, in: g)
        #expect(g.history.count == 1)
        g.undo()
        #expect(g.board.placed.map(\.rect) == [rect])
        #expect(g.history == history)
    }

    /// A lifted mat came back from undo marked as hinted.
    @Test func undoingALiftKeepsTheMatsProvenance() {
        let g = game()
        let rect = solution(g)[0]
        lay(rect, in: g)
        _ = g.assistiveRemove(at: Cell(row: rect.minRow, col: rect.minCol))
        g.undo()
        #expect(g.history.map(\.hinted) == [false])
    }

    /// Laying a mat clears hint claims under it; undo now brings them back.
    @Test func undoRestoresClaimsUnderAMat() {
        let g = game()
        let rect = solution(g)[0]
        let cell = Cell(row: rect.minRow, col: rect.minCol)
        let clue = g.puzzle.clues.firstIndex { rect.contains($0.cell) } ?? 0
        g.applyHintClaim(cell: cell, clueIndex: clue)
        lay(rect, in: g)
        #expect(g.board.claims.isEmpty)
        g.undo()
        #expect(g.board.claims[cell] == clue)
    }

    // MARK: - Saves

    @Test func aSaveKeepsHistoryUndoCreditsAndTheTrial() throws {
        let g = game()
        let rects = solution(g)
        lay(rects[0], in: g)
        _ = g.claimMasteryCredit(forClue: 3)
        g.beginTrial()
        lay(rects[1], in: g)
        let data = try JSONEncoder().encode(g.snapshot)
        let snapshot = try JSONDecoder().decode(GameSnapshot.self, from: data)
        let resumed = ShikakuGame(snapshot: snapshot)
        #expect(resumed.board == g.board)
        #expect(resumed.history == g.history)
        #expect(resumed.isTrying)
        #expect(resumed.looseMats.map(\.rect) == [rects[1]])
        #expect(!resumed.claimMasteryCredit(forClue: 3), "credits survive a resume")
        resumed.discardTrial()
        #expect(resumed.board.placed.map(\.rect) == [rects[0]])
        resumed.undo()
        #expect(resumed.board.placed.isEmpty)
    }

    /// A 1.2 save has none of the new fields and still opens.
    @Test func aSaveFromBefore13StillOpens() throws {
        let g = game()
        lay(solution(g)[0], in: g)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(g.snapshot)) as? [String: Any])
        for key in ["history", "undo", "creditedClues", "trial"] { json.removeValue(forKey: key) }
        let old = try JSONDecoder().decode(GameSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        let resumed = ShikakuGame(snapshot: old)
        #expect(resumed.board == g.board)
        #expect(!resumed.canUndo)
        #expect(!resumed.isTrying)
    }

    @Test func aTrialOlderThanTheSavedUndoIsSavedAsKept() {
        let g = game()
        g.beginTrial()
        // Lift and relay one mat until the trial's start falls off the saved undo.
        let rect = solution(g)[0]
        let cell = Cell(row: rect.minRow, col: rect.minCol)
        for _ in 0...(ShikakuGame.savedUndoLimit / 2 + 1) {
            lay(rect, in: g)
            _ = g.assistiveRemove(at: cell)
        }
        #expect(g.snapshot.trial == nil)
        #expect(g.snapshot.undo?.count == ShikakuGame.savedUndoLimit)
    }

    // MARK: - Drag

    /// A drag cut off without an end (Control Center, a call) left its
    /// corner behind; the next drag must start from its own.
    @Test func aNewDragDoesNotInheritAStaleCorner() {
        let g = game()
        g.dragChanged(anchor: Cell(row: 0, col: 0), current: Cell(row: 2, col: 2))
        // No dragEnded: the gesture was cancelled.
        g.dragChanged(anchor: Cell(row: 4, col: 4), current: Cell(row: 5, col: 5))
        #expect(g.preview?.rect == GridRect(minRow: 4, minCol: 4, maxRow: 5, maxCol: 5))
    }

    // MARK: - Gate

    @Test func trialAndArchiveArePartOfTheUnlock() {
        #expect(!FeatureGate.isTrialAvailable(unlocked: false))
        #expect(FeatureGate.isTrialAvailable(unlocked: true))
        #expect(!FeatureGate.isDailyArchiveAvailable(unlocked: false))
        #expect(FeatureGate.isDailyArchiveAvailable(unlocked: true))
    }
}
