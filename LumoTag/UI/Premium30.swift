import SwiftUI

/// Build 30 visual direction (owner 2026-12-29: "I don't like the design of the whole game", it felt like a cartoon).
/// A premium AAA mobile-shooter look over theme 7's desert-sunset ziggurat: near-black charcoal panels with a thin
/// hairline instead of bronze frames and glows, tight corners, SF Pro (condensed bold titles, calmer body weights),
/// ONE signal-amber accent instead of teal / magenta / lime, no drifting particles and no animated film grain.
enum Premium30 {
    static let radius: CGFloat = 6
    static let panelFill = LinearGradient(colors: [Color(hex: 0x1A1815).opacity(0.90), Color(hex: 0x0D0C0B).opacity(0.93)], startPoint: .top, endPoint: .bottom)
    static let hairline = Color.white.opacity(0.11)
    static let accent = Color(hex: 0xE8A93E)

    /// Calmer weights: black / heavy read as toy titles at menu sizes.
    static func weight(_ w: Font.Weight) -> Font.Weight {
        switch w {
        case .black, .heavy: return .bold
        case .bold: return .semibold
        default: return w
        }
    }

    /// Corner radius used by the redesign for a radius an older screen asked for (tight, never bubbly).
    static func corner(_ r: CGFloat) -> CGFloat { r <= 4 ? r : (r <= 9 ? 4 : 6) }
}
