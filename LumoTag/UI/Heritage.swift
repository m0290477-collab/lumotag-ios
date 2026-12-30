import SwiftUI
import UIKit

// Build 12: the whole app is back to build 8's simple look (bright blue backdrop, navy panels, teal accents,
// green PLAY button, rounded system fonts). The build 9 names below are kept so every screen and feature added
// in builds 9-11 keeps working, but they now draw in the build 8 style.

extension Theme {
    // build 33 Obsidian & Gold (b30: night 0x07080D, lapis 0x1F4FD8, lapisDeep 0x0B1533, gold 0xE8A93E, goldHi white, clay 0xFFB13D)
    static let night = Color(hex: 0x060607)
    static let lapis = Color(hex: 0x2A2A30)
    static let lapisDeep = Color(hex: 0x0E0E11)
    static let gold = Color(hex: 0xD4AF5A)
    static let goldHi = Color(hex: 0xF0D592)
    static let clay = Color(hex: 0xC9963E)

    /// Titles: build 8's heavy rounded italic.
    /// Build 30: condensed bold, upright (no bubbly heavy rounded italic).
    /// Build 33: serif capitals (engraved stone), like the owner's chosen mockup.
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .serif) }
    static func num(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .default).monospacedDigit() }
}

enum HeritageImages {
    private static var cache: [String: UIImage] = [:]
    static func ui(_ name: String) -> UIImage? {
        if let i = cache[name] { return i }
        guard let u = Bundle.main.url(forResource: name, withExtension: "png") ?? Bundle.main.url(forResource: name, withExtension: "jpg"),
              let i = UIImage(contentsOfFile: u.path) else { return nil }
        cache[name] = i
        return i
    }
    static func image(_ name: String) -> Image? { ui(name).map { Image(uiImage: $0) } }
}

/// Menu background: build 8's blue backdrop.
struct HeritageBackdrop: View {
    var motes = true
    @ObservedObject private var menuBG = MenuBackground.shared
    var body: some View {
        // build 21: the equipped background here too (gate / portal screens)
        if let l = menuBG.current { MenuLookBackdrop(look: l) } else { BlueBackdrop() }
    }
}

/// Build 8 panel shape: a plain rounded rectangle (kept under the name `Chamfer` so older call sites keep working).
struct Chamfer: InsettableShape {
    var cut: CGFloat = 12
    var inset: CGFloat = 0
    func path(in r0: CGRect) -> Path {
        let r = r0.insetBy(dx: inset, dy: inset)
        return RoundedRectangle(cornerRadius: min(16, max(8, cut)), style: .continuous).path(in: r)
    }
    func inset(by amount: CGFloat) -> Chamfer { var s = self; s.inset += amount; return s }
}

/// Rounded badge shape (was the ziggurat steps).
struct ZigguratShape: Shape {
    var steps = 3
    func path(in r: CGRect) -> Path { RoundedRectangle(cornerRadius: min(r.height, r.width) * 0.25, style: .continuous).path(in: r) }
}
/// Capsule (was a hexagon).
struct HexShape: Shape {
    func path(in r: CGRect) -> Path { Capsule().path(in: r) }
}

/// Build 8 menu panel: navy glass with a thin coloured edge.
struct HeritagePanel: View {
    var tint: Color = Theme.teal
    // build 29 theme: bronze / gold framed warm dark glass over the sunset backdrop
    var body: some View { BronzePanel29(tint: tint) }
}

/// A thin divider line (was the cuneiform border).
struct CuneiformRule: View {
    var body: some View {
        Rectangle().fill(Obsidian33.lineSoft).frame(height: 1)   // build 33: engraved gold line
            .allowsHitTesting(false)
    }
}

/// Build 8's green slanted PLAY button (kept under the build 9 name).
struct IgniteButtonStyle: ButtonStyle {
    var enabled = true
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        // build 29 theme: teal plate with hexagon ends and a gold rim (was build 8's green parallelogram)
        // build 33: the black plate with a double gold rim and gold serif capitals (one primary action per screen)
        configuration.label
            .font(Obsidian33.serif(compact ? 16 : 21, .semibold))
            .textCase(.uppercase)
            .goldText33(enabled)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 9 : 12)
            .background(GoldPlateBackground33(enabled: enabled, pressed: configuration.isPressed))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in if down { Haptics.shared.fire() } }
    }
}

/// One item of a tab bar.
struct RailItem: Identifiable, Hashable {
    let id: String
    let symbol: String
    let title: String
}

/// Build 8 tab bar: uppercase titles with a teal underline (kept under the build 9 name).
struct NavDock: View {
    let items: [RailItem]
    @Binding var selection: String
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { it in
                let on = selection == it.id
                Button { Haptics.shared.tap(); selection = it.id } label: {
                    VStack(spacing: 3) {
                        Text(it.title.uppercased()).font(Obsidian33.serif(13, .medium))
                            .foregroundStyle(on ? Color(hex: Obsidian33.goldHi) : Color(hex: Obsidian33.ivory).opacity(0.55)).lineLimit(1).minimumScaleFactor(0.7)
                        Rectangle().fill(on ? Color(hex: Obsidian33.gold) : .clear).frame(height: 1.5)
                    }
                    .padding(.horizontal, 8)
                }
                .accessibilityIdentifier("tab_\(it.id)")
            }
        }
    }
}

/// No podium in the build 8 look (kept so older call sites compile).
struct HexPodium: View {
    var body: some View { EmptyView() }
}

/// Eight-petal rosette (small icon shape).
struct Rosette: Shape {
    var petals = 8
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<petals {
            let a = Double(i) / Double(petals) * 2 * .pi
            let tip = CGPoint(x: c.x + CGFloat(cos(a)) * R, y: c.y + CGFloat(sin(a)) * R)
            let l = CGPoint(x: c.x + CGFloat(cos(a - 0.35)) * R * 0.45, y: c.y + CGFloat(sin(a - 0.35)) * R * 0.45)
            let rr = CGPoint(x: c.x + CGFloat(cos(a + 0.35)) * R * 0.45, y: c.y + CGFloat(sin(a + 0.35)) * R * 0.45)
            p.move(to: c); p.addQuadCurve(to: tip, control: l); p.addQuadCurve(to: c, control: rr)
        }
        return p
    }
}
