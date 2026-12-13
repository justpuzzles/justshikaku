//
//  StrategyLessonView.swift
//  Shikaku
//
//  One "Reading the room" lesson: the scripted steps, then the player lays
//  the mat the lesson points to. Free, like the rules.
//

import SwiftUI

struct StrategyLessonView: View {
    let lesson: StrategyLesson

    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    @State private var game: ShikakuGame
    @State private var index = 0
    @State private var finished = false

    init(lesson: StrategyLesson) {
        self.lesson = lesson
        let board = lesson.board
        _game = State(initialValue: ShikakuGame(
            puzzle: board.puzzle, size: .five, difficulty: .gentle,
            board: board.startingBoard))
    }

    private var steps: [StrategyStep] { lesson.steps }
    private var isLast: Bool { index == steps.count - 1 }
    /// The last step of a lesson with a target hands the board over.
    private var playing: Bool { isLast && lesson.target != nil && !finished }

    var body: some View {
        ZStack {
            Theme.floor.ignoresSafeArea()
            LessonColumn(title: lesson.title) {
                RoomBoard(game: game, interactive: playing)
                    .allowsHitTesting(playing)
            } prompt: {
                AnnotationRail(marked: !playing) {
                    Text(finished ? "That's it. You'll find this on real boards now." : steps[index].text)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } controls: {
                controls
            }
        }
        .navigationTitle("Reading the room")
        .inlineNavigationTitle()
        .swipeBackDisabled()
        .onAppear { show(0) }
        .onChange(of: game.board) { checkTarget() }
    }

    @ViewBuilder
    private var controls: some View {
        if finished || (isLast && lesson.target == nil) {
            Button("Done") {
                progress.recordStrategyLesson(lesson)
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, Layout.s6)
        } else if !playing {
            Button("Next") { show(index + 1) }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, Layout.s6)
        }
    }

    private func show(_ next: Int) {
        guard steps.indices.contains(next) else { return }
        index = next
        let step = steps[next]
        for clue in step.lays {
            game.applyHintPlacement(Placement(clueIndex: clue, rect: game.puzzle.solution[clue]))
        }
        game.activeHint = Hint(level: .highlight, step: nil, text: step.text, focusCells: step.focus)
    }

    private func checkTarget() {
        guard playing, let target = lesson.target else { return }
        let mat = PlacedRect(rect: game.puzzle.solution[target], clueIndex: target)
        if game.board.placed.contains(mat) {
            game.activeHint = nil
            finished = true
            Haptics.matSettle()
        }
    }
}
