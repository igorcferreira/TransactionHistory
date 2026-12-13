//
//  TransactionSummary.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

/// A spending summary: overview and hints written by the on-device language model,
/// and a comparison with the previous period built deterministically in code.
nonisolated
struct TransactionSummary: Equatable, Sendable {
    let overview: String
    let comparison: String?
    let hints: [String]
}

extension TransactionSummary {
    /// Plain-text rendering, used where rich layout is not available (e.g. Siri / Shortcuts).
    var plainText: String {
        let hintLines = hints.map { "• \($0)" }
        return ([overview, comparison].compactMap(\.self) + hintLines).joined(separator: "\n")
    }

    /// Completes a generated summary with what must not be left to the model:
    /// the comparison is computed from the figures (the model miscalculates differences),
    /// and there are never more hints than notable patterns to ground them (none without patterns).
    func grounded(in statistics: SpendingStatistics, locale: Locale = .current) -> TransactionSummary {
        let insightCount = statistics.primary?.insights.count ?? 0
        return TransactionSummary(
            overview: overview,
            comparison: statistics.comparisonSentence(locale: locale),
            hints: Array(hints.prefix(insightCount))
        )
    }
}
