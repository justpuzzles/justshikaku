//
//  CloudSyncTests.swift
//  ShikakuTests
//
//  iCloud sync (1.4): the merge is per field, order-free, and never loses
//  what either device earned.
//

import Foundation
import Testing
@testable import Shikaku

@Suite @MainActor struct CloudSyncTests {

    private func store() -> ProgressStore {
        ProgressStore(userDefaults: UserDefaults(suiteName: "sync-\(UUID().uuidString)")!)
    }

    private func record(last: DayKey?, streak: Int, best: Int, times: [String: TimeInterval]) -> DailyRecord {
        var r = DailyRecord()
        r.lastCompleted = last
        r.currentStreak = streak
        r.bestStreak = best
        r.completedTimes = times
        return r
    }

    @Test func dailyTimesUniteAndTheLaterStreakWins() {
        let mon = DayKey(year: 2026, month: 12, day: 7), tue = mon.next()
        let phone = record(last: tue, streak: 2, best: 2, times: [mon.isoString: 90, tue.isoString: 80])
        let ipad = record(last: mon, streak: 5, best: 9, times: [mon.isoString: 70])
        let merged = SyncPayload.mergedDaily(phone, ipad)
        #expect(merged.completedTimes == [mon.isoString: 70, tue.isoString: 80])
        #expect(merged.lastCompleted == tue)
        #expect(merged.currentStreak == 2)
        #expect(merged.bestStreak == 9)
        #expect(SyncPayload.mergedDaily(ipad, phone) == merged, "order does not matter")
    }

    @Test func bestTimesMasteryAndSealsKeepTheBestOfBoth() {
        var a = SyncPayload(daily: DailyRecord(), bestTimes: ["7-2": 120, "5-0": 30],
                            mastery: MasteryState(perTechnique: [1: TechniqueMastery(seen: 1, drilled: 3, unaided: 0)]),
                            weeklySeals: ["2026-W48"], climbBest: 4, strategyDone: [0])
        var b = a
        b.bestTimes = ["7-2": 100, "10-3": 400]
        b.mastery = MasteryState(perTechnique: [1: TechniqueMastery(seen: 2, drilled: 1, unaided: 5),
                                                2: TechniqueMastery(seen: 1, drilled: 0, unaided: 0)])
        b.weeklySeals = ["2026-W49"]
        b.climbBest = 2
        b.strategyDone = [3]
        let m = SyncPayload.merged(a, b)
        #expect(m.bestTimes == ["7-2": 100, "5-0": 30, "10-3": 400])
        #expect(m.mastery.perTechnique[1] == TechniqueMastery(seen: 2, drilled: 3, unaided: 5))
        #expect(m.mastery.perTechnique[2] != nil)
        #expect(m.weeklySeals == ["2026-W48", "2026-W49"])
        #expect(m.climbBest == 4)
        #expect(m.strategyDone == [0, 3])
        a = m
        #expect(SyncPayload.merged(a, b) == m, "merging again changes nothing")
    }

    @Test func absorbSavesWhatArrivedAndReportsNothingNewTheSecondTime() {
        let phone = store(), ipad = store()
        ipad.recordStrategyLesson(.corners)
        ipad.recordClimb(rooms: 6)
        #expect(phone.absorb(ipad.syncPayload))
        #expect(phone.strategyLessonsDone == [StrategyLesson.corners.rawValue])
        #expect(phone.climbBest == 6)
        #expect(!phone.absorb(ipad.syncPayload))
    }

    @Test func syncIsOffUntilTurnedOnAndOldSettingsStillDecode() throws {
        let defaults = UserDefaults(suiteName: "sync-\(UUID().uuidString)")!
        defaults.set(Data(#"{"hapticsEnabled":false,"errorFeedback":true}"#.utf8), forKey: "shikaku.settings.v1")
        let s = ProgressStore(userDefaults: defaults)
        #expect(s.settings.hapticsEnabled == false, "1.3 settings decode")
        #expect(s.settings.iCloudSync == nil)
    }
}
