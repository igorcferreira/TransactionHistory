//
//  SpendingChartSummaryTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import SwiftData
import Testing
@testable import TransactionHistory

@Suite("SpendingChartViewModel summary")
struct SpendingChartSummaryTests {

    private static func makeContainer(withTransactionIn month: YearMonth? = nil) throws -> ModelContainer {
        let schema = Schema([CardTransaction.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        if let month {
            let context = ModelContext(container)
            context.insert(CardTransaction(
                name: "Coffee",
                currency: "EUR",
                amount: 3.5,
                merchant: "Cafe",
                card: "Visa",
                category: .coffee,
                createdAt: month.dateInterval.start.addingTimeInterval(3_600)
            ))
            try context.save()
        }
        return container
    }

    /// The mock's summary after grounding: one transaction and no previous spending
    /// mean no comparison and no notable patterns, so no hints.
    private static let expectedSummary = TransactionSummary(
        overview: MockSummaryEngine.sampleSummary.overview,
        comparison: nil,
        hints: []
    )

    @Test("summary starts hidden")
    @MainActor
    func initialState() {
        // GIVEN / WHEN a new view model
        let viewModel = SpendingChartViewModel(summaryService: SummaryService.isolated(MockSummaryEngine()))

        // THEN no summary is shown
        #expect(viewModel.summaryState == .hidden)
    }

    @Test("summarise loads the generated summary for the month")
    @MainActor
    func summariseLoads() async throws {
        // GIVEN a month with spending and an available engine
        let month = YearMonth(year: 2026, month: 3)
        let engine = MockSummaryEngine()
        let viewModel = SpendingChartViewModel(summaryService: SummaryService.isolated(engine))
        let container = try Self.makeContainer(withTransactionIn: month)

        // WHEN summarising the month
        await viewModel.summarise(month: month, container: container)

        // THEN the summary is shown, without a comparison as the previous month had no spending
        #expect(viewModel.summaryState == .loaded(Self.expectedSummary))
        let facts = try #require(engine.recorder.facts.first)
        #expect(facts.contains("Period: \(month.displayTitle)"))
        #expect(facts.contains("No spending in the previous period."))
    }

    @Test("revisiting a month reuses the cached summary")
    @MainActor
    func summariseUsesCache() async throws {
        // GIVEN a month that was already summarised
        let month = YearMonth(year: 2026, month: 3)
        let engine = MockSummaryEngine()
        let viewModel = SpendingChartViewModel(summaryService: SummaryService.isolated(engine))
        let container = try Self.makeContainer(withTransactionIn: month)
        await viewModel.summarise(month: month, container: container)

        // WHEN summarising the same month again (e.g. navigating back to it)
        await viewModel.summarise(month: month, container: container)

        // THEN the summary is shown without generating it again
        #expect(viewModel.summaryState == .loaded(Self.expectedSummary))
        #expect(engine.recorder.facts.count == 1)
    }

    @Test("summarise hides the card when the engine is unavailable")
    @MainActor
    func summariseUnavailable() async throws {
        // GIVEN an unavailable engine
        let month = YearMonth(year: 2026, month: 3)
        let viewModel = SpendingChartViewModel(
            summaryService: SummaryService.isolated(MockSummaryEngine(isAvailable: false))
        )
        let container = try Self.makeContainer(withTransactionIn: month)

        // WHEN summarising
        await viewModel.summarise(month: month, container: container)

        // THEN nothing is shown
        #expect(viewModel.summaryState == .hidden)
    }

    @Test("summarise hides the card when generation fails")
    @MainActor
    func summariseFailure() async throws {
        // GIVEN an engine that fails
        let month = YearMonth(year: 2026, month: 3)
        let viewModel = SpendingChartViewModel(
            summaryService: SummaryService.isolated(MockSummaryEngine(result: .failure(.init())))
        )
        let container = try Self.makeContainer(withTransactionIn: month)

        // WHEN summarising
        await viewModel.summarise(month: month, container: container)

        // THEN the chart stays usable without a summary
        #expect(viewModel.summaryState == .hidden)
    }

    @Test("summarise hides the card when the month has no transactions")
    @MainActor
    func summariseEmptyMonth() async throws {
        // GIVEN an empty container
        let viewModel = SpendingChartViewModel(summaryService: SummaryService.isolated(MockSummaryEngine()))
        let container = try Self.makeContainer()

        // WHEN summarising
        await viewModel.summarise(month: YearMonth(year: 2026, month: 3), container: container)

        // THEN nothing is shown
        #expect(viewModel.summaryState == .hidden)
    }
}
