//
//  StatsView.swift
//  Shikaku
//
//  Best times are free; solve counts, the hints-taken trend, and the mastery
//  path come with the full game. The locked section stays tappable and
//  presents the paywall — never .disabled.
//

import SwiftUI

struct StatsView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ProgressStore.self) private var progress
    @Environment(TodayClock.self) private var clock
    @Environment(EntitlementStore.self) private var entitlements
    @Environment(PaywallPresenter.self) private var paywall
    @Environment(MasteryTracker.self) private var mastery

    var body: some View {
        List {
            dailySection
            bestTimesSection
            if FeatureGate.isFullStatsAvailable(unlocked: entitlements.isUnlocked) {
                solvesSection
                hintTrendSection
                masterySection
            } else {
                lockedSection
            }
        }
        .navigationTitle("Statistics")
        .groundListBackground()
        .background(Theme.floor)
    }

    /// The streak belongs to the free daily and stays visible regardless of
    /// the unlock — per-panel gating, never a locked whole screen.
    private var dailySection: some View {
        Section("Today's room") {
            Group {
                LabeledContent("Streak",
                               value: "\(progress.displayStreak(today: clock.today))")
                LabeledContent("Best streak", value: "\(progress.daily.bestStreak)")
                LabeledContent("Rooms finished", value: "\(progress.daily.completedTimes.count)")
            }
            .readableRow()
        }
    }

    private var bestTimesSection: some View {
        Section("Best times") {
            ForEach(BoardSize.offeredOnThisDevice) { size in
                bestTimesRow(size: size).readableRow()
            }
        }
    }

    @ViewBuilder
    private func bestTimesRow(size: BoardSize) -> some View {
        if typeSize.isAccessibilitySize {
            // Five columns of times can't fit at accessibility sizes: one
            // line per difficulty instead.
            VStack(alignment: .leading, spacing: Layout.s1) {
                Text(size.label)
                    .numberFont(15)
                    .foregroundStyle(Theme.ink)
                ForEach(Difficulty.allCases) { tier in
                    LabeledContent(tier.label, value: bestLabel(size: size, tier: tier))
                }
            }
        } else {
            compactBestTimesRow(size: size)
        }
    }

    private func compactBestTimesRow(size: BoardSize) -> some View {
        HStack {
            Text(size.label)
                .numberFont(15)
                .foregroundStyle(Theme.ink)
                .frame(width: Metrics.scaled(64), alignment: .leading)
            Spacer()
            ForEach(Difficulty.allCases) { tier in
                VStack(spacing: 2) {
                    Text(tier.label.prefix(1))
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                    Text(bestLabel(size: size, tier: tier))
                        .numberFont(12)
                        .foregroundStyle(Theme.ink)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func bestLabel(size: BoardSize, tier: Difficulty) -> String {
        guard let best = progress.bestTime(size: size, difficulty: tier) else { return "–" }
        return TimeFormatting.clock(best)
    }

    private var solvesSection: some View {
        Section("Solved rooms") {
            LabeledContent("Total", value: "\(progress.stats.totalSolves)").readableRow()
            ForEach(BoardSize.offeredOnThisDevice) { size in
                let count = Difficulty.allCases.reduce(0) {
                    $0 + (progress.stats.solvesBySizeAndDifficulty[
                        ProgressStore.SolveKey(size: size, difficulty: $1)] ?? 0)
                }
                if count > 0 {
                    LabeledContent(size.label, value: "\(count)").readableRow()
                }
            }
        }
    }

    /// The hints-taken trend — the number that proves the app works: as the
    /// techniques land, harder tiers should need fewer hints, not more.
    private var hintTrendSection: some View {
        Section("Hints taken, by difficulty") {
            ForEach(Difficulty.allCases) { tier in
                LabeledContent(tier.label,
                               value: "\(progress.stats.hintsByDifficulty[tier.rawValue] ?? 0)")
                    .readableRow()
            }
        }
    }

    /// The seal path in detail: the same stones as Home, with each stage
    /// named and a finish line ("3 of 5 unaided") instead of a bare count.
    private var masterySection: some View {
        Section {
            TechniquePath(mastery: mastery)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .padding(.vertical, Layout.s2)
            ForEach(Technique.allCases) { technique in
                masteryRow(technique).readableRow()
            }
        } header: {
            Text("Techniques")
        }
    }

    private func masteryRow(_ technique: Technique) -> some View {
        let record = progress.mastery.perTechnique[technique.rawValue]
        let stage = mastery.stage(for: technique)
        return LabeledContent {
            Text(stageLabel(stage, unaided: record?.unaided ?? 0))
                .numberFont(13)
        } label: {
            Text(TechniqueContent.name(for: technique))
                .foregroundStyle(stage == .unseen ? Theme.inkSoft : Theme.ink)
        }
    }

    private func stageLabel(_ stage: MasteryTracker.Stage, unaided: Int) -> String {
        switch stage {
        case .unseen: "not yet met"
        case .seen: "introduced"
        case .practicing: "\(min(unaided, MasteryTracker.learnedThreshold)) of \(MasteryTracker.learnedThreshold) unaided"
        case .learned: "learned"
        }
    }

    private var lockedSection: some View {
        Section {
            Button {
                paywall.present(.fullStats)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Solve counts, hint trend, mastery path")
                            .foregroundStyle(Theme.ink)
                        Text("Comes with the full game. The app is tracking your progress either way, so nothing is lost.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Image(systemName: "lock")
                        .foregroundStyle(Theme.inkSoft)
                }
            }
        }
    }
}
