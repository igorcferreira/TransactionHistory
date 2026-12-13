//
//  SummaryInterval+AppIntent.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import AppIntents

extension SummaryInterval: AppEnum {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Transaction summary interval"

    // Must be a dictionary literal: App Intents extracts it at build time.
    // Keep the titles in sync with `SummaryInterval.displayName`.
    public static var caseDisplayRepresentations: [SummaryInterval: DisplayRepresentation] {
        [
            // Intervals are the previous complete calendar unit, so "this week/month/year" is not a synonym.
            .lastWeek: DisplayRepresentation(title: "Last week", synonyms: ["Previous week"]),
            .lastMonth: DisplayRepresentation(title: "Last month", synonyms: ["Previous month"]),
            .lastYear: DisplayRepresentation(title: "Last year", synonyms: ["Previous year"]),
            .allTime: DisplayRepresentation(title: "All time", synonyms: ["Everything"])
        ]
    }
}
