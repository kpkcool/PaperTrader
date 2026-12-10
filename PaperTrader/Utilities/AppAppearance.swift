//
//  AppAppearance.swift
//  PaperTrader
//

import SwiftUI

/// The user's choice of light or dark mode, picked in Settings.
/// Saved in UserDefaults through `@AppStorage`, so it is kept across launches.
/// It is a display preference, not account data, so it does not belong in the SwiftData store.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    /// The UserDefaults key. The app root and Settings both read it, so a change applies at once.
    static let storageKey = "appearance"

    /// Dark by default, like most trading apps: the candles and buy/sell colors stand out more.
    /// Used until the user picks something else in Settings.
    static let defaultValue: AppAppearance = .dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: L10n.Appearance.system
        case .light: L10n.Appearance.light
        case .dark: L10n.Appearance.dark
        }
    }

    /// `nil` means "follow the system setting".
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
