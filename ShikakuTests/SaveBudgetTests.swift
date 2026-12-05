import Foundation
import Testing
@testable import Shikaku

/// Audit S1: 1.3 (11) saved 80 whole-position undo steps per game and up to
/// eight dailies under one defaults key, about 1 MB in the worst case. tvOS
/// warns at 512 KB of defaults and terminates the app at 1 MB. These build
/// the heaviest saves the limits allow and weigh their JSON.
@Suite @MainActor struct SaveBudgetTests {

    /// A game with every mat down and a long undo stack of near-full boards,
    /// with a trial open (its base position is saved too).
    private func heavyGame(size: BoardSize) -> ShikakuGame {
        let puzzle = BakedPuzzles.puzzle(size: size)
        let g = ShikakuGame(puzzle: puzzle, size: size, difficulty: .gentle)
        let rects = puzzle.solution
        // All but the last mat, so the room is never solved.
        for (index, rect) in rects.enumerated().dropLast() {
            g.applyHintPlacement(Placement(clueIndex: index, rect: rect))
        }
        g.beginTrial()
        let last = rects.count - 2
        for _ in 0..<100 {
            let placed = PlacedRect(rect: rects[last], clueIndex: last)
            g.undoableRemove(placed)
            g.applyHintPlacement(Placement(clueIndex: last, rect: rects[last]))
        }
        return g
    }

    private func bytes(_ snapshot: GameSnapshot) throws -> Int {
        try JSONEncoder().encode(snapshot).count
    }

    @Test func theWorstTelevisionSaveStaysUnder400KB() throws {
        // 15×15 free play (offered on tvOS) plus eight dailies.
        let free = try bytes(heavyGame(size: .fifteen)
            .snapshot(undoLimit: ShikakuGame.savedUndoLimitTV))
        let daily = try bytes(heavyGame(size: .seven)
            .snapshot(undoLimit: ShikakuGame.dailySavedUndoLimitTV))
        let total = free + daily * ProgressStore.dailySaveLimit
        #expect(total < 400_000, "tvOS worst case \(total) bytes")
    }

    @Test func theSavedUndoIsCapped() {
        let g = heavyGame(size: .seven)
        #expect(g.snapshot.undo?.count == ShikakuGame.savedUndoLimit)
        #expect(g.snapshot(undoLimit: ShikakuGame.dailySavedUndoLimit).undo?.count
                == ShikakuGame.dailySavedUndoLimit)
    }
}
