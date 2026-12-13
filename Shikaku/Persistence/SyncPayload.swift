//
//  SyncPayload.swift
//  Shikaku
//
//  What iCloud sync carries (1.4, opt-in): progress a player earns, never
//  settings or a game in progress. Merging is per field and order-free, so
//  two devices that both played offline end up with everything:
//  daily times united (the faster time wins), the later streak, the best of
//  every best time, the most of every mastery count, every seal.
//

import Foundation
#if canImport(PuzzleKit)
import PuzzleKit
#endif

nonisolated struct SyncPayload: Codable, Equatable, Sendable {
    var daily: DailyRecord
    /// Seconds by "size-difficulty" (raw values), e.g. "7-2".
    var bestTimes: [String: Int]
    var mastery: MasteryState
    var weeklySeals: [String]
    var climbBest: Int
    var strategyDone: [Int]

    static func merged(_ a: SyncPayload, _ b: SyncPayload) -> SyncPayload {
        var best = a.bestTimes
        for (key, time) in b.bestTimes { best[key] = min(best[key] ?? time, time) }

        var mastery = a.mastery
        for (technique, theirs) in b.mastery.perTechnique {
            let ours = mastery.perTechnique[technique] ?? TechniqueMastery()
            mastery.perTechnique[technique] = TechniqueMastery(
                seen: max(ours.seen, theirs.seen),
                drilled: max(ours.drilled, theirs.drilled),
                unaided: max(ours.unaided, theirs.unaided))
        }

        return SyncPayload(
            daily: mergedDaily(a.daily, b.daily),
            bestTimes: best,
            mastery: mastery,
            weeklySeals: Array(Set(a.weeklySeals).union(b.weeklySeals)).sorted(),
            climbBest: max(a.climbBest, b.climbBest),
            strategyDone: Array(Set(a.strategyDone).union(b.strategyDone)).sorted())
    }

    /// Times: every day either device finished, the faster time. The streak
    /// comes from the record that finished the later day (on a tie, the
    /// longer run); the best streak is the larger. PuzzleKit's own rules
    /// (archive days never move the streak) were applied on each device.
    static func mergedDaily(_ a: DailyRecord, _ b: DailyRecord) -> DailyRecord {
        var times = a.completedTimes
        for (day, time) in b.completedTimes { times[day] = min(times[day] ?? time, time) }
        let lead: DailyRecord
        switch (a.lastCompleted, b.lastCompleted) {
        case (nil, _): lead = b
        case (_, nil): lead = a
        case let (x?, y?): lead = x == y ? (a.currentStreak >= b.currentStreak ? a : b) : (x > y ? a : b)
        }
        var merged = lead
        merged.completedTimes = times
        merged.bestStreak = max(a.bestStreak, b.bestStreak, lead.currentStreak)
        return merged
    }
}
