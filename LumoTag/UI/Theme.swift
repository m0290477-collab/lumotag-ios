import CoreImage
import SwiftUI
import UIKit

enum Theme {
    static let amber = Color(hex: 0xFFB43C)
    static let amberDeep = Color(hex: 0xC9731A)
    static let amberHot = Color(hex: 0xFFD27A)
    static let teal = Color(hex: 0x45E6D6)
    static let tealDeep = Color(hex: 0x127C78)
    static let steel = Color(hex: 0xC9D2D8)
    static let gunmetal = Color(hex: 0x1A2026)
    static let ink = Color(hex: 0x07090B)
    static let text = Color(hex: 0xEEF3F6)
    static let dim = Color(hex: 0x9AA8B2)
    static let danger = Color(hex: 0xFF4D3D)

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
    static func label(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w) }
    static func number(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).monospacedDigit() }
}

/// Pictures shipped in Resources (jpg / png / webp), loaded once and cached.
enum Art {
    private static let cache = NSCache<NSString, UIImage>()
    static func ui(_ name: String) -> UIImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        // build 41: "<name>#h<degrees>" = that picture with its hue turned (the new weapons' own finish)
        if let r = name.range(of: "#h") {
            guard let base = ui(String(name[..<r.lowerBound])) else { return nil }
            let deg = Double(name[r.upperBound...]) ?? 0
            let out = hueTurned(base, deg) ?? base
            cache.setObject(out, forKey: name as NSString)
            return out
        }
        for ext in ["jpg", "png", "webp"] {
            if let p = Bundle.main.path(forResource: name, ofType: ext), let i = UIImage(contentsOfFile: p) {
                cache.setObject(i, forKey: name as NSString)
                return i
            }
        }
        return nil
    }
    static func image(_ name: String) -> Image {
        if let i = ui(name) { return Image(uiImage: i) }
        return Image(systemName: "photo")
    }
    /// Pictures exist for the four v3 models; the other lasers use their model's set (Catalog.Weapon.model).
    static func weapon(_ id: String, _ skin: String) -> String { "w_\(Catalog.weapon(id).model)_\(skin)" + tint(id) }
    static func thumb(_ id: String, _ skin: String) -> String { "t_\(Catalog.weapon(id).model)_\(skin)" + tint(id) }
    /// Build 41: the new weapons show their base set's pictures with their own hue.
    static func tint(_ id: String) -> String {
        let h = Arsenal41.hue(Tiers.base(id))
        return h == 0 ? "" : "#h\(h)"
    }
    private static let ciContext = CIContext(options: nil)
    static func hueTurned(_ i: UIImage, _ degrees: Double) -> UIImage? {
        guard let ci = CIImage(image: i), let f = CIFilter(name: "CIHueAdjust") else { return nil }
        f.setValue(ci, forKey: kCIInputImageKey)
        f.setValue(degrees * Double.pi / 180, forKey: kCIInputAngleKey)
        guard let out = f.outputImage, let cg = ciContext.createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg, scale: i.scale, orientation: i.imageOrientation)
    }
}

/// Full-screen art backdrop.
struct Backdrop: View {
    let name: String
    var dim: Double = 0
    var body: some View {
        GeometryReader { g in
            Art.image(name).resizable().scaledToFill()
                .frame(width: g.size.width, height: g.size.height).clipped()
                .overlay(Color.black.opacity(dim))
        }
        .ignoresSafeArea()
    }
}

/// Maps a point of a 1376 x 768 backdrop (aspect-fill) to the screen.
struct ArtMap {
    let size: CGSize
    static let art = CGSize(width: 1376, height: 768)
    var scale: CGFloat { max(size.width / Self.art.width, size.height / Self.art.height) }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        let s = scale
        return CGPoint(x: (x - Self.art.width / 2) * s + size.width / 2, y: (y - Self.art.height / 2) * s + size.height / 2)
    }
}

/// Rectangle with cut corners (the sci-fi plate shape of the mockups).
struct Plate: Shape {
    var cut: CGFloat = 10
    var cutTopLeading = true, cutBottomTrailing = true, cutTopTrailing = false, cutBottomLeading = false
    func path(in r: CGRect) -> Path {
        let c = min(cut, r.height / 2.2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + (cutTopLeading ? c : 0), y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - (cutTopTrailing ? c : 0), y: r.minY))
        if cutTopTrailing { p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c)) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - (cutBottomTrailing ? c : 0)))
        if cutBottomTrailing { p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY)) }
        p.addLine(to: CGPoint(x: r.minX + (cutBottomLeading ? c : 0), y: r.maxY))
        if cutBottomLeading { p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c)) }
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + (cutTopLeading ? c : 0)))
        p.closeSubpath()
        return p
    }
}

/// Octagon-ish plate (all four corners cut), used for the big buttons.
struct Hex: Shape {
    var cut: CGFloat = 12
    func path(in r: CGRect) -> Path {
        Plate(cut: cut, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true).path(in: r)
    }
}

/// The one Sparks icon (amber crystal) used everywhere.
struct CrystalIcon: View {
    var size: CGFloat = 22
    var body: some View {
        Art.image("crystal").resizable().scaledToFit().frame(width: size, height: size)
            .shadow(color: Theme.amber.opacity(0.6), radius: size * 0.25)
            .accessibilityIdentifier("crystalIcon")
    }
}

struct CurrencyChip: View {
    let amount: Int
    /// Build 39 (owner: tapping the Sparks balance anywhere opens the Sparks packs). Set once by RootView.
    static var onTap: (() -> Void)?
    var body: some View {
        HStack(spacing: 8) {
            CrystalIcon(size: 26)
            Text(amount.grouped).font(Theme.number(20)).foregroundStyle(Theme.text)
                .contentTransition(.numericText())
            Image(systemName: "plus.circle.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.amberHot)
        }
        .contentShape(Rectangle())
        .onTapGesture { Haptics.shared.ui(); Self.onTap?() }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Plate(cut: 9, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: false, cutBottomLeading: false).fill(Color.black.opacity(0.55)))
        .overlay(Plate(cut: 9).stroke(Theme.steel.opacity(0.35), lineWidth: 1))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("currencyChip")
    }
}

/// Silver brushed-metal BABYLON wordmark with an amber rim and a flare (drawn in code, no baked text).
struct Wordmark: View {
    var size: CGFloat = 60
    var flare = true
    var body: some View {
        ZStack {
            Text("BABYLON").font(.system(size: size, weight: .black).width(.expanded))
                .foregroundStyle(Theme.amberDeep)
                .offset(y: size * 0.035)
                .blur(radius: size * 0.02)
            Text("BABYLON").font(.system(size: size, weight: .black).width(.expanded))
                .foregroundStyle(LinearGradient(colors: [Color(white: 0.97), Color(white: 0.72), Color(white: 0.42), Color(white: 0.8), Color(white: 0.55)],
                                                startPoint: .top, endPoint: .bottom))
                .overlay(
                    Text("BABYLON").font(.system(size: size, weight: .black).width(.expanded))
                        .foregroundStyle(.clear)
                        .shadow(color: Theme.amber.opacity(0.9), radius: 1)
                )
                .shadow(color: .black.opacity(0.7), radius: size * 0.06, y: size * 0.03)
            if flare {
                Capsule().fill(LinearGradient(colors: [.clear, Theme.amberHot, .white, Theme.amberHot, .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 5.2, height: max(1.5, size * 0.035))
                    .offset(y: -size * 0.52)
                    .blur(radius: 0.6)
                    .blendMode(.plusLighter)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityLabel("BABYLON")
    }
}

/// A soft light band that slides across a button every few seconds (cheap: one gradient, 24 fps cap).
struct LightSweep: ViewModifier {
    var period: Double = 3.2
    @ObservedObject private var q = Quality.shared
    func body(content: Content) -> some View {
        content.overlay(
            TimelineView(.animation(minimumInterval: 1.0 / q.tier.menuFPS, paused: q.tier == .saver)) { tl in
                GeometryReader { g in
                    let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                    let x = (CGFloat(t) * 2.4 - 0.7) * g.size.width
                    LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.35)
                        .rotationEffect(.degrees(18))
                        .offset(x: x)
                        .blendMode(.plusLighter)
                }
            }
            .allowsHitTesting(false)
            // build 40 (owner IMG_0359 / shots39: a grey bar next to EQUIPPED / START): the band stays inside the button
            .mask(content)
        )
    }
}

extension View {
    func lightSweep(_ period: Double = 3.2) -> some View { modifier(LightSweep(period: period)) }
}

/// Glowing amber primary button (PLAY / EQUIP / COLLECT / CONTINUE).
struct AmberButton: View {
    let title: String
    var height: CGFloat = 58
    var minWidth: CGFloat = 200
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            Text(title)
                .font(Theme.title(height * 0.5))
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(enabled ? Color.white : Theme.dim)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .padding(.horizontal, 30)
                .frame(minWidth: minWidth, minHeight: height)
                .background(Hex(cut: height * 0.22).fill(LinearGradient(colors: enabled ? [Color(hex: 0xF2A23A), Color(hex: 0xB85E12)] : [Color(hex: 0x3A3F44), Color(hex: 0x24282C)],
                                                                         startPoint: .top, endPoint: .bottom)))
                .overlay(Hex(cut: height * 0.22).stroke(enabled ? Theme.amberHot : Theme.dim.opacity(0.4), lineWidth: 2))
                .overlay(Hex(cut: height * 0.22).inset(by: -5).stroke(Theme.amber.opacity(enabled ? 0.55 : 0), lineWidth: 1.5))
                .clipShape(Hex(cut: height * 0.22).inset(by: -7))
                .lightSweep()
                .shadow(color: Theme.amber.opacity(enabled ? 0.55 : 0), radius: 14)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
    }
}

extension Hex: InsettableShape {
    func inset(by amount: CGFloat) -> InsetHex { InsetHex(cut: cut, inset: amount) }
}
struct InsetHex: InsettableShape {
    var cut: CGFloat
    var inset: CGFloat
    func path(in r: CGRect) -> Path { Hex(cut: cut).path(in: r.insetBy(dx: inset, dy: inset)) }
    func inset(by amount: CGFloat) -> InsetHex { InsetHex(cut: cut, inset: inset + amount) }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Outlined glass button (teal = Game Center style, steel = secondary).
struct GlassButton: View {
    let title: String
    var tint: Color = Theme.teal
    var height: CGFloat = 54
    var icon: String?
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 10) {
                if let icon { Image(systemName: icon).font(.system(size: height * 0.36, weight: .semibold)) }
                Text(title).font(Theme.label(height * 0.4, .semibold))
            }
            .foregroundStyle(tint == Theme.teal ? Theme.teal : Theme.text)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Hex(cut: height * 0.2).fill(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.08)], startPoint: .top, endPoint: .bottom)))
            .background(Hex(cut: height * 0.2).fill(Color.black.opacity(0.45)))
            .overlay(Hex(cut: height * 0.2).stroke(tint.opacity(0.9), lineWidth: 1.5))
            .shadow(color: tint.opacity(0.35), radius: 10)
        }
        .buttonStyle(PressScale())
    }
}

/// Small angled icon tile with a label under it (Home: Armory / Store / Ranks / Spin).
struct IconTile: View {
    let icon: String
    let title: String
    var badge = false
    let action: () -> Void
    /// Build 38 (owner IMG_0327): every tile the same size, one aligned row, the label on one line.
    static let size = CGSize(width: 64, height: 44)
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: Self.size.width, height: Self.size.height)
                    .background(Plate(cut: 7, cutTopLeading: true, cutBottomTrailing: true).fill(LinearGradient(colors: [Color(hex: 0x2B333A), Color(hex: 0x14191D)], startPoint: .top, endPoint: .bottom)))
                    .overlay(Plate(cut: 7).stroke(Theme.steel.opacity(0.35), lineWidth: 1))
                    .overlay(alignment: .topTrailing) {
                        if badge {
                            Circle().fill(Theme.danger).frame(width: 10, height: 10).offset(x: 3, y: -3)
                                .shadow(color: Theme.danger, radius: 4)
                        }
                    }
                Text(title).font(Theme.label(11, .semibold)).foregroundStyle(Theme.text.opacity(0.9))
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .frame(width: Self.size.width + 6, height: 14)
            }
            .frame(width: Self.size.width + 6, height: Self.size.height + 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
    }
}

struct BackButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 16) {
                Image(systemName: L.isRTL ? "chevron.right.2" : "chevron.left.2")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Theme.amber)
                    .frame(width: 58, height: 44)
                    .background(Plate(cut: 10, cutTopLeading: false, cutBottomTrailing: true).fill(Color.black.opacity(0.55)))
                    .overlay(Plate(cut: 10, cutTopLeading: false, cutBottomTrailing: true).stroke(Theme.steel.opacity(0.4), lineWidth: 1))
                Text(title).font(Theme.title(28)).foregroundStyle(Theme.text)
            }
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("back")
    }
}

/// Dark glass panel with a thin light rim (stats, skins, results).
struct GlassPanel<Content: View>: View {
    var tint: Color = Theme.steel
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .background(Plate(cut: 12, cutTopLeading: false, cutBottomTrailing: false, cutTopTrailing: true, cutBottomLeading: true)
                .fill(LinearGradient(colors: [Color(hex: 0x1C252C, alpha: 0.78), Color(hex: 0x0A0E11, alpha: 0.85)], startPoint: .top, endPoint: .bottom)))
            .overlay(Plate(cut: 12, cutTopLeading: false, cutBottomTrailing: false, cutTopTrailing: true, cutBottomLeading: true).stroke(tint.opacity(0.55), lineWidth: 1))
    }
}

/// Drifting embers and slow smoke over a backdrop. Pure function of time (no state), capped at the tier's menu
/// frame rate and paused off-screen / in Battery saver.
struct Embers: View {
    var tint: Color = Color(hex: 0xFF9A3C)
    var smoke = true
    @ObservedObject private var q = Quality.shared
    @State private var visible = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / q.tier.menuFPS, paused: !visible || q.tier == .saver)) { tl in
            Canvas { ctx, size in
                Embers.draw(ctx: ctx, size: size, t: tl.date.timeIntervalSinceReferenceDate, n: q.tier.embers, smoke: smoke, tint: tint)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
}

extension Embers {
    static func draw(ctx: GraphicsContext, size: CGSize, t: Double, n: Int, smoke: Bool, tint: Color) {
        let w = Double(size.width), h = Double(size.height)
        if smoke {
            for k in 0..<3 {
                let ph: Double = t * 0.03 + Double(k) * 2.1
                let x: Double = w * (0.2 + 0.6 * (0.5 + 0.5 * sin(ph)))
                let y: Double = h * (0.75 - 0.1 * Double(k))
                let r: Double = w * 0.35
                let rect = CGRect(x: x - r, y: y - r * 0.35, width: r * 2, height: r * 0.7)
                let shade = GraphicsContext.Shading.radialGradient(Gradient(colors: [Color.white.opacity(0.05), Color.clear]),
                                                                   center: CGPoint(x: x, y: y), startRadius: 0, endRadius: CGFloat(r))
                ctx.fill(Path(ellipseIn: rect), with: shade)
            }
        }
        for i in 0..<n {
            let seed: Double = Double(i) * 12.9898
            let fx: Double = abs((sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1))
            let speed: Double = 0.04 + abs((sin(seed * 1.7) * 9631.1).truncatingRemainder(dividingBy: 1)) * 0.08
            let life: Double = (t * speed + fx).truncatingRemainder(dividingBy: 1)
            let x: Double = w * fx + sin(t * 0.7 + seed) * 18
            let y: Double = h * (1.05 - life * 1.1)
            let a: Double = sin(life * Double.pi) * (0.55 + 0.45 * sin(t * 6 + seed))
            let s: Double = 1.6 + abs(sin(seed * 3.3)) * 2.2
            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)), with: .color(tint.opacity(max(0, a))))
        }
    }
}

/// The equipped weapon as a hero picture: slow float, gentle idle turn, warm glow behind.
struct WeaponHero: View {
    let weapon: String
    let skin: String
    var glow: Color = Theme.amber
    var idle = true
    @ObservedObject private var q = Quality.shared
    @State private var visible = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / q.tier.menuFPS, paused: !idle || !visible || q.tier == .saver)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                Ellipse().fill(RadialGradient(colors: [glow.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 260))
                    .scaleEffect(x: 1.3, y: 0.7)
                    .blendMode(.plusLighter)
                Art.image(Art.weapon(weapon, skin)).resizable().scaledToFit()
                    .rotation3DEffect(.degrees(idle ? sin(t * 0.45) * 7 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
                    .rotationEffect(.degrees(idle ? sin(t * 0.6) * 1.2 : 0))
                    .offset(y: idle ? sin(t * 1.1) * 6 : 0)
                    .shadow(color: .black.opacity(0.55), radius: 18, y: 16)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityIdentifier("weaponHero")
    }
}

/// Toast line at the top.
struct Toast: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.label(15, .semibold)).foregroundStyle(Theme.text)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.75)))
            .overlay(Capsule().stroke(Theme.amber.opacity(0.6), lineWidth: 1))
    }
}
