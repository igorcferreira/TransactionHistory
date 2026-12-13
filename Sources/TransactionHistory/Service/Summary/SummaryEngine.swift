//
//  SummaryEngine.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import FoundationModels

/// Produces a `TransactionSummary` from a textual description of spending.
/// Abstracted so the service can be tested without Apple Intelligence.
protocol SummaryEngine: Sendable {
    /// Whether the engine can currently generate summaries on this device.
    var isAvailable: Bool { get }

    /// Generates a summary for the given, pre-computed, spending facts.
    func summarise(facts: String) async throws -> TransactionSummary
}

/// What the model generates: only the prose. The comparison is computed in code afterwards.
///
/// `@Generable` makes the model produce this structure directly (guided generation),
/// so there is no free-form text to parse.
@Generable
nonisolated
private struct GeneratedSummary {
    @Guide(description: "One or two short sentences describing overall spending and where most money went.")
    let overview: String

    @Guide(
        description: "Up to two short hints. Each addresses one notable pattern with one practical action.",
        .maximumCount(2)
    )
    let hints: [String]
}

/// `SummaryEngine` backed by Apple's on-device `SystemLanguageModel` (FoundationModels).
struct FoundationModelsSummaryEngine: SummaryEngine {
    private static let instructions = """
        You are a friendly personal finance assistant inside a spending tracker app.
        Summarise the user's spending using ONLY the facts provided.
        Quote amounts and percentages exactly as written, with their currency symbol.
        Never calculate, estimate or invent numbers, targets or goals.
        Each hint must address exactly one item listed under "Notable patterns" and suggest \
        one simple, practical action. If the notable patterns are "none", give no hints.
        Do not compare with the previous period; that is shown separately.
        If the period is still in progress, do not describe lower spending as a saving.
        Keep the tone positive and non-judgemental, and address the user as "you".
        """

    /// Greedy sampling: the same facts always produce the same summary, which keeps
    /// the output consistent and makes cached and fresh summaries indistinguishable.
    private static let options = GenerationOptions(samplingMode: .greedy)

    private let model: SystemLanguageModel

    init(model: SystemLanguageModel = .default) {
        self.model = model
    }

    var isAvailable: Bool {
        model.isAvailable
    }

    func summarise(facts: String) async throws -> TransactionSummary {
        // A fresh session per request: summaries are independent, so no transcript is kept.
        let session = LanguageModelSession(model: model, instructions: Self.instructions)
        let response = try await session.respond(
            to: "Summarise this spending:\n\(facts)",
            generating: GeneratedSummary.self,
            options: Self.options
        )
        // The comparison is filled in by `SummaryService`, from the figures.
        return TransactionSummary(overview: response.content.overview, comparison: nil, hints: response.content.hints)
    }
}
