import Foundation
import Testing
@testable import Shikaku

/// 1.3: every past daily, this week free, older days in the unlock.
@Suite struct DailyArchiveTests {
    @Test func listsPastDaysNewestFirstFromTheFirstDaily() {
        let today = DayKey(year: 2026, month: 9, day: 4)
        let days = DailyArchive.days(before: today)
        #expect(days == [DayKey(year: 2026, month: 9, day: 3),
                         DayKey(year: 2026, month: 9, day: 2),
                         DayKey(year: 2026, month: 9, day: 1)])
        #expect(DailyArchive.days(before: DailyArchive.firstDay).isEmpty)
    }

    @Test func holdsAtMostAYear() {
        let today = DayKey(year: 2028, month: 6, day: 1)
        #expect(DailyArchive.days(before: today).count == 366)
    }

    @Test func thisWeekIsFreeAndLastWeekIsNot() {
        let wednesday = DayKey(year: 2026, month: 12, day: 2)
        let monday = DayKey(year: 2026, month: 11, day: 30)
        let sunday = DayKey(year: 2026, month: 11, day: 29)
        #expect(DailyArchive.isFree(monday, today: wednesday))
        #expect(!DailyArchive.isFree(sunday, today: wednesday))
    }
}
