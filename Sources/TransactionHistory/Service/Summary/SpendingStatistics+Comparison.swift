//
//  SpendingStatistics+Comparison.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

extension SpendingStatistics {
    /// One sentence comparing the primary currency's total with the previous period,
    /// computed in code. `nil` when there was no spending in the previous period.
    func comparisonSentence(locale: Locale = .current) -> String? {
        guard hasComparison, let primary, let previousTotal = primary.previousTotal else { return nil }
        let format = SummaryFormatter(currency: primary.currency, locale: locale)
        let previous = format.money(previousTotal)

        // A period still in progress is not complete, so it is not called "less" or a saving.
        if isInProgress {
            return "So far you have spent \(format.money(primary.total)), "
                + "compared with \(previous) in the whole previous period."
        }

        let difference = primary.total - previousTotal
        guard let change = primary.change, abs(change) >= 0.005 else {
            return "That is about the same as the previous period (\(previous))."
        }
        let direction = difference > 0 ? "more" : "less"
        let sentence = "That is \(format.money(abs(difference))) \(direction) than the previous period (\(previous))"
        // Percentages from a small baseline are misleading, so very large rises omit them.
        guard abs(change) <= 2 else { return sentence + "." }
        return sentence + ", \(format.describe(change))."
    }
}
