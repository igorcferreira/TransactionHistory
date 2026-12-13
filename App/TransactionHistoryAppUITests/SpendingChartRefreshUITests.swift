//
//  SpendingChartRefreshUITests.swift
//  TransactionHistoryAppUITests
//
//  Created by Igor Ferreira on 13/12/2026.
//

import UIKit
import XCTest

/// Verifies end to end that the spending chart reflects registered and edited transactions,
/// without navigating months or relaunching.
///
/// Two layouts are covered:
/// - **Tabbed (iPhone):** returning to the Spending tab re-runs its `.onAppear` and `.task`,
///   so these tests are end-to-end smoke tests; they pass even without live refresh.
/// - **Side-by-side (iPad, landscape):** the chart stays visible while transactions change,
///   so only the live-refresh content signature can update it. These are the regression tests.
/// Each test skips on the device family whose layout it does not cover.
///
/// The app runs on the seeded in-memory store. The current month's sample data has no
/// Travel or Generic spending, so totals in those categories come only from the test.
/// Notifications are out of scope: transactions are always created with a category,
/// which is the path that does not post a "set category" notification.
@MainActor
final class SpendingChartRefreshUITests: XCTestCase {

    private enum Constants {
        static let transactionName = "UITest Refresh"
        static let amount = "500"
        static let formattedAmount = "€500.00"
        static let timeout: TimeInterval = 5
    }

    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["IS_UI_TESTING"] = "1"
        app.launchArguments += [
            // Skip onboarding (read by @AppStorage from the arguments domain).
            "-hasCompletedOnboarding", "YES",
            // Euro default currency and "€" formatting, matching the seeded data.
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_IE"
        ]
        app.launch()
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        app = nil
    }

    // MARK: - Tabbed layout (iPhone)

    func testChartRefreshesWhenTransactionIsRegistered() throws {
        try requireTabbedLayout()

        // GIVEN the Spending tab is loaded, with no Travel spending this month
        openTab("Spending")
        XCTAssertFalse(categoryTotal(.travel).exists, "Seed data unexpectedly has Travel spending this month")

        // WHEN a Travel transaction is registered from the Transactions tab
        openTab("Transactions")
        createTransaction(category: "Travel")

        // THEN the Spending tab shows it without changing month
        openTab("Spending")
        assertTotal(.travel, equals: Constants.formattedAmount)
    }

    func testChartRefreshesWhenCategoryIsEdited() throws {
        try requireTabbedLayout()

        // GIVEN a Travel transaction shown on the loaded Spending tab
        openTab("Spending")
        openTab("Transactions")
        createTransaction(category: "Travel")
        openTab("Spending")
        assertTotal(.travel, equals: Constants.formattedAmount)
        XCTAssertFalse(categoryTotal(.generic).exists, "Seed data unexpectedly has Generic spending this month")

        // WHEN its category is changed to Generic on the detail screen
        openTab("Transactions")
        editCategory(of: Constants.transactionName, to: "Generic")

        // THEN the amount moves from Travel to Generic without changing month
        openTab("Spending")
        assertTotal(.generic, equals: Constants.formattedAmount)
        XCTAssertTrue(
            categoryTotal(.travel).waitForNonExistence(timeout: Constants.timeout),
            "Travel total should disappear after the category change"
        )
    }

    // MARK: - Side-by-side layout (iPad, landscape)

    func testVisibleChartRefreshesLiveWhenTransactionIsRegistered() throws {
        try requireSideBySideLayout()

        // GIVEN the chart is visible next to the transactions, with no Travel spending this month
        XCTAssertFalse(categoryTotal(.travel).exists, "Seed data unexpectedly has Travel spending this month")

        // WHEN a Travel transaction is registered from the transactions pane
        createTransaction(category: "Travel")

        // THEN the visible chart updates live
        assertTotal(.travel, equals: Constants.formattedAmount)
    }

    func testVisibleChartRefreshesLiveWhenCategoryIsEdited() throws {
        try requireSideBySideLayout()

        // GIVEN a Travel transaction shown on the visible chart
        createTransaction(category: "Travel")
        assertTotal(.travel, equals: Constants.formattedAmount)
        XCTAssertFalse(categoryTotal(.generic).exists, "Seed data unexpectedly has Generic spending this month")

        // WHEN its category is changed to Generic on the detail screen, while the chart stays visible
        editCategory(of: Constants.transactionName, to: "Generic")

        // THEN the amount moves from Travel to Generic live
        assertTotal(.generic, equals: Constants.formattedAmount)
        XCTAssertTrue(
            categoryTotal(.travel).waitForNonExistence(timeout: Constants.timeout),
            "Travel total should disappear after the category change"
        )
    }

    // MARK: - Layout

    /// Skips on iPad, where the app shows the side-by-side layout instead of tabs.
    private func requireTabbedLayout() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "Tabbed layout is covered on iPhone")
    }

    /// Rotates an iPad to landscape and checks both panes are shown; skips on iPhone.
    private func requireSideBySideLayout() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Side-by-side layout requires an iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(
            app.buttons["Add Transaction"].waitForExistence(timeout: Constants.timeout),
            "Transactions pane should be visible"
        )
        XCTAssertTrue(
            app.staticTexts["Spending by Category"].waitForExistence(timeout: Constants.timeout),
            "Spending pane should be visible at the same time"
        )
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Expected side-by-side panes, not tabs")
    }

    // MARK: - Helpers

    /// Category identifiers, matching `EntryCategory` case names used in accessibility identifiers.
    private enum Category: String {
        case travel
        case generic
    }

    private func categoryTotal(_ category: Category) -> XCUIElement {
        app.staticTexts["spendingChart.total.\(category.rawValue)"]
    }

    private func assertTotal(
        _ category: Category,
        equals expected: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let total = categoryTotal(category)
        XCTAssertTrue(
            total.waitForExistence(timeout: Constants.timeout),
            "Missing \(category.rawValue) total on the Spending tab",
            file: file,
            line: line
        )
        XCTAssertEqual(total.label, expected, file: file, line: line)
    }

    private func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: Constants.timeout), "Missing \(name) tab")
        tab.tap()
    }

    /// Fills and saves the "New Transaction" form with an explicit category.
    private func createTransaction(category: String) {
        let addButton = app.buttons["Add Transaction"]
        XCTAssertTrue(addButton.waitForExistence(timeout: Constants.timeout))
        addButton.tap()

        // Pick the category first, while no keyboard is shown.
        selectMenuOption(category, in: "Category")

        // Fill fields in on-screen order, closing the keyboard after each one. An open keyboard
        // scrolls the form, pushing other rows out of view (e.g. Amount, while typing the Card
        // on iPad), or covers the rows below the focused field.
        type(Constants.transactionName, into: app.textFields["Name"], submit: true)
        type("UITest Store", into: app.textFields["Merchant"], submit: true)
        // The decimal pad has no Return key, so it is closed with the keyboard's hide key instead.
        type(Constants.amount, into: app.textFields["0.00"], submit: false)
        dismissKeyboardIfNeeded()
        type("UITest Card", into: app.textFields["Card"], submit: true)

        let save = app.buttons["Save"]
        XCTAssertTrue(save.isEnabled, "Save should be enabled once the form is valid")
        save.tap()
        XCTAssertTrue(addButton.waitForExistence(timeout: Constants.timeout), "Form should dismiss after saving")
    }

    /// Opens a transaction's detail screen and changes its category.
    private func editCategory(of transactionName: String, to category: String) {
        let row = app.staticTexts[transactionName].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: Constants.timeout), "Missing transaction \(transactionName)")
        row.tap()

        app.buttons["Edit"].tap()
        selectMenuOption(category, in: "Category")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: Constants.timeout), "Edit should be saved")
    }

    /// Types into a text field. With `submit`, ends with Return, which also closes the keyboard.
    private func type(_ text: String, into field: XCUIElement, submit: Bool) {
        XCTAssertTrue(field.waitForExistence(timeout: Constants.timeout), "Missing field \(field)")
        field.tap()
        field.typeText(submit ? text + "\n" : text)
    }

    /// Closes the software keyboard with its hide key, when it has one (iPad keyboards do).
    ///
    /// The iPhone decimal pad has neither a hide nor a Return key; there the keyboard stays up,
    /// which is safe because the form is filled top to bottom and the next field is still visible.
    /// Swiping to dismiss is deliberately avoided: on a sheet it can dismiss the whole sheet.
    private func dismissKeyboardIfNeeded() {
        // The keyboard element can exist while laid out off screen (e.g. on iPad simulators),
        // so act only when its hide key can actually be tapped.
        let hideKey = app.keyboards.firstMatch.buttons["Hide keyboard"]
        guard hideKey.exists, hideKey.isHittable else { return }
        hideKey.tap()
        // A hidden keyboard may stay in the hierarchy, so wait for it to stop being tappable.
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == false"), object: hideKey)
        XCTAssertEqual(XCTWaiter().wait(for: [hidden], timeout: Constants.timeout), .completed, "Keyboard should hide")
    }

    /// Selects an option from a menu-style SwiftUI `Picker`.
    /// The picker's accessibility label combines its title and current value (e.g. "Category, Generic").
    private func selectMenuOption(_ option: String, in pickerLabel: String) {
        dismissKeyboardIfNeeded()
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", pickerLabel)).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: Constants.timeout), "Missing \(pickerLabel) picker")
        picker.tap()

        let choice = app.buttons[option].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: Constants.timeout), "Missing \(option) option")
        choice.tap()
    }
}
