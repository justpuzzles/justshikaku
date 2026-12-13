import SwiftUI

#if DEBUG
/// App Store screenshot scenes for the platforms a script cannot tap (a Mac
/// window, Vision Pro): `-ShikakuScreenshotScene <home|game|hint|lesson|win|duo>`.
/// `duo` is a 10×10 with a room being drawn, for the iPhone Duo's inner display.
/// Debug builds only, like the unlock flag (`ReleaseBuildTests`).
enum ScreenshotScene: String, CaseIterable {
    case home, game, hint, lesson, win, duo, trial, archive, learn, strategy

    static var current: ScreenshotScene? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-ShikakuScreenshotScene"), i + 1 < args.count else { return nil }
        return ScreenshotScene(rawValue: args[i + 1])
    }

    /// Where the scene opens.
    var initialPath: [Route] {
        switch self {
        case .home: []
        case .game, .hint, .win, .trial: [.play(size: .seven, difficulty: .steady)]
        case .archive: [.dailyArchive]
        case .learn: [.learn]
        case .strategy: [.learn, .strategy(.shapes)]
        case .duo: [.play(size: .ten, difficulty: .steady)]
        // The second technique: its lesson draws a real argument.
        case .lesson: [.lesson(Technique.allCases[min(1, Technique.allCases.count - 1)])]
        }
    }

    /// The Duo session card of a player some weeks in: a best time on this
    /// board and the first two seals learned, instead of "none yet · 0 of 7".
    static func seedRecords(progress: ProgressStore, mastery: MasteryTracker,
                            size: BoardSize, difficulty: Difficulty) {
        progress.recordSolve(size: size, difficulty: difficulty, seconds: 252, hintsUsed: 1)
        for technique in Technique.allCases.prefix(2) {
            for _ in 0..<MasteryTracker.learnedThreshold {
                mastery.recordUnaidedPlacement(chain: [technique])
            }
        }
    }

    /// Lays half the room (all of it for the win), corner to corner through
    /// the same input a remote uses, and for the hint climbs the ladder to
    /// the rung that draws the argument on the board.
    func stage(_ game: ShikakuGame, mastery: MasteryTracker) {
        // A believable clock: a staged room is laid in no time at all.
        game.resumeClockForScreenshot(seconds: self == .win ? 214 : 96)
        // Smallest first: with every 1 housed, the hint is a real argument
        // rather than "this 1 fills its cell".
        let rooms = game.puzzle.solution.sorted { $0.area < $1.area }
        let laid = self == .win ? rooms.count : rooms.count / 2
        for room in rooms.prefix(laid) {
            _ = game.assistiveCorner(Cell(row: room.minRow, col: room.minCol))
            _ = game.assistiveCorner(Cell(row: room.maxRow, col: room.maxCol))
        }
        if self == .duo, let next = rooms.dropFirst(laid).first(where: { $0.area >= 4 }) {
            // A room half drawn: the corner input's pending corner and its
            // preview, which is what a finger mid-drag shows.
            game.pressCorner(Cell(row: next.minRow, col: next.minCol))
            game.cornerCursor(at: Cell(row: next.maxRow, col: next.maxCol))
        }
        // Trial mode (1.3): three loose mats laid after the trial began.
        if self == .trial {
            game.beginTrial()
            for room in rooms.dropFirst(laid).sorted(by: { $0.area > $1.area }).prefix(3) {
                _ = game.assistiveCorner(Cell(row: room.minRow, col: room.minCol))
                _ = game.assistiveCorner(Cell(row: room.maxRow, col: room.maxCol))
            }
        }
        guard self == .hint else { return }
        let engine = HintEngine()
        var hint = engine.hint(for: game, mastery: mastery, showErrors: false)
        for _ in 0..<2 { hint = engine.escalate(hint, for: game, mastery: mastery) }
        game.activeHint = hint
    }
}
#endif
