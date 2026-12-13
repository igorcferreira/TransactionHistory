//
//  SummaryCacheTests.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import Foundation
import Testing
@testable import TransactionHistory

@Suite("SummaryCache")
struct SummaryCacheTests {

    private static func key(_ periodName: String, amount: Double = 10) -> SummaryCache.Key {
        let entry = TransactionSnapshot(currency: "EUR", amount: amount, merchant: "Cafe", category: .coffee)
        return SummaryCache.Key(
            periodName: periodName,
            statistics: SpendingStatistics(current: [entry], previous: nil)
        )
    }

    private static func summary(_ overview: String) -> TransactionSummary {
        TransactionSummary(overview: overview, comparison: nil, hints: ["Hint"])
    }

    @Test("stored summaries are returned for an equal key")
    func storeAndRetrieve() async {
        // GIVEN a cache with one summary
        let cache = SummaryCache()
        await cache.store(Self.summary("A"), for: Self.key("March"))

        // WHEN looking up an equal key
        let cached = await cache.summary(for: Self.key("March"))

        // THEN the stored summary is returned
        #expect(cached == Self.summary("A"))
    }

    @Test("different period names or figures miss the cache")
    func differentKeysMiss() async {
        // GIVEN a cache with one summary
        let cache = SummaryCache()
        await cache.store(Self.summary("A"), for: Self.key("March"))

        // WHEN looking up a different period or different figures
        let otherPeriod = await cache.summary(for: Self.key("April"))
        let otherFigures = await cache.summary(for: Self.key("March", amount: 11))

        // THEN nothing is returned
        #expect(otherPeriod == nil)
        #expect(otherFigures == nil)
    }

    @Test("the least recently used entry is evicted when full")
    func evictsLeastRecentlyUsed() async {
        // GIVEN a full cache of two entries where "March" was used most recently
        let cache = SummaryCache(capacity: 2)
        await cache.store(Self.summary("A"), for: Self.key("March"))
        await cache.store(Self.summary("B"), for: Self.key("April"))
        _ = await cache.summary(for: Self.key("March"))

        // WHEN storing a third entry
        await cache.store(Self.summary("C"), for: Self.key("May"))

        // THEN "April" is evicted and the others remain
        #expect(await cache.count == 2)
        #expect(await cache.summary(for: Self.key("April")) == nil)
        #expect(await cache.summary(for: Self.key("March")) == Self.summary("A"))
        #expect(await cache.summary(for: Self.key("May")) == Self.summary("C"))
    }

    @Test("removeAll empties the cache")
    func removeAll() async {
        // GIVEN a cache with an entry
        let cache = SummaryCache()
        await cache.store(Self.summary("A"), for: Self.key("March"))

        // WHEN clearing it
        await cache.removeAll()

        // THEN it is empty
        #expect(await cache.count == 0)
    }
}
