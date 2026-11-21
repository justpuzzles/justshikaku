//
//  GameView.swift
//  Shikaku
//
//  The play screen: chrome around BoardView, the save-as-you-work policy,
//  and the win moment. Saving happens on board change + scene backgrounding
//  + disappear — never phase-change-only, which silently loses a game that
//  was started and never paused (a sibling shipped that twice).
//

import SwiftUI

struct GameView: View {
    let game: ShikakuGame

    @Environment(ProgressStore.self) private var progress
    @Environment(PuzzleCache.self) private var cache
    @Environment(TodayClock.self) private var clock
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    @State private var wasRecord = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            Theme.floor.ignoresSafeArea()
            // The room sits in the middle of the screen with the controls
            // docked to the bottom edge. It used to be top-aligned against a
            // 64pt cell cap, which left the lower 40% of every screen — and
            // every App Store screenshot — empty.
            #if os(iOS)
            // By the window's shape, never the device: an iPhone in portrait
            // stacks; an iPad or an iPhone Duo's inner display, when wider
            // than tall, puts the room beside its talk as the Mac and the
            // television do. One layout for every shape keeps the room (and
            // a mat being drawn) the same view through a turn, an open or a
            // fold.
            GeometryReader { geo in
                let wide = sizeClass == .regular && geo.size.width > geo.size.height
                let fold = DuoFold.active(in: geo)
                let roomy = sizeClass == .regular
                DuoGameLayout(sideBySide: wide, fold: fold,
                              boardCap: wide || fold != nil ? 900 : 760,
                              columnMax: 380, columnMin: 260,
                              spacing: Layout.s4,
                              // No side margin on a phone: the wood band runs to
                              // the screen edges, so the room is the full width.
                              margin: roomy ? Layout.s6 : 0,
                              stackMax: roomy ? 760 : .infinity) {
                    header.duoRole(.header)
                    RoomBoard(game: game).duoRole(.board)
                    // Docked directly above the controls rather than floating
                    // under the board: the rail then appears in the same place
                    // every time instead of shunting the room up the screen.
                    roomTalk(roomy: roomy)
                        .animation(Motion.chrome, value: game.activeHint)
                        .duoRole(.panel)
                    // Not at accessibility sizes: the column keeps its room
                    // for the hint and the tiles.
                    if (wide || fold != nil) && !typeSize.isAccessibilitySize {
                        RoomSessionCard(game: game).duoRole(.session)
                    }
                    footer(roomy: roomy).duoRole(.controls)
                }
                .animation(Motion.chrome, value: wide)
                .animation(Motion.chrome, value: fold)
            }
            .padding(.top, Layout.s3)
            #else
            // A window, a television and a Vision Pro window are wider than
            // tall: the room takes the full height and its talk sits beside
            // it, so a hint never shrinks the board.
            HStack(spacing: Layout.s6) {
                RoomBoard(game: game)
                VStack(alignment: .leading, spacing: Layout.s4) {
                    header
                    HintBanner(game: game)
                        .animation(Motion.chrome, value: game.activeHint)
                    Spacer(minLength: 0)
                    #if os(tvOS) || os(macOS)
                    inputGuide
                    #endif
                    footer
                }
                .frame(width: Metrics.isTelevision ? 560 : 320)
                // A finished room takes no more mats: Undo and Hint behind
                // the win card would otherwise still answer a remote.
                .disabled(game.didWin)
                #if os(tvOS)
                // The board's focus stops and these buttons are two regions:
                // a right press off the board's last column lands here.
                .focusSection()
                #endif
            }
            .padding(Layout.s5)
            #endif
            if game.didWin {
                WinOverlay(game: game, wasRecord: wasRecord) {
                    dismiss()
                }
                .transition(.opacity)
            }
        }
        .swipeBackDisabled()
        .modeGuide(mode)
        .navigationBarBackButtonHidden(game.didWin)
        #if os(macOS)
        // Edit › Undo Mat (⌘Z) takes back the last mat.
        .focusedSceneValue(\.undoAction, BoardAction(enabled: game.canUndo && !game.didWin,
                                                      perform: { game.undo() }))
        #endif
        .task(id: game.didWin) {
            guard game.didWin else { return }
            progress.recordLastSolve(ProgressStore.LastSolve(
                puzzle: game.puzzle, moves: game.history,
                sizeRaw: game.size.rawValue, difficultyRaw: game.difficulty.rawValue,
                seconds: game.elapsedSeconds))
            if let day = game.dailyDay {
                // The daily records into the streak, not the best-time table,
                // and never owned the save slot.
                progress.recordDailyCompleted(day: day, seconds: game.elapsedSeconds)
                progress.awardWeekIfComplete(containing: day)
                progress.clearDailySave()
            } else {
                progress.clearSavedGame()
                wasRecord = progress.recordSolve(
                    size: game.size, difficulty: game.difficulty,
                    seconds: game.elapsedSeconds, hintsUsed: game.hintsUsed)
                cache.warm(size: game.size, tier: game.difficulty)
            }
        }
        .task {
            // One warm pass for "next puzzle" while the player thinks.
            cache.warm(size: game.size, tier: game.difficulty)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                game.tickSecond()
            }
        }
        // Board change + scene backgrounding + disappear, never phase-change
        // only (the family invariant).
        .onChange(of: game.board) { persist() }
        .onChange(of: scenePhase) {
            if scenePhase != .active { persist() }
        }
        .onDisappear { persist() }
    }

    /// The daily has its own slot keyed by day; free play has the Continue
    /// slot. Both are written only once a mat is down (or when this *is* the
    /// saved game), so laying out a room and backing out cannot erase either.
    private func persist() {
        guard !game.didWin else { return }
        if let day = game.dailyDay {
            progress.saveDaily(game.snapshot, day: day, hasProgress: game.hasMoves)
        } else if game.featuring == nil {
            guard game.hasMoves || progress.savedGame?.puzzle == game.puzzle else { return }
            progress.save(game.snapshot)
        }
    }

    private var header: some View {
        HStack {
            Text(headerLabel)
                .font(Metrics.isTelevision ? .title3.weight(.medium) : .subheadline.weight(.medium))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(TimeFormatting.clock(game.elapsedSeconds))
                .numberFont(17)
                .foregroundStyle(Theme.inkSoft)
                .monospacedDigit()
                .accessibilityLabel("Elapsed \(TimeFormatting.spoken(game.elapsedSeconds))")
        }
        .padding(.horizontal, Layout.s4)
    }

    /// Which way to play this game is, for the info button.
    private var mode: Mode {
        if game.dailyDay != nil { return .daily }
        if game.featuring != nil { return .techniqueRoom }
        return .freePlay
    }

    private var headerLabel: String {
        if let day = game.dailyDay {
            // A room opened from the week strip is that day's, not today's.
            let name = day == clock.today ? "Today's room"
                : day.date().formatted(.dateTime.weekday(.wide)) + "'s room"
            return "\(name) · \(game.size.label)"
        }
        if let technique = game.featuring {
            return "Needs \(TechniqueContent.name(for: technique)) · \(game.size.label)"
        }
        return "\(game.size.label) · \(game.difficulty.label)"
    }

    #if os(tvOS) || os(macOS)
    /// How a remote or a keyboard lays a mat, where the touch screens need
    /// no words.
    private var inputGuide: some View {
        #if os(tvOS)
        let text = game.pendingCorner == nil
            ? "Select a corner of a room, then its opposite corner. Select a mat twice to lift it."
            : "Move to the opposite corner and press Select. Back drops the corner."
        #else
        let text = game.pendingCorner == nil
            ? "Drag from corner to corner, or click a mat to lift it. With the keyboard: arrows move, Return marks a corner, Delete lifts a mat."
            : "Move to the opposite corner and press Return. Escape drops the corner."
        #endif
        return Text(text)
            .font(.callout)
            .foregroundStyle(Theme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Layout.s4)
    }
    #endif

    private var footer: some View { footer(roomy: false) }

    /// Undo and Hint. On a regular-width screen (iPad, an iPhone Duo open)
    /// they are two wide tiles on the bottom edge, under both thumbs.
    private func footer(roomy: Bool) -> some View {
        HStack(spacing: roomy ? Layout.s3 : Layout.s5) {
            Button {
                game.undo()
            } label: {
                if roomy {
                    ToolTile(title: "Undo", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .toolLabel()
                        .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
                }
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(!game.canUndo)
            .accessibilityLabel("Undo")

            if !roomy { Spacer() }

            HintButton(game: game, roomy: roomy)
        }
        .padding(.horizontal, roomy ? Layout.s4 : Layout.s5)
        .padding(.bottom, Layout.s3)
    }

    /// What the room has to say: the hint rung when there is one, otherwise,
    /// on a regular-width screen, a note on the mat being drawn. Not on a
    /// phone: a note that came and went with every drag would move the room
    /// under the finger.
    @ViewBuilder
    private func roomTalk(roomy: Bool) -> some View {
        if game.activeHint != nil {
            HintBanner(game: game)
        } else if roomy {
            RoomNote(game: game)
        }
    }
}

// MARK: - Win

/// The room finishes: a light sweep crosses the floor and the vermilion hanko
/// stamp lands with the time. The only celebration in the app, and the only
/// time shu appears at full strength.
private struct WinOverlay: View {
    let game: ShikakuGame
    let wasRecord: Bool
    let done: () -> Void

    @State private var stamped = false
    @State private var shareImage: Image?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        VStack(spacing: Layout.s4) {
            Spacer()
            stamp
            Text("The room is finished.")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
            Text(TimeFormatting.clock(game.elapsedSeconds))
                .numberFont(34)
                .foregroundStyle(Theme.ink)
            if wasRecord {
                Text("Your best yet on this size.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            // No share sheet on Apple TV.
            #if !os(tvOS)
            if let day = game.dailyDay {
                shareButton(day)
            }
            #endif
            Spacer()
            Button("Done") { done() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, Layout.s6)
                .padding(.bottom, Layout.s6)
        }
        .boardColumn()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.floor.opacity(0.94).ignoresSafeArea())
        .onAppear {
            // Under Reduce Motion the stamp is simply there: no swing, no
            // scale, no fade.
            if reduceMotion { stamped = true } else {
                withAnimation(Motion.winSweep) { stamped = true }
            }
            AccessibilityNotification.Announcement(
                "Solved. The room is finished in \(TimeFormatting.spoken(game.elapsedSeconds))"
                + (wasRecord ? ", your best yet on this size." : ".")).post()
        }
        .accessibilityAddTraits(.isModal)
        // Keyed on the text: the daily is recorded by GameView's own win task,
        // which can land after this appears, and the streak and week seal
        // on the card must be the recorded ones.
        .task(id: game.dailyDay.map(shareText)) {
            guard let day = game.dailyDay else { return }
            let card = DailyShareCard(puzzle: game.puzzle, day: day, seconds: sharedSeconds(day),
                                      streak: sharedStreak(day), weekSealed: weekSealed(day))
            let renderer = ImageRenderer(content: card)
            renderer.scale = 3
            #if os(macOS)
            if let image = renderer.nsImage {
                shareImage = Image(nsImage: image)
            }
            #else
            if let image = renderer.uiImage {
                shareImage = Image(uiImage: image)
            }
            #endif
        }
    }

    /// The streak this solve belongs to, or nil for a missed day of the week
    /// finished late, which records a time but doesn't extend the chain.
    private func sharedStreak(_ day: DayKey) -> Int? {
        progress.daily.lastCompleted == day ? progress.daily.currentStreak : nil
    }

    /// The time on record for the day. A replay of a finished daily keeps
    /// its first time (`recordDailyCompleted` is idempotent), so the card and
    /// the text share that one, not the replay's.
    private func sharedSeconds(_ day: DayKey) -> Int {
        progress.dailyTime(day) ?? game.elapsedSeconds
    }

    private func weekSealed(_ day: DayKey) -> Bool {
        progress.weeklySeals.contains(ProgressStore.weekKey(of: day))
    }

    private func shareText(_ day: DayKey) -> String {
        DailyShareCard.text(day: day, size: game.puzzle.size, seconds: sharedSeconds(day),
                        streak: sharedStreak(day), weekSealed: weekSealed(day))
    }

    #if !os(tvOS)
    @ViewBuilder
    private func shareButton(_ day: DayKey) -> some View {
        let text = shareText(day)
        Group {
            if let shareImage {
                ShareLink(item: shareImage, subject: Text("Just Shikaku daily"), message: Text(text),
                          preview: SharePreview("Just Shikaku daily", image: shareImage)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } else {
                ShareLink(item: text) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel("Share result")
    }
    #endif

    private var stamp: some View {
        Text("済")
            .font(.system(size: 64, weight: .bold))
            .foregroundStyle(Theme.onShu)
            .accessibilityHidden(true)
            .frame(width: 110, height: 110)
            .background(Theme.shu, in: Rectangle())
            .overlay(Rectangle().strokeBorder(.black.opacity(0.3), lineWidth: 1))
            .rotationEffect(.degrees(stamped ? -6 : -20))
            .scaleEffect(stamped ? 1.0 : 1.6)
            .opacity(stamped ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Solved")
    }
}

// MARK: - Formatting

nonisolated enum TimeFormatting {
    /// "3 minutes 12 seconds", for VoiceOver (a clock reads as a ratio).
    static func spoken(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        let minutes = m == 1 ? "1 minute" : "\(m) minutes"
        let secs = s == 1 ? "1 second" : "\(s) seconds"
        return m == 0 ? secs : "\(minutes) \(secs)"
    }

    static func clock(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

}

extension Difficulty {
    var label: String {
        switch self {
        case .gentle: "Gentle"
        case .steady: "Steady"
        case .sharp: "Sharp"
        case .deep: "Deep"
        case .severe: "Severe"
        }
    }
}

extension BoardSize {
    var label: String { "\(rawValue)×\(rawValue)" }
}
