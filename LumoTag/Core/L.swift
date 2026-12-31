import Foundation
import SwiftUI

/// Babylon v3: two fixed languages (English + Arabic). Any other system language falls back to English.
enum Lang: String, Codable, CaseIterable, Identifiable {
    case system, en, ar
    var id: String { rawValue }
}

enum L {
    /// The language the UI is drawn in right now (resolved from the setting).
    static var current: Lang = resolve(.system)
    static var isAR: Bool { current == .ar }
    static var layout: LayoutDirection { isAR ? .rightToLeft : .leftToRight }

    static func resolve(_ setting: Lang, preferred: [String] = Locale.preferredLanguages) -> Lang {
        switch setting {
        case .en: return .en
        case .ar: return .ar
        case .system:
            let first = preferred.first?.lowercased() ?? "en"
            return first.hasPrefix("ar") ? .ar : .en
        }
    }
}

/// English / Arabic text pair. Every visible string in the game goes through this.
@inline(__always) func T(_ en: String, _ ar: String) -> String { L.isAR ? ar : en }

extension Int {
    /// 1,250 style (Western digits in both languages, like the mockups).
    var grouped: String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: self)) ?? String(self)
    }
}
