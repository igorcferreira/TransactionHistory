//
//  SpendingInsight.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

/// A notable spending pattern, detected in code.
///
/// Hints from the language model must each address one of these, which keeps them
/// grounded in the user's data instead of generic advice.
nonisolated
enum SpendingInsight: Hashable, Sendable {
    /// A category grew noticeably compared with the previous period.
    case increase(SpendingStatistics.CategoryShare)
    /// A category shrank noticeably compared with the previous period.
    case decrease(SpendingStatistics.CategoryShare)
    /// A category with spending now and none in the previous period.
    case newCategory(SpendingStatistics.CategoryShare)
    /// Repeated purchases at the same merchant.
    case frequentMerchant(SpendingStatistics.MerchantTotal)
    /// A single category accounts for most of the spending.
    case dominantCategory(SpendingStatistics.CategoryShare)
}

extension SpendingInsight {
    /// Thresholds deciding what counts as "notable".
    enum Threshold {
        /// Minimum relative change (±25%) for an increase or decrease.
        static let change = 0.25
        /// Minimum purchases at one merchant to count as frequent.
        static let frequentPurchases = 3
        /// Minimum share of spending (50%) for a dominant category.
        static let dominantShare = 0.5
        /// Minimum transactions in the period before any pattern is reported.
        static let minimumTransactions = 2
    }
}

extension SpendingStatistics.CurrencyBreakdown {
    /// Notable patterns, at most one of each kind, most relevant first.
    /// Empty when there is too little data for a pattern to be meaningful.
    var insights: [SpendingInsight] {
        guard count >= SpendingInsight.Threshold.minimumTransactions else { return [] }
        return [
            biggestIncrease.map(SpendingInsight.increase),
            frequentMerchant.map(SpendingInsight.frequentMerchant),
            biggestNewCategory.map(SpendingInsight.newCategory),
            biggestDecrease.map(SpendingInsight.decrease),
            dominantCategory.map(SpendingInsight.dominantCategory)
        ].compactMap(\.self)
    }

    /// The category with the largest absolute increase, if it grew by at least the threshold.
    private var biggestIncrease: SpendingStatistics.CategoryShare? {
        categories
            .filter { ($0.change ?? 0) >= SpendingInsight.Threshold.change }
            .max { growth(of: $0) < growth(of: $1) }
    }

    /// The category with the largest absolute decrease, if it shrank by at least the threshold.
    private var biggestDecrease: SpendingStatistics.CategoryShare? {
        categories
            .filter { ($0.change ?? 0) <= -SpendingInsight.Threshold.change }
            .min { growth(of: $0) < growth(of: $1) }
    }

    /// The largest category with no spending in the previous period.
    private var biggestNewCategory: SpendingStatistics.CategoryShare? {
        categories.first { $0.previousTotal == 0 }
    }

    private var frequentMerchant: SpendingStatistics.MerchantTotal? {
        mostFrequentMerchant.flatMap { $0.count >= SpendingInsight.Threshold.frequentPurchases ? $0 : nil }
    }

    /// The top category, when it holds at least the dominant share. Single-category periods are skipped.
    private var dominantCategory: SpendingStatistics.CategoryShare? {
        guard categories.count > 1, let top = categories.first else { return nil }
        return top.share >= SpendingInsight.Threshold.dominantShare ? top : nil
    }

    private func growth(of share: SpendingStatistics.CategoryShare) -> Double {
        share.total - (share.previousTotal ?? 0)
    }
}
