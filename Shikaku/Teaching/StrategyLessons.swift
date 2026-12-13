//
//  StrategyLessons.swift
//  Shikaku
//
//  "Reading the room" (1.4): five free lessons about where to look, not new
//  rules. The seven techniques already solve every board the app makes; what
//  players miss is where to start. Each lesson is a real generated 5×5 board
//  (found by the strategy harness, pinned by StrategyLessonTests: unique,
//  solvable by the solver, and every count the text gives is the engine's),
//  a few scripted steps, then the player lays the mat the lesson points to.
//

import Foundation

nonisolated struct StrategyStep: Sendable {
    let text: String
    /// Cells marked while the step is shown.
    let focus: [Cell]
    /// Clues whose solution mats the app lays when the step opens.
    var lays: [Int] = []
}

nonisolated enum StrategyLesson: Int, CaseIterable, Identifiable, Sendable {
    case corners, bigFirst, shapes, followTheLastMat, tryAnIdea

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .corners: "Start in the corners"
        case .bigFirst: "Big numbers first"
        case .shapes: "The shapes of a number"
        case .followTheLastMat: "Follow the last mat"
        case .tryAnIdea: "When to try an idea"
        }
    }

    var oneLine: String {
        switch self {
        case .corners: "Walls take choices away. Look where there are two."
        case .bigFirst: "A big number has few places to go."
        case .shapes: "Count the shapes a number can take, then rule them out."
        case .followTheLastMat: "Each mat crowds its neighbours. Look beside it next."
        case .tryAnIdea: "Picture a guess and see what it breaks."
        }
    }

    /// Generated 5×5 boards, as `BakedPuzzles.build` specs (rect, then clue).
    var board: LessonBoard {
        switch self {
        case .corners:
            // Seed 3, gentle.
            LessonBoard(puzzle: BakedPuzzles.build(5, [
                [0, 0, 3, 0, 0, 0], [0, 1, 0, 3, 0, 1], [0, 4, 4, 4, 0, 4], [1, 1, 2, 2, 1, 1],
                [1, 3, 4, 3, 4, 3], [3, 1, 4, 2, 4, 1], [4, 0, 4, 0, 4, 0],
            ]), preplacedClues: [])
        case .bigFirst:
            // Seed 4, steady.
            LessonBoard(puzzle: BakedPuzzles.build(5, [
                [0, 0, 3, 1, 1, 1], [0, 2, 1, 3, 0, 2], [0, 4, 4, 4, 3, 4], [2, 2, 4, 3, 2, 3],
                [4, 0, 4, 1, 4, 1],
            ]), preplacedClues: [])
        case .shapes:
            // Seed 1, gentle.
            LessonBoard(puzzle: BakedPuzzles.build(5, [
                [0, 0, 0, 4, 0, 0], [1, 0, 1, 3, 1, 0], [1, 4, 4, 4, 4, 4], [2, 0, 2, 3, 2, 0],
                [3, 0, 4, 1, 4, 0], [3, 2, 4, 3, 4, 2],
            ]), preplacedClues: [])
        case .followTheLastMat:
            // Seed 15, gentle.
            LessonBoard(puzzle: BakedPuzzles.build(5, [
                [0, 0, 0, 4, 0, 0], [1, 0, 1, 1, 1, 0], [1, 2, 2, 3, 1, 2], [1, 4, 3, 4, 1, 4],
                [2, 0, 4, 0, 4, 0], [2, 1, 3, 1, 2, 1], [3, 2, 4, 3, 4, 2], [4, 1, 4, 1, 4, 1],
                [4, 4, 4, 4, 4, 4],
            ]), preplacedClues: [])
        case .tryAnIdea:
            // Seed 4, severe, with the 4 in the top right already laid.
            LessonBoard(puzzle: BakedPuzzles.build(5, [
                [0, 0, 0, 2, 0, 2], [0, 3, 1, 4, 1, 3], [1, 0, 3, 0, 2, 0], [1, 1, 2, 2, 1, 1],
                [2, 3, 4, 4, 2, 3], [3, 1, 3, 2, 3, 1], [4, 0, 4, 2, 4, 2],
            ]), preplacedClues: [1])
        }
    }

    /// The clue whose mat the player lays at the end; nil when the lesson
    /// ends on the idea itself.
    var target: Int? {
        switch self {
        case .corners: 0
        case .bigFirst: 0
        case .shapes: 4
        case .followTheLastMat: 2
        case .tryAnIdea: nil
        }
    }

    var steps: [StrategyStep] {
        switch self {
        case .corners:
            [
                StrategyStep(text: "Two 4s. The one inside the room can still lie four different ways.",
                             focus: [Cell(row: 1, col: 1)]),
                StrategyStep(text: "The 4 in the corner has walls on two sides. Across, it would take the 3. As a square, it would take the other 4. Only the strip down the wall is left.",
                             focus: [Cell(row: 0, col: 0), Cell(row: 0, col: 1), Cell(row: 1, col: 1)]),
                StrategyStep(text: "Your turn: lay the corner 4. Corners and edges run out of room first, so look there before the middle.",
                             focus: [Cell(row: 0, col: 0)]),
            ]
        case .bigFirst:
            [
                StrategyStep(text: "Small numbers wander. The 2 at the bottom can lie three ways, the 6 five ways.",
                             focus: [Cell(row: 4, col: 1), Cell(row: 2, col: 3)]),
                StrategyStep(text: "The 8 needs a block two cells by four, since a strip of eight is longer than the room. Only one such block holds the 8 and no other number.",
                             focus: [Cell(row: 1, col: 1)]),
                StrategyStep(text: "Your turn: lay the 8. Settle the big numbers and the small ones have less room to wander.",
                             focus: [Cell(row: 1, col: 1)]),
            ]
        case .shapes:
            [
                StrategyStep(text: "A 4 has three shapes: a strip of four across, a strip of four down, or a square two by two.",
                             focus: [Cell(row: 4, col: 0)]),
                StrategyStep(text: "This 4 sits in the bottom corner. Up the wall, it would take the 4s above it. Across, it would take the 4 beside it.",
                             focus: [Cell(row: 4, col: 0), Cell(row: 2, col: 0), Cell(row: 4, col: 2)]),
                StrategyStep(text: "Your turn: only the square is left. Lay it. List the shapes first, then rule them out one by one.",
                             focus: [Cell(row: 4, col: 0)]),
            ]
        case .followTheLastMat:
            [
                StrategyStep(text: "The 5 has one place: the whole top row, since down the wall it would take the 2.",
                             focus: [Cell(row: 0, col: 0)], lays: [0]),
                StrategyStep(text: "Now look right under the new mat. With the top row gone, this 4 has one way left.",
                             focus: [Cell(row: 1, col: 2)]),
                StrategyStep(text: "Your turn: lay the 4. Each mat takes room from its neighbours, so the next move is often right beside the last one.",
                             focus: [Cell(row: 1, col: 2)]),
            ]
        case .tryAnIdea:
            [
                StrategyStep(text: "This 3 can still lie four ways. Try one in your head: across its row.",
                             focus: [Cell(row: 2, col: 0), Cell(row: 2, col: 1), Cell(row: 2, col: 2)]),
                StrategyStep(text: "Then no number could reach this cell: every mat that might cover it would need room the 3 has taken. A cell nothing can reach means the guess was wrong.",
                             focus: [Cell(row: 1, col: 2)]),
                StrategyStep(text: "So the 3 does not lie across. On a big board, Try an idea does this for real: lay a guess loosely, see what it breaks, and wash it away.",
                             focus: [Cell(row: 2, col: 0)]),
            ]
        }
    }
}
