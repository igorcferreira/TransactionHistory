//
//  EntryCategoryTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 05/12/2026.
//

import Foundation
import SwiftData
import Testing
@testable import TransactionHistory

@Suite("EntryCategory")
struct EntryCategoryTests {

    // MARK: - Helpers

    /// Creates an in-memory ModelContainer isolated from the shared container.
    private static func makeContainer() throws -> ModelContainer {
        let schema = Schema([CardTransaction.self])
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [config])
    }

    // MARK: - Legacy "Food & Drink" compatibility

    @Test("Legacy 'Food & Drink' raw value maps to eatingOut")
    func legacyRawValueMapsToEatingOut() {
        // GIVEN the raw value used by the former catch-all food category
        let legacyRawValue = "Food & Drink"
        // WHEN initialising a category from it
        let category = EntryCategory(rawValue: legacyRawValue)
        // THEN it resolves to eatingOut
        #expect(category == .eatingOut)
    }

    @Test("Persisted legacy 'Food & Drink' transaction reads back as eatingOut")
    func persistedLegacyTransactionReadsAsEatingOut() throws {
        // GIVEN a stored transaction whose raw category is the legacy value
        let container = try Self.makeContainer()
        let context = ModelContext(container)
        let transaction = CardTransaction(
            name: "Dinner",
            currency: "EUR",
            amount: 30.0,
            merchant: "Bistro",
            card: "Card",
            category: .generic
        )
        transaction.categoryRawType = "Food & Drink"
        context.insert(transaction)
        try context.save()
        // WHEN fetching it back from a fresh context
        let fetched = try ModelContext(container).fetch(FetchDescriptor<CardTransaction>())
        // THEN its category is eatingOut
        #expect(fetched.first?.category == .eatingOut)
    }

    @Test("Intent created with eatingOut persists the legacy raw value")
    func intentEatingOutPersistsLegacyRawValue() throws {
        // GIVEN an intent backed by an empty in-memory container
        let container = try Self.makeContainer()
        let intent = CreateTransactionIntent(container: container)
        // WHEN creating an eatingOut transaction
        let created = try intent.createTransaction(.init(
            name: "Dinner",
            merchant: "Bistro",
            amount: "€30.00",
            card: "Visa",
            category: .eatingOut,
            date: Date()
        ))
        // THEN the stored raw value stays compatible with Apple Wallet automations
        #expect(created.categoryRawType == "Food & Drink")
    }

    // MARK: - New food categories

    @Test(
        "Food-related categories have distinct raw values",
        arguments: [
            (EntryCategory.coffee, "Coffee"),
            (.lunch, "Lunch"),
            (.eatingOut, "Food & Drink"),
            (.drinks, "Drinks"),
            (.food, "Food")
        ]
    )
    func foodCategoryRawValues(category: EntryCategory, expected: String) {
        // GIVEN a food-related category
        // WHEN reading its raw value
        let rawValue = category.rawValue
        // THEN it matches the expected persistence identifier
        #expect(rawValue == expected)
    }

    @Test("eatingOut displays a user-facing name instead of the legacy raw value")
    func eatingOutDisplayName() {
        // GIVEN the eatingOut category
        let category = EntryCategory.eatingOut
        // WHEN resolving its display name
        let name = String(localized: category.displayName)
        // THEN the user sees "Eating Out"
        #expect(name == "Eating Out")
    }

    // MARK: - AppEnum

    @Test("Every category has an App Intent display representation")
    func everyCaseHasDisplayRepresentation() {
        // GIVEN all categories
        let cases = EntryCategory.allCases
        // WHEN reading the AppEnum display representations
        let representations = EntryCategory.caseDisplayRepresentations
        // THEN each case is represented
        for category in cases {
            #expect(representations[category] != nil, "Missing representation for \(category)")
        }
    }
}
