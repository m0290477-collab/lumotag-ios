import Foundation
import SwiftUI

/// Babylon v3 languages. Build 38 (owner 11:06 PST): the 16 languages of build 27 are back. English and Arabic are
/// written in code (`T(en, ar)`); the 14 others come from Resources/tr38.json (hand-checked glossary + offline machine
/// translation kept only where it passed the build-27 filters), keyed by the English text. Anything missing = English.
enum Lang: String, Codable, CaseIterable, Identifiable {
    case system, en, ar
    case id, ja, ru, de, fr, it
    case zhHans = "zh-Hans", zhHant = "zh-Hant"
    case ko, vi, pl, ms, ur, bn
    var id: String { rawValue }
    /// Right-to-left scripts (Arabic, Urdu).
    var isRTL: Bool { self == .ar || self == .ur }
    /// Every language a player can pick (the "system" entry follows the phone).
    static var picks: [Lang] { allCases.filter { $0 != .system } }
    /// The language's own name.
    var label: String {
        switch self {
        case .system: return "System"
        case .en: return "English"
        case .ar: return "العربية"
        case .id: return "Bahasa Indonesia"
        case .ja: return "日本語"
        case .ru: return "Русский"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .it: return "Italiano"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .ko: return "한국어"
        case .vi: return "Tiếng Việt"
        case .pl: return "Polski"
        case .ms: return "Bahasa Melayu"
        case .ur: return "اردو"
        case .bn: return "বাংলা"
        }
    }
    /// English name (second line in the picker).
    var englishName: String {
        switch self {
        case .system: return "Phone language"
        case .en: return "English"
        case .ar: return "Arabic"
        case .id: return "Indonesian"
        case .ja: return "Japanese"
        case .ru: return "Russian"
        case .de: return "German"
        case .fr: return "French"
        case .it: return "Italian"
        case .zhHans: return "Chinese (Simplified)"
        case .zhHant: return "Chinese (Traditional)"
        case .ko: return "Korean"
        case .vi: return "Vietnamese"
        case .pl: return "Polish"
        case .ms: return "Malay"
        case .ur: return "Urdu"
        case .bn: return "Bengali"
        }
    }
    /// Voice for spoken callouts.
    var voiceCode: String {
        switch self {
        case .ar: return "ar-SA"
        case .system, .en: return "en-US"
        case .zhHans: return "zh-CN"
        case .zhHant: return "zh-TW"
        case .id: return "id-ID"
        case .ja: return "ja-JP"
        case .ru: return "ru-RU"
        case .de: return "de-DE"
        case .fr: return "fr-FR"
        case .it: return "it-IT"
        case .ko: return "ko-KR"
        case .vi: return "vi-VN"
        case .pl: return "pl-PL"
        case .ms: return "ms-MY"
        case .ur: return "ur-PK"
        case .bn: return "bn-IN"
        }
    }
}

enum L {
    /// The language the UI is drawn in right now (resolved from the setting).
    static var current: Lang = resolve(.system)
    static var isAR: Bool { current == .ar }
    static var isRTL: Bool { current.isRTL }
    static var layout: LayoutDirection { current.isRTL ? .rightToLeft : .leftToRight }

    static func resolve(_ setting: Lang, preferred: [String] = Locale.preferredLanguages) -> Lang {
        setting == .system ? match(preferred) : setting
    }

    /// The phone's first preferred language we ship, else English.
    static func match(_ preferred: [String]) -> Lang {
        for p in preferred {
            let lp = p.lowercased()
            if lp.hasPrefix("zh") {
                if lp.contains("hant") || lp.contains("-tw") || lp.contains("-hk") || lp.contains("-mo") { return .zhHant }
                return .zhHans
            }
            if lp.hasPrefix("in") { return .id }
            let code = String(lp.split(separator: "-").first ?? Substring(lp))
            if let l = Lang(rawValue: code), l != .system { return l }
        }
        return .en
    }

    /// [language code: [English text: translation]] for the 14 added languages.
    static let extra: [String: [String: String]] = {
        guard let u = Bundle.main.url(forResource: "tr38", withExtension: "json"), let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode([String: [String: String]].self, from: d) else { return [:] }
        return m
    }()

    /// The English text in the current added language, or the English itself.
    static func tr(_ english: String) -> String {
        guard current != .en, current != .ar, current != .system, let t = extra[current.rawValue]?[english], !t.isEmpty else { return english }
        return t
    }

    static func translated(_ english: String, in l: Lang) -> Bool { extra[l.rawValue]?[english].map { !$0.isEmpty } ?? false }
}

/// English / Arabic text pair. Every visible string in the game goes through this; the 14 other languages look the
/// English up in tr38.json.
func T(_ en: String, _ ar: String) -> String {
    switch L.current {
    case .ar: return ar
    case .en, .system: return en
    default: return L.tr(en)
    }
}

extension Int {
    /// 1,250 style (Western digits in every language, like the mockups).
    var grouped: String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: self)) ?? String(self)
    }
}
