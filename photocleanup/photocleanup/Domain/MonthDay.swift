import Foundation

/// A month and a day with no year: the thing the app lets you browse.
///
/// Because there is no year, February 29 exists in every year. Whether a
/// given year has a February 29 is a question for the calendar, not for this type.
nonisolated struct MonthDay: Equatable, Hashable, Sendable {
    let month: Int
    let day: Int
}
