//
//  HomeView.swift
//  Shikaku
//
//  The start screen: wordmark with the drag-diagonal, the daily, Continue,
//  one way into a new room, and the seal path. A column of real buttons —
//  the previous version led with a large non-interactive board, which looked
//  playable and wasn't; everything here does what it looks like it does.
//

import SwiftUI

struct HomeView: View {
    @Binding var path: [Route]

    @Environment(ProgressStore.self) private var progress
    @Environment(EntitlementStore.self) private var entitlements
    @Environment(PuzzleCache.self) private var cache
    @Environment(MasteryTracker.self) private var mastery

    @State private var size: BoardSize = .five
    @State private var difficulty: Difficulty = .gentle
    @State private var showingNewRoom = false
    /// The seal the player tapped; drives the three-door dialog.
    @State private var sealChoice: Technique?

    var body: some View {
        ZStack {
            Theme.floor.ignoresSafeArea()
            // The board's lattice dots as a whisper on the floor: Home stays
            // in the game's world without pretending to be a board.
            FloorDots()
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.s5) {
                    Wordmark()
                    firstRunCard
                    // The path rides directly under the wordmark: the
                    // curriculum is the pitch, and its progress must be the
                    // first thing that visibly moves.
                    sealPath
                    HintTrendLine(series: progress.hintTrend)
                        .padding(.top, -Layout.s3)
                    warmUp
                        .padding(.top, -Layout.s3)
                    DailyCard(path: $path)
                    WeekView(path: $path)
                        .padding(.top, -Layout.s3)
                    ProofCard(path: $path)
                    climbCard
                    if progress.savedGame != nil {
                        continueCard
                    }
                    playButton
                    #if os(tvOS)
                    tvRows
                    #endif
                }
                .padding(Layout.s5)
                .frame(maxWidth: Layout.column(560))
                .frame(maxWidth: .infinity)
            }
        }
        #if !os(tvOS)
        // A toolbar is a focus trap on a television; there Statistics and
        // Settings are rows at the foot of the column.
        .toolbar { toolbarItems }
        #endif
        .sheet(isPresented: $showingNewRoom) {
            NewRoomSheet(size: $size, difficulty: $difficulty, onStart: start)
        }
        .onAppear(perform: restoreLastPlayed)
    }

    // MARK: - Continue

    private var continueCard: some View {
        Button {
            Haptics.previewTick()
            path.append(.resume)
        } label: {
            CardRow {
                if let saved = progress.savedGame {
                    BoardThumbnail(puzzle: saved.puzzle, board: saved.board)
                        .frame(width: 56, height: 56)
                }
                VStack(alignment: .leading, spacing: Layout.s1) {
                    Text("Continue")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(savedLabel)
                        .numberFont(13)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(Theme.inkSoft)
            }
            .padding(Layout.s4)
            .homeCard()
        }
        .buttonStyle(.tile)
    }

    private var savedLabel: String {
        guard let saved = progress.savedGame else { return "" }
        let size = BoardSize(rawValue: saved.sizeRaw)?.label ?? ""
        let tier = Difficulty(rawValue: saved.difficultyRaw)?.label ?? ""
        return "\(size) · \(tier) · \(TimeFormatting.clock(saved.elapsedSeconds))"
    }

    /// The front door for a brand-new player. The rules entry used to live
    /// on the tappable board; when that board left, so did the only visible
    /// way in. This card shows until the first room is solved or the first
    /// technique is begun, then gets out of the way.
    @ViewBuilder
    private var firstRunCard: some View {
        let untouched = progress.stats.totalSolves == 0
            && Technique.allCases.allSatisfy { mastery.stage(for: $0) == .unseen }
        if untouched {
            Button {
                Haptics.previewTick()
                path.append(.learn)
            } label: {
                CardRow {
                    Text("学")
                        .font(.system(size: Metrics.scaled(20), weight: .bold))
                        .foregroundStyle(Theme.floor)
                        .frame(width: Metrics.scaled(40), height: Metrics.scaled(40))
                        .background(Theme.heri)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Layout.s1) {
                        Text("New here? Start with the rules")
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text("Three moves on a tiny board, then the first technique.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    Image(systemName: "arrow.right")
                        .foregroundStyle(Theme.inkSoft)
                }
                .padding(Layout.s4)
                .homeCard()
            }
            .buttonStyle(.tile)
        }
    }

    /// The Climb's card: one line, the personal best, a way in.
    private var climbCard: some View {
        Button {
            Haptics.previewTick()
            path.append(.climb)
        } label: {
            CardRow {
                Text("段")
                    .font(.system(size: Metrics.scaled(20), weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
                    .frame(width: Metrics.scaled(40), height: Metrics.scaled(40))
                    .background(Theme.frame)
                    .overlay(Rectangle().strokeBorder(Theme.hairline, lineWidth: 1))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Layout.s1) {
                    Text("The Climb")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(progress.climbBest > 0
                         ? "Best: \(progress.climbBest) rooms"
                         : ModeGuide.oneLine(.climb))
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(Theme.inkSoft)
            }
            .padding(Layout.s4)
            .homeCard()
        }
        .buttonStyle(.tile)
    }

    // MARK: - New room

    private var playButton: some View {
        Button("Lay out a room") { showingNewRoom = true }
            .buttonStyle(PrimaryButtonStyle())
    }

    private func start() {
        progress.recordLastPlayed(size: size, difficulty: difficulty)
        path.append(.play(size: size, difficulty: difficulty))
    }

    /// Restores the last choice and warms a puzzle for it, so the common path
    /// — open the app, tap through the sheet — does not meet a loading
    /// screen. Warming is skipped for a size the player cannot open.
    private func restoreLastPlayed() {
        guard let choice = progress.lastPlayed else { return }
        size = choice.size
        difficulty = choice.difficulty
        guard FeatureGate.isBoardSizeAvailable(choice.size, unlocked: entitlements.isUnlocked)
        else { return }
        cache.warm(size: choice.size, tier: choice.difficulty)
    }

    // MARK: - The seal path

    /// The weakest seal, by unaided-per-seen ratio among techniques the
    /// player has met but not learned — the one that would benefit most from
    /// a drill right now. Hidden until at least two techniques are begun,
    /// because "weakest of one" is noise.
    private var weakestSeal: Technique? {
        let candidates = Technique.allCases.filter {
            let stage = mastery.stage(for: $0)
            return stage > .unseen && stage < .learned
        }
        guard candidates.count >= 2 else { return nil }
        return candidates.min { a, b in
            ratio(a) < ratio(b)
        }
    }

    private func ratio(_ technique: Technique) -> Double {
        let record = progress.mastery.perTechnique[technique.rawValue]
        let unaided = Double(record?.unaided ?? 0)
        let seen = Double(record?.seen ?? 0)
        return unaided / (seen + 1)
    }

    @ViewBuilder
    private var warmUp: some View {
        if let technique = weakestSeal {
            HStack(spacing: Layout.s3) {
                Text("Weakest seal: \(TechniqueContent.name(for: technique))")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                Button("Drill it") { path.append(.drill(technique)) }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.heri)
                    .frame(minHeight: Metrics.minTarget)
                    .contentShape(Rectangle())
                    .bareButton()
                Spacer(minLength: 0)
            }
        }
    }

    /// Each seal opens three doors — the lesson, the timed drill, and a
    /// fresh room generated to need that technique. The row is the app's
    /// second game launcher, not a decoration. A gated technique routes to
    /// the Learn menu instead, whose locked rows present the paywall (the
    /// family rule: gates are tappable, never dead).
    private var sealPath: some View {
        TechniquePath(mastery: mastery) { technique in
            if FeatureGate.isLessonAvailable(technique, unlocked: entitlements.isUnlocked) {
                sealChoice = technique
            } else {
                path.append(.learn)
            }
        }
        .confirmationDialog(
            sealChoice.map { TechniqueContent.name(for: $0) } ?? "",
            isPresented: Binding(get: { sealChoice != nil },
                                 set: { if !$0 { sealChoice = nil } }),
            titleVisibility: .visible
        ) {
            if let technique = sealChoice {
                Button("The lesson") { path.append(.lesson(technique)) }
                if mastery.stage(for: technique) > .unseen {
                    Button("A timed drill") { path.append(.drill(technique)) }
                    Button("Spot it, ten times") { path.append(.spotIt(technique)) }
                }
                Button("A room that needs it") {
                    path.append(.techniqueRoom(technique,
                                               seed: UInt64.random(in: .min ... .max)))
                }
            }
        }
    }

    #if os(tvOS)
    private var tvRows: some View {
        HStack(spacing: Layout.s5) {
            Button { path.append(.stats) } label: {
                Label("Statistics", systemImage: "chart.bar")
            }
            Button { path.append(.settings) } label: {
                Label("Settings", systemImage: "gearshape")
            }
        }
        .buttonStyle(SecondaryButtonStyle())
    }
    #endif

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .barTrailing) {
            HStack(spacing: Layout.s2) {
                Button { path.append(.stats) } label: {
                    Image(systemName: "chart.bar")
                        .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
                }
                .accessibilityLabel("Statistics")
                Button { path.append(.settings) } label: {
                    Image(systemName: "gearshape")
                        .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
                }
                .accessibilityLabel("Settings")
            }
            .foregroundStyle(Theme.inkSoft)
        }
    }
}

// MARK: - Shared home vocabulary

extension View {
    /// The home card: a step up from the floor, square, hairline-edged. The
    /// same material logic as the mats and seals — Kakuro-like in
    /// composition, never in corner radius.
    func homeCard() -> some View {
        background(Theme.surface)
            .overlay(Rectangle().strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

/// A small non-interactive render of a board — the Continue card's preview
/// and the daily's done-state. Deliberately chrome-free: lattice and mats
/// only, no clues at this size.
struct BoardThumbnail: View {
    let puzzle: Puzzle
    let board: BoardState

    var body: some View {
        GeometryReader { proxy in
            let geo = BoardGeometry(size: puzzle.size, container: proxy.size)
            ZStack(alignment: .topLeading) {
                ForEach(board.placed, id: \.self) { placed in
                    let f: CGRect = geo.rect(for: placed.rect)
                    Rectangle()
                        .fill(Theme.mat)
                        .overlay(Rectangle().strokeBorder(Theme.heri, lineWidth: 0.5))
                        .frame(width: f.width, height: f.height)
                        .position(x: f.midX, y: f.midY)
                        .padding(0.5)
                }
            }
            .background(Theme.floor)
            .overlay(Rectangle().strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The board's intersection dots, tiled across the floor at low contrast.
private struct FloorDots: View {
    var body: some View {
        Canvas { context, size in
            let pitch: CGFloat = 44
            let r: CGFloat = 1.2
            var y: CGFloat = pitch / 2
            while y < size.height {
                var x: CGFloat = pitch / 2
                while x < size.width {
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                        with: .color(.white.opacity(0.03)))
                    x += pitch
                }
                y += pitch
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The number that proves the app works, on the front page: hints per room,
/// then vs now, with a whisper of a sparkline. Appears only once there are
/// enough solves for the comparison to mean anything — below that it would
/// be noise dressed as insight.
struct HintTrendLine: View {
    let series: [Int]

    var body: some View {
        if series.count >= 4 {
            let half = series.count / 2
            let early = average(series.prefix(half))
            let late = average(series.suffix(series.count - half))
            HStack(spacing: Layout.s3) {
                Text("Hints per room")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                Text("\(formatted(early)) → \(formatted(late))")
                    .numberFont(13)
                    .foregroundStyle(late <= early ? Theme.heri : Theme.inkSoft)
                spark
                Spacer(minLength: 0)
            }
            .accessibilityElement()
            .accessibilityLabel(
                "Hints per room, from \(formatted(early)) \(late < early ? "down" : late > early ? "up" : "steady") to \(formatted(late))")
        }
    }

    /// Tiny bars, floor-material, no chart machinery.
    private var spark: some View {
        let peak = max(series.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(series.suffix(10).enumerated()), id: \.offset) { _, value in
                Rectangle()
                    .fill(Theme.heri.opacity(0.7))
                    .frame(width: 3,
                           height: max(2, 12 * CGFloat(value) / CGFloat(peak)))
            }
        }
        .frame(height: 12, alignment: .bottom)
    }

    private func average(_ slice: some Collection<Int>) -> Double {
        slice.isEmpty ? 0 : Double(slice.reduce(0, +)) / Double(slice.count)
    }

    private func formatted(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
