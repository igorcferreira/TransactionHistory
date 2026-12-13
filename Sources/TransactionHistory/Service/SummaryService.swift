//
//  SummaryService.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import Logging
import Metrics
import SwiftData

/// Typed, user-facing failures when creating a spending summary.
enum SummaryServiceError: LocalizedError, Equatable {
    case unavailable
    case noTransactions
    case fetchFailed
    case generationFailed

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Spending summaries require Apple Intelligence, which is not available on this device."
        case .noTransactions:
            return "There are no transactions in this period to summarise."
        case .fetchFailed:
            return "Unable to load transactions. Please try again."
        case .generationFailed:
            return "Unable to create a spending summary right now. Please try again later."
        }
    }
}

/// Creates spending summaries: fetches transactions, computes statistics in code,
/// and asks a `SummaryEngine` (Apple's on-device model by default) to describe them.
/// Generated summaries are cached, so unchanged data is never summarised twice.
struct SummaryService: Sendable {
    private static let successCounter = AppMetrics.makeCounter(label: "summary.created")
    private static let cacheHitCounter = AppMetrics.makeCounter(label: "summary.cache.hit")
    private static let failureCounter = AppMetrics.makeCounter(label: "summary.failed")

    private let engine: any SummaryEngine
    private let cache: SummaryCache
    private let logger: Logger

    init(
        engine: any SummaryEngine = FoundationModelsSummaryEngine(),
        cache: SummaryCache = .shared,
        logger: Logger = AppLogger.makeLogger(label: "service.summary")
    ) {
        self.engine = engine
        self.cache = cache
        self.logger = logger
    }

    /// Whether summaries can be generated on this device.
    var isAvailable: Bool {
        engine.isAvailable
    }

    /// Summarises a predefined calendar interval (used by the Shortcuts / Siri intent),
    /// in the most used currency.
    func createSummary(
        _ interval: SummaryInterval,
        container: ModelContainer,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async throws(SummaryServiceError) -> TransactionSummary {
        try await createSummary(
            period: interval.period(relativeTo: now, calendar: calendar),
            periodName: String(localized: interval.displayName),
            container: container
        )
    }

    /// Summarises the transactions in `period.current`, compared with `period.previous` when set.
    /// Only `currency` is summarised (the most used one when `nil`), so currencies are never mixed.
    func createSummary(
        period: SummaryPeriod,
        periodName: String,
        container: ModelContainer,
        currency: String? = nil
    ) async throws(SummaryServiceError) -> TransactionSummary {
        // Check availability first, to avoid fetching data that cannot be used.
        guard isAvailable else {
            logger.info("Skipping summary because the language model is unavailable")
            throw .unavailable
        }
        let statistics = try await statistics(for: period, container: container, currency: currency)
        return try await createSummary(statistics: statistics, periodName: periodName)
    }

    /// Fetches the period's transactions and computes their statistics for a single currency
    /// (`currency`, or the most used one when `nil` or absent).
    func statistics(
        for period: SummaryPeriod,
        container: ModelContainer,
        currency: String? = nil,
        now: Date = Date()
    ) async throws(SummaryServiceError) -> SpendingStatistics {
        let storage = DataStorage(container: container)
        let current = try fetch(in: period.current, from: storage)
        let previous = try period.previous.map { interval throws(SummaryServiceError) in
            try fetch(in: interval, from: storage)
        }
        return SpendingStatistics(
            current: current,
            previous: previous,
            isInProgress: period.current?.contains(now) ?? false
        )
        .focused(on: currency)
    }

    /// Returns a previously generated summary for these exact facts, without generating one.
    func cachedSummary(statistics: SpendingStatistics, periodName: String) async -> TransactionSummary? {
        await cache.summary(for: SummaryCache.Key(periodName: periodName, statistics: statistics))
    }

    /// Returns the summary for already computed statistics, generating it only on a cache miss.
    func createSummary(
        statistics: SpendingStatistics,
        periodName: String
    ) async throws(SummaryServiceError) -> TransactionSummary {
        guard isAvailable else { throw .unavailable }
        guard !statistics.isEmpty else { throw .noTransactions }

        let key = SummaryCache.Key(periodName: periodName, statistics: statistics)
        if let cached = await cache.summary(for: key) {
            Self.cacheHitCounter.increment()
            logger.debug("Reused cached spending summary")
            return cached
        }

        let summary = try await generate(statistics: statistics, periodName: periodName)
            .grounded(in: statistics)
        // Only successful generations are cached, so failures are retried next time.
        await cache.store(summary, for: key)
        return summary
    }

    // MARK: - Private

    private func generate(
        statistics: SpendingStatistics,
        periodName: String
    ) async throws(SummaryServiceError) -> TransactionSummary {
        do {
            let summary = try await engine.summarise(facts: statistics.promptDescription(periodName: periodName))
            Self.successCounter.increment()
            logger.info("Created spending summary", metadata: ["currencies": "\(statistics.currencies.count)"])
            return summary
        } catch {
            Self.failureCounter.increment()
            logger.error("Failed to generate spending summary", metadata: ["error": "\(error)"])
            throw .generationFailed
        }
    }

    private func fetch(
        in interval: DateInterval?,
        from storage: DataStorage
    ) throws(SummaryServiceError) -> [TransactionSnapshot] {
        do {
            return try storage.snapshots(in: interval)
        } catch {
            logger.error("Failed to fetch transactions for summary")
            throw .fetchFailed
        }
    }
}
