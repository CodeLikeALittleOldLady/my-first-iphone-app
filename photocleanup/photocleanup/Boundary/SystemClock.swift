import Foundation

/// The real clock: the system's date, in the phone's current time zone.
///
/// The calendar is always Gregorian, even if the phone is set to another one,
/// so "today" is the same kind of date the photo queries use.
nonisolated struct SystemClock: AppClock {
    var now: Date { Date() }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        // autoupdatingCurrent follows the phone if the person travels or changes zone.
        calendar.timeZone = TimeZone.autoupdatingCurrent
        return calendar
    }
}
