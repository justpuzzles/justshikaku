//
//  StrategyLessonTests.swift
//  ShikakuTests
//
//  "Reading the room" (1.4): every board is a real puzzle, and every claim
//  a lesson's text makes is the engine's.
//

import Foundation
import Testing
@testable import Shikaku

@Suite struct StrategyLessonTests {

    private func state(_ lesson: StrategyLesson, laying extra: [Int] = []) -> SolverState {
        let board = lesson.board
        var state = SolverState(puzzle: board.puzzle)
        for clue in board.preplacedClues + extra {
            state.apply(placement: Placement(clueIndex: clue, rect: board.puzzle.solution[clue]))
        }
        return state
    }

    @Test(arguments: StrategyLesson.allCases)
    func everyBoardIsUniqueAndSolvableByReasoning(_ lesson: StrategyLesson) {
        let puzzle = lesson.board.puzzle
        var budget = 2_000_000
        #expect(BacktrackingSolver.countSolutions(puzzle: puzzle, limit: 2, budget: &budget) == 1)
        var steps = 10_000
        #expect(LogicalSolver.solve(puzzle: puzzle, budget: &steps).solved)
        for step in lesson.steps {
            #expect(step.focus.allSatisfy { $0.row >= 0 && $0.col >= 0 && $0.row < puzzle.size && $0.col < puzzle.size })
        }
    }

    /// The mat the player lays has exactly one fit once the steps' mats are down.
    @Test(arguments: StrategyLesson.allCases)
    func theTargetHasOneFitWhenThePlayerIsAsked(_ lesson: StrategyLesson) {
        guard let target = lesson.target else { return }
        let laid = lesson.steps.flatMap(\.lays)
        let s = state(lesson, laying: laid)
        #expect(s.candidates[target] == [lesson.board.puzzle.solution[target]])
    }

    @Test func theCountsInTheTextAreTheEngines() {
        // Corners: the inner 4 (clue 3) has four fits, the corner 4 one.
        let corners = state(.corners)
        #expect(corners.candidates[3].count == 4)
        #expect(corners.candidates[0].count == 1)
        // Big numbers: the 2 three ways, the 6 five, the 8 one.
        let big = state(.bigFirst)
        #expect(big.candidates[4].count == 3)
        #expect(big.candidates[3].count == 5)
        #expect(big.candidates[0].count == 1)
        // Follow the last mat: the 4 goes from more than one fit to one.
        #expect(state(.followTheLastMat).candidates[2].count > 1)
        #expect(state(.followTheLastMat, laying: [0]).candidates[2].count == 1)
        // Try an idea: the 3 (clue 2) has four fits, and the solver rules
        // out "across its row" because the cell above the middle is stranded.
        let try3 = state(.tryAnIdea)
        #expect(try3.candidates[2].count == 4)
        let step = LogicalSolver.nextStep(puzzle: StrategyLesson.tryAnIdea.board.puzzle, state: try3)
        #expect(step?.technique == .strandedCell)
        #expect(step?.explanation.focusCell == Cell(row: 1, col: 2))
        #expect(step?.explanation.eliminatedRects == [GridRect(minRow: 2, minCol: 0, maxRow: 2, maxCol: 2)])
    }

    @Test func finishedLessonsAreRemembered() {
        let defaults = UserDefaults(suiteName: "strategy-\(UUID().uuidString)")!
        let store = ProgressStore(userDefaults: defaults)
        store.recordStrategyLesson(.shapes)
        #expect(ProgressStore(userDefaults: defaults).strategyLessonsDone == [StrategyLesson.shapes.rawValue])
    }
}
