//
//  SpendingSummaryView.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import SwiftUI

/// Card showing the AI-generated spending summary.
/// Pass `nil` while the summary is being generated to show a placeholder.
struct SpendingSummaryView: View {
    let summary: TransactionSummary?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Summary", systemImage: "sparkles")
                .font(.headline)

            if let summary {
                content(for: summary)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Preparing your summary…")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.fill.tertiary, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func content(for summary: TransactionSummary) -> some View {
        Text(summary.overview)

        if let comparison = summary.comparison {
            Text(comparison)
                .foregroundStyle(.secondary)
        }

        ForEach(summary.hints, id: \.self) { hint in
            Label(hint, systemImage: "lightbulb")
                .font(.subheadline)
        }
    }
}

// MARK: - Previews

#Preview("Loaded") {
    SpendingSummaryView(summary: TransactionSummary(
        overview: "You spent €1,240.00 this month, mostly on groceries and eating out.",
        comparison: "That is up 12% compared with last month.",
        hints: [
            "Eating out grew 40%; cooking at home a couple of nights could help.",
            "Coffee is a small but frequent expense worth keeping an eye on."
        ]
    ))
    .padding()
}

#Preview("Loading") {
    SpendingSummaryView(summary: nil)
        .padding()
}
