import Foundation

/// Where the app gets "now" and the calendar to read it with.
///
/// Named AppClock because Swift's standard library already has a `Clock` protocol.
/// Nothing in the app asks the system for the date directly, so a test can hand in
/// any instant and any time zone.
nonisolated protocol AppClock {
    var now: Date { get }
    var calendar: Calendar { get }
}

extension AppClock {
    /// Today as a month and day, in the clock's calendar and time zone.
    ///
    /// The calendar decides which day an instant falls on, so one minute before
    /// midnight can be two different days in two time zones.
    var today: MonthDay {
        MonthDay(
            month: calendar.component(.month, from: now),
            day: calendar.component(.day, from: now)
        )
    }
}
