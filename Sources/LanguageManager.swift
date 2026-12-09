import SwiftUI
import AppKit
import Combine

// MARK: - App Language Enum (Vietnamese / English / Simplified Chinese)

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case vi = "vi"
    case en = "en"
    case zh = "zh"

    public var id: String { rawValue }

    public var code: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .vi: return "VI"
        case .en: return "EN"
        case .zh: return "中文"
        }
    }

    public var displayName: String {
        switch self {
        case .vi: return "Tiếng Việt"
        case .en: return "English"
        case .zh: return "简体中文"
        }
    }
}

// MARK: - Language Manager

public class LanguageManager: ObservableObject {
    public static let shared = LanguageManager()

    private let storageKey = "hypermac_app_language"

    @Published public var currentLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: storageKey)
        }
    }

    private init() {
        if let saved = UserDefaults.standard.string(forKey: storageKey),
           let lang = AppLanguage(rawValue: saved) {
            self.currentLanguage = lang
        } else {
            self.currentLanguage = .vi
        }
    }

    public var nextLanguage: AppLanguage {
        switch currentLanguage {
        case .vi: return .en
        case .en: return .zh
        case .zh: return .vi
        }
    }

    public func switchLanguage(to language: AppLanguage) {
        currentLanguage = language
    }

    public func toggleLanguage() {
        currentLanguage = nextLanguage
    }

    /// Chuyển nhanh ngôn ngữ (VI ➔ EN ➔ 中文) ngay trong popover.
    public func promptLanguageSwitch() {
        toggleLanguage()
    }
}

// MARK: - Global Trilingual Localization Helpers (VI / EN / 中文)

@inline(__always)
public func tr(_ vi: String, _ en: String, _ zh: String) -> String {
    switch LanguageManager.shared.currentLanguage {
    case .vi: return vi
    case .en: return en
    case .zh: return zh
    }
}

@inline(__always)
public func tr(_ vi: String, _ en: String) -> String {
    switch LanguageManager.shared.currentLanguage {
    case .vi:
        return vi
    case .en:
        return en
    case .zh:
        return LocalizationZH.translate(en)
    }
}
