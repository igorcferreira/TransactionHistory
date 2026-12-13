//
//  GetTransactionsSummaryIntentTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import SwiftData
import Testing
@testable import TransactionHistory

@Suite("GetTransactionsSummaryIntent")
struct GetTransactionsSummaryIntentTests {

    private static var lastMonthStart: Date {
        SummaryInterval.lastMonth.period().current?.start ?? Date()
    }

    private static func makeContainer(withTransaction: Bool) throws -> ModelContainer {
        let schema = Schema([CardTransaction.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        if withTransaction {
            let context = ModelContext(container)
            context.insert(CardTransaction(
                name: "Lunch",
                currency: "EUR",
                amount: 12,
                merchant: "Bistro",
                card: "Visa",
                category: .lunch,
                // Inside the previous calendar month, which `.lastMonth` summarises.
                createdAt: lastMonthStart.addingTimeInterval(3_600)
            ))
            try context.save()
        }
        return container
    }

    @Test("summaryText returns the plain-text summary")
    func summaryText() async throws {
        // GIVEN an intent with data and an available engine
        let container = try Self.makeContainer(withTransaction: true)
        let intent = GetTransactionsSummaryIntent(
            container: container,
            summaryService: SummaryService.isolated(MockSummaryEngine())
        )
        intent.interval = .lastMonth

        // WHEN building the summary text
        let text = try await intent.summaryText()

        // THEN it is the plain-text summary: one transaction and no previous spending
        // mean no comparison and no hints, so only the overview remains
        #expect(text == MockSummaryEngine.sampleSummary.overview)
    }

    @Test("summaryText surfaces typed errors")
    func summaryTextUnavailable() async throws {
        // GIVEN an intent on a device without Apple Intelligence
        let container = try Self.makeContainer(withTransaction: true)
        let intent = GetTransactionsSummaryIntent(
            container: container,
            summaryService: SummaryService.isolated(MockSummaryEngine(isAvailable: false))
        )
        intent.interval = .allTime

        // WHEN / THEN the user-facing error is thrown
        await #expect(throws: SummaryServiceError.unavailable) {
            try await intent.summaryText()
        }
    }
}
