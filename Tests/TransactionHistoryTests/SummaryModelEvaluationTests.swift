//
//  SummaryModelEvaluationTests.swift
//  TransactionHistory
//
//  Opt-in evaluation of the real on-device model. Not part of the regular suite:
//  runs only with RUN_SUMMARY_EVAL=1 (pass TEST_RUNNER_RUN_SUMMARY_EVAL=1 to xcodebuild).
//
import Foundation
import FoundationModels
import Testing
@testable import TransactionHistory

@Suite(
    "Summary model evaluation",
    .enabled(if: ProcessInfo.processInfo.environment["RUN_SUMMARY_EVAL"] == "1"),
    .serialized
)
struct SummaryModelEvaluationTests {

    private struct Scenario {
        let name: String
        let periodName: String
        let current: [TransactionSnapshot]
        let previous: [TransactionSnapshot]?
        var isInProgress = false
    }

    private static func entry(
        _ amount: Double,
        _ category: EntryCategory,
        _ merchant: String,
        currency: String = "EUR"
    ) -> TransactionSnapshot {
        TransactionSnapshot(currency: currency, amount: amount, merchant: merchant, category: category)
    }

    private static let scenarios: [Scenario] = [
        Scenario(
            name: "Typical month, spending up, eating out grew",
            periodName: "November 2026",
            current: [
                entry(67.40, .food, "Grocery Mart"), entry(53.20, .food, "Grocery Mart"),
                entry(42.00, .eatingOut, "Bistro Chez"), entry(55.00, .eatingOut, "Sushi Zen"),
                entry(38.50, .eatingOut, "Pizza Roma"), entry(4.50, .coffee, "Coffee Corner"),
                entry(4.50, .coffee, "Coffee Corner"), entry(3.90, .coffee, "Coffee Corner"),
                entry(4.20, .coffee, "Bean Bar"), entry(35.00, .transport, "City Transit"),
                entry(89.99, .shopping, "TechStore")
            ],
            previous: [
                entry(70.10, .food, "Grocery Mart"), entry(42.00, .eatingOut, "Bistro Chez"),
                entry(4.50, .coffee, "Coffee Corner"), entry(35.00, .transport, "City Transit"),
                entry(28.50, .shopping, "Book Haven")
            ]
        ),
        Scenario(
            name: "Spending down, frequent small coffee purchases",
            periodName: "Last week",
            current: [
                entry(3.80, .coffee, "Bean Bar"), entry(3.80, .coffee, "Bean Bar"),
                entry(3.80, .coffee, "Bean Bar"), entry(3.80, .coffee, "Bean Bar"),
                entry(3.80, .coffee, "Bean Bar"), entry(12.50, .lunch, "Deli Express"),
                entry(25.00, .transport, "City Transit")
            ],
            previous: [
                entry(120.00, .travel, "Rail Europe"), entry(3.80, .coffee, "Bean Bar"),
                entry(48.00, .eatingOut, "Bistro Chez"), entry(25.00, .transport, "City Transit")
            ]
        ),
        Scenario(
            name: "All time, no previous period",
            periodName: "All time",
            current: [
                entry(210.00, .travel, "AirEurope"), entry(120.00, .travel, "Central Hotel"),
                entry(80.00, .health, "Dental Care"), entry(48.30, .food, "Grocery Mart"),
                entry(13.99, .services, "StreamNow"), entry(9.99, .services, "CloudSync")
            ],
            previous: nil
        ),
        Scenario(
            name: "Two currencies (must not be added together)",
            periodName: "October 2026",
            current: [
                entry(45.00, .food, "Grocery Mart"), entry(30.00, .eatingOut, "Bistro Chez"),
                entry(22.00, .drinks, "The Crown", currency: "GBP"),
                entry(18.00, .drinks, "The Crown", currency: "GBP"),
                entry(60.00, .travel, "National Rail", currency: "GBP")
            ],
            previous: [
                entry(50.00, .food, "Grocery Mart"),
                entry(15.00, .drinks, "The Crown", currency: "GBP")
            ]
        ),
        Scenario(
            name: "Single small transaction",
            periodName: "Last week",
            current: [entry(4.50, .coffee, "Coffee Corner")],
            previous: []
        ),
        Scenario(
            name: "Current month in progress, lower than last month so far",
            periodName: "December 2026",
            current: [
                entry(45.00, .food, "Grocery Mart"), entry(4.50, .coffee, "Coffee Corner"),
                entry(4.50, .coffee, "Coffee Corner"), entry(4.50, .coffee, "Coffee Corner"),
                entry(35.00, .transport, "City Transit")
            ],
            previous: [
                entry(130.00, .food, "Grocery Mart"), entry(90.00, .eatingOut, "Bistro Chez"),
                entry(9.00, .coffee, "Coffee Corner"), entry(35.00, .transport, "City Transit")
            ],
            isInProgress: true
        )
    ]

    @Test("print real model summaries for review")
    func evaluate() async {
        let model = SystemLanguageModel.default
        print("EVAL availability: \(model.availability)")
        guard model.isAvailable else { return }

        let service = SummaryService(engine: FoundationModelsSummaryEngine(), cache: SummaryCache())
        let locale = Locale(identifier: "en_IE")

        // Warm-up: the first request in the simulator can fail while the model loads; discard it.
        let warmUp = SpendingStatistics(current: [Self.entry(1, .generic, "Warm-up")], previous: nil)
        _ = try? await service.createSummary(statistics: warmUp, periodName: "Warm-up")

        for scenario in Self.scenarios {
            // Mirror production: one currency per summary (the most used one).
            let statistics = SpendingStatistics(
                current: scenario.current,
                previous: scenario.previous,
                isInProgress: scenario.isInProgress
            )
            .focused(on: nil)
            print("EVAL ===== \(scenario.name)")
            print("EVAL --- facts:\n\(statistics.promptDescription(periodName: scenario.periodName, locale: locale))")
            let start = ContinuousClock.now
            do {
                let summary = try await service.createSummary(statistics: statistics, periodName: scenario.periodName)
                print("EVAL --- output (\(ContinuousClock.now - start)):\n\(summary.plainText)")
            } catch {
                print("EVAL --- error: \(error) — \(error.localizedDescription)")
            }
        }
    }
}
