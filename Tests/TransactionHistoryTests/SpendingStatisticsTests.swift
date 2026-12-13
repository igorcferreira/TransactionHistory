//
//  SpendingStatisticsTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import Testing
@testable import TransactionHistory

@Suite("SpendingStatistics")
struct SpendingStatisticsTests {

    private static let locale = Locale(identifier: "en_GB")

    private static func entry(
        _ amount: Double,
        currency: String = "EUR",
        merchant: String = "Cafe",
        category: EntryCategory = .coffee
    ) -> TransactionSnapshot {
        TransactionSnapshot(currency: currency, amount: amount, merchant: merchant, category: category)
    }

    // MARK: - Aggregation

    @Test("empty input produces empty statistics")
    func emptyInput() {
        // GIVEN no transactions
        // WHEN building statistics
        let statistics = SpendingStatistics(current: [], previous: nil)

        // THEN there is nothing to summarise
        #expect(statistics.isEmpty)
        #expect(!statistics.hasPreviousPeriod)
    }

    @Test("invalid amounts are ignored")
    func ignoresInvalidAmounts() {
        // GIVEN a mix of valid, refund, NaN and infinite amounts
        let current = [Self.entry(10), Self.entry(-5), Self.entry(.nan), Self.entry(.infinity)]

        // WHEN building statistics
        let statistics = SpendingStatistics(current: current, previous: nil)

        // THEN only the valid amount is counted
        #expect(statistics.currencies.first?.total == 10)
        #expect(statistics.currencies.first?.count == 1)
    }

    @Test("currencies are kept separate and sorted by usage")
    func separatesCurrencies() {
        // GIVEN transactions in two currencies, GBP used more often
        let current = [
            Self.entry(100, currency: "EUR"),
            Self.entry(5, currency: "GBP"),
            Self.entry(6, currency: "GBP")
        ]

        // WHEN building statistics
        let statistics = SpendingStatistics(current: current, previous: nil)

        // THEN totals are not mixed and GBP comes first
        #expect(statistics.currencies.map(\.currency) == ["GBP", "EUR"])
        #expect(statistics.currencies.map(\.total) == [11, 100])
    }

    @Test("categories hold totals, shares and previous totals")
    func categoryShares() throws {
        // GIVEN current spending on coffee and groceries, and previous coffee spending
        let current = [Self.entry(30, category: .food), Self.entry(10, category: .coffee)]
        let previous = [Self.entry(20, category: .coffee)]

        // WHEN building statistics
        let statistics = SpendingStatistics(current: current, previous: previous)
        let categories = try #require(statistics.currencies.first?.categories)

        // THEN categories are sorted by total with correct shares and comparisons
        #expect(categories.map(\.category) == [.food, .coffee])
        #expect(categories.map(\.share) == [0.75, 0.25])
        #expect(categories.map(\.previousTotal) == [0, 20])
    }

    @Test("change is relative to the previous period total")
    func changeAgainstPrevious() throws {
        // GIVEN 30 spent now against 20 before
        let statistics = SpendingStatistics(current: [Self.entry(30)], previous: [Self.entry(20)])

        // WHEN reading the breakdown
        let breakdown = try #require(statistics.currencies.first)

        // THEN spending rose by 50%
        #expect(statistics.hasPreviousPeriod)
        #expect(breakdown.previousTotal == 20)
        #expect(breakdown.change == 0.5)
        #expect(breakdown.average == 30)
    }

    @Test("change is nil when the previous period had no spending")
    func changeWithoutBaseline() {
        // GIVEN an empty previous period
        let statistics = SpendingStatistics(current: [Self.entry(30)], previous: [])

        // WHEN / THEN there is no meaningful percentage change
        #expect(statistics.currencies.first?.previousTotal == 0)
        #expect(statistics.currencies.first?.change == nil)
    }

    @Test("top merchants are limited, sorted, and skip blank names")
    func topMerchants() throws {
        // GIVEN spending at several merchants, including a blank one
        let current = [
            Self.entry(5, merchant: "A"),
            Self.entry(5, merchant: "A"),
            Self.entry(20, merchant: "B"),
            Self.entry(1, merchant: "C"),
            Self.entry(50, merchant: "  ")
        ]

        // WHEN building statistics with a limit of 2 merchants
        let statistics = SpendingStatistics(current: current, previous: nil, merchantLimit: 2)
        let merchants = try #require(statistics.currencies.first?.topMerchants)

        // THEN the two biggest named merchants are listed
        #expect(merchants.map(\.merchant) == ["B", "A"])
        #expect(merchants.map(\.count) == [1, 2])
    }

    // MARK: - Prompt

    @Test("prompt contains pre-formatted figures and comparison")
    func promptWithComparison() {
        // GIVEN statistics with a previous period
        let statistics = SpendingStatistics(
            current: [Self.entry(30, merchant: "Cafe")],
            previous: [Self.entry(20)]
        )

        // WHEN rendering the prompt
        let prompt = statistics.promptDescription(periodName: "March 2026", locale: Self.locale)

        // THEN the facts are present and quotable
        #expect(prompt.contains("Period: March 2026"))
        #expect(prompt.contains("Currency EUR: spent €30.00 across 1 transactions"))
        #expect(prompt.contains("Previous period: €20.00, up 50%."))
        #expect(prompt.contains("- Coffee: €30.00 (100% of spending), previously €20.00 (up 50%)"))
        #expect(prompt.contains("- Cafe: €30.00 over 1 transactions"))
        #expect(!prompt.contains("no previous period"))
    }

    @Test("prompt states when there is no previous period")
    func promptWithoutComparison() {
        // GIVEN statistics without a previous period
        let statistics = SpendingStatistics(current: [Self.entry(30)], previous: nil)

        // WHEN rendering the prompt
        let prompt = statistics.promptDescription(periodName: "All time", locale: Self.locale)

        // THEN the model is told there is nothing to compare with
        #expect(prompt.contains("There is no previous period to compare with."))
        #expect(!prompt.contains("Previous period:"))
    }

    @Test("prompt describes decreases and stable spending")
    func promptDescribesTrends() {
        // GIVEN coffee spending went down and groceries stayed the same
        let statistics = SpendingStatistics(
            current: [Self.entry(15, category: .coffee), Self.entry(40, category: .food)],
            previous: [Self.entry(20, category: .coffee), Self.entry(40, category: .food)]
        )

        // WHEN rendering the prompt
        let prompt = statistics.promptDescription(periodName: "Week", locale: Self.locale)

        // THEN both trends are worded for the model
        #expect(prompt.contains("previously €20.00 (down 25%)"))
        #expect(prompt.contains("previously €40.00 (about the same)"))
    }

    @Test("plain text joins overview, comparison and hints")
    func summaryPlainText() {
        // GIVEN a generated summary
        let summary = TransactionSummary(overview: "Overview.", comparison: nil, hints: ["Hint one.", "Hint two."])

        // WHEN / THEN its plain text skips the missing comparison
        #expect(summary.plainText == "Overview.\n• Hint one.\n• Hint two.")
    }
}
