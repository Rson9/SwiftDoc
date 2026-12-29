import Foundation
import Observation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case chinese = "zh-Hans"

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        switch self {
        case .system:
            return L10n.isChinese ? "跟随系统" : "System Default"
        case .english:
            return "English"
        case .chinese:
            return "简体中文"
        }
    }
}

@MainActor
@Observable
public final class L10n {
    public static let shared = L10n()

    private static let storageKey = "SwiftDoc.AppLanguage.v1"

    public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.storageKey)
        }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: Self.storageKey),
           let saved = AppLanguage(rawValue: raw) {
            self.language = saved
        } else {
            self.language = .system
        }
    }

    public var resolvedIsChinese: Bool {
        switch language {
        case .english:
            return false
        case .chinese:
            return true
        case .system:
            return Locale.preferredLanguages.first?.hasPrefix("zh") == true
        }
    }

    public static var isChinese: Bool {
        shared.resolvedIsChinese
    }

    /// Returns localized string reactively for SwiftUI views observing `L10n.shared`.
    public static func t(_ en: String, _ zh: String) -> String {
        shared.resolvedIsChinese ? zh : en
    }
}
