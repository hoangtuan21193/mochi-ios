import Foundation
import Testing
@testable import Mochi

/// Cover is counted in whole days of the book's calendar, so a warranty that
/// ended yesterday evening reads as ended this morning, not as "0 days".
struct WarrantyDaysTests {
    static func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        Calendar.book.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    @Test func coverThatEndedLastNightHasEnded() {
        // Ended 19 hours before "now": the clock difference rounds to 0.
        #expect(Finance.warrantyDaysLeft(until: Self.at(2026, 3, 9, 20), today: Self.at(2026, 3, 10, 15)) == -1)
    }

    @Test func theLastCoveredDayIsZero() {
        #expect(Finance.warrantyDaysLeft(until: Self.at(2026, 3, 10, 0), today: Self.at(2026, 3, 10, 23)) == 0)
    }

    @Test func daysAheadCountCalendarDays() {
        // Tomorrow morning is one day away even when it is less than 24 hours off.
        #expect(Finance.warrantyDaysLeft(until: Self.at(2026, 3, 11, 1), today: Self.at(2026, 3, 10, 23)) == 1)
        #expect(Finance.warrantyDaysLeft(until: Self.at(2026, 5, 9), today: Self.at(2026, 3, 10, 12)) == 60)
    }

    /// 548 days is a year and a half, not "1 year".
    @Test func aLongCoverKeepsTheMonthsOverItsYears() {
        let left = Finance.warrantyLeft(until: Self.at(2027, 9, 10), today: Self.at(2026, 3, 10, 23))
        #expect(left.years == 1 && left.months == 6)
        let whole = Finance.warrantyLeft(until: Self.at(2028, 3, 10), today: Self.at(2026, 3, 10))
        #expect(whole.years == 2 && whole.months == 0)
        // A day short of the year stays in days.
        #expect(Finance.warrantyLeft(until: Self.at(2027, 3, 9), today: Self.at(2026, 3, 10)).years == 0)
    }
}
