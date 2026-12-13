//
//  SpendingStatistics+Prompt.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

extension SpendingStatistics {
    /// Renders the statistics as compact, pre-formatted facts for the language model.
    ///
    /// Amounts and percentages are formatted here so the model can quote them verbatim.
    /// Notable patterns are pre-worded, so hints can be grounded in them.
    /// The output is kept short, as the on-device model has a small context window.
    func promptDescription(
        periodName: String,
        categoryLimit: Int = 5,
        locale: Locale = .current
    ) -> String {
        var lines = ["Period: \(periodName)"]
        if isInProgress {
            lines.append("This period is still in progress, so it is not yet complete.")
        }
        if !hasPreviousPeriod {
            lines.append("There is no previous period to compare with.")
        }
        for breakdown in currencies {
            lines.append("")
            lines.append(contentsOf: breakdown.promptLines(categoryLimit: categoryLimit, locale: locale))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Formatting

/// Formatting shared by the prompt lines and the comparison sentence.
nonisolated
struct SummaryFormatter {
    let currency: String
    let locale: Locale

    func money(_ value: Double) -> String {
        value.formatted(.currency(code: currency).locale(locale))
    }

    func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    /// "1 transaction" / "3 transactions".
    func transactions(_ count: Int) -> String {
        count == 1 ? "1 transaction" : "\(count) transactions"
    }

    /// Describes a relative change in words, e.g. "up 12%" or "down 5%".
    /// Very large rises from a small baseline are described without a misleading percentage.
    func describe(_ change: Double?) -> String {
        guard let change else { return "new this period" }
        // Anything that rounds to 0% is reported as stable rather than "up 0%".
        guard abs(change) >= 0.005 else { return "about the same" }
        guard change <= 2 else { return "much higher than before" }
        return change > 0 ? "up \(percent(abs(change)))" : "down \(percent(abs(change)))"
    }
}

private extension SpendingStatistics.CurrencyBreakdown {
    func promptLines(categoryLimit: Int, locale: Locale) -> [String] {
        let format = SummaryFormatter(currency: currency, locale: locale)
        var lines = [
            "Currency \(currency): spent \(format.money(total)) across \(format.transactions(count)) "
                + "(average \(format.money(average)) per transaction)."
        ]
        if let previousPeriod = previousPeriodLine(format) {
            lines.append(previousPeriod)
        }

        lines.append("Top categories:")
        lines += categories.prefix(categoryLimit).map { $0.promptLine(format) }

        if !topMerchants.isEmpty {
            lines.append("Top merchants:")
            lines += topMerchants.map {
                "- \($0.merchant): \(format.money($0.total)) over \(format.transactions($0.count))"
            }
        }

        let patterns = insights.map { "- \($0.promptLine(format))" }
        lines.append(patterns.isEmpty ? "Notable patterns: none." : "Notable patterns:")
        lines += patterns
        return lines
    }

    /// The comparison with the previous period, or `nil` when there is no previous period.
    private func previousPeriodLine(_ format: SummaryFormatter) -> String? {
        guard let previousTotal else { return nil }
        guard previousTotal > 0 else { return "No spending in the previous period." }
        return "Previous period: \(format.money(previousTotal)), \(format.describe(change))."
    }
}

private extension SpendingStatistics.CategoryShare {
    func promptLine(_ format: SummaryFormatter) -> String {
        let line = "- \(category.promptName): \(format.money(total)) (\(format.percent(share)) of spending)"
        guard let previousTotal else { return line }
        guard previousTotal > 0 else { return line + ", new this period" }
        return line + ", previously \(format.money(previousTotal)) (\(format.describe(change)))"
    }
}

private extension SpendingInsight {
    /// A pre-worded fact for the "Notable patterns" section.
    func promptLine(_ format: SummaryFormatter) -> String {
        switch self {
        case .increase(let share):
            "\(share.category.promptName) rose to \(format.money(share.total)) "
                + "from \(format.money(share.previousTotal ?? 0))."
        case .decrease(let share):
            "\(share.category.promptName) fell to \(format.money(share.total)) "
                + "from \(format.money(share.previousTotal ?? 0))."
        case .newCategory(let share):
            "\(share.category.promptName) is new this period, at \(format.money(share.total))."
        case .frequentMerchant(let merchant):
            "\(merchant.count) purchases at \(merchant.merchant), totalling \(format.money(merchant.total))."
        case .dominantCategory(let share):
            "\(share.category.promptName) is \(format.percent(share.share)) of all spending."
        }
    }
}

private extension EntryCategory {
    var promptName: String {
        String(localized: displayName)
    }
}
