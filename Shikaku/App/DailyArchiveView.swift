//
//  DailyArchiveView.swift
//  Shikaku
//
//  Every past daily (1.3). Each day's room is deterministic, so a past day
//  is still that day's room, built around its named technique. This week's
//  rooms are free from the week strip and stay free here; older days are
//  part of the unlock. The list itself is visible to everyone, because the
//  times in it are the player's own, and a locked row stays tappable and
//  presents the paywall.
//

import SwiftUI

/// Which past days the archive offers. Apart from the view so the range is
/// tested without a calendar.
nonisolated enum DailyArchive {
    /// The first build with the curriculum daily (1.0, resubmitted
    /// 2026-09-01). Any day can be generated, but a room from before the
    /// daily existed was never anybody's daily.
    static let firstDay = DayKey(year: 2026, month: 9, day: 1)

    /// Newest first, today excluded (Home carries it), at most a year.
    static func days(before today: DayKey, limit: Int = 366) -> [DayKey] {
        var days: [DayKey] = []
        var day = today.adding(days: -1)
        while !(day < firstDay) && days.count < limit {
            days.append(day)
            day = day.adding(days: -1)
        }
        return days
    }

    /// Free: the days of the current week (the week strip's). Older days are
    /// the archive the unlock sells.
    static func isFree(_ day: DayKey, today: DayKey) -> Bool {
        ProgressStore.weekDays(containing: today).contains(day)
    }
}

struct DailyArchiveView: View {
    @Binding var path: [Route]
    @Environment(ProgressStore.self) private var progress
    @Environment(EntitlementStore.self) private var entitlements
    @Environment(PaywallPresenter.self) private var paywall
    @Environment(TodayClock.self) private var clock

    var body: some View {
        let today = clock.today
        let days = DailyArchive.days(before: today)
        List {
            if days.isEmpty {
                Text("The first past daily appears here tomorrow.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            ForEach(days, id: \.self) { day in
                row(day, today: today)
            }
        }
        .navigationTitle("Past dailies")
        .groundListBackground()
        .background(Theme.floor)
    }

    private func isOpen(_ day: DayKey, today: DayKey) -> Bool {
        DailyArchive.isFree(day, today: today)
            || FeatureGate.isDailyArchiveAvailable(unlocked: entitlements.isUnlocked)
    }

    private func row(_ day: DayKey, today: DayKey) -> some View {
        let plan = DailySeed.spec(for: day)
        let time = progress.dailyTime(day)
        let open = isOpen(day, today: today)
        let inProgress = time == nil && progress.dailySnapshot(for: day) != nil
        return Button {
            if open {
                path.append(.daily(day))
            } else {
                paywall.present(.dailyArchive)
            }
        } label: {
            HStack(spacing: Layout.s3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(day.date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.ink)
                    Text("\(TechniqueContent.name(for: plan.technique)) · \(plan.size.label)")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: Layout.s2)
                if let time {
                    Text(TimeFormatting.clock(time))
                        .numberFont(15)
                        .foregroundStyle(Theme.inkSoft)
                } else if inProgress {
                    Text("Begun")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                Image(systemName: open ? "chevron.right" : "lock")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            .frame(minHeight: Metrics.minTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(day, technique: plan.technique, size: plan.size,
                                   time: time, inProgress: inProgress))
        .accessibilityHint(open ? "" : "Part of the full game")
        .accessibilityAddTraits(.isButton)
    }

    private func spoken(_ day: DayKey, technique: Technique, size: BoardSize,
                        time: Int?, inProgress: Bool) -> String {
        let date = day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
        let base = "\(date), \(TechniqueContent.name(for: technique)), \(size.label)"
        if let time { return "\(base), finished in \(TimeFormatting.spoken(time))" }
        return inProgress ? "\(base), begun" : base
    }
}
