import SwiftUI

// MARK: - Backgrounds (build 38: the equipped background changes Home, Modes and Armory)

/// A background cosmetic drawn as a full scene: deep gradient, its motif repeated as a soft pattern, light shafts and a
/// slow star / ember drift for the animated (Epic+) ones. The same view is the Store thumbnail and the menu backdrop.
struct BackgroundArt: View {
    let item: Cosmetic
    var animate = true
    @ObservedObject private var q = Quality.shared
    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [item.color, item.color.opacity(0.85), Color.black], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [item.color2.opacity(0.45), .clear], center: UnitPoint(x: 0.72, y: 0.28), startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.6)
                BackgroundMotif(symbol: item.symbol, tint: item.color2, size: g.size)
                LinearGradient(colors: [.clear, Color.black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                if animate && item.animated && q.tier != .saver {
                    Embers(tint: item.color2, smoke: false)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .accessibilityIdentifier("bgArt." + item.id)
    }
}

struct BackgroundMotif: View {
    let symbol: String
    let tint: Color
    let size: CGSize
    var body: some View {
        // b43 (QA b42: busy behind the operator): smaller, fainter tiles and a smaller hero motif off to the side
        let s = max(14, min(size.width, size.height) * 0.09)
        let cols = max(2, Int(size.width / (s * 2.2)))
        let rows = max(2, Int(size.height / (s * 2.2)))
        ZStack {
            ForEach(0..<(cols * rows), id: \.self) { i in
                let cx = CGFloat(i % cols) + (i / cols % 2 == 0 ? 0.25 : 0.75)
                let cy = CGFloat(i / cols) + 0.5
                Image(systemName: symbol).font(.system(size: s * 0.8, weight: .semibold))
                    .foregroundStyle(tint.opacity(0.045))
                    .position(x: cx * size.width / CGFloat(cols), y: cy * size.height / CGFloat(rows))
            }
            Image(systemName: symbol).font(.system(size: min(size.width, size.height) * 0.3, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [tint.opacity(0.14), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .position(x: size.width * 0.86, y: size.height * 0.3)
        }
        .allowsHitTesting(false)
    }
}

/// The menu backdrop: the equipped background when one is worn, else the screen's own art.
struct MenuBackdrop: View {
    @EnvironmentObject var store: ProfileStore
    let fallback: String
    var dim: Double = 0
    var body: some View {
        Group {
            if let id = store.profile.wearing(.background), !Cosmetics.isDefault(id), let c = Cosmetics.item(id) {
                BackgroundArt(item: c).ignoresSafeArea().overlay(Color.black.opacity(dim).ignoresSafeArea())
            } else {
                Backdrop(name: fallback, dim: dim)
            }
        }
    }
}

// MARK: - Space medals / charms (build 38)

/// Space-themed charm art drawn in code: planets, ringed giant, moon, star, rocket, galaxy, comet, astronaut, satellite,
/// UFO, constellation, nebula, black hole, supernova, the Star of Babylon.
struct SpaceArt: View {
    let kind: String
    let c1: Color
    let c2: Color
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack { art(s) }
                .frame(width: g.size.width, height: g.size.height)
        }
    }

    @ViewBuilder private func art(_ s: CGFloat) -> some View {
        switch kind {
        case "planet":
            Circle().fill(RadialGradient(colors: [c1, c2], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: s * 0.45)).frame(width: s * 0.7, height: s * 0.7)
            Ellipse().fill(c2.opacity(0.4)).frame(width: s * 0.5, height: s * 0.1).offset(y: s * 0.08)
        case "ringed":
            Ellipse().stroke(c1.opacity(0.9), lineWidth: s * 0.05).frame(width: s * 0.95, height: s * 0.3).rotationEffect(.degrees(-18))
            Circle().fill(RadialGradient(colors: [c1, c2], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: s * 0.35)).frame(width: s * 0.55, height: s * 0.55)
            Ellipse().trim(from: 0.5, to: 1).stroke(c1, lineWidth: s * 0.05).frame(width: s * 0.95, height: s * 0.3).rotationEffect(.degrees(-18))
        case "moon":
            Image(systemName: "moon.fill").font(.system(size: s * 0.62, weight: .bold)).foregroundStyle(LinearGradient(colors: [c1, c2], startPoint: .top, endPoint: .bottom))
        case "star", "babylonstar":
            Image(systemName: kind == "star" ? "star.fill" : "sparkle").font(.system(size: s * 0.66, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [c1, c2], startPoint: .top, endPoint: .bottom))
                .shadow(color: c1.opacity(0.8), radius: s * 0.08)
            if kind == "babylonstar" { Circle().stroke(c2, lineWidth: s * 0.03).frame(width: s * 0.86, height: s * 0.86) }
        case "rocket":
            RocketShape().fill(LinearGradient(colors: [c1, c1.opacity(0.7)], startPoint: .leading, endPoint: .trailing)).frame(width: s * 0.34, height: s * 0.7)
                .overlay(Circle().fill(Color(hex: 0x3FA9FF)).frame(width: s * 0.1, height: s * 0.1).offset(y: -s * 0.08))
                .overlay(Capsule().fill(c2).frame(width: s * 0.09, height: s * 0.2).offset(y: s * 0.42))
                .rotationEffect(.degrees(35))
        case "galaxy":
            ForEach(0..<4, id: \.self) { i in
                Ellipse().stroke(i % 2 == 0 ? c1.opacity(0.8) : c2.opacity(0.7), lineWidth: s * 0.04)
                    .frame(width: s * (0.9 - CGFloat(i) * 0.16), height: s * (0.36 - CGFloat(i) * 0.06)).rotationEffect(.degrees(Double(i) * 38))
            }
            Circle().fill(Color.white).frame(width: s * 0.12, height: s * 0.12).shadow(color: c1, radius: s * 0.1)
        case "comet":
            Capsule().fill(LinearGradient(colors: [c2.opacity(0), c1], startPoint: .leading, endPoint: .trailing)).frame(width: s * 0.75, height: s * 0.16)
                .rotationEffect(.degrees(-30)).offset(x: -s * 0.08, y: s * 0.05)
            Circle().fill(Color.white).frame(width: s * 0.22, height: s * 0.22).shadow(color: c1, radius: s * 0.1).offset(x: s * 0.22, y: -s * 0.12)
        case "astronaut":
            Circle().fill(c1).frame(width: s * 0.62, height: s * 0.62)
            Capsule().fill(LinearGradient(colors: [c2, c2.opacity(0.6)], startPoint: .top, endPoint: .bottom)).frame(width: s * 0.42, height: s * 0.26).offset(y: -s * 0.03)
            Circle().fill(Color.white.opacity(0.6)).frame(width: s * 0.08, height: s * 0.08).offset(x: -s * 0.1, y: -s * 0.08)
        case "satellite":
            Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: s * 0.6, weight: .bold)).foregroundStyle(c1)
        case "ufo":
            Ellipse().fill(c2).frame(width: s * 0.86, height: s * 0.26).offset(y: s * 0.06)
            Ellipse().fill(LinearGradient(colors: [c1, c1.opacity(0.4)], startPoint: .top, endPoint: .bottom)).frame(width: s * 0.42, height: s * 0.34).offset(y: -s * 0.06)
            HStack(spacing: s * 0.08) { ForEach(0..<3, id: \.self) { _ in Circle().fill(c1).frame(width: s * 0.07, height: s * 0.07) } }.offset(y: s * 0.08)
        case "constellation":
            Path { p in
                let pts = [CGPoint(x: 0.15, y: 0.7), CGPoint(x: 0.35, y: 0.4), CGPoint(x: 0.55, y: 0.55), CGPoint(x: 0.75, y: 0.25), CGPoint(x: 0.85, y: 0.6)]
                p.move(to: CGPoint(x: pts[0].x * s, y: pts[0].y * s))
                for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.x * s, y: q.y * s)) }
            }
            .stroke(c1.opacity(0.6), lineWidth: s * 0.02)
            .frame(width: s, height: s)
            Image(systemName: "sparkles").font(.system(size: s * 0.5)).foregroundStyle(c1)
        case "nebula":
            Circle().fill(c1.opacity(0.7)).frame(width: s * 0.5, height: s * 0.5).blur(radius: s * 0.08).offset(x: -s * 0.12)
            Circle().fill(c2.opacity(0.7)).frame(width: s * 0.5, height: s * 0.5).blur(radius: s * 0.08).offset(x: s * 0.12, y: s * 0.06)
            Image(systemName: "sparkle").font(.system(size: s * 0.25)).foregroundStyle(.white)
        case "blackhole":
            Ellipse().stroke(AngularGradient(colors: [c2, .white, c2, c2.opacity(0.3), c2], center: .center), lineWidth: s * 0.1).frame(width: s * 0.9, height: s * 0.36)
            Circle().fill(Color.black).frame(width: s * 0.4, height: s * 0.4).overlay(Circle().stroke(c2, lineWidth: s * 0.03))
        case "supernova":
            ForEach(0..<8, id: \.self) { i in
                Capsule().fill(c2.opacity(0.8)).frame(width: s * 0.06, height: s * 0.42).offset(y: -s * 0.24).rotationEffect(.degrees(Double(i) * 45))
            }
            Circle().fill(RadialGradient(colors: [.white, c1, c2.opacity(0)], center: .center, startRadius: 0, endRadius: s * 0.3)).frame(width: s * 0.6, height: s * 0.6)
        case "none":
            Image(systemName: "circle.slash").font(.system(size: s * 0.5)).foregroundStyle(Theme.dim)
        default:
            Image(systemName: kind).font(.system(size: s * 0.5)).foregroundStyle(c1)
        }
    }
}

struct RocketShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - w * 0.2, y: r.minY + h * 0.62), control: CGPoint(x: r.maxX, y: r.minY + h * 0.25))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - h * 0.08))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.25, y: r.maxY - h * 0.16))
        p.addLine(to: CGPoint(x: r.minX + w * 0.25, y: r.maxY - h * 0.16))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - h * 0.08))
        p.addLine(to: CGPoint(x: r.minX + w * 0.2, y: r.minY + h * 0.62))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX, y: r.minY + h * 0.25))
        p.closeSubpath()
        return p
    }
}

/// A flag charm (emoji) hanging on a short chain.
struct FlagBadge: View {
    let code: String
    var size: CGFloat = 30
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.steel.opacity(0.7)).frame(width: 1.5, height: size * 0.3)
            Text(Flags38.emoji(code)).font(.system(size: size))
                .padding(size * 0.08)
                .background(RoundedRectangle(cornerRadius: size * 0.18).fill(Color.black.opacity(0.35)))
                .overlay(RoundedRectangle(cornerRadius: size * 0.18).stroke(Theme.amberHot.opacity(0.6), lineWidth: 1))
        }
        .accessibilityIdentifier("flagBadge")
    }
}

// MARK: - Store items with life (build 38)

/// Animated beam preview: a glowing beam fires across the tile again and again.
struct BeamPreview: View {
    let core: Color
    let glow: Color
    var rainbow = false
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / q.tier.menuFPS, paused: q.tier == .saver)) { tl in
            GeometryReader { g in
                let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                let w = g.size.width
                let head = CGFloat(min(1, t * 2.2)) * w
                let fade = t > 0.5 ? max(0, 1 - (t - 0.5) * 2.2) : 1
                ZStack(alignment: .leading) {
                    Capsule().fill(rainbow ? AnyShapeStyle(LinearGradient(colors: [.red, .orange, .yellow, .green, .cyan, .purple], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(glow))
                        .frame(width: max(2, head), height: 10).blur(radius: 4).opacity(0.85 * fade)
                    Capsule().fill(core).frame(width: max(2, head), height: 3).opacity(fade)
                    Circle().fill(Color.white).frame(width: 12, height: 12).blur(radius: 2).offset(x: head - 6).opacity(t < 0.45 ? 1 : 0)
                }
                .frame(width: w, height: g.size.height)
                .rotationEffect(.degrees(-8))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Rarity glow + gentle idle float for store / armory tiles (one cheap repeating animation per tile).
struct RarityLife: ViewModifier {
    let rarity: Rarity
    var float = true
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .shadow(color: rarity.color.opacity(rarity >= .epic ? (on ? 0.75 : 0.35) : (on ? 0.35 : 0.15)), radius: rarity >= .epic ? 12 : 6)
            .offset(y: float ? (on ? -2 : 2) : 0)
            .onAppear {
                guard !SnapshotEnv.active, Quality.shared.tier != .saver else { return }
                withAnimation(.easeInOut(duration: 1.6 + Double(rarity.rank) * 0.2).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

extension View {
    func rarityLife(_ r: Rarity, float: Bool = true) -> some View { modifier(RarityLife(rarity: r, float: float)) }
}

/// Animated frame ring (rotating angular gradient) and bouncing emote for previews.
struct FrameRing: View {
    let item: Cosmetic
    var animate = true
    @State private var spin = false
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack {
                Circle().fill(Color.black.opacity(0.5)).frame(width: s * 0.62, height: s * 0.62)
                Image(systemName: "person.fill").font(.system(size: s * 0.3)).foregroundStyle(Theme.dim)
                Circle().stroke(AngularGradient(colors: [item.color, item.color2, item.color], center: .center), lineWidth: s * 0.08)
                    .frame(width: s * 0.7, height: s * 0.7)
                    .rotationEffect(.degrees(spin ? 360 : 0))
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .onAppear {
            guard animate, !SnapshotEnv.active, Quality.shared.tier != .saver else { return }
            withAnimation(.linear(duration: item.rarity >= .epic ? 3 : 6).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

struct EmoteBounce: View {
    let item: Cosmetic
    @State private var up = false
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            Image(systemName: item.symbol).font(.system(size: s * 0.42, weight: .bold)).foregroundStyle(item.color)
                .shadow(color: item.color.opacity(0.7), radius: s * 0.06)
                .rotationEffect(.degrees(up ? 10 : -10))
                .offset(y: up ? -s * 0.06 : s * 0.04)
                .frame(width: g.size.width, height: g.size.height)
        }
        .onAppear {
            guard !SnapshotEnv.active, Quality.shared.tier != .saver else { return }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { up = true }
        }
    }
}

/// Live, animated look of any cosmetic (store tiles, previews, armory).
struct CosmeticVisual: View {
    let item: Cosmetic
    var big = false
    var body: some View {
        switch item.cat {
        case .beam:
            BeamPreview(core: item.color2, glow: item.color, rainbow: item.rarity == .mythic).padding(.horizontal, 8)
        case .background:
            BackgroundArt(item: item, animate: big)
        case .frame:
            FrameRing(item: item)
        case .emote:
            EmoteBounce(item: item)
        case .charm:
            SpaceArt(kind: item.symbol, c1: item.color, c2: item.color2).padding(big ? 20 : 8)
        case .flag:
            if Cosmetics.isDefault(item.id) {
                Image(systemName: "flag.slash").font(.system(size: big ? 60 : 26)).foregroundStyle(Theme.dim)
            } else {
                Text(item.symbol).font(.system(size: big ? 90 : 40))
            }
        // build 40 categories: each draws itself
        case .banner:
            BannerArt(item: item).clipShape(RoundedRectangle(cornerRadius: 4)).padding(.vertical, big ? 30 : 10)
        case .namecolor:
            Text("Aa").font(.system(size: big ? 80 : 30, weight: .black).width(.expanded))
                .foregroundStyle(LinearGradient(colors: [item.color, item.color2], startPoint: .leading, endPoint: .trailing))
                .shadow(color: item.color.opacity(0.5), radius: 4)
        case .trail:
            ZStack {
                BeamPreview(core: .white, glow: item.color, rainbow: item.rarity == .mythic).padding(.horizontal, 8)
                Image(systemName: item.symbol).font(.system(size: big ? 30 : 14, weight: .bold)).foregroundStyle(item.color2).offset(x: big ? 60 : 24, y: big ? 14 : 8)
            }
        case .crosshair:
            ZStack {
                Circle().fill(Color.black.opacity(0.45)).padding(big ? 20 : 6)
                Crosshair40(kind: item.symbol, color: item.color, size: big ? 110 : 40)
            }
        case .hud:
            HUDThemeSwatch(item: item, big: big)
        case .victory:
            VictorySwatch(item: item, big: big)
        case .music:
            MusicSwatch(item: item, big: big)
        default:
            CosmeticSwatch(item: item)
        }
    }
}

/// HUD theme preview: a tiny health bar, score pill and fire button in the theme colour.
struct HUDThemeSwatch: View {
    let item: Cosmetic
    var big = false
    var body: some View {
        let k: CGFloat = big ? 2.2 : 1
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [item.color2, Color.black], startPoint: .top, endPoint: .bottom))
            VStack(spacing: 4 * k) {
                HStack(spacing: 3 * k) {
                    Capsule().fill(item.color).frame(width: 26 * k, height: 4 * k)
                    Spacer()
                    Capsule().stroke(item.color, lineWidth: 1).frame(width: 18 * k, height: 7 * k)
                }
                Spacer()
                HStack {
                    Spacer()
                    Circle().stroke(item.color, lineWidth: 1.5 * k).frame(width: 14 * k, height: 14 * k)
                }
            }
            .padding(5 * k)
            Crosshair40(kind: "cross", color: item.color, size: 16 * k)
        }
        .padding(big ? 16 : 3)
    }
}

/// Victory pose: the figure bouncing on a small podium.
struct VictorySwatch: View {
    let item: Cosmetic
    var big = false
    @State private var up = false
    var body: some View {
        ZStack(alignment: .bottom) {
            Ellipse().fill(item.color.opacity(0.35)).frame(width: big ? 120 : 44, height: big ? 20 : 8)
            Image(systemName: item.symbol).font(.system(size: big ? 80 : 30, weight: .bold)).foregroundStyle(LinearGradient(colors: [item.color, item.color.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                .offset(y: up ? (big ? -14 : -6) : 0)
                .padding(.bottom, big ? 10 : 4)
        }
        .onAppear {
            if SnapshotEnv.active { return }
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { up = true }
        }
    }
}

/// Music pack: a note over three sound waves.
struct MusicSwatch: View {
    let item: Cosmetic
    var big = false
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle().stroke(item.color.opacity(0.5 - Double(i) * 0.14), lineWidth: big ? 3 : 1.5)
                    .frame(width: CGFloat(big ? 70 : 26) + CGFloat(i) * (big ? 30 : 11), height: CGFloat(big ? 70 : 26) + CGFloat(i) * (big ? 30 : 11))
            }
            Image(systemName: item.symbol).font(.system(size: big ? 46 : 18, weight: .bold)).foregroundStyle(item.color)
        }
    }
}

// MARK: - Loading screen (build 38: replaces the "Entering Arena" menu)

struct LoadingView38: View {
    let mode: GameMode
    let weapon: Weapon
    let skin: String
    let progress: Double
    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0C1217), Color(hex: 0x05070A)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                RadialGradient(colors: [weapon.beamColor.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: g.size.width * 0.45)
                    .ignoresSafeArea()
                VStack(spacing: 10) {
                    Text(mode.title).font(Theme.title(min(30, g.size.width * 0.032))).foregroundStyle(Theme.text)
                    // build 41 (owner item 10): the mode's twist and its enemies before every match
                    ModeIntro41(mode: mode)
                    // build 40 (owner: the loading weapon was tiny)
                    Art.image(Art.weapon(weapon.id, skin)).resizable().scaledToFit()
                        .frame(width: g.size.width * 0.52, height: g.size.height * 0.36)
                        .shadow(color: weapon.beamColor.opacity(0.4), radius: 16)
                    Text(weapon.name).font(Theme.label(12, .bold)).foregroundStyle(weapon.beamColor)
                    VStack(spacing: 6) {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.1))
                            Capsule().fill(LinearGradient(colors: [Theme.amberDeep, Theme.amberHot], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(6, g.size.width * 0.36 * CGFloat(progress)))
                        }
                        .frame(width: g.size.width * 0.36, height: 6)
                        .environment(\.layoutDirection, .leftToRight)
                        Text(stage).font(Theme.label(11, .semibold)).foregroundStyle(Theme.dim)
                    }
                    .padding(.top, 6)
                    if g.size.height > 400 {
                        Text(tip).font(Theme.label(11)).foregroundStyle(Theme.text.opacity(0.75)).multilineTextAlignment(.center)
                            .frame(maxWidth: g.size.width * 0.5)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityIdentifier("screen.loading")
    }

    private var stage: String {
        if progress < 0.35 { return T("Starting the camera…", "تشغيل الكاميرا…") }
        if progress < 0.7 { return T("Loading your weapon…", "تحميل سلاحك…") }
        return T("Mapping your room…", "مسح غرفتك…")
    }

    private var tip: String {
        let tips = [T("Clear a space around you and keep your eyes on the room.", "فضّي مكان حولك وانتبه للغرفة."),
                    T("Tap ZOOM to aim closer. The sniper has a 4x scope.", "اضغط زوم حتى تقرّب. القناص بيه منظار ٤x."),
                    T("Tap DODGE when an orange orb comes at you.", "اضغط تفادي لما تجيك كرة برتقالية."),
                    T("Shots hit exactly what is under the crosshair.", "الطلقة تصيب بالضبط اللي تحت علامة التصويب.")]
        return tips[mode.rawValue.count % tips.count]
    }
}

// MARK: - Scope (sniper 4x) and tutorial

struct ScopeOverlay: View {
    let range: Int
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let r = g.size.height * 0.46
            let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: g.size))
                    p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                }
                .fill(Color.black.opacity(0.93), style: FillStyle(eoFill: true))
                Circle().stroke(Color.black, lineWidth: 6).frame(width: r * 2, height: r * 2).position(c)
                Circle().stroke(tint.opacity(0.5), lineWidth: 1).frame(width: r * 2 - 10, height: r * 2 - 10).position(c)
                Path { p in
                    p.move(to: CGPoint(x: c.x - r, y: c.y)); p.addLine(to: CGPoint(x: c.x - 10, y: c.y))
                    p.move(to: CGPoint(x: c.x + 10, y: c.y)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                    p.move(to: CGPoint(x: c.x, y: c.y - r)); p.addLine(to: CGPoint(x: c.x, y: c.y - 10))
                    p.move(to: CGPoint(x: c.x, y: c.y + 10)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
                    for i in 1...4 {
                        let d = CGFloat(i) * r / 5
                        p.move(to: CGPoint(x: c.x - 4, y: c.y + d)); p.addLine(to: CGPoint(x: c.x + 4, y: c.y + d))
                        p.move(to: CGPoint(x: c.x + d, y: c.y - 4)); p.addLine(to: CGPoint(x: c.x + d, y: c.y + 4))
                        p.move(to: CGPoint(x: c.x - d, y: c.y - 4)); p.addLine(to: CGPoint(x: c.x - d, y: c.y + 4))
                    }
                }
                .stroke(Color.black.opacity(0.85), lineWidth: 1.6)
                Circle().fill(Color.red).frame(width: 4, height: 4).position(c)
                Text(range > 0 ? "\(range) M" : "-- M").font(Theme.number(13)).foregroundStyle(tint)
                    .position(x: c.x + r * 0.55, y: c.y + r * 0.62)
                Text("4×").font(Theme.number(13)).foregroundStyle(tint).position(x: c.x - r * 0.55, y: c.y + r * 0.62)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityIdentifier("hud.scope")
    }
}

struct TutorialBanner: View {
    let step: Int
    let skip: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: ["hand.tap.fill", "arrow.left.and.right", "plus.magnifyingglass"][max(0, min(2, step))])
                .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.amberHot)
            VStack(alignment: .leading, spacing: 1) {
                Text(T("TRAINING", "تدريب") + " \(step + 1)/3").font(Theme.label(10, .heavy)).foregroundStyle(Theme.teal)
                Text(text).font(Theme.label(13, .semibold)).foregroundStyle(Theme.text)
            }
            Button(action: skip) {
                Text(T("Skip", "تخطي")).font(Theme.label(11, .bold)).foregroundStyle(Theme.dim)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.62)))
        .overlay(Capsule().stroke(Theme.teal.opacity(0.5), lineWidth: 1))
        .accessibilityIdentifier("hud.tutorial")
    }
    private var text: String {
        switch step {
        case 0: return T("Put the crosshair on a drone and hold FIRE", "حط علامة التصويب على درون واضغط إطلاق")
        case 1: return T("Tap DODGE to slide away from an orb", "اضغط تفادي حتى تنزاح عن الكرة")
        default: return T("Tap ZOOM to aim closer, tap again to stop", "اضغط زوم حتى تقرّب، واضغط مرة ثانية حتى ترجع")
        }
    }
}

// MARK: - Daily reward + missions (build 38)

struct DailyRewardSheet: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    let close: () -> Void
    @State private var claimed: Int?
    var body: some View {
        let next = DailyLogin.nextIndex(store.profile)
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea().onTapGesture { if claimed != nil { close() } }
            GlassPanel(tint: Theme.amber) {
                VStack(spacing: 12) {
                    Text(T("DAILY REWARD", "جائزة اليوم")).font(Theme.title(24)).foregroundStyle(Theme.amberHot)
                    HStack(spacing: 8) {
                        ForEach(0..<DailyLogin.rewards.count, id: \.self) { i in
                            dayCell(i, next: next)
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    if let n = claimed {
                        Text("+\(n.grouped) " + T("Sparks", "شرارة")).font(Theme.title(22)).foregroundStyle(Theme.text)
                        AmberButton(title: T("CONTINUE", "استمرار"), height: 42, minWidth: 200, action: close)
                    } else {
                        AmberButton(title: T("CLAIM", "استلم"), height: 42, minWidth: 200) {
                            let n = store.claimLogin()
                            Haptics.shared.reward()
                            SFX.shared.play("spin_win", volume: 0.7)
                            withAnimation(.spring(duration: 0.4)) { claimed = n }
                        }
                        .accessibilityIdentifier("daily.claim")
                    }
                    Text(T("Come back every day: day 7 pays the most. Missing a day starts again at day 1.", "ارجع كل يوم: اليوم السابع أكثر جائزة. إذا فوّتت يوم ترجع لليوم الأول."))
                        .font(Theme.label(11)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).frame(maxWidth: 480)
                }
                .padding(4)
            }
        }
        .accessibilityIdentifier("daily.sheet")
    }

    private func dayCell(_ i: Int, next: Int) -> some View {
        let done = claimed != nil ? i <= next : i < next
        let today = i == next
        return VStack(spacing: 4) {
            Text(T("DAY", "يوم") + " \(i + 1)").font(Theme.label(9, .heavy)).foregroundStyle(today ? Theme.amberHot : Theme.dim)
            CrystalIcon(size: i == 6 ? 26 : 18)
            Text(DailyLogin.rewards[i].grouped).font(Theme.number(11)).foregroundStyle(Theme.text)
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 11)).foregroundStyle(done ? Theme.teal : Theme.dim.opacity(0.5))
        }
        .frame(width: 58, height: 92)
        .background(Plate(cut: 6).fill(today ? Theme.amber.opacity(0.22) : Color.white.opacity(0.05)))
        .overlay(Plate(cut: 6).stroke(today ? Theme.amberHot : Theme.steel.opacity(0.25), lineWidth: today ? 2 : 1))
    }
}

struct MissionsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    let close: () -> Void
    var body: some View {
        let p = store.profile
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea().onTapGesture(perform: close)
            GlassPanel(tint: Theme.teal) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(T("DAILY MISSIONS", "المهام اليومية")).font(Theme.title(22)).foregroundStyle(Theme.text)
                        Spacer()
                        ResetTimer()
                    }
                    ForEach(p.missions, id: \.self) { id in
                        if let m = Missions.mission(id) { row(m, p) }
                    }
                    HStack {
                        Spacer()
                        GlassButton(title: T("Close", "إغلاق"), tint: Theme.steel, height: 38, action: close).frame(width: 180)
                    }
                }
                .frame(width: 520)
            }
        }
        .onAppear { store.rollMissions() }
        .accessibilityIdentifier("missions.sheet")
    }

    private func row(_ m: Mission, _ p: Profile) -> some View {
        let v = p.missionProgress[m.id] ?? 0
        let done = v >= m.goal
        let claimed = p.missionsClaimed.contains(m.id)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(m.title).font(Theme.label(13, .semibold)).foregroundStyle(Theme.text)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(done ? Theme.teal : Theme.amber).frame(width: 260 * CGFloat(min(1, Double(v) / Double(max(1, m.goal)))))
                }
                .frame(width: 260, height: 5)
                .environment(\.layoutDirection, .leftToRight)
            }
            Spacer()
            HStack(spacing: 3) {
                CrystalIcon(size: 13)
                Text(m.sparks.grouped).font(Theme.number(12)).foregroundStyle(Theme.amberHot)
                Text("+\(m.xp) XP").font(Theme.label(10, .bold)).foregroundStyle(Theme.dim)
            }
            .environment(\.layoutDirection, .leftToRight)
            if claimed {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.teal).frame(width: 90)
            } else {
                Button {
                    if store.claimMission(m.id) { Haptics.shared.reward(); SFX.shared.play("spin_win", volume: 0.6); app.say("+\(m.sparks.grouped) " + T("Sparks", "شرارة")) }
                } label: {
                    Text(done ? T("CLAIM", "استلم") : "\(v)/\(m.goal)").font(Theme.label(12, .heavy))
                        .foregroundStyle(done ? Color.black : Theme.dim)
                        .frame(width: 90, height: 30)
                        .background(Capsule().fill(done ? Theme.amberHot : Color.white.opacity(0.08)))
                }
                .disabled(!done)
                .accessibilityIdentifier("mission." + m.id)
            }
        }
        .padding(8)
        .background(Plate(cut: 6).fill(Color.white.opacity(0.04)))
    }
}

// MARK: - Sparks history (build 38)

struct SparkHistoryView: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let log = store.profile.sparkLog
        VStack(alignment: .leading, spacing: 4) {
            if log.isEmpty {
                InfoText(T("No Sparks moved yet.", "ما صار أي حركة بالشرارات بعد."))
            }
            ForEach(Array(log.prefix(60))) { e in
                HStack(spacing: 8) {
                    Text(e.amount > 0 ? "+\(e.amount.grouped)" : (e.amount == 0 ? "0" : "−\((-e.amount).grouped)"))
                        .font(Theme.number(13)).foregroundStyle(e.amount > 0 ? Theme.teal : (e.amount == 0 ? Theme.dim : Theme.amberHot))
                        .frame(width: 90, alignment: .leading)
                    if e.test {
                        Text("TEST").font(Theme.label(9, .heavy)).foregroundStyle(.black).padding(.horizontal, 4).background(Capsule().fill(Theme.amberHot))
                    }
                    Text(e.text).font(Theme.label(12)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text(Self.when(e.date)).font(Theme.label(10)).foregroundStyle(Theme.dim)
                    Text("= \(e.balance.grouped)").font(Theme.number(10)).foregroundStyle(Theme.dim).frame(width: 80, alignment: .trailing)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .accessibilityIdentifier("sparkHistory")
    }
    static func when(_ t: Double) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMM d HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date(timeIntervalSince1970: t))
    }
}
