import SwiftUI
import UIKit

// Build 9 visual identity: night black + Babylonian lapis glazed brick + gold, teal as the secondary accent.
// Textures are static images drawn for the game (glazed bricks, khatam star lattice, cuneiform border, palm line);
// the only motion is a few slow motes at 10 fps, and it stops while a match is on screen.

extension Theme {
    static let night = Color(hex: 0x07080D)
    static let lapis = Color(hex: 0x1D3A9E)
    static let lapisDeep = Color(hex: 0x0F1F5C)
    static let gold = Color(hex: 0xE2B04A)
    static let goldHi = Color(hex: 0xFFD98A)
    static let clay = Color(hex: 0xC9895A)

    /// Display numerals / Latin titles (Rajdhani Bold, OFL) and clean Arabic (Tajawal, OFL).
    static func display(_ size: CGFloat) -> Font {
        L.lang == .ar ? .custom("Tajawal-ExtraBold", fixedSize: size) : .custom("Rajdhani-Bold", fixedSize: size * 1.08)
    }
    static func num(_ size: CGFloat) -> Font { .custom("Rajdhani-Bold", fixedSize: size).monospacedDigit() }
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

/// Menu background: night gradient, dim lapis brick wall, gold khatam lattice, palm horizon, lapis + gold light pools.
struct HeritageBackdrop: View {
    var motes = true
    @ObservedObject private var activity = AppActivity.shared
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0A0D1C), Theme.night, Color(hex: 0x0B0A12)], startPoint: .top, endPoint: .bottom)
            if let b = HeritageImages.image("ui_bricks") {
                b.resizable(resizingMode: .tile).opacity(0.38)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom))
            }
            if let g = HeritageImages.image("ui_girih") {
                g.resizable(resizingMode: .tile).foregroundStyle(Theme.gold).colorMultiply(Theme.gold).opacity(0.07)
            }
            GeometryReader { geo in
                ZStack {
                    Ellipse().fill(RadialGradient(colors: [Theme.lapis.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.45))
                        .frame(width: geo.size.width * 0.9, height: geo.size.height * 0.9)
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.42)
                    Ellipse().fill(RadialGradient(colors: [Theme.gold.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.25))
                        .frame(width: geo.size.width * 0.55, height: geo.size.height * 0.4)
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.92)
                    if let p = HeritageImages.image("ui_palms") {
                        p.resizable().aspectRatio(contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height * 0.26)
                            .colorMultiply(Color(hex: 0x05060A))
                            .opacity(0.9)
                            .position(x: geo.size.width / 2, y: geo.size.height * 0.87)
                    }
                }
            }
            if motes && !AppEnv.uiTest && !activity.inMatch { GoldMotes() }
            RadialGradient(colors: [.clear, Color.black.opacity(0.6)], center: .center, startRadius: 260, endRadius: 760)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// A handful of slow gold motes, 10 fps (idle menus never redraw at 60/120 Hz).
private struct GoldMotes: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 10)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                for i in 0..<18 {
                    let seed = Double(i) * 7.31
                    let x = abs(sin(seed * 3.1)) * size.width + sin(t * 0.2 + seed) * 12
                    let y = (1 - (t * 0.012 * (1 + Double(i % 3)) + abs(cos(seed))).truncatingRemainder(dividingBy: 1)) * size.height
                    let r = 1.2 + Double(i % 3)
                    g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(Theme.goldHi.opacity(0.35 + 0.25 * sin(t + seed))))
                }
            }
        }
    }
}

/// Arch-topped panel (Mesopotamian gate profile): small rounded corners, the top edge rises in a shallow
/// pointed arch to the middle. (Kept under the name `Chamfer` so older call sites keep working.)
struct Chamfer: InsettableShape {
    var cut: CGFloat = 12
    var inset: CGFloat = 0
    func path(in r0: CGRect) -> Path {
        let r = r0.insetBy(dx: inset, dy: inset)
        let rise = min(cut, r.height / 6)
        let c: CGFloat = min(6, min(r.width, r.height) / 4)
        let top = r.minY + rise
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: top + c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: top), control: CGPoint(x: r.minX, y: top))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.3, y: top))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX + r.width * 0.45, y: top))
        p.addQuadCurve(to: CGPoint(x: r.maxX - r.width * 0.3, y: top), control: CGPoint(x: r.maxX - r.width * 0.45, y: top))
        p.addLine(to: CGPoint(x: r.maxX - c, y: top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: top + c), control: CGPoint(x: r.maxX, y: top))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - c), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
    func inset(by amount: CGFloat) -> Chamfer { var s = self; s.inset += amount; return s }
}

/// Ziggurat steps: a stepped top (3 tiers) used for buttons, the dock and the podium.
struct ZigguratShape: Shape {
    var steps = 3
    func path(in r: CGRect) -> Path {
        let h = r.height * 0.16
        let w = r.width * 0.06
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        var x = r.minX, y = r.minY + h * CGFloat(steps - 1)
        p.addLine(to: CGPoint(x: x, y: y))
        for _ in 1..<steps { x += w; p.addLine(to: CGPoint(x: x, y: y)); y -= h; p.addLine(to: CGPoint(x: x, y: y)) }
        let xr = r.maxX - (x - r.minX)
        p.addLine(to: CGPoint(x: xr, y: y))
        var xx = xr
        for _ in 1..<steps { y += h; p.addLine(to: CGPoint(x: xx, y: y)); xx += w; p.addLine(to: CGPoint(x: xx, y: y)) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
        return p
    }
}
/// Hexagon (pointy left/right) for the ignite button and the podium.
struct HexShape: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.height * 0.5
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX + k * 0.6, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - k * 0.6, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX - k * 0.6, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX + k * 0.6, y: r.maxY)); p.closeSubpath()
        return p
    }
}

/// Chamfered night-glass panel with a thin glowing gold/lapis edge and a faint lattice.
struct HeritagePanel: View {
    var tint: Color = Theme.gold
    var body: some View {
        ZStack {
            Chamfer(cut: 14).fill(LinearGradient(colors: [Color(hex: 0x10142A).opacity(0.92), Color(hex: 0x090B16).opacity(0.94)], startPoint: .top, endPoint: .bottom))
            if let g = HeritageImages.image("ui_girih") {
                g.resizable(resizingMode: .tile).colorMultiply(tint).opacity(0.035).clipShape(Chamfer(cut: 14))
            }
            Chamfer(cut: 14).strokeBorder(LinearGradient(colors: [tint.opacity(0.85), Theme.lapis.opacity(0.5), tint.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.1)
                .shadow(color: tint.opacity(0.35), radius: 4)
        }
    }
}

/// Gold cuneiform-style border strip (decorative line under headings).
struct CuneiformRule: View {
    var body: some View {
        Group {
            if let c = HeritageImages.image("ui_cuneiform") {
                c.resizable(resizingMode: .tile).frame(height: 14).opacity(0.75)
            } else {
                Rectangle().fill(Theme.gold.opacity(0.6)).frame(height: 1)
            }
        }
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The big gold engraved ziggurat "ignite" PLAY button: gold core, lapis rim, a charge sweep while pressed.
struct IgniteButtonStyle: ButtonStyle {
    var enabled = true
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        IgniteFace(label: configuration.label, pressed: configuration.isPressed, enabled: enabled, compact: compact)
            .onChange(of: configuration.isPressed) { _, down in if down { Haptics.shared.fire() } }
    }
}

private struct IgniteFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let enabled: Bool
    let compact: Bool
    @State private var charge: CGFloat = 0
    var body: some View {
        label
            .font(Theme.display(compact ? 17 : 24))
            .foregroundStyle(enabled ? Color(hex: 0x1A1205) : Color.white.opacity(0.45))
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 10 : 15)
            .background(
                ZStack {
                    ZigguratShape().fill(enabled ? AnyShapeStyle(LinearGradient(colors: [Theme.goldHi, Theme.gold, Color(hex: 0xA8741F)], startPoint: .top, endPoint: .bottom))
                                    : AnyShapeStyle(Color.white.opacity(0.1)))
                    if enabled {
                        // charge sweep
                        GeometryReader { g in
                            ZigguratShape().fill(LinearGradient(colors: [.white.opacity(0.0), .white.opacity(0.55), .white.opacity(0.0)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: g.size.width * 0.35)
                                .offset(x: -g.size.width * 0.35 + charge * g.size.width * 1.35)
                        }
                        .clipShape(ZigguratShape())
                    }
                    ZigguratShape().stroke(enabled ? Theme.lapis : Color.white.opacity(0.2), lineWidth: 3)
                    InsetZig(a: 4).stroke(Theme.goldHi.opacity(enabled ? 0.7 : 0.1), lineWidth: 1)
                }
            )
            .shadow(color: enabled ? Theme.gold.opacity(pressed ? 0.85 : 0.45) : .clear, radius: pressed ? 18 : 10)
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: pressed)
            .onChange(of: pressed) { _, down in
                if down { withAnimation(.easeIn(duration: 0.45)) { charge = 1 } } else { charge = 0 }
            }
    }
}

private struct InsetZig: Shape {
    let a: CGFloat
    func path(in r: CGRect) -> Path { ZigguratShape().path(in: r.insetBy(dx: a, dy: a)) }
}

/// One item of the bottom dock.
struct RailItem: Identifiable, Hashable {
    let id: String
    let symbol: String
    let title: String
}

/// Bottom dock navigation (a glazed-brick bar with a gold arch over the selected item).
struct NavDock: View {
    let items: [RailItem]
    @Binding var selection: String
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { it in
                let on = selection == it.id
                Button { Haptics.shared.tap(); selection = it.id } label: {
                    VStack(spacing: 2) {
                        Image(systemName: it.symbol).font(.system(size: 16, weight: .bold))
                        Text(it.title).font(Theme.body(10, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: 92, height: 44)
                    .foregroundStyle(on ? Color(hex: 0x1A1205) : .white.opacity(0.7))
                    .background(Chamfer(cut: 9).fill(on ? AnyShapeStyle(LinearGradient(colors: [Theme.goldHi, Theme.gold], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear)))
                }
                .accessibilityIdentifier("tab_\(it.id)")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(
            ZStack {
                if let b = HeritageImages.image("ui_bricks") { b.resizable(resizingMode: .tile).opacity(0.9) }
                LinearGradient(colors: [Color.black.opacity(0.1), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(Capsule())
        )
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.2))
        .shadow(color: .black.opacity(0.6), radius: 10)
    }
}

/// Ziggurat podium with volumetric light shafts (static gradients; no per-frame work).
struct HexPodium: View {
    var body: some View {
        ZStack {
            // light shafts
            ForEach(0..<3, id: \.self) { i in
                LinearGradient(colors: [Theme.goldHi.opacity(0.0), Theme.goldHi.opacity(0.16), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(width: 70, height: 260)
                    .rotationEffect(.degrees(Double(i - 1) * 14))
                    .offset(x: CGFloat(i - 1) * 60, y: -70)
                    .blur(radius: 6)
            }
            ZigguratShape(steps: 3).fill(LinearGradient(colors: [Color(hex: 0x23307A), Color(hex: 0x0A0E22)], startPoint: .top, endPoint: .bottom))
                .frame(width: 320, height: 54)
                .overlay(ZigguratShape(steps: 3).stroke(Theme.gold.opacity(0.85), lineWidth: 1.4))
                .shadow(color: Theme.gold.opacity(0.35), radius: 12)
                .offset(y: 92)
        }
        .allowsHitTesting(false)
    }
}

/// Babylonian rosette (8 petals) used as the daily wheel's centre and as a badge.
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
