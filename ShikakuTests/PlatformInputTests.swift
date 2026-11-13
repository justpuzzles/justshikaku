import Foundation
import Testing
@testable import Shikaku

/// The Apple TV remote and the Mac keyboard lay mats corner by corner
/// (`ShikakuGame.pressCorner`), with a preview that follows the cursor.
@Suite @MainActor struct PlatformInputTests {

    private func game() -> ShikakuGame {
        ShikakuGame(puzzle: BakedPuzzles.puzzle(size: .seven), size: .seven, difficulty: .gentle)
    }

    @Test func twoCornersLayTheRoomAndThePreviewFollowsTheCursor() throws {
        let g = game()
        let rect = try #require(g.puzzle.solution.first { $0.area > 1 })
        let a = Cell(row: rect.minRow, col: rect.minCol), b = Cell(row: rect.maxRow, col: rect.maxCol)
        #expect(g.pressCorner(a) == .cornerSet(a))
        g.cornerCursor(at: b)
        #expect(g.preview?.rect == rect)
        if case .placed = g.pressCorner(b) {} else { Issue.record("the room was not laid") }
        #expect(g.board.placed.map(\.rect) == [rect])
        #expect(g.preview == nil)
        #expect(g.pendingCorner == nil)
    }

    @Test func theSameCellTwiceIsATap() throws {
        let g = game()
        let ones = g.puzzle.solution.filter { $0.area == 1 }
        let one = try #require(ones.first)
        let cell = Cell(row: one.minRow, col: one.minCol)
        g.pressCorner(cell)
        g.pressCorner(cell)
        #expect(g.board.placed.map(\.rect) == [one])
        // Twice more on the laid mat lifts it, as a tap inside a mat does.
        g.pressCorner(cell)
        g.pressCorner(cell)
        #expect(g.board.placed.isEmpty)
    }

    @Test func cancelDropsTheCornerAndThePreview() {
        let g = game()
        g.pressCorner(Cell(row: 0, col: 0))
        g.cornerCursor(at: Cell(row: 2, col: 2))
        #expect(g.cancelCorner() == .cancelled)
        #expect(g.pendingCorner == nil)
        #expect(g.preview == nil)
        #expect(g.cancelCorner() == .nothing)
    }

    @Test func theCursorWithoutACornerPreviewsNothing() {
        let g = game()
        g.cornerCursor(at: Cell(row: 3, col: 3))
        #expect(g.preview == nil)
    }

    @Test func keysMapToBoardActions() {
        #expect(BoardKey.from(keyCode: 126, hasModifier: false) == .move(dRow: -1, dCol: 0))
        #expect(BoardKey.from(keyCode: 124, hasModifier: false) == .move(dRow: 0, dCol: 1))
        #expect(BoardKey.from(keyCode: 36, hasModifier: false) == .press)
        #expect(BoardKey.from(keyCode: 49, hasModifier: false) == .press)
        #expect(BoardKey.from(keyCode: 51, hasModifier: false) == .remove)
        #expect(BoardKey.from(keyCode: 53, hasModifier: false) == .cancel)
        // ⌘Z belongs to the menu bar.
        #expect(BoardKey.from(keyCode: 6, hasModifier: true) == nil)
        #expect(BoardKey.from(keyCode: 36, hasModifier: true) == nil)
    }

    @Test func theCursorStaysOnTheBoard() {
        #expect(BoardKey.moved(nil, dRow: 1, dCol: 0, size: 5) == Cell(row: 0, col: 0))
        #expect(BoardKey.moved(Cell(row: 0, col: 0), dRow: -1, dCol: -1, size: 5) == Cell(row: 0, col: 0))
        #expect(BoardKey.moved(Cell(row: 4, col: 4), dRow: 1, dCol: 1, size: 5) == Cell(row: 4, col: 4))
        #expect(BoardKey.moved(Cell(row: 2, col: 2), dRow: 0, dCol: 1, size: 5) == Cell(row: 2, col: 3))
    }
}
