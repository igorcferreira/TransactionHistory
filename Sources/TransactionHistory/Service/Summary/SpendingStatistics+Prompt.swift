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
    /// The output is kept short, as the on-device model has a small context window.
    func promptDescription(
        periodName: String,
        categoryLimit: Int = 5,
        locale: Locale = .current
    ) -> String {
        var lines = ["Period: \(periodName)"]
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

private extension SpendingStatistics.CurrencyBreakdown {
    func promptLines(categoryLimit: Int, locale: Locale) -> [String] {
        let money = { (value: Double) in value.formatted(.currency(code: currency).locale(locale)) }

        var lines = [
            "Currency \(currency): spent \(money(total)) across \(count) transactions "
                + "(average \(money(average)) per transaction)."
        ]
        if let previousTotal {
            lines.append("Previous period: \(money(previousTotal)), \(Self.describe(change, locale: locale)).")
        }

        lines.append("Top categories:")
        lines += categories.prefix(categoryLimit).map { $0.promptLine(money: money, locale: locale) }

        if !topMerchants.isEmpty {
            lines.append("Top merchants:")
            lines += topMerchants.map { "- \($0.merchant): \(money($0.total)) over \($0.count) transactions" }
        }
        return lines
    }

    /// Describes a relative change in words, e.g. "up 12%" or "down 5%".
    static func describe(_ change: Double?, locale: Locale) -> String {
        guard let change else { return "no spending to compare with" }
        // Anything that rounds to 0% is reported as stable rather than "up 0%".
        guard abs(change) >= 0.005 else { return "about the same" }
        let percent = abs(change).formatted(.percent.precision(.fractionLength(0)).locale(locale))
        return change > 0 ? "up \(percent)" : "down \(percent)"
    }
}

private extension SpendingStatistics.CategoryShare {
    func promptLine(money: (Double) -> String, locale: Locale) -> String {
        let name = String(localized: category.displayName)
        let share = share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
        var line = "- \(name): \(money(total)) (\(share) of spending)"
        if let previousTotal {
            let change = SpendingStatistics.change(from: previousTotal, to: total)
            let trend = SpendingStatistics.CurrencyBreakdown.describe(change, locale: locale)
            line += ", previously \(money(previousTotal)) (\(trend))"
        }
        return line
    }
}
