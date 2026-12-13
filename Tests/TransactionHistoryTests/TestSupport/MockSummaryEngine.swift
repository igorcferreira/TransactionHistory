//
//  MockSummaryEngine.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import Synchronization
@testable import TransactionHistory

/// Deterministic `SummaryEngine` for tests, so no Apple Intelligence is needed.
struct MockSummaryEngine: SummaryEngine {
    struct GenerationError: Error {}

    /// Thread-safe record of the facts sent to the engine.
    final class Recorder: Sendable {
        private let storage = Mutex<[String]>([])

        var facts: [String] {
            storage.withLock { $0 }
        }

        func record(_ facts: String) {
            storage.withLock { $0.append(facts) }
        }
    }

    static let sampleSummary = TransactionSummary(
        overview: "You spent €30.00, mostly on coffee.",
        comparison: "That is up 50% on the previous period.",
        hints: ["Try brewing coffee at home."]
    )

    var isAvailable: Bool = true
    var result: Result<TransactionSummary, GenerationError> = .success(Self.sampleSummary)
    let recorder = Recorder()

    func summarise(facts: String) async throws -> TransactionSummary {
        recorder.record(facts)
        return try result.get()
    }
}

extension SummaryService {
    /// Service with a fresh cache, so tests never share generated summaries.
    static func isolated(_ engine: MockSummaryEngine = MockSummaryEngine()) -> SummaryService {
        SummaryService(engine: engine, cache: SummaryCache())
    }
}
