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

/// `SummaryEngine` backed by Apple's on-device `SystemLanguageModel` (FoundationModels).
struct FoundationModelsSummaryEngine: SummaryEngine {
    private static let instructions = """
        You are a friendly personal finance assistant inside a spending tracker app.
        Summarise the user's spending using ONLY the facts provided.
        Quote amounts and percentages exactly as written; never calculate or invent numbers.
        Never add amounts in different currencies together.
        Keep the tone positive and non-judgemental, and address the user as "you".
        """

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
            generating: TransactionSummary.self
        )
        return response.content
    }
}
