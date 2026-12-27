import SwiftUI
import simd

// Landscape FPS-style HUD pieces shared by Solo, Practice and Party matches.

struct RadarBlip: Equatable, Identifiable {
    enum Kind: Int { case drone, boss, rival, mate, orb }
    var id: String
    var x: Float     // -1...1, right of you
    var y: Float     // -1...1, ahead of you (+) / behind (-)
    var kind: Kind
}

struct FeedLine: Equatable, Identifiable {
    var id: Int
    var left: String
    var right: String
    var weapon: String     // weapon model id for the icon
    var color: UInt32
    var mine: Bool
}

/// Mini radar: you in the middle, facing up.
struct RadarView: View {
    var blips: [RadarBlip]
    var body: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.42))
            Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
            Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1).padding(22)
            Path { p in p.move(to: CGPoint(x: 46, y: 6)); p.addLine(to: CGPoint(x: 46, y: 86)); p.move(to: CGPoint(x: 6, y: 46)); p.addLine(to: CGPoint(x: 86, y: 46)) }
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
            // view cone
            Path { p in
                p.move(to: CGPoint(x: 46, y: 46))
                p.addArc(center: CGPoint(x: 46, y: 46), radius: 40, startAngle: .degrees(-90 - 30), endAngle: .degrees(-90 + 30), clockwise: false)
                p.closeSubpath()
            }
            .fill(Color.white.opacity(0.09))
            ForEach(blips) { b in
                let c: Color = {
                    switch b.kind {
                    case .drone: return Color(hex: 0xFF4A4A)
                    case .boss: return Color(hex: 0xFF2BD6)
                    case .rival: return Color(hex: 0xFF4A4A)
                    case .mate: return Color(hex: 0x3DA9FF)
                    case .orb: return Color(hex: 0xFFB547)
                    }
                }()
                let s: CGFloat = b.kind == .boss ? 10 : (b.kind == .orb ? 4 : 7)
                Circle().fill(c).frame(width: s, height: s)
                    .position(x: 46 + CGFloat(b.x) * 40, y: 46 - CGFloat(b.y) * 40)
            }
            Image(systemName: "location.north.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: 92, height: 92)
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityIdentifier("radar")
    }

    /// Projects world points onto the radar around the player (range in metres).
    static func project(_ p: SIMD3<Float>, from pose: ArenaCore.Pose, range: Float = 6) -> (Float, Float) {
        var f = SIMD2<Float>(pose.fwd.x, pose.fwd.z)
        if simd_length(f) < 0.01 { f = [0, -1] }
        f = simd_normalize(f)
        let r = SIMD2<Float>(-f.y, f.x)     // right on the floor plane
        let d = SIMD2<Float>(p.x - pose.pos.x, p.z - pose.pos.z)
        var x = simd_dot(d, r) / range, y = simd_dot(d, f) / range
        let len = sqrt(x * x + y * y)
        if len > 1 { x /= len; y /= len }
        return (x, y)
    }
}

/// "A ⟶ B" tag feed (top-right), newest at the bottom.
struct TagFeedView: View {
    var lines: [FeedLine]
    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            ForEach(lines.suffix(4)) { l in
                HStack(spacing: 6) {
                    Text(l.left).font(Theme.body(12, .heavy)).foregroundStyle(l.mine ? Theme.lime : .white).lineLimit(1)
                    WeaponThumb(model: l.weapon, height: 14).opacity(0.95)
                    Text(l.right).font(Theme.body(12, .heavy)).foregroundStyle(Color(hex: l.color)).lineLimit(1)
                }
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.45)))
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .animation(.easeOut(duration: 0.2), value: lines)
        .allowsHitTesting(false)
        .accessibilityIdentifier("tagFeed")
    }
}

/// Pre-rendered side view of a weapon (or ship) model.
struct WeaponThumb: View {
    var model: String
    var height: CGFloat
    var body: some View {
        // build 25: the sci-fi gear thumbnails (gthumb_*); the old realistic thumbs are never shown
        if let ui = UIImage(named: "gthumb_" + model) ?? (model.hasPrefix("w_") ? nil : UIImage(named: "thumb_" + model)) {
            Image(uiImage: ui).resizable().interpolation(.high).scaledToFit().frame(height: height)
        } else {
            Image(systemName: "scope").font(.system(size: height * 0.8)).frame(height: height)
        }
    }
}

/// Thin FPS crosshair; spreads while firing, turns red on target, shows a hit marker.
struct Crosshair: View {
    var locked: Bool
    var spread: CGFloat
    var hitPulse: Int
    var hidden: Bool
    /// Build 19: Settings preview passes the style / colour being chosen; the HUD follows the saved settings live.
    var style: CrosshairStyle? = nil
    var color: UInt32? = nil
    /// Build 21: bump on a kill / knock-out: the hit marker turns red and a little bigger.
    var killPulse: Int = 0
    @ObservedObject private var live = LiveSettings.shared
    @State private var marker = false
    @State private var killMark = false
    var body: some View {
        let st = live.value
        let gap = 7 + spread
        let c: Color = locked ? Color(hex: st.colorBlind.lock) : Color(hex: color ?? st.crosshairColor)
        ZStack {
            if !hidden {
                switch style ?? st.crosshair {
                case .cross:
                    ForEach(0..<4) { i in
                        Capsule().fill(c).frame(width: 2, height: 9)
                            .overlay(Capsule().stroke(Color.black.opacity(0.55), lineWidth: 0.6))
                            .offset(y: -(gap + 4.5))
                            .rotationEffect(.degrees(Double(i) * 90))
                    }
                    Circle().fill(c).frame(width: 3, height: 3)
                case .dot:
                    Circle().fill(c).frame(width: 6, height: 6).overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 1))
                case .circle:
                    Circle().stroke(c, lineWidth: 2).frame(width: gap * 2 + 10, height: gap * 2 + 10)
                        .overlay(Circle().stroke(Color.black.opacity(0.4), lineWidth: 0.6).frame(width: gap * 2 + 13, height: gap * 2 + 13))
                    Circle().fill(c).frame(width: 3, height: 3)
                case .chevron:
                    Image(systemName: "chevron.up").font(.system(size: 14, weight: .heavy)).foregroundStyle(c)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .offset(y: 5 + spread * 0.4)
                }
            }
            if marker || killMark {
                // build 21: PUBG-style X marker: white on a hit, red on a kill / KO
                let mc = Color(hex: HitMarkLook.color(kill: killMark))
                let big: CGFloat = killMark ? 1.35 : 1
                switch st.hitMarker {
                case .cross:
                    ForEach(0..<4) { i in
                        Capsule().fill(mc).frame(width: 2.6 * big, height: 9 * big)
                            .overlay(Capsule().stroke(Color.black.opacity(0.5), lineWidth: 0.5))
                            .offset(y: -10 * big)
                            .rotationEffect(.degrees(45 + Double(i) * 90))
                    }
                case .ring:
                    Circle().stroke(mc, lineWidth: 2.5).frame(width: 22 * big, height: 22 * big)
                case .off:
                    EmptyView()
                }
            }
        }
        .scaleEffect(style == nil ? st.crosshairSize : 1)   // build 23: Settings › HUD › Crosshair size
        .animation(.easeOut(duration: 0.08), value: spread)
        .onChange(of: hitPulse) { _, _ in
            guard live.value.hitMarker != .off else { return }
            marker = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { marker = false }
        }
        .onChange(of: killPulse) { _, _ in
            guard live.value.hitMarker != .off else { return }
            killMark = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { killMark = false }
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("reticle")
    }
}

/// Build 21: getting hit, PUBG-style: red light pulses in from the screen edges, stronger for bigger hits, and a
/// faint red edge stays (with a heartbeat buzz) while health is low. Red is UI light only: no blood, no splatter,
/// in solo and in party matches. Reduce Motion: a steady edge instead of the pulse. The camera image is never touched.
struct RedFlash: View {
    var pulse: Int
    /// 0...1 how much shield is left (the low-health edge follows it).
    var hpFrac: Double = 1
    var knocked = false
    /// 0.35...1 strength of the last hit (HurtLook.flash).
    var amount: Double = 0.7
    @State private var on = false

    static var energy: Color {
        GameConfig.settings.colorBlind == .off ? Color(hex: HurtLook.redHex) : Color(hex: GameConfig.settings.colorBlind.danger)
    }

    var body: some View {
        let c = Self.energy
        let low = HurtLook.lowEdge(hpFrac: knocked ? 0 : hpFrac)
        let reduced = MotionRule.current
        ZStack {
            // hit pulse (centre stays clear so you can still aim)
            // build 22: sized to the whole screen (no hard-edged rectangle on wide screens)
            EdgeLight(color: c, opacity: on ? 0.7 * amount : 0)
            if low > 0 {
                LowHealthEdge(color: c, strength: low, pulse: !reduced)
            }
            if knocked {
                Color(white: 0.12).opacity(0.55)
                LinearGradient(colors: [Color.black.opacity(0.5), .clear, Color.black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.6), value: knocked)
        .onChange(of: pulse) { _, _ in
            if MotionRule.current {
                withAnimation(.linear(duration: 0.01)) { on = true }
                withAnimation(.linear(duration: 0.2).delay(0.4)) { on = false }
            } else {
                withAnimation(.easeOut(duration: 0.06)) { on = true }
                withAnimation(.easeIn(duration: 0.5).delay(0.1)) { on = false }
            }
        }
        .task(id: low > 0) {
            // heartbeat buzz while health is low (two soft thumps about once a second)
            while low > 0 && !knocked && !Task.isCancelled {
                Haptics.shared.heartbeat()
                try? await Task.sleep(nanoseconds: 1_050_000_000)
            }
        }
        .accessibilityIdentifier("redFlash")
    }
}

/// Faint red edges while health is low: a slow pulse, or steady with Reduce Motion.
struct LowHealthEdge: View {
    var color: Color
    var strength: Double
    var pulse: Bool
    @State private var beat = false
    var body: some View {
        EdgeLight(color: color, opacity: min(0.38, strength * (pulse ? (beat ? 1.15 : 0.75) : 1)))   // build 24: subtle, capped
            .onAppear { if pulse && !SnapshotEnv.active { withAnimation(.easeInOut(duration: 0.52).repeatForever(autoreverses: true)) { beat = true } } }
    }
}

/// Pure rules for the hit overlay (unit-tested).
enum HurtRule {
    /// Electric violet energy (not red).
    static let energyHex: UInt32 = 0xB44BFF
    /// Crack lines from the edges: none above 70% shield, up to 9 near 0.
    static func cracks(hpFrac f: Double) -> Int { f >= 0.7 ? 0 : min(9, Int(((0.7 - max(0, f)) / 0.7 * 9).rounded(.up))) }
    static func lowPulse(hpFrac f: Double) -> Bool { f > 0 && f < 0.3 }
}

/// Thin glowing crack lines growing in from the screen edges (never across the centre).
struct ShieldCracks: View {
    var count: Int
    var color: Color
    var body: some View {
        Canvas { ctx, size in
            var g = SeededRandom(seed: 7)
            func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + CGFloat(g.next() % 10_000) / 10_000 * (b - a) }
            for i in 0..<count {
                // start on an edge (corners first), grow inward 18-30% of the short side
                let side = i % 4
                var p: CGPoint
                switch side {
                case 0: p = CGPoint(x: 0, y: size.height * r(0.05, 0.4))
                case 1: p = CGPoint(x: size.width, y: size.height * r(0.6, 0.95))
                case 2: p = CGPoint(x: size.width * r(0.05, 0.3), y: size.height)
                default: p = CGPoint(x: size.width * r(0.7, 0.95), y: 0)
                }
                let target = CGPoint(x: size.width / 2, y: size.height / 2)
                let reach = min(size.width, size.height) * r(0.18, 0.3)
                var path = Path()
                path.move(to: p)
                let steps = 5
                for _ in 0..<steps {
                    let dx = target.x - p.x, dy = target.y - p.y
                    let ang: CGFloat = atan2(dy, dx) + r(-0.7, 0.7)
                    let seg: CGFloat = reach / CGFloat(steps)
                    p = CGPoint(x: p.x + cos(ang) * seg, y: p.y + sin(ang) * seg)
                    path.addLine(to: p)
                }
                ctx.stroke(path, with: .color(color.opacity(0.35)), lineWidth: 4)
                ctx.stroke(path, with: .color(.white.opacity(0.8)), lineWidth: 1)
            }
        }
    }
}

/// Sniper scope view. AR: the magnified lens (drawn in the 3D view by ScopeLens) gets a scope housing and reticle;
/// outside the lens the camera feed is only dimmed a little (never blurred or scaled). Preview stage: classic black mask.
struct ScopeOverlay: View {
    var lens: Bool = false
    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height) * (lens ? ScopeLens.radiusFraction * 2 : 0.92)
            let cx = g.size.width / 2, cy = g.size.height / 2
            ZStack {
                Rectangle().fill(Color.black.opacity(lens ? 0.42 : 1))
                    .mask(
                        Rectangle().overlay(Circle().frame(width: d, height: d).blendMode(.destinationOut))
                            .compositingGroup()
                    )
                // housing: thick dark ring with a thin bright edge
                Circle().strokeBorder(Color.black, lineWidth: lens ? 14 : 6).frame(width: d + (lens ? 22 : 0), height: d + (lens ? 22 : 0))
                if lens {
                    Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1).frame(width: d + 2, height: d + 2)
                }
                Path { p in
                    let r = d / 2
                    // reticle: thick outer posts, thin centre cross, gap in the middle
                    p.move(to: CGPoint(x: cx - r, y: cy)); p.addLine(to: CGPoint(x: cx - 10, y: cy))
                    p.move(to: CGPoint(x: cx + 10, y: cy)); p.addLine(to: CGPoint(x: cx + r, y: cy))
                    p.move(to: CGPoint(x: cx, y: cy - r)); p.addLine(to: CGPoint(x: cx, y: cy - 10))
                    p.move(to: CGPoint(x: cx, y: cy + 10)); p.addLine(to: CGPoint(x: cx, y: cy + r))
                }
                .stroke(Color.black.opacity(0.85), lineWidth: 1.2)
                Path { p in
                    let r = d / 2
                    p.move(to: CGPoint(x: cx - r, y: cy)); p.addLine(to: CGPoint(x: cx - r * 0.55, y: cy))
                    p.move(to: CGPoint(x: cx + r * 0.55, y: cy)); p.addLine(to: CGPoint(x: cx + r, y: cy))
                    p.move(to: CGPoint(x: cx, y: cy + r * 0.55)); p.addLine(to: CGPoint(x: cx, y: cy + r))
                }
                .stroke(Color.black, lineWidth: 4)
                ForEach(1..<4) { i in
                    Capsule().fill(Color.black.opacity(0.8)).frame(width: 7, height: 1.2)
                        .position(x: cx, y: cy + CGFloat(i) * d * 0.06)
                }
                Circle().fill(Color.red).frame(width: 4, height: 4).position(x: cx, y: cy)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityIdentifier("scope")
    }
}

/// Health/shield bar (bottom centre).
struct HealthBar: View {
    var value: Int
    var max: Int
    /// Build 16: the slimmer top-centre version (under the wave panel).
    var compact = false
    var body: some View {
        let f = CGFloat(Swift.max(0, Swift.min(1, Double(value) / Double(Swift.max(1, max)))))
        let c: Color = f > 0.5 ? .white : (f > 0.25 ? Theme.amber : Color(hex: GameConfig.settings.colorBlind == .off ? 0xFF3B3B : GameConfig.settings.colorBlind.danger))
        VStack(spacing: 3) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.45))
                    RoundedRectangle(cornerRadius: 3).fill(c).frame(width: g.size.width * f)
                }
            }
            .frame(width: compact ? 170 : 230, height: compact ? 7 : 9)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            if !compact {
                HStack(spacing: 4) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 10, weight: .bold))
                    Text("\(value)").font(.system(size: 12, weight: .heavy, design: .monospaced))
                }
                .foregroundStyle(.white.opacity(0.9))
            }
        }
        .overlay(alignment: .leading) {
            if compact {
                HStack(spacing: 3) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 9, weight: .bold))
                    Text("\(value)").font(.system(size: 10, weight: .heavy, design: .monospaced))
                }
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize()
                .offset(x: -44)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .animation(.easeOut(duration: 0.2), value: value)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shieldBar")
    }
}

/// Ammo counter next to the fire button.
struct AmmoView: View {
    var rounds: Int
    var mag: Int
    var reload: Double?
    var weapon: String
    var name: String
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .trailing, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(rounds)").font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(rounds == 0 ? Color(hex: 0xFF3B3B) : .white)
                    Text("/\(mag)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                }
                Text(name).font(Theme.body(10, .bold)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
            if let r = reload {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.2), lineWidth: 3)
                    Circle().trim(from: 0, to: r).stroke(Theme.amber, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .frame(width: 22, height: 22)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ammo")
    }
}

/// Build 16: narrow ammo counter for the camera side bar.
struct BarAmmo: View {
    var rounds: Int
    var mag: Int
    var reload: Double?
    var body: some View {
        VStack(spacing: 0) {
            Text("\(rounds)").font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(rounds == 0 ? Color(hex: 0xFF3B3B) : .white)
                .minimumScaleFactor(0.6).lineLimit(1)
            if let r = reload {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2))
                    Capsule().fill(Theme.amber).frame(width: 44 * CGFloat(Swift.max(0, Swift.min(1, r))))
                }
                .frame(width: 44, height: 3)
            } else {
                Text("/\(mag)").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ammo")
    }
}

/// Round translucent HUD button (fire / aim / reload / switch).
struct HUDRound<Content: View>: View {
    var size: CGFloat
    var tint: Color = .white
    var active = false
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Circle().fill(active ? tint.opacity(0.35) : Color.black.opacity(0.35))
            Circle().strokeBorder(tint.opacity(active ? 0.95 : 0.55), lineWidth: 1.5)
            content.foregroundStyle(tint)
        }
        .frame(width: size, height: size)
    }
}

struct FireButton: View {
    var size: CGFloat
    var empty: Bool
    /// Build 23: slide on the button while firing = look (preview stage); nil = ignore the slide.
    var onDrag: ((CGFloat, CGFloat) -> Void)? = nil
    var onChange: (Bool) -> Void
    var body: some View {
        // build 23: instant UIKit touch surface (first round on touch-down, ≥ 88 pt round hit area, multi-touch)
        InstantPress(minHit: max(88, size), a11y: L.lang == .ar ? "رمي" : "Fire", onChange: onChange, onDrag: onDrag) { pressed in
            HUDRound(size: size, tint: empty ? Theme.amber : Color(hex: 0xFF4A4A), active: pressed) {
                Image(systemName: empty ? "arrow.triangle.2.circlepath" : "scope")
                    .font(.system(size: size * 0.36, weight: .bold))
            }
            .scaleEffect(pressed ? 0.92 : 1)
            .animation(.spring(response: 0.15, dampingFraction: 0.6), value: pressed)
        }
    }
}

/// Build 8 menu backdrop: bright blue, light streaks and a moving horizon grid.
struct BlueBackdrop: View {
    var animated = true
    @ObservedObject private var activity = AppActivity.shared
    var body: some View {
        // build 12: build 8's backdrop at 20 fps, frozen while a match is on screen (build 19: and when covered)
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !animated || AppEnv.uiTest || activity.inMatch || MotionRule.current)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x0B2BD6), Color(hex: 0x1648F0), Color(hex: 0x0A1C8C)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                // diagonal light streaks
                for i in 0..<7 {
                    let x = CGFloat(i) * size.width / 5 + CGFloat((t * 18).truncatingRemainder(dividingBy: Double(size.width / 5)))
                    var p = Path()
                    p.move(to: CGPoint(x: x - size.height * 0.6, y: size.height)); p.addLine(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x + 46, y: 0)); p.addLine(to: CGPoint(x: x + 46 - size.height * 0.6, y: size.height))
                    g.fill(p, with: .color(.white.opacity(0.035)))
                }
                // horizon grid
                let horizon = size.height * 0.7
                var lines = Path()
                for i in -14...14 {
                    let x = size.width / 2 + CGFloat(i) * size.width * 0.09
                    lines.move(to: CGPoint(x: size.width / 2, y: horizon)); lines.addLine(to: CGPoint(x: size.width / 2 + (x - size.width / 2) * 4, y: size.height))
                }
                let phase = CGFloat(t.truncatingRemainder(dividingBy: 2) / 2)
                for k in 0..<8 {
                    let p = (CGFloat(k) + phase) / 8
                    let y = horizon + (size.height - horizon) * p * p
                    lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y))
                }
                g.stroke(lines, with: .color(Color(hex: 0x7FD4FF).opacity(0.22)), lineWidth: 1)
                g.fill(Path(ellipseIn: CGRect(x: size.width * 0.5 - 340, y: horizon - 160, width: 680, height: 320)),
                       with: .radialGradient(Gradient(colors: [Color(hex: 0x6FE3FF).opacity(0.35), .clear]), center: CGPoint(x: size.width / 2, y: horizon), startRadius: 0, endRadius: 340))
            }
        }
        .ignoresSafeArea()
    }
}
