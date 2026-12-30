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
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xFFE2B0).opacity(selected ? 0.13 : 0.07), Color(hex: 0x2A1A12).opacity(selected ? 0.35 : 0.25)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(selected ? (tint ?? Theme.cyan).opacity(0.9) : Color(hex: Sunset29.gold).opacity(0.22), lineWidth: selected ? 1.2 : 1)
            )
            .shadow(color: selected ? (tint ?? Theme.cyan).opacity(0.35) : .clear, radius: selected ? 8 : 0)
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
            Capsule().fill(tint).frame(width: 12, height: 2).shadow(color: tint, radius: 3)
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
                LinearGradient(colors: [Color(hex: 0x3A2214).opacity(0.55), Color(hex: 0x120B08).opacity(0.8)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [blaster.rarity.color.opacity(0.35), .clear], center: UnitPoint(x: 0.5, y: 0.55), startRadius: 4, endRadius: max(g.size.width, g.size.height) * 0.5)
                Ellipse().fill(RadialGradient(colors: [Color(hex: Sunset29.teal).opacity(0.55), .clear], center: .center, startRadius: 2, endRadius: g.size.width * 0.3))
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
            Text(title.uppercased())
                .font(.system(size: MenuMetrics.tab, weight: .black, design: .rounded)).italic()
                .foregroundStyle(selected ? .white : .white.opacity(0.55))
                .lineLimit(1).minimumScaleFactor(0.7)
            Capsule().fill(selected ? tint : .clear).frame(height: 2.5)
                .shadow(color: selected ? tint : .clear, radius: 4)
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .contentShape(Rectangle())
    }
}
