//
//  SpendingChartSignatureTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import SwiftData
import Testing
@testable import TransactionHistory

@Suite("SpendingChartViewModel content signature")
@MainActor
struct SpendingChartSignatureTests {

    private static let month = YearMonth(year: 2026, month: 3)

    private static func makeTransaction(in container: ModelContainer) throws -> CardTransaction {
        let transaction = CardTransaction(
            name: "Purchase",
            currency: "EUR",
            amount: 12,
            merchant: "Shop",
            card: "Visa",
            category: .generic,
            createdAt: month.dateInterval.start.addingTimeInterval(3_600)
        )
        container.mainContext.insert(transaction)
        try container.mainContext.save()
        return transaction
    }

    private static func makeContainer() throws -> ModelContainer {
        let schema = Schema([CardTransaction.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private static func signature(_ transactions: [CardTransaction]) -> SpendingChartSignature {
        SpendingChartViewModel.signature(month: month, transactions: transactions)
    }

    @Test("signature is stable when nothing changes")
    func stable() throws {
        // GIVEN a transaction
        let container = try Self.makeContainer()
        let transaction = try Self.makeTransaction(in: container)

        // WHEN computing the signature twice
        // THEN both are equal, so no refresh is triggered
        #expect(Self.signature([transaction]) == Self.signature([transaction]))
        withExtendedLifetime(container) {}
    }

    @Test("signature changes when a transaction is registered")
    func changesOnInsert() throws {
        // GIVEN the signature of one transaction
        let container = try Self.makeContainer()
        let first = try Self.makeTransaction(in: container)
        let before = Self.signature([first])

        // WHEN a new transaction is registered
        let second = try Self.makeTransaction(in: container)

        // THEN the signature changes
        #expect(Self.signature([first, second]) != before)
        withExtendedLifetime(container) {}
    }

    @Test("signature changes when the category of an existing transaction is set")
    func changesOnCategoryEdit() throws {
        // GIVEN the signature of an uncategorised transaction (e.g. from a Wallet automation)
        let container = try Self.makeContainer()
        let transaction = try Self.makeTransaction(in: container)
        let before = Self.signature([transaction])

        // WHEN its category is picked afterwards
        transaction.category = .coffee

        // THEN the signature changes, so the chart and summary refresh
        #expect(Self.signature([transaction]) != before)
        withExtendedLifetime(container) {}
    }

    @Test("signature changes when the amount of an existing transaction is edited")
    func changesOnAmountEdit() throws {
        // GIVEN the signature of a transaction
        let container = try Self.makeContainer()
        let transaction = try Self.makeTransaction(in: container)
        let before = Self.signature([transaction])

        // WHEN its amount is edited
        transaction.amount = 15

        // THEN the signature changes
        #expect(Self.signature([transaction]) != before)
        withExtendedLifetime(container) {}
    }

    @Test("signature changes with the month even without data")
    func changesWithMonth() {
        // GIVEN / WHEN two empty months
        let march = SpendingChartViewModel.signature(month: Self.month, transactions: [])
        let april = SpendingChartViewModel.signature(month: Self.month.next(), transactions: [])

        // THEN their signatures differ
        #expect(march != april)
    }
}
