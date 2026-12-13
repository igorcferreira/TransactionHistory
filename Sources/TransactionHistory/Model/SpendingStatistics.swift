//
//  SpendingStatistics.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

/// Deterministic spending figures for a period, optionally compared with a previous period.
///
/// All arithmetic happens here, in code, so the language model only has to *describe*
/// the numbers — on-device models are not reliable at calculating them.
nonisolated
struct SpendingStatistics: Hashable, Sendable {

    /// Spending in one category, within one currency.
    struct CategoryShare: Hashable, Sendable {
        let category: EntryCategory
        let total: Double
        /// Fraction (0...1) of the currency's total spending.
        let share: Double
        /// Total in the previous period, or `nil` when there is no previous period.
        let previousTotal: Double?
    }

    /// Spending at one merchant, within one currency.
    struct MerchantTotal: Hashable, Sendable {
        let merchant: String
        let total: Double
        let count: Int
    }

    /// All figures for a single currency. Currencies are never mixed, as there is no exchange rate.
    struct CurrencyBreakdown: Hashable, Sendable {
        let currency: String
        let total: Double
        let count: Int
        /// Total in the previous period, or `nil` when there is no previous period.
        let previousTotal: Double?
        /// Categories sorted by total, highest first.
        let categories: [CategoryShare]
        /// Merchants sorted by total, highest first.
        let topMerchants: [MerchantTotal]

        var average: Double {
            count > 0 ? total / Double(count) : 0
        }

        /// Relative change against the previous period (e.g. `0.25` is +25%),
        /// or `nil` when there is nothing to compare with.
        var change: Double? {
            SpendingStatistics.change(from: previousTotal, to: total)
        }
    }

    /// Breakdowns per currency, sorted by number of transactions, most used first.
    let currencies: [CurrencyBreakdown]

    /// Whether the figures include a previous period to compare with.
    let hasPreviousPeriod: Bool

    var isEmpty: Bool {
        currencies.isEmpty
    }

    /// Builds statistics from the transactions of the current period and, optionally, the previous one.
    /// Currencies with spending only in the previous period are ignored.
    init(
        current: [TransactionSnapshot],
        previous: [TransactionSnapshot]?,
        merchantLimit: Int = 3
    ) {
        let currentByCurrency = Dictionary(grouping: current.filter(\.isSpending), by: \.currency)
        let previousByCurrency = previous.map { Dictionary(grouping: $0.filter(\.isSpending), by: \.currency) }

        self.hasPreviousPeriod = previous != nil
        self.currencies = currentByCurrency
            .map { currency, entries in
                Self.breakdown(
                    currency: currency,
                    entries: entries,
                    previous: previousByCurrency.map { $0[currency] ?? [] },
                    merchantLimit: merchantLimit
                )
            }
            .sorted { lhs, rhs in
                lhs.count == rhs.count ? lhs.currency < rhs.currency : lhs.count > rhs.count
            }
    }

    // MARK: - Private

    private static func breakdown(
        currency: String,
        entries: [TransactionSnapshot],
        previous: [TransactionSnapshot]?,
        merchantLimit: Int
    ) -> CurrencyBreakdown {
        let total = sum(entries)
        return CurrencyBreakdown(
            currency: currency,
            total: total,
            count: entries.count,
            previousTotal: previous.map(sum),
            categories: categories(entries: entries, previous: previous, total: total),
            topMerchants: merchants(entries: entries, limit: merchantLimit)
        )
    }

    private static func categories(
        entries: [TransactionSnapshot],
        previous: [TransactionSnapshot]?,
        total: Double
    ) -> [CategoryShare] {
        let previousByCategory = previous.map { Dictionary(grouping: $0, by: \.category) }
        return Dictionary(grouping: entries, by: \.category)
            .map { category, items in
                let categoryTotal = sum(items)
                return CategoryShare(
                    category: category,
                    total: categoryTotal,
                    share: total > 0 ? categoryTotal / total : 0,
                    previousTotal: previousByCategory.map { sum($0[category] ?? []) }
                )
            }
            .sorted { lhs, rhs in
                lhs.total == rhs.total ? lhs.category.rawValue < rhs.category.rawValue : lhs.total > rhs.total
            }
    }

    private static func merchants(entries: [TransactionSnapshot], limit: Int) -> [MerchantTotal] {
        // Blank merchants carry no useful information for the summary.
        let named = entries.filter { !$0.merchant.trimmingCharacters(in: .whitespaces).isEmpty }
        let grouped: [String: [TransactionSnapshot]] = Dictionary(grouping: named, by: \.merchant)
        let totals: [MerchantTotal] = grouped.map { merchant, items in
            MerchantTotal(merchant: merchant, total: sum(items), count: items.count)
        }
        let sorted = totals.sorted { lhs, rhs in
            lhs.total == rhs.total ? lhs.merchant < rhs.merchant : lhs.total > rhs.total
        }
        return Array(sorted.prefix(limit))
    }

    private static func sum(_ entries: [TransactionSnapshot]) -> Double {
        entries.reduce(0) { $0 + $1.amount }
    }

    /// Relative change between two totals; `nil` when there is no meaningful baseline.
    static func change(from previous: Double?, to current: Double) -> Double? {
        guard let previous, previous > 0 else { return nil }
        return (current - previous) / previous
    }
}
