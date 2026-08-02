//
//  Localization.swift
//  VELORA
//
//  Lightweight in-app bilingual layer (English / Spanish).
//
//  VELORA lets the user pick a language on the welcome screen, independently of
//  the device locale, so strings are resolved at runtime through `LanguageStore`
//  rather than through `.lproj` bundles. Adding a new language means adding one
//  case to `AppLanguage` and one extra argument to `T(...)` call sites, or moving
//  the table into a generated resource — the call sites do not change shape.
//

import SwiftUI

enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case english = "en"
    case spanish = "es"

    var nativeName: String {
        switch self {
        case .english: "English"
        case .spanish: "Español"
        }
    }

    var flagSymbol: String {
        switch self {
        case .english: "🇬🇧"
        case .spanish: "🇪🇸"
        }
    }

    /// Locale used for date and number formatting.
    var locale: Locale { Locale(identifier: rawValue) }
}

/// Observable holder for the active language. Reading `current` inside a SwiftUI
/// body registers the view for updates, so the whole UI re-renders on change.
@Observable
final class LanguageStore {
    static let shared = LanguageStore()

    private static let storageKey = "velora.language"

    var current: AppLanguage {
        didSet {
            guard current != oldValue else { return }
            UserDefaults.standard.set(current.rawValue, forKey: Self.storageKey)
        }
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.storageKey)
        if let saved, let language = AppLanguage(rawValue: saved) {
            current = language
        } else {
            // Fall back to the device language when the user has not chosen yet.
            let preferred = Locale.preferredLanguages.first ?? "en"
            current = preferred.hasPrefix("es") ? .spanish : .english
        }
    }

    func text(_ english: String, _ spanish: String) -> String {
        current == .english ? english : spanish
    }
}

/// Localized string helper. Usage: `T("Discover", "Descubrir")`.
func T(_ english: String, _ spanish: String) -> String {
    LanguageStore.shared.text(english, spanish)
}

