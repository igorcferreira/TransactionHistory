//
//  SpendingInsightTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import Testing
@testable import TransactionHistory

@Suite("Spending insights, comparison and grounding")
struct SpendingInsightTests {

    private static let locale = Locale(identifier: "en_IE")

    private static func entry(
        _ amount: Double,
        _ category: EntryCategory = .coffee,
        merchant: String = "Cafe",
        currency: String = "EUR"
    ) -> TransactionSnapshot {
        TransactionSnapshot(currency: currency, amount: amount, merchant: merchant, category: category)
    }

    private static func insights(
        current: [TransactionSnapshot],
        previous: [TransactionSnapshot]?
    ) -> [SpendingInsight] {
        SpendingStatistics(current: current, previous: previous).primary?.insights ?? []
    }

    // MARK: - Insights

    @Test("a category growing by 25% or more is an increase")
    func increase() {
        // GIVEN groceries grew from 40 to 60 and coffee stayed the same
        let current = [Self.entry(60, .food, merchant: "Shop"), Self.entry(10, merchant: "A")]
        let previous = [Self.entry(40, .food, merchant: "Shop"), Self.entry(10, merchant: "A")]

        // WHEN detecting insights
        let insights = Self.insights(current: current, previous: previous)

        // THEN the groceries increase is reported first
        guard case .increase(let share) = insights.first else {
            Issue.record("Expected an increase, got \(insights)")
            return
        }
        #expect(share.category == .food)
    }

    @Test("a category shrinking by 25% or more is a decrease")
    func decrease() {
        // GIVEN travel fell from 100 to 50
        let current = [Self.entry(50, .travel, merchant: "Rail"), Self.entry(50, .food, merchant: "Shop")]
        let previous = [Self.entry(100, .travel, merchant: "Rail"), Self.entry(50, .food, merchant: "Shop")]

        // WHEN / THEN a decrease is reported for travel
        #expect(Self.insights(current: current, previous: previous).contains { insight in
            if case .decrease(let share) = insight { return share.category == .travel }
            return false
        })
    }

    @Test("three purchases at one merchant are frequent")
    func frequentMerchant() {
        // GIVEN three purchases at the same cafe
        let current = [Self.entry(3), Self.entry(3), Self.entry(3)]

        // WHEN / THEN the merchant is reported
        #expect(Self.insights(current: current, previous: nil).contains { insight in
            if case .frequentMerchant(let merchant) = insight { return merchant.count == 3 }
            return false
        })
    }

    @Test("a category without previous spending is new")
    func newCategory() {
        // GIVEN lunch only appears this period
        let current = [Self.entry(12, .lunch, merchant: "Deli"), Self.entry(5, merchant: "A")]
        let previous = [Self.entry(5, merchant: "A")]

        // WHEN / THEN lunch is reported as new
        #expect(Self.insights(current: current, previous: previous).contains { insight in
            if case .newCategory(let share) = insight { return share.category == .lunch }
            return false
        })
    }

    @Test("a category with half the spending or more is dominant")
    func dominantCategory() {
        // GIVEN travel is 80% of spending
        let current = [Self.entry(80, .travel, merchant: "Air"), Self.entry(20, .food, merchant: "Shop")]

        // WHEN / THEN travel is reported as dominant
        #expect(Self.insights(current: current, previous: nil).contains { insight in
            if case .dominantCategory(let share) = insight { return share.category == .travel }
            return false
        })
    }

    @Test("a single transaction has no insights")
    func tooLittleData() {
        // GIVEN one transaction, new this period
        // WHEN / THEN nothing is notable
        #expect(Self.insights(current: [Self.entry(4.5)], previous: []).isEmpty)
    }

    @Test("prompt lists notable patterns, or none")
    func promptPatterns() {
        // GIVEN statistics with and without patterns
        let withPatterns = SpendingStatistics(current: [Self.entry(3), Self.entry(3), Self.entry(3)], previous: nil)
        let withoutPatterns = SpendingStatistics(current: [Self.entry(3)], previous: nil)

        // WHEN rendering the prompts
        let patterned = withPatterns.promptDescription(periodName: "Week", locale: Self.locale)
        let plain = withoutPatterns.promptDescription(periodName: "Week", locale: Self.locale)

        // THEN patterns are pre-worded, or explicitly absent
        #expect(patterned.contains("Notable patterns:\n- 3 purchases at Cafe, totalling €9.00."))
        #expect(plain.contains("Notable patterns: none."))
    }

    @Test("prompt flags periods in progress and avoids percentages on tiny baselines")
    func promptInProgressAndTinyBaseline() {
        // GIVEN an in-progress period that grew from 10 to 100
        let statistics = SpendingStatistics(current: [Self.entry(100)], previous: [Self.entry(10)], isInProgress: true)

        // WHEN rendering the prompt
        let prompt = statistics.promptDescription(periodName: "December", locale: Self.locale)

        // THEN the period is flagged and the rise is not given as "up 900%"
        #expect(prompt.contains("This period is still in progress"))
        #expect(prompt.contains("Previous period: €10.00, much higher than before."))
        #expect(!prompt.contains("900%"))
    }

    // MARK: - Focus

    @Test("focusing keeps only the requested currency, or the most used one")
    func focused() {
        // GIVEN two currencies, GBP used more often
        let statistics = SpendingStatistics(
            current: [Self.entry(10, currency: "EUR"), Self.entry(5, currency: "GBP"), Self.entry(6, currency: "GBP")],
            previous: nil
        )

        // WHEN / THEN focusing picks the requested or most used currency
        #expect(statistics.focused(on: "EUR").currencies.map(\.currency) == ["EUR"])
        #expect(statistics.focused(on: nil).currencies.map(\.currency) == ["GBP"])
        #expect(statistics.focused(on: "USD").currencies.map(\.currency) == ["GBP"])
    }

    // MARK: - Comparison

    @Test("comparison states the computed difference and percentage")
    func comparisonUpAndDown() {
        // GIVEN spending rose from 20 to 30, and fell from 200 to 50
        let rising = SpendingStatistics(current: [Self.entry(30)], previous: [Self.entry(20)])
        let falling = SpendingStatistics(current: [Self.entry(50)], previous: [Self.entry(200)])

        // WHEN / THEN the sentences carry correct figures
        #expect(rising.comparisonSentence(locale: Self.locale)
            == "That is €10.00 more than the previous period (€20.00), up 50%.")
        #expect(falling.comparisonSentence(locale: Self.locale)
            == "That is €150.00 less than the previous period (€200.00), down 75%.")
    }

    @Test("comparison omits misleading percentages and handles stable spending")
    func comparisonEdgeCases() {
        // GIVEN a large rise from a small baseline, and unchanged spending
        let large = SpendingStatistics(current: [Self.entry(100)], previous: [Self.entry(15)])
        let same = SpendingStatistics(current: [Self.entry(20)], previous: [Self.entry(20)])

        // WHEN / THEN
        #expect(large.comparisonSentence(locale: Self.locale)
            == "That is €85.00 more than the previous period (€15.00).")
        #expect(same.comparisonSentence(locale: Self.locale)
            == "That is about the same as the previous period (€20.00).")
    }

    @Test("comparison of a period in progress is framed as partial")
    func comparisonInProgress() {
        // GIVEN an in-progress month below the previous month
        let statistics = SpendingStatistics(
            current: [Self.entry(93.5)],
            previous: [Self.entry(264)],
            isInProgress: true
        )

        // WHEN / THEN it is not described as "less"
        #expect(statistics.comparisonSentence(locale: Self.locale)
            == "So far you have spent €93.50, compared with €264.00 in the whole previous period.")
    }

    @Test("no comparison without previous spending")
    func comparisonWithoutBaseline() {
        // GIVEN no previous period, or one without spending
        // WHEN / THEN there is no comparison
        #expect(SpendingStatistics(current: [Self.entry(10)], previous: nil).comparisonSentence() == nil)
        #expect(SpendingStatistics(current: [Self.entry(10)], previous: []).comparisonSentence() == nil)
    }

    // MARK: - Grounding

    @Test("grounding replaces the comparison and caps hints at the number of insights")
    func grounding() {
        // GIVEN a generated summary with two hints, and statistics with exactly one insight
        let generated = TransactionSummary(overview: "Overview.", comparison: "Invented.", hints: ["One.", "Two."])
        let statistics = SpendingStatistics(
            current: [Self.entry(80, .travel, merchant: "Air"), Self.entry(20, .food, merchant: "Shop")],
            previous: nil
        )

        // WHEN grounding it
        let grounded = generated.grounded(in: statistics, locale: Self.locale)

        // THEN the invented comparison is gone and only one hint is kept
        #expect(statistics.primary?.insights.count == 1)
        #expect(grounded == TransactionSummary(overview: "Overview.", comparison: nil, hints: ["One."]))
    }
}
