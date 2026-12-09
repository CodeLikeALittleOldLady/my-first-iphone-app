import Foundation
import Testing
@testable import photocleanup

/// SystemClock reads the real clock, so these tests check what it is allowed to
/// promise and not a fixed answer. They cannot change the phone's time zone or
/// calendar setting. What they can show is that the clock is wired to the
/// system and that it keeps its two promises: Gregorian, and the current zone.
struct SystemClockTests {

    @Test func nowIsTheCurrentInstant() {
        #expect(abs(SystemClock().now.timeIntervalSinceNow) < 60)
    }

    @Test func calendarIsGregorian() {
        #expect(SystemClock().calendar.identifier == .gregorian)
    }

    @Test func calendarUsesThePhonesCurrentTimeZone() {
        #expect(SystemClock().calendar.timeZone == TimeZone.autoupdatingCurrent)
    }

    /// Today agrees with an independent reading of the system date. The date is
    /// read before and after, so the test does not fail if midnight passes in between.
    /// It catches a wrong zone only when the local date and the UTC date differ, so
    /// the time zone test above is the dependable guard for that.
    @Test func todayMatchesTheSystemDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.autoupdatingCurrent
        func monthDay(of date: Date) -> MonthDay {
            MonthDay(month: calendar.component(.month, from: date), day: calendar.component(.day, from: date))
        }

        let before = monthDay(of: Date())
        let today = SystemClock().today
        let after = monthDay(of: Date())

        #expect(today == before || today == after)
    }
}
