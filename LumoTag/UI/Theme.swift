import RealityKit
import SwiftUI

enum AppEnv {
    static let uiTest = ProcessInfo.processInfo.arguments.contains("-uitest")
}

enum Theme {
    // build 33 Obsidian & Gold: black stone, ONE gold accent; the old names keep every screen compiling
    static let bg = Color(hex: 0x08080A)   // build 33 obsidian (b29 0x0C0B0A)
    static let panel = Color(hex: 0x121215)   // build 33 stone (b29 0x15130F)
    static let cyan = Color(hex: 0xD4AF5A)   // build 33: the gold accent (b30 signal amber 0xE8A93E)
    static let magenta = Color(hex: 0xB0574E)   // build 33 muted carnelian (b30 0xC9566E)
    static let lime = Color(hex: 0xC9C27E)   // build 33 pale gold-olive for "done / owned" (b30 0x9DBE5A)
    static let amber = Color(hex: 0xE6C574)   // build 33 light gold (b30 0xF0B354)
    static let violet = Color(hex: 0x9A8C76)   // build 33 warm grey (b30 0x9A86C8)
    static let text = Color(hex: 0xF2EBDD)   // build 33 warm ivory
    static let dim = Color(hex: 0xF2EBDD).opacity(0.58)
    static let gradient = LinearGradient(colors: [Color(hex: 0xF0D592), Color(hex: 0xD4AF5A), Color(hex: 0x8A6A2E)], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Build 33: titles in a serif (New York) like engraved stone capitals; body stays SF Pro.
    static func title(_ size: CGFloat = 28) -> Font { .system(size: size, weight: .semibold, design: .serif) }
    static func body(_ size: CGFloat = 16, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: Premium30.weight(w), design: .default) }
}

/// Animated neon backdrop: drifting light specks over a perspective grid.
struct NeonBackdrop: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: AppEnv.uiTest)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x0B0D26), Color(hex: 0x07081A), Color(hex: 0x100822)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                // perspective grid at the bottom
                let horizon = size.height * 0.62
                let vp = CGPoint(x: size.width / 2, y: horizon)
                var lines = Path()
                for i in -12...12 {
                    let x = size.width / 2 + CGFloat(i) * size.width * 0.16
                    lines.move(to: vp); lines.addLine(to: CGPoint(x: x, y: size.height))
                }
                let phase = CGFloat(t.truncatingRemainder(dividingBy: 1.6) / 1.6)
                for k in 0..<10 {
                    let p = (CGFloat(k) + phase) / 10
                    let y = horizon + (size.height - horizon) * p * p
                    lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y))
                }
                g.stroke(lines, with: .color(Theme.cyan.opacity(0.13)), lineWidth: 1)
                // glows
                for (i, c) in [Theme.cyan, Theme.magenta, Theme.violet].enumerated() {
                    let x = size.width * (0.2 + 0.3 * CGFloat(i)) + CGFloat(sin(t * 0.3 + Double(i) * 2)) * 40
                    let y = size.height * (0.18 + 0.12 * CGFloat(i)) + CGFloat(cos(t * 0.25 + Double(i))) * 30
                    let r: CGFloat = 170
                    g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                           with: .radialGradient(Gradient(colors: [c.opacity(0.22), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
                }
                // specks
                for i in 0..<40 {
                    let seed = Double(i) * 12.9898
                    let x = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let y0 = (cos(seed) * 24634.6345).truncatingRemainder(dividingBy: 1)
                    let y = (abs(y0) + t * 0.01 * (1 + Double(i % 3))).truncatingRemainder(dividingBy: 1)
                    let s = 1.0 + Double(i % 3)
                    g.fill(Path(ellipseIn: CGRect(x: abs(x) * size.width, y: (1 - y) * size.height, width: s, height: s)),
                           with: .color(.white.opacity(0.25 + 0.2 * sin(t + seed))))
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct GlassCard<Content: View>: View {
    var tint: Color = Theme.cyan
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .background(ObsidianPanel33())   // build 33
    }
}

struct NeonButtonStyle: ButtonStyle {
    var color: Color = Theme.cyan
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // build 33: filled = the gold-rimmed black plate (one primary per screen); outline = a single hairline
            .font(filled ? Obsidian33.serif(16, .semibold) : Theme.body(15, .semibold))
            .textCase(filled ? .uppercase : nil)
            .foregroundStyle(filled ? AnyShapeStyle(Obsidian33.goldMetal) : AnyShapeStyle(Color(hex: Obsidian33.ivory)))
            .padding(.vertical, 13).padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .background {
                if filled { GoldPlateBackground33(pressed: configuration.isPressed) }
                else { ChamferRect33(cut: 5).fill(Color.white.opacity(configuration.isPressed ? 0.08 : 0.03)) }
            }
            .overlay { if !filled { ChamferRect33(cut: 5).strokeBorder(Obsidian33.line, lineWidth: 1) } }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in if down { Haptics.shared.tap() } }
    }
}

struct PillLabel: View {
    let text: String
    var color: Color = Theme.cyan
    var body: some View {
        Text(text)
            .font(Theme.body(12, .bold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(ChamferRect33(cut: 4).fill(color.opacity(0.10)))
            .overlay(ChamferRect33(cut: 4).strokeBorder(color.opacity(0.45), lineWidth: 1))
            .foregroundStyle(color)
    }
}

/// Build 21: the Lamassu medallion picture (round, gold ring, cyan glow; transparent outside). The picture is
/// `canvas` points square and the medallion fills `circleFraction` of it; the rest is glow.
struct LumoEmblem: View {
    static let circleFraction: CGFloat = 0.78
    var canvas: CGFloat
    var body: some View {
        Image("LamassuEmblem").resizable().interpolation(.high).scaledToFit()
            .frame(width: canvas, height: canvas)
            .accessibilityHidden(true)
    }
}

/// Logo mark drawn in code (original): a light prism with a beam.
struct LumoMark: View {
    var size: CGFloat = 64
    @State private var spin = false
    /// Build 20: the Lamassu head (same art as the app icon) is the logo everywhere: splash, top bar, gate.
    var body: some View {
        // build 21: the round medallion (no square crop); `size` is the medallion's diameter
        LumoEmblem(canvas: size / LumoEmblem.circleFraction)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// The build 1-19 ring mark (kept for reference, no longer shown).
    var oldMark: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Theme.violet.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: size * 0.7))
            Circle().strokeBorder(AngularGradient(colors: [Theme.cyan, Theme.magenta, Theme.lime, Theme.amber, Theme.cyan], center: .center), lineWidth: size * 0.06)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .frame(width: size * 0.92, height: size * 0.92)
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(Theme.gradient)
                .shadow(color: Theme.cyan.opacity(0.8), radius: 8)
        }
        .frame(width: size, height: size)
        .onAppear { if !AppEnv.uiTest { withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) { spin = true } } }
    }
}

// MARK: - HUD pieces

/// Hosts the game's ARView inside a plain container. The container follows the current arena's view, so
/// "Play again" (a new arena) always shows the live camera, and SwiftUI tearing down an old screen can never pull
/// the shared AR view out of the screen that is using it now.
struct ARContainer: UIViewRepresentable {
    let view: ARView
    func makeUIView(context: Context) -> UIView {
        let c = ARHostView()
        c.backgroundColor = .black
        attach(c)
        return c
    }
    func updateUIView(_ c: UIView, context: Context) { attach(c) }
    private func attach(_ c: UIView) {
        guard view.superview !== c else { return }
        for sv in c.subviews where sv is ARView { sv.removeFromSuperview() }
        view.autoresizingMask = []
        c.addSubview(view)
        view.frame = CameraFit.frame(in: c.bounds.size, aspect: ArenaCore.viewAspect(for: view))
        c.setNeedsLayout()
    }
}

/// Build 15: lays the AR view out at the camera picture's shape (Settings › Graphics › Camera view), centred and
/// as tall as the screen, so the picture is not cropped into a zoom. Dark bars fill the sides.
final class ARHostView: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        for v in subviews where v is ARView {
            let f = CameraFit.frame(in: bounds.size, aspect: ArenaCore.viewAspect(for: v))
            if v.frame != f { v.frame = f }
        }
    }
}

struct Reticle: View {
    var locked: Bool
    var focus: Bool
    var color: Color
    var pulse: Int
    @State private var pop = false
    var body: some View {
        let s: CGFloat = focus ? 44 : 64
        ZStack {
            Circle().strokeBorder(locked ? color : .white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: locked ? [] : [6, 6]))
                .frame(width: s, height: s)
                .rotationEffect(.degrees(locked ? 45 : 0))
            ForEach(0..<4) { i in
                Capsule().fill(locked ? color : .white)
                    .frame(width: 3, height: 12)
                    .offset(y: -(s / 2 + 8))
                    .rotationEffect(.degrees(Double(i) * 90))
            }
            Circle().fill(locked ? color : .white).frame(width: 6, height: 6)
                .shadow(color: color, radius: locked ? 8 : 0)
        }
        .scaleEffect(pop ? 1.25 : 1)
        .animation(.spring(response: 0.2, dampingFraction: 0.5), value: locked)
        .animation(.easeOut(duration: 0.12), value: pop)
        .animation(.easeInOut(duration: 0.15), value: focus)
        .onChange(of: pulse) { _, _ in
            pop = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { pop = false }
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("reticle")
    }
}

/// Press-and-hold button that reports down/up (for the beam trigger and focus).
struct HoldButton<Label: View>: View {
    var onChange: (Bool) -> Void
    @ViewBuilder var label: (Bool) -> Label
    /// Build 18: a GestureState resets by itself when the touch is cancelled (a pause card or alert appears over
    /// the button, a system gesture, a second finger takes over). The old @State + onEnded stayed "down" in those
    /// cases, so the gun kept firing on its own until the button was tapped again.
    @GestureState private var down = false
    var body: some View {
        label(down)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).updating($down) { _, s, _ in if !s { s = true } })
            .onChange(of: down) { _, v in onChange(v) }
            .onDisappear { onChange(false) }
    }
}

struct FireButtonFace: View {
    var pressed: Bool
    var heat: Int
    var overheated: Bool
    var color: Color
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(pressed ? 0.95 : 0.75), color.opacity(0.25)], center: .center, startRadius: 2, endRadius: 52))
            Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 8)
            Circle().trim(from: 0, to: CGFloat(heat) / 100)
                .stroke(overheated ? Color.red : Theme.amber, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(4)
            Text(overheated ? "!" : L.t("match.fire"))
                .font(Theme.body(overheated ? 34 : 17, .black))
                .foregroundStyle(.black.opacity(0.85))
        }
        .frame(width: 104, height: 104)
        .scaleEffect(pressed ? 0.93 : 1)
        .shadow(color: color.opacity(0.7), radius: pressed ? 22 : 12)
        .animation(.spring(response: 0.18, dampingFraction: 0.6), value: pressed)
    }
}

struct ShieldBar: View {
    var value: Int
    var max: Int
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(color)
                Text("\(L.t("match.shield")) \(value)").font(Theme.body(13, .bold)).foregroundStyle(.white)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(LinearGradient(colors: [color, color.opacity(0.6)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(Swift.max(0, Swift.min(1, Double(value) / Double(Swift.max(1, max))))))
                        .shadow(color: color, radius: 6)
                }
            }
            .frame(height: 9)
            .animation(.easeOut(duration: 0.2), value: value)
        }
        .frame(width: 170)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shieldBar")
    }
}

/// Soft colored edge flash for incoming hits (never red/blood: a cool energy shimmer).
struct HurtFlash: View {
    var pulse: Int
    @State private var on = false
    var body: some View {
        ChamferRect33(cut: 0)
            .strokeBorder(LinearGradient(colors: [Theme.violet, Theme.cyan], startPoint: .top, endPoint: .bottom), lineWidth: on ? 26 : 0)
            .blur(radius: 14)
            .opacity(on ? 0.9 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onChange(of: pulse) { _, _ in
                withAnimation(.easeOut(duration: 0.08)) { on = true }
                withAnimation(.easeIn(duration: 0.35).delay(0.1)) { on = false }
            }
    }
}

struct CircleIconButton: View {
    let symbol: String
    var color: Color = .white
    var action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.tap(); action() }) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.black.opacity(0.45)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25)))
        }
    }
}
