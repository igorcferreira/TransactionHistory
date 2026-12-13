//
//  SummaryServiceTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import SwiftData
import Testing
@testable import TransactionHistory

@Suite("SummaryService")
struct SummaryServiceTests {

    // MARK: - Helpers

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Wednesday 13 January 2027, 12:00 UTC.
    private static let now = calendar.date(from: DateComponents(year: 2027, month: 1, day: 13, hour: 12)) ?? Date()

    /// The calendar weeks summarised by `.lastWeek` at `now`.
    private static let lastWeek = SummaryInterval.lastWeek.period(relativeTo: now, calendar: calendar)

    private static func makeContainer() throws -> ModelContainer {
        let schema = Schema([CardTransaction.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// Inserts a coffee transaction one hour after the start of `interval`.
    private static func insert(amount: Double, in interval: DateInterval?, container: ModelContainer) throws {
        let context = ModelContext(container)
        context.insert(CardTransaction(
            name: "Coffee",
            currency: "EUR",
            amount: amount,
            merchant: "Cafe",
            card: "Visa",
            category: .coffee,
            createdAt: (interval?.start ?? now).addingTimeInterval(3_600)
        ))
        try context.save()
    }

    private static func summariseLastWeek(
        _ service: SummaryService,
        container: ModelContainer
    ) async throws -> TransactionSummary {
        try await service.createSummary(.lastWeek, container: container, now: now, calendar: calendar)
    }

    // MARK: - Generation

    @Test("unavailable engine throws unavailable without generating")
    func unavailableEngine() async throws {
        // GIVEN an engine that is not available
        let engine = MockSummaryEngine(isAvailable: false)
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()

        // WHEN / THEN creating a summary fails with a typed error
        await #expect(throws: SummaryServiceError.unavailable) {
            try await Self.summariseLastWeek(service, container: container)
        }
        #expect(engine.recorder.facts.isEmpty)
        #expect(!service.isAvailable)
    }

    @Test("empty period throws noTransactions without generating")
    func emptyPeriod() async throws {
        // GIVEN a transaction in the current, still ongoing, week only
        let engine = MockSummaryEngine()
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()
        try Self.insert(amount: 10, in: nil, container: container)

        // WHEN / THEN summarising last week finds nothing
        await #expect(throws: SummaryServiceError.noTransactions) {
            try await Self.summariseLastWeek(service, container: container)
        }
        #expect(engine.recorder.facts.isEmpty)
    }

    @Test("summary compares the calendar week with the week before")
    func summaryWithComparison() async throws {
        // GIVEN spending last week, the week before, and the ongoing week
        let engine = MockSummaryEngine()
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()
        try Self.insert(amount: 30, in: Self.lastWeek.current, container: container)
        try Self.insert(amount: 20, in: Self.lastWeek.previous, container: container)
        try Self.insert(amount: 999, in: nil, container: container)

        // WHEN summarising last week
        let summary = try await Self.summariseLastWeek(service, container: container)

        // THEN the generated overview is kept, with a comparison computed in code
        #expect(summary.overview == MockSummaryEngine.sampleSummary.overview)
        #expect(summary.comparison?.contains("more than the previous period") == true)
        #expect(summary.comparison?.contains("up 50%") == true)
        // AND a single transaction has no notable pattern, so no hints are kept
        #expect(summary.hints.isEmpty)
        // AND the facts come from the two complete weeks only
        let facts = try #require(engine.recorder.facts.first)
        #expect(facts.contains("Period: Last week"))
        #expect(facts.contains("1 transaction "))
        #expect(facts.contains("up 50%"))
        #expect(!facts.contains("999"))
    }

    @Test("engine failure is mapped to generationFailed")
    func generationFailure() async throws {
        // GIVEN an engine that fails to generate
        let engine = MockSummaryEngine(result: .failure(.init()))
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()
        try Self.insert(amount: 10, in: nil, container: container)

        // WHEN / THEN the failure surfaces as a user-facing error
        await #expect(throws: SummaryServiceError.generationFailed) {
            try await service.createSummary(.allTime, container: container, now: Self.now)
        }
    }

    @Test("errors have user-facing descriptions")
    func errorDescriptions() {
        // GIVEN / WHEN / THEN every error explains itself to the user
        let errors: [SummaryServiceError] = [.unavailable, .noTransactions, .fetchFailed, .generationFailed]
        for error in errors {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }

    // MARK: - Cache

    @Test("unchanged data reuses the cached summary")
    func cacheHit() async throws {
        // GIVEN a summary already generated for last week
        let engine = MockSummaryEngine()
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()
        try Self.insert(amount: 30, in: Self.lastWeek.current, container: container)
        _ = try await Self.summariseLastWeek(service, container: container)

        // WHEN summarising the same, unchanged, data again
        let summary = try await Self.summariseLastWeek(service, container: container)

        // THEN the cached summary is returned without generating again
        #expect(summary.overview == MockSummaryEngine.sampleSummary.overview)
        #expect(engine.recorder.facts.count == 1)
    }

    @Test("data changes in the period generate a new summary")
    func cacheMissOnDataChange() async throws {
        // GIVEN a summary already generated for last week
        let engine = MockSummaryEngine()
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()
        try Self.insert(amount: 30, in: Self.lastWeek.current, container: container)
        _ = try await Self.summariseLastWeek(service, container: container)

        // WHEN a new transaction is added to the summarised week
        try Self.insert(amount: 5, in: Self.lastWeek.current, container: container)
        _ = try await Self.summariseLastWeek(service, container: container)

        // THEN the summary is generated again from the new figures
        #expect(engine.recorder.facts.count == 2)
    }

    @Test("data changes outside the period keep the cached summary")
    func cacheHitOnUnrelatedChange() async throws {
        // GIVEN a summary already generated for last week
        let engine = MockSummaryEngine()
        let service = SummaryService.isolated(engine)
        let container = try Self.makeContainer()
        try Self.insert(amount: 30, in: Self.lastWeek.current, container: container)
        _ = try await Self.summariseLastWeek(service, container: container)

        // WHEN a transaction is added to the ongoing week
        try Self.insert(amount: 5, in: nil, container: container)
        _ = try await Self.summariseLastWeek(service, container: container)

        // THEN the cached summary is still valid
        #expect(engine.recorder.facts.count == 1)
    }

    @Test("failed generations are not cached")
    func failuresNotCached() async throws {
        // GIVEN a shared cache and an engine that fails
        let cache = SummaryCache()
        let failing = SummaryService(engine: MockSummaryEngine(result: .failure(.init())), cache: cache)
        let container = try Self.makeContainer()
        try Self.insert(amount: 30, in: Self.lastWeek.current, container: container)
        _ = try? await Self.summariseLastWeek(failing, container: container)

        // WHEN a working engine summarises the same data with the same cache
        let engine = MockSummaryEngine()
        let working = SummaryService(engine: engine, cache: cache)
        _ = try await Self.summariseLastWeek(working, container: container)

        // THEN it had to generate, as the failure left nothing behind
        #expect(engine.recorder.facts.count == 1)
    }
}
