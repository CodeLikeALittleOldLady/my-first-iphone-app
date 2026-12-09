import Foundation
import Testing
@testable import photocleanup

/// A clock that stands still at an instant of the test's choosing.
nonisolated struct FixedClock: AppClock {
    let now: Date
    let calendar: Calendar
}

struct MonthDayTests {

    /// A Gregorian calendar set to the named time zone.
    private func gregorian(in zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    /// Every "today" produced by noon on each day of one year, in UTC.
    private func todays(in year: Int) throws -> [MonthDay] {
        let calendar = try gregorian(in: "UTC")
        let start = try #require(calendar.date(from: DateComponents(year: year, month: 1, day: 1, hour: 12)))
        let length = try #require(calendar.range(of: .day, in: .year, for: start)).count
        return try (0..<length).map { offset in
            let noon = try #require(calendar.date(byAdding: .day, value: offset, to: start))
            return FixedClock(now: noon, calendar: calendar).today
        }
    }

    /// 2027 has no February 29 and 2028 has one, so it is "today" zero times and once.
    @Test(arguments: [(2027, 0), (2028, 1)])
    func february29IsTodayOnlyInLeapYears(year: Int, expected: Int) throws {
        let leapDay = MonthDay(month: 2, day: 29)
        #expect(try todays(in: year).filter { $0 == leapDay }.count == expected)
    }

    /// One minute before midnight in New York on 28 February 2028 is already
    /// 29 February in UTC. The same instant is two different "today"s.
    @Test func oneMinuteBeforeMidnightIsTwoDifferentDaysInTwoTimeZones() throws {
        let newYork = try gregorian(in: "America/New_York")
        let utc = try gregorian(in: "UTC")
        let instant = try #require(newYork.date(from: DateComponents(year: 2028, month: 2, day: 28, hour: 23, minute: 59)))

        #expect(FixedClock(now: instant, calendar: newYork).today == MonthDay(month: 2, day: 28))
        #expect(FixedClock(now: instant, calendar: utc).today == MonthDay(month: 2, day: 29))
    }
}
