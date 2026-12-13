//
//  GetTransactionsSummaryIntent.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 13/12/2026.
//
import AppIntents
import Foundation
import Logging
import SwiftData

/// Siri / Shortcuts entry point that summarises spending for a given interval,
/// using Apple's on-device FoundationModels.
struct GetTransactionsSummaryIntent: AppIntent, Sendable {
    private enum Constants: Sendable {
        static let loggerLabel = "intent.gettransactionsummary"
    }

    static let title: LocalizedStringResource = "Get Transactions Summary"
    static let description = IntentDescription(
        "Summarises your spending for a period, compares it with the previous one and suggests hints."
    )
    static let supportedModes: IntentModes = .background

    private let container: ModelContainer
    private let summaryService: SummaryService
    private let logger: Logger

    @Parameter(
        title: "Interval",
        default: SummaryInterval.lastMonth,
        requestValueDialog: "Which interval should be summarised?"
    )
    var interval: SummaryInterval

    init(
        container: ModelContainer,
        summaryService: SummaryService = SummaryService(),
        logger: Logger = AppLogger.makeLogger(label: Constants.loggerLabel)
    ) {
        self.container = container
        self.summaryService = summaryService
        self.logger = logger
    }

    init() {
        self.init(container: DataStorage().sharedModelContainer)
    }

    func perform() async throws -> some ReturnsValue<String> & ProvidesDialog {
        let text = try await summaryText()
        return .result(value: text, dialog: "\(text)")
    }

    /// Builds the plain-text summary for the selected interval.
    /// Errors are `SummaryServiceError`, whose descriptions are shown to the user by Siri / Shortcuts.
    func summaryText() async throws(SummaryServiceError) -> String {
        logger.info("Performing transaction summary intent", metadata: ["interval": "\(interval.rawValue)"])
        do {
            let summary = try await summaryService.createSummary(interval, container: container)
            return summary.plainText
        } catch {
            logger.warning(
                "Transaction summary intent failed",
                metadata: ["interval": "\(interval.rawValue)", "error": "\(error)"]
            )
            throw error
        }
    }
}
