//
//  SummaryInterval.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

nonisolated
public enum SummaryInterval: String, Codable, CaseIterable, Hashable, Sendable {
    case lastWeek
    case lastMonth
    case lastYear
    case allTime
}

public extension SummaryInterval {
    /// User-facing, localisable name for the interval.
    /// Decoupled from `rawValue`, which is a persistence/intent identifier.
    var displayName: LocalizedStringResource {
        switch self {
        case .lastWeek: "Last week"
        case .lastMonth: "Last month"
        case .lastYear: "Last year"
        case .allTime: "All time"
        }
    }
}

extension SummaryInterval {
    /// Resolves the interval into concrete calendar date ranges, relative to `now`.
    ///
    /// Intervals are the last *complete* calendar unit (e.g. `lastWeek` is the previous
    /// calendar week, honouring the calendar's first weekday), compared against the unit before it.
    /// `allTime` has no bounds and therefore no previous period to compare with.
    func period(relativeTo now: Date = Date(), calendar: Calendar = .current) -> SummaryPeriod {
        guard
            let component = calendarComponent,
            let ongoing = calendar.dateInterval(of: component, for: now),
            let current = Self.unit(component, before: ongoing, calendar: calendar),
            let previous = Self.unit(component, before: current, calendar: calendar)
        else {
            return SummaryPeriod(current: nil, previous: nil)
        }
        return SummaryPeriod(current: current, previous: previous)
    }

    /// The full calendar unit immediately preceding `interval`.
    private static func unit(
        _ component: Calendar.Component,
        before interval: DateInterval,
        calendar: Calendar
    ) -> DateInterval? {
        calendar.date(byAdding: component, value: -1, to: interval.start)
            .flatMap { calendar.dateInterval(of: component, for: $0) }
    }

    /// Calendar unit used to step back one window, or `nil` for unbounded intervals.
    private var calendarComponent: Calendar.Component? {
        switch self {
        case .lastWeek: .weekOfYear
        case .lastMonth: .month
        case .lastYear: .year
        case .allTime: nil
        }
    }
}

/// The date ranges compared by a spending summary.
/// A `nil` range means "unbounded" for `current`, and "no comparison" for `previous`.
nonisolated
struct SummaryPeriod: Hashable, Sendable {
    let current: DateInterval?
    let previous: DateInterval?
}
