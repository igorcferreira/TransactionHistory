//
//  SummaryCache.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation

/// In-memory, least-recently-used cache of generated summaries.
///
/// Entries are keyed by the *facts* sent to the model (period name + statistics), not by
/// the transactions themselves: unchanged data reuses the summary, while any change that
/// affects the figures produces a different key and triggers a new generation.
/// Nothing is persisted; the cache lives for the process lifetime.
actor SummaryCache {
    struct Key: Hashable, Sendable {
        let periodName: String
        let statistics: SpendingStatistics
    }

    /// Process-wide cache, shared by the chart and the Siri / Shortcuts intent.
    static let shared = SummaryCache()

    private let capacity: Int
    private var entries: [Key: TransactionSummary] = [:]
    /// Keys from least to most recently used, for eviction.
    private var usage: [Key] = []

    init(capacity: Int = 24) {
        self.capacity = max(1, capacity)
    }

    var count: Int {
        entries.count
    }

    /// Returns the cached summary for `key`, marking it as recently used.
    func summary(for key: Key) -> TransactionSummary? {
        guard let summary = entries[key] else { return nil }
        touch(key)
        return summary
    }

    /// Stores `summary`, evicting the least recently used entry when full.
    func store(_ summary: TransactionSummary, for key: Key) {
        entries[key] = summary
        touch(key)
        while usage.count > capacity {
            entries[usage.removeFirst()] = nil
        }
    }

    func removeAll() {
        entries.removeAll()
        usage.removeAll()
    }

    // MARK: - Private

    private func touch(_ key: Key) {
        usage.removeAll { $0 == key }
        usage.append(key)
    }
}
