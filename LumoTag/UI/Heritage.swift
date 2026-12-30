import SwiftUI
import UIKit

// Build 12: the whole app is back to build 8's simple look (bright blue backdrop, navy panels, teal accents,
// green PLAY button, rounded system fonts). The build 9 names below are kept so every screen and feature added
// in builds 9-11 keeps working, but they now draw in the build 8 style.

extension Theme {
    static let night = Color(hex: 0x07080D)
    /// build 8 blues (used where build 9 used lapis)
    static let lapis = Color(hex: 0x1F4FD8)
    static let lapisDeep = Color(hex: 0x0B1533)
    /// build 8 accent (teal) and white titles (used where build 9 used gold)
    static let gold = Color(hex: 0xE8A93E)   // build 30 amber (was teal 0xE8A93E)
    static let goldHi = Color.white
    static let clay = Color(hex: 0xFFB13D)

    /// Titles: build 8's heavy rounded italic.
    /// Build 30: condensed bold, upright (no bubbly heavy rounded italic).
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .default).width(.condensed) }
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
        Rectangle().fill(Color.white.opacity(0.15)).frame(height: 1)
            .allowsHitTesting(false)
    }
}

/// Build 8's green slanted PLAY button (kept under the build 9 name).
struct IgniteButtonStyle: ButtonStyle {
    var enabled = true
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        // build 29 theme: teal plate with hexagon ends and a gold rim (was build 8's green parallelogram)
        configuration.label
            .font(.system(size: compact ? 16 : 20, weight: .bold, design: .default)).italic()
            .foregroundStyle(enabled ? Color(hex: 0x06211F) : Color.white.opacity(0.5))
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 9 : 12)
            .background(
                HexPlate29().fill(enabled ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xF4C163), Color(hex: Sunset29.teal), Color(hex: Sunset29.tealDeep)], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(Color.white.opacity(0.15)))
            )
            .overlay(HexPlate29().stroke(enabled ? Color.white.opacity(0.35) : Color.white.opacity(0.15), lineWidth: 1))
            .shadow(color: enabled ? Color(hex: Sunset29.teal).opacity(configuration.isPressed ? 0.2 : 0.5) : .clear, radius: 12)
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
                        Text(it.title.uppercased()).font(.system(size: 13, weight: .bold, design: .default))
                            .foregroundStyle(on ? .white : .white.opacity(0.6)).lineLimit(1).minimumScaleFactor(0.7)
                        Capsule().fill(on ? Color(hex: Sunset29.teal) : .clear).frame(height: 3)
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
