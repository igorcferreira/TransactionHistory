//
//  EntryCategory.swift
//  TransactionHistory
//
//  Created by Igor Ferreira on 17/03/2026.
//
import Foundation

nonisolated
public enum EntryCategory: String, Codable, CaseIterable, Sendable {
    case generic = "Generic"
    /// Coffee shops & breakfast.
    case coffee = "Coffee"
    /// Lunch food or similar.
    case lunch = "Lunch"
    /// Dinner and weekend eating out.
    /// Keeps the legacy "Food & Drink" raw value so previously persisted transactions
    /// and Apple Wallet automations (via `CreateTransactionIntent`) resolve to this case.
    case eatingOut = "Food & Drink"
    /// Pub / club drinks.
    case drinks = "Drinks"
    /// House food shopping (groceries).
    case food = "Food"
    case shopping = "Shopping"
    case travel = "Travel"
    case services = "Services"
    case entertrainment = "Entertrainment"
    case health = "Health"
    case transport = "Transport"
}

extension EntryCategory {
    /// User-facing, localisable name for the category.
    /// Decoupled from `rawValue`, which is a persistence/intent identifier and may hold legacy values.
    var displayName: LocalizedStringResource {
        switch self {
        case .eatingOut: "Eating Out"
        case .food: "Groceries"
        default: LocalizedStringResource(stringLiteral: rawValue.capitalized)
        }
    }
}
