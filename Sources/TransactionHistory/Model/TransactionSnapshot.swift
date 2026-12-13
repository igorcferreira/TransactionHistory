//
//  TransactionSnapshot.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

/// An immutable, `Sendable` copy of the fields of a `CardTransaction` needed for analysis.
///
/// SwiftData models are bound to their `ModelContext` and are not `Sendable`,
/// so they are copied into snapshots before crossing concurrency domains.
nonisolated
struct TransactionSnapshot: Hashable, Sendable {
    let currency: String
    let amount: Double
    let merchant: String
    let category: EntryCategory
    let createdAt: Date

    init(
        currency: String,
        amount: Double,
        merchant: String,
        category: EntryCategory,
        createdAt: Date = Date()
    ) {
        self.currency = currency
        self.amount = amount
        self.merchant = merchant
        self.category = category
        self.createdAt = createdAt
    }

    init(_ transaction: CardTransaction) {
        self.init(
            currency: transaction.currency,
            amount: transaction.amount,
            merchant: transaction.merchant,
            category: transaction.category,
            createdAt: transaction.createdAt
        )
    }

    /// Whether the amount represents real spending.
    /// Mirrors the chart's rule: NaN, infinite and non-positive amounts (e.g. refunds) are ignored.
    var isSpending: Bool {
        amount.isFinite && amount > 0
    }
}
