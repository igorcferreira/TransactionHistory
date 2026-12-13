//
//  SpendingChartViewModel.swift
//  TransactionHistory
//

import Foundation
import SwiftData
import SwiftUI

// A year+month pair used to scope the chart to a single calendar month.
struct YearMonth: Hashable, Comparable {
    let year: Int
    let month: Int

    static var current: YearMonth {
        let components = Calendar.current.dateComponents([.year, .month], from: Date())
        return YearMonth(year: components.year ?? 0, month: components.month ?? 1)
    }

    func previous() -> YearMonth {
        month == 1 ? YearMonth(year: year - 1, month: 12) : YearMonth(year: year, month: month - 1)
    }

    func next() -> YearMonth {
        month == 12 ? YearMonth(year: year + 1, month: 1) : YearMonth(year: year, month: month + 1)
    }

    /// Locale-formatted string, e.g. "April 2026".
    var displayTitle: String {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        guard let date = Calendar.current.date(from: components) else { return "" }
        return date.formatted(.dateTime.month(.wide).year())
    }

    /// The full calendar month as a half-open interval [start, start+1 month).
    var dateInterval: DateInterval {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        let calendar = Calendar.current
        let start = calendar.date(from: components) ?? Date()
        let end = calendar.date(byAdding: .month, value: 1, to: start) ?? Date()
        return DateInterval(start: start, end: end)
    }

    static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        lhs.year != rhs.year ? lhs.year < rhs.year : lhs.month < rhs.month
    }
}

/// Everything the spending chart and its summary depend on. Any difference means they must refresh.
struct SpendingChartSignature: Hashable {
    struct Row: Hashable {
        let id: PersistentIdentifier
        let snapshot: TransactionSnapshot
    }

    let month: YearMonth
    let rows: [Row]
}

/// Aggregates transaction data by category for chart display.
@Observable
@MainActor
final class SpendingChartViewModel {

    /// A single category's share of spending in a given currency.
    struct CategoryTotal: Identifiable {
        let id: UUID = UUID()
        let category: EntryCategory
        let currency: String
        let total: Double
        let percentage: Double

        /// User-facing category name, matching the labels used on the
        /// category picker and transaction detail screens.
        var displayName: String {
            String(localized: category.displayName)
        }

        /// Locale-formatted currency string (e.g. "€42.50").
        var formattedTotal: String {
            total.formatted(.currency(code: currency))
        }

        /// Percentage string (e.g. "35%").
        var formattedPercentage: String {
            percentage.formatted(.percent.precision(.fractionLength(0)))
        }
    }

    /// All distinct currencies found in the current transactions.
    private(set) var availableCurrencies: [String] = []

    /// The currency currently displayed in the chart.
    var selectedCurrency: String = ""

    /// Lifecycle of the AI-generated summary card.
    enum SummaryState: Equatable {
        /// Nothing to show: unavailable device, no data, or generation failed.
        case hidden
        /// The on-device model is generating the summary.
        case loading
        case loaded(TransactionSummary)
    }

    /// Aggregated totals per category, sorted descending by amount.
    private(set) var categoryTotals: [CategoryTotal] = []

    /// State of the AI-generated summary for the selected month.
    private(set) var summaryState: SummaryState = .hidden

    /// The calendar month currently shown in the chart.
    var selectedYearMonth: YearMonth = .current

    /// Whether there are multiple currencies to choose from.
    var hasMultipleCurrencies: Bool {
        availableCurrencies.count > 1
    }

    /// Whether there is no spending data to display.
    var isEmpty: Bool {
        categoryTotals.isEmpty
    }

    /// Whether the user can navigate forward to a later month.
    var canGoToNextMonth: Bool {
        selectedYearMonth < .current
    }

    private let summaryService: SummaryService

    init(summaryService: SummaryService = SummaryService()) {
        self.summaryService = summaryService
    }

    /// Builds the signature of the displayed data: identity plus every field used by
    /// the chart or the summary (amount, currency, category, merchant, date).
    static func signature(month: YearMonth, transactions: [CardTransaction]) -> SpendingChartSignature {
        SpendingChartSignature(
            month: month,
            rows: transactions.map { .init(id: $0.persistentModelID, snapshot: TransactionSnapshot($0)) }
        )
    }

    /// Moves back one calendar month.
    func goToPreviousMonth() {
        selectedYearMonth = selectedYearMonth.previous()
    }

    /// Moves forward one calendar month (capped at current month).
    func goToNextMonth() {
        selectedYearMonth = selectedYearMonth.next()
    }

    /// Returns a SwiftData query that fetches only transactions in the given month,
    /// letting the database engine apply the date filter rather than loading all rows.
    func createQuery(for month: YearMonth) -> Query<CardTransaction, [CardTransaction]> {
        let start = month.dateInterval.start
        let end = month.dateInterval.end
        return Query(
            filter: #Predicate<CardTransaction> { $0.createdAt >= start && $0.createdAt < end },
            sort: [SortDescriptor(\.createdAt, order: .reverse)]
        )
    }

    /// Groups and aggregates the provided transactions by category.
    /// The caller is responsible for supplying only the relevant transactions
    /// (date filtering is handled by the SwiftData query, not here).
    func aggregate(transactions: [CardTransaction]) {
        // Exclude NaN, infinite, and non-positive amounts (e.g. refunds).
        let valid = transactions.filter { $0.amount.isFinite && $0.amount > 0 }

        let byCurrency = Dictionary(grouping: valid) { $0.currency }
        availableCurrencies = byCurrency.keys.sorted()

        // Auto-select the currency with the most transactions if none is selected.
        if selectedCurrency.isEmpty || !byCurrency.keys.contains(selectedCurrency) {
            selectedCurrency = byCurrency
                .max { $0.value.count < $1.value.count }?.key ?? ""
        }

        buildTotals(from: byCurrency)
    }

    /// Re-aggregates for the currently selected currency without recomputing currency
    /// lists or auto-selecting. Call this when only `selectedCurrency` changes.
    func rebuildForSelectedCurrency(transactions: [CardTransaction]) {
        let valid = transactions.filter { $0.amount.isFinite && $0.amount > 0 }
        let byCurrency = Dictionary(grouping: valid) { $0.currency }
        buildTotals(from: byCurrency)
    }

    /// Generates a summary of `month` in the selected currency, compared with the month before it.
    ///
    /// Cached summaries are shown immediately; otherwise a loading state is shown while generating.
    /// Failures hide the summary card instead of showing an error: the summary is
    /// a complement to the chart, which remains fully usable without it.
    func summarise(month: YearMonth, container: ModelContainer) async {
        guard summaryService.isAvailable else {
            summaryState = .hidden
            return
        }
        let period = SummaryPeriod(current: month.dateInterval, previous: month.previous().dateInterval)
        let periodName = month.displayTitle
        // Summarise only the currency shown in the chart (the most used one before aggregation).
        let currency = selectedCurrency.isEmpty ? nil : selectedCurrency
        guard
            let statistics = try? await summaryService.statistics(
                for: period,
                container: container,
                currency: currency
            ),
            !statistics.isEmpty
        else {
            updateSummaryState(.hidden)
            return
        }

        // Cache hit: skip the loading state, so revisiting a month does not flicker.
        if let cached = await summaryService.cachedSummary(statistics: statistics, periodName: periodName) {
            updateSummaryState(.loaded(cached))
            return
        }

        summaryState = .loading
        let summary = try? await summaryService.createSummary(statistics: statistics, periodName: periodName)
        updateSummaryState(summary.map(SummaryState.loaded) ?? .hidden)
    }

    // MARK: - Private

    private func updateSummaryState(_ state: SummaryState) {
        // A newer request (e.g. the month changed) replaced this one; let it own the state.
        guard !Task.isCancelled else { return }
        withAnimation {
            summaryState = state
        }
    }

    private func buildTotals(from byCurrency: [String: [CardTransaction]]) {
        guard let currencyTransactions = byCurrency[selectedCurrency] else {
            categoryTotals = []
            return
        }

        let byCategory = Dictionary(grouping: currencyTransactions) { $0.category }
        let grandTotal = currencyTransactions.reduce(0.0) { $0 + $1.amount }

        categoryTotals = byCategory.map { category, transactions in
            let sum = transactions.reduce(0.0) { $0 + $1.amount }
            let pct = grandTotal > 0 ? sum / grandTotal : 0
            return CategoryTotal(
                category: category,
                currency: selectedCurrency,
                total: sum,
                percentage: pct
            )
        }
        .sorted { $0.total > $1.total }
    }
}
