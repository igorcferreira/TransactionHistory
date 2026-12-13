//
//  SummaryIntervalTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import Testing
@testable import TransactionHistory

@Suite("SummaryInterval")
struct SummaryIntervalTests {

    /// Gregorian, UTC, weeks starting on Monday — deterministic regardless of the device settings.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    private static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
    }

    private static func interval(_ start: Date, _ end: Date) -> DateInterval {
        DateInterval(start: start, end: end)
    }

    @Test("lastWeek is the previous full calendar week, compared with the week before")
    func lastWeekPeriod() {
        // GIVEN Sunday 13 December 2026, in the week starting Monday 7 December
        let now = Self.date(2026, 12, 13, hour: 18)

        // WHEN resolving the last week period
        let period = SummaryInterval.lastWeek.period(relativeTo: now, calendar: Self.calendar)

        // THEN the current and previous periods are complete Monday-to-Monday weeks
        #expect(period.current == Self.interval(Self.date(2026, 11, 30), Self.date(2026, 12, 7)))
        #expect(period.previous == Self.interval(Self.date(2026, 11, 23), Self.date(2026, 11, 30)))
    }

    @Test("lastWeek on the first instant of a week is the week that just ended")
    func lastWeekOnBoundary() {
        // GIVEN exactly Monday 7 December 2026, 00:00
        let now = Self.date(2026, 12, 7)

        // WHEN resolving the last week period
        let period = SummaryInterval.lastWeek.period(relativeTo: now, calendar: Self.calendar)

        // THEN the week that just finished is used
        #expect(period.current == Self.interval(Self.date(2026, 11, 30), Self.date(2026, 12, 7)))
    }

    @Test("lastMonth is the previous calendar month, compared with the month before")
    func lastMonthPeriod() {
        // GIVEN a date in mid December
        let now = Self.date(2026, 12, 13)

        // WHEN resolving the last month period
        let period = SummaryInterval.lastMonth.period(relativeTo: now, calendar: Self.calendar)

        // THEN November is compared with October
        #expect(period.current == Self.interval(Self.date(2026, 11, 1), Self.date(2026, 12, 1)))
        #expect(period.previous == Self.interval(Self.date(2026, 10, 1), Self.date(2026, 11, 1)))
    }

    @Test("lastMonth handles the turn of the year and short months")
    func lastMonthAcrossYears() {
        // GIVEN a date in early March 2027
        let now = Self.date(2027, 3, 2)

        // WHEN resolving the last month period
        let period = SummaryInterval.lastMonth.period(relativeTo: now, calendar: Self.calendar)

        // THEN February (28 days) is compared with January
        #expect(period.current == Self.interval(Self.date(2027, 2, 1), Self.date(2027, 3, 1)))
        #expect(period.previous == Self.interval(Self.date(2027, 1, 1), Self.date(2027, 2, 1)))
    }

    @Test("lastYear is the previous calendar year, compared with the year before")
    func lastYearPeriod() {
        // GIVEN a date in 2026
        let now = Self.date(2026, 12, 13)

        // WHEN resolving the last year period
        let period = SummaryInterval.lastYear.period(relativeTo: now, calendar: Self.calendar)

        // THEN 2025 is compared with 2024
        #expect(period.current == Self.interval(Self.date(2025, 1, 1), Self.date(2026, 1, 1)))
        #expect(period.previous == Self.interval(Self.date(2024, 1, 1), Self.date(2025, 1, 1)))
    }

    @Test("allTime is unbounded and has no previous period")
    func allTimePeriod() {
        // GIVEN / WHEN resolving the all time period
        let period = SummaryInterval.allTime.period(relativeTo: Date(), calendar: Self.calendar)

        // THEN there are no bounds to filter or compare with
        #expect(period.current == nil)
        #expect(period.previous == nil)
    }
}
