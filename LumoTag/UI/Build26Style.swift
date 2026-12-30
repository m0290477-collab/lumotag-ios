import SwiftUI
import UIKit

// Build 26 visual pass (owner 2026-12-27: "only the modes look nice"). Every menu now uses the mode key-art look:
// a deep-space portal backdrop (same renderer and palette as the mode art, one colour per screen), dark glass panels
// with a thin light edge, uppercase italic display titles, capsule chips, one accent per screen. Weapons are shown as
// key-art pictures on a portal stage (Resources/MenuArt, rendered offline from the game's own gear designs).

enum MenuArt26 {
    private static var cache: [String: UIImage] = [:]
    static func ui(_ name: String) -> UIImage? {
        if let c = cache[name] { return c }
        guard let u = Bundle.main.url(forResource: name, withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path) else { return nil }
        cache[name] = i
        return i
    }
    /// The key-art picture of a weapon (its own gear design).
}

/// Which portal colour the menus show (set by the top bar and by sheets such as Settings).
final class PortalScene: ObservableObject {
    static let shared = PortalScene()
    @Published var scene: String = "home"
    static func accent(_ scene: String) -> Color {
        // build 29 theme: teal energy for the main screens, warm amber / gold for shopping
        switch scene {
        case "store": return Color(hex: Sunset29.amber)
        case "standings": return Color(hex: Sunset29.gold)
        default: return Color(hex: Sunset29.teal)
        }
    }
}

/// The deep-space portal backdrop behind every menu. A still picture (cheap: no per-frame drawing), with a slow
/// breathing glow only when motion is allowed and Battery saver is off.
struct PortalBackdrop: View {
    var scene: String
    var animated = true
    var body: some View {
        // build 29: theme 7 "desert sunset ziggurat" (owner's pick) behind every menu
        SunsetBackdrop29(scene: scene, animated: animated)
    }
}

/// Dark glass card used inside panels (rows, groups, tiles).
struct Glass26: ViewModifier {
    var radius: CGFloat = 12
    var tint: Color? = nil
    var selected = false
    func body(content: Content) -> some View {
        content
            // build 33: a black stone tile with an engraved gold hairline; selected = brighter gold rim + faint gold wash
            .background(
                ChamferRect33(cut: min(5, max(3, radius * 0.4))).fill(Obsidian33.tileFill)
                    .overlay(ChamferRect33(cut: min(5, max(3, radius * 0.4))).fill(Color(hex: Obsidian33.gold).opacity(selected ? 0.10 : 0)))
            )
            .overlay(
                ChamferRect33(cut: min(5, max(3, radius * 0.4)))
                    .strokeBorder(selected ? (tint ?? Theme.cyan).opacity(0.9) : Premium30.hairline, lineWidth: selected ? 1.2 : 1)
            )
    }
}

extension View {
    func glass26(radius: CGFloat = 12, tint: Color? = nil, selected: Bool = false) -> some View {
        modifier(Glass26(radius: radius, tint: tint, selected: selected))
    }
}

/// Uppercase section caption with a short light rule (mode-screen style).
struct Caption26: View {
    var text: String
    var tint: Color = Theme.cyan
    var body: some View {
        HStack(spacing: 6) {
            Rectangle().fill(tint).frame(width: 12, height: 2)
            Text(text.uppercased()).font(Theme.body(MenuMetrics.caption, .black)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// A weapon's key-art picture (portal stage). Falls back to the small gear thumbnail.
struct GearArt: View {
    var blaster: Blaster
    var body: some View {
        // build 29: the weapon's own design on a warm stage that sits on the sunset backdrop (the old key-art pictures
        // had a purple space background)
        GeometryReader { g in
            ZStack {
                // build 33: black stone stage with a warm gold pool of light (b29: warm brown + teal pool)
                LinearGradient(colors: [Color(hex: 0x16161A).opacity(0.75), Color(hex: 0x070708).opacity(0.9)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: Obsidian33.gold).opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.55), startRadius: 4, endRadius: max(g.size.width, g.size.height) * 0.5)
                Ellipse().fill(RadialGradient(colors: [Color(hex: Sunset29.teal).opacity(0.45), .clear], center: .center, startRadius: 2, endRadius: g.size.width * 0.3))
                    .frame(width: g.size.width * 0.6, height: g.size.height * 0.12).position(x: g.size.width / 2, y: g.size.height * 0.8)
                StageArt29(blaster: blaster, skin: nil)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }
}

/// Top-bar tab: text with a glowing underline when selected (like the mode category tabs).
struct TopTab26: View {
    var title: String
    var selected: Bool
    var tint: Color
    var body: some View {
        VStack(spacing: 3) {
            // build 33: serif capitals, gold when selected, a thin gold rule with a small diamond
            Text(title.uppercased())
                .font(Obsidian33.serif(MenuMetrics.tab + 0.5, .medium))
                .foregroundStyle(selected ? Color(hex: Obsidian33.goldHi) : Color(hex: Obsidian33.ivory).opacity(0.55))
                .lineLimit(1).minimumScaleFactor(0.7)
            ZStack {
                Rectangle().fill(selected ? LinearGradient(colors: [.clear, Color(hex: Obsidian33.gold), .clear], startPoint: .leading, endPoint: .trailing)
                                          : LinearGradient(colors: [.clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1.2)
                if selected { Rectangle().fill(Color(hex: Obsidian33.gold)).frame(width: 4.5, height: 4.5).rotationEffect(.degrees(45)) }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .contentShape(Rectangle())
    }
}
