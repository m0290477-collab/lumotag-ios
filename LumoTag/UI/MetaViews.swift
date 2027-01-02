import LinkPresentation
import SwiftUI
import UIKit

/// Build 47 (owner: a lean project): builds 38-41 screens and pieces in one file: backdrops, cosmetics, crates, profile
/// cards, deals, season, friends lobby, price tags, frames, season card, share card, charts.

// MARK: - ===== from Build38Views.swift =====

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

// MARK: - ===== from Build39Views.swift =====

extension Notification.Name {
    /// Build 39: a Sparks chip was tapped while the Store is already open.
    static let openSparks = Notification.Name("babylon.openSparks")
}

// MARK: - Crate art (drawn, no image files)

/// A chunky sci-fi crate in its tier colour: three shaded faces, glowing straps and seams, a tier emblem, a lid
/// that lifts with `open` (0...1). Used in the Crates tab and the opening animation.
struct CrateArt: View {
    let tint: Color
    var open: Double = 0
    @State private var glow = false
    var body: some View {
        GeometryReader { g in
            let w = min(g.size.width, g.size.height * 1.15)
            let h = w * 0.86
            let cx = g.size.width / 2
            let top = (g.size.height - h) / 2 + h * 0.12
            let lift = CGFloat(open) * h * 0.22
            ZStack {
                Ellipse().fill(tint.opacity(glow ? 0.38 : 0.22)).frame(width: w * 1.05, height: h * 0.3).blur(radius: 12)
                    .position(x: cx, y: top + h * 0.82)
                // left face
                Path { p in
                    p.move(to: CGPoint(x: cx - w * 0.44, y: top + h * 0.28)); p.addLine(to: CGPoint(x: cx, y: top + h * 0.44))
                    p.addLine(to: CGPoint(x: cx, y: top + h * 0.92)); p.addLine(to: CGPoint(x: cx - w * 0.44, y: top + h * 0.74)); p.closeSubpath()
                }.fill(LinearGradient(colors: [tint.opacity(0.55), Color(hex: 0x0B0F14)], startPoint: .top, endPoint: .bottom))
                // right face
                Path { p in
                    p.move(to: CGPoint(x: cx + w * 0.44, y: top + h * 0.28)); p.addLine(to: CGPoint(x: cx, y: top + h * 0.44))
                    p.addLine(to: CGPoint(x: cx, y: top + h * 0.92)); p.addLine(to: CGPoint(x: cx + w * 0.44, y: top + h * 0.74)); p.closeSubpath()
                }.fill(LinearGradient(colors: [tint.opacity(0.3), Color(hex: 0x06080B)], startPoint: .top, endPoint: .bottom))
                // straps + seams
                Path { p in
                    p.move(to: CGPoint(x: cx - w * 0.22, y: top + h * 0.36)); p.addLine(to: CGPoint(x: cx - w * 0.22, y: top + h * 0.83))
                    p.move(to: CGPoint(x: cx + w * 0.22, y: top + h * 0.36)); p.addLine(to: CGPoint(x: cx + w * 0.22, y: top + h * 0.83))
                    p.move(to: CGPoint(x: cx, y: top + h * 0.44)); p.addLine(to: CGPoint(x: cx, y: top + h * 0.92))
                }.stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).shadow(color: tint, radius: glow ? 6 : 3)
                // emblem
                Image(systemName: "hexagon.fill").font(.system(size: w * 0.16, weight: .bold)).foregroundStyle(tint)
                    .overlay(Image(systemName: "bolt.fill").font(.system(size: w * 0.08, weight: .black)).foregroundStyle(.black.opacity(0.7)))
                    .position(x: cx + w * 0.22, y: top + h * 0.6).shadow(color: tint, radius: 4)
                // light from inside when the lid lifts
                if open > 0 {
                    Ellipse().fill(RadialGradient(colors: [.white, tint, .clear], center: .center, startRadius: 0, endRadius: w * 0.4))
                        .frame(width: w * 0.9, height: h * 0.45).position(x: cx, y: top + h * 0.3).opacity(open)
                }
                // lid (top face)
                Path { p in
                    p.move(to: CGPoint(x: cx, y: top + h * 0.12)); p.addLine(to: CGPoint(x: cx + w * 0.44, y: top + h * 0.28))
                    p.addLine(to: CGPoint(x: cx, y: top + h * 0.44)); p.addLine(to: CGPoint(x: cx - w * 0.44, y: top + h * 0.28)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint, tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Path { p in
                    p.move(to: CGPoint(x: cx, y: top + h * 0.12)); p.addLine(to: CGPoint(x: cx + w * 0.44, y: top + h * 0.28))
                    p.addLine(to: CGPoint(x: cx, y: top + h * 0.44)); p.addLine(to: CGPoint(x: cx - w * 0.44, y: top + h * 0.28)); p.closeSubpath()
                }.stroke(Color.white.opacity(0.55), lineWidth: 1))
                .offset(y: -lift)
                .rotationEffect(.degrees(-open * 8), anchor: .center)
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.4).repeatForever()) { glow = true } }
        .accessibilityHidden(true)
    }
}

// MARK: - Profile cards

/// The worn profile card behind the player card / mini profile. Legendary+ cards move (a slow light sweep).
struct ProfileCardArt: View {
    let item: Cosmetic
    /// Build 41 (owner IMG_0369: the store grid was heavy): thumbnails are still; only the selected card animates.
    var animate = true
    var body: some View {
        ZStack {
            LinearGradient(colors: [item.color, item.color2], startPoint: .topLeading, endPoint: .bottomTrailing)
            // build 40: each card its own pattern (not only a recolour)
            Pattern40(seed: Seed40.of(item.id), c1: item.color, c2: item.color2).opacity(0.7)
            GeometryReader { g in
                Image(systemName: item.symbol).font(.system(size: g.size.height * 0.9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.08)).position(x: g.size.width * 0.82, y: g.size.height * 0.5)
            }
            if item.animated && animate && !SnapshotEnv.active {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, Color.white.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.35)
                            .offset(x: CGFloat((t * 0.35).truncatingRemainder(dividingBy: 1)) * g.size.width * 1.6 - g.size.width * 0.4)
                    }
                }
            }
            LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
        }
    }
}

struct ProfileCardsTab: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @Binding var preview: PreviewItem?
    var body: some View {
        let p = store.profile
        let cards = Cosmetics.list(.card).filter { !Cosmetics.isDefault($0.id) && !p.ownsCos($0.id) }.sorted { $0.rarity > $1.rarity }
        VStack(alignment: .leading, spacing: 8) {
            Text(T("PROFILE CARDS · shown on your profile and to friends", "بطاقات الحساب · تنعرض بملفك وللأصدقاء")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
            // build 40 (owner IMG_0352: "Mol...", "REC...", prices wrapped): two wide columns so the card reads in full
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                ForEach(cards) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        PlayerCard(profile: p, override: c).frame(height: 112).allowsHitTesting(false)
                        HStack(spacing: 5) {
                            Text(c.name).font(Theme.label(11, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                            RarityTag(r: c.rarity)
                            Spacer(minLength: 0)
                            if c.price > 0 {
                                PriceTag(price: c.price, size: 12)
                            } else {
                                Text(T("Crates", "صناديق")).font(Theme.label(10, .bold)).foregroundStyle(Theme.dim)
                            }
                        }
                    }
                    .padding(6)
                    .tierFrame(c.rarity)
                    .onTapGesture {
                        store.noteLooked(c.id)
                        guard c.price > 0 else { app.say(T("From crates or the Shard shop.", "من الصناديق أو متجر الشظايا.")); return }
                        if p.level < c.unlockLevel { app.say(T("Reach level \(c.unlockLevel) to buy this.", "وصل المستوى \(c.unlockLevel) حتى تشتريه.")); return }
                        if store.buyCosmetic(c.id, price: c.price) { Haptics.shared.reward(); store.wear(c.id); app.say(c.name) }
                        else { app.needSparks(c.price, have: store.profile.sparks) }
                    }
                    .accessibilityIdentifier("store.card." + c.id)
                }
            }
        }
    }
}

// MARK: - Tier weapons

struct TierWeaponsTab: View {
    @EnvironmentObject var store: ProfileStore
    @Binding var preview: PreviewItem?
    var body: some View {
        let p = store.profile
        VStack(alignment: .leading, spacing: 8) {
            // build 40 (owner IMG_0354: "PRO" overlapped): one chip per tier with room, the rule on its own line
            HStack(spacing: 10) {
                ForEach(0..<Tiers.count, id: \.self) { t in
                    HStack(spacing: 4) {
                        Circle().fill(Tiers.rarity(t).color).frame(width: 8, height: 8)
                        Text(Tiers.rarity(t).title).font(Theme.label(10, .heavy)).foregroundStyle(Tiers.rarity(t).color).lineLimit(1).fixedSize()
                    }
                }
                Spacer(minLength: 0)
            }
            Text(T("+13% damage, faster fire and reload, more range per tier", "+١٣٪ ضرر ورمي وتعبئة أسرع ومدى أكثر لكل درجة"))
                .font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
            ForEach(Catalog.weapons) { base in
                let list = (0..<Tiers.count).map { Catalog.weapon(Tiers.variantID(base.id, $0)) }.filter { !p.owns(weapon: $0.id) }
                if !list.isEmpty {
                    Text(base.name).font(Theme.label(11, .heavy)).foregroundStyle(Theme.text).padding(.top, 2)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                        ForEach(list) { w in TierWeaponCard(weapon: w, level: p.level).onTapGesture { preview = .weapon(w.id) } }
                    }
                }
            }
        }
    }
}

struct TierWeaponCard: View {
    let weapon: Weapon
    let level: Int
    /// In My Items: no price line.
    var mine = false
    var body: some View {
        let c = weapon.tierColor
        VStack(spacing: 2) {
            Art.image(Art.thumb(weapon.id, weapon.defaultSkin)).resizable().scaledToFit().frame(height: 40)
                .shadow(color: weapon.beamColor.opacity(0.7), radius: 5 + CGFloat(weapon.tier) * 2)
            Text(weapon.tierRarity.title).font(Theme.label(9, .heavy)).foregroundStyle(c).lineLimit(1)
            Text("DMG \(weapon.damage) · \(String(format: "%.1f", weapon.fireRate))/s").font(Theme.number(9)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
            if mine {
                EmptyView()
            } else if weapon.price == 0 && weapon.tier == 4 {
                Text(T("Mastery 10 + Legendary", "إتقان ١٠ + الأسطوري"))   // b46: Mythic weapons are earned by play.font(Theme.label(9, .bold)).foregroundStyle(Theme.dim).lineLimit(1)
            } else if level < weapon.unlockLevel {
                Label(T("LV \(weapon.unlockLevel)", "مستوى \(weapon.unlockLevel)"), systemImage: "lock.fill").font(Theme.label(9, .bold)).foregroundStyle(Theme.dim)
            } else {
                PriceTag(price: weapon.price, size: 10)
            }
        }
        .padding(5)
        .frame(maxWidth: .infinity)
        .tierFrame(weapon.tierRarity, cut: 6)
        .accessibilityIdentifier("store.tier." + weapon.id)
    }
}

// MARK: - Smart deals

struct Countdown: View {
    let to: Date
    var color: Color = Theme.amberHot
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let s = max(0, Int(to.timeIntervalSince(tl.date)))
            // b42: over a day reads as days + hours ("51d 14h"), not "1238:07:52"
            Text(s >= 86_400 ? T("\(s / 86_400)d \((s / 3600) % 24)h", "\(s / 86_400) يوم \((s / 3600) % 24) س") : String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60))
                .font(Theme.number(12)).foregroundStyle(color)
        }
    }
}

struct DealsTab: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @Binding var preview: PreviewItem?
    var body: some View {
        let p = store.profile
        let deals = Deals39.today(p)
        VStack(alignment: .leading, spacing: 10) {
            if let sp = Deals39.special(p), let c = sp.item {
                HStack(spacing: 12) {
                    CosmeticVisual(item: c).frame(width: 110, height: 76)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(T("ONE-TIME SPECIAL · never comes back", "عرض لمرة وحدة · ما يرجع أبد")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.danger)
                        Text(c.name).font(Theme.title(18)).foregroundStyle(Theme.text).lineLimit(1)
                        HStack(spacing: 6) { RarityTag(r: c.rarity); Text(T("Ends in", "ينتهي بعد")).font(Theme.label(10)).foregroundStyle(Theme.dim); Countdown(to: sp.ends, color: Theme.danger) }
                    }
                    Spacer()
                    PriceButton(title: T("BUY", "اشترِ"), price: Deals39.price(sp), afford: p.sparks >= Deals39.price(sp)) {
                        if store.buyDeal(sp) { Haptics.shared.reward(); store.wear(c.id); app.say(c.name) } else { app.needSparks(Deals39.price(sp), have: store.profile.sparks) }
                    }
                    .accessibilityIdentifier("deal.special")
                }
                .padding(10)
                .background(Plate(cut: 10).fill(LinearGradient(colors: [Theme.danger.opacity(0.25), Color.black.opacity(0.6)], startPoint: .leading, endPoint: .trailing)))
                .overlay(Plate(cut: 10).stroke(Theme.danger.opacity(0.8), lineWidth: 1.2))
            }
            HStack {
                Text(T("PICKED FOR YOU TODAY", "مختارة إلك اليوم")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
                Spacer()
                Text(T("New deals in", "عروض جديدة بعد")).font(Theme.label(10)).foregroundStyle(Theme.dim)
                Countdown(to: StoreRotation.nextReset(Date()))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(deals) { d in
                    if let c = d.item {
                        let price = Deals39.price(d)
                        CosmeticCard(item: c, price: price, discount: d.off, owned: p.ownsCos(c.id), worn: p.wearing(c.cat) == c.id)
                            .onTapGesture {
                                if store.buyDeal(d) { Haptics.shared.reward(); store.wear(c.id); app.say(c.name) } else { app.needSparks(price, have: store.profile.sparks) }
                            }
                    }
                }
            }
            Text(T("Deals are chosen on this phone from what you do not own yet and what you looked at. Sparks prices only; App Store prices never change.",
                   "العروض تنختار على جهازك من اللي ما عندك والي شفته. أسعار الشرارات بس؛ أسعار App Store ما تتغير."))
                .font(Theme.label(10)).foregroundStyle(Theme.dim)
        }
    }
}

// MARK: - My Items (k)

struct MyItemsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    enum Sec: Hashable { case weapons, skins, cat(Cosmetic.Cat), history }
    @State private var sec: Sec = .weapons
    @State private var tier: Int = -1

    private var sections: [(Sec, String, String)] {
        [(.weapons, T("Weapons", "الأسلحة"), "scope"), (.skins, T("Skins", "الأشكال"), "paintpalette.fill")]
        + Cosmetic.Cat.allCases.filter { $0 != .flag }.map { (Sec.cat($0), $0.title, $0.icon) }
        + [(.history, T("History", "السجل"), "clock.arrow.circlepath")]
    }

    var body: some View {
        let p = store.profile
        ZStack {
            MenuBackdrop(fallback: "bg_armory", dim: 0.5)
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    BackButton(title: T("MY ITEMS", "أغراضي")) { app.go(.home) }
                    Spacer()
                    CurrencyChip(amount: p.sparks)
                }
                HStack(alignment: .top, spacing: 10) {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(sections, id: \.0) { s in
                                Button { Haptics.shared.tick(); sec = s.0 } label: {
                                    Label(s.1, systemImage: s.2).font(Theme.label(11, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                                        .foregroundStyle(sec == s.0 ? Color.black : Theme.text)
                                        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading).padding(.horizontal, 7)
                                        .background(Plate(cut: 4).fill(sec == s.0 ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                                }
                            }
                        }
                    }
                    .frame(width: 128)
                    VStack(alignment: .leading, spacing: 6) {
                        if sec != .history {
                            HStack(spacing: 5) {
                                tierChip(-1, T("ALL", "الكل"), Theme.steel)
                                ForEach(0..<Tiers.count, id: \.self) { t in tierChip(t, Tiers.rarity(t).title, Tiers.rarity(t).color) }
                            }
                        }
                        ScrollView(.vertical, showsIndicators: false) { content(p) }
                    }
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 10)
        }
        .accessibilityIdentifier("screen.items")
    }

    private func tierChip(_ t: Int, _ title: String, _ c: Color) -> some View {
        Button { tier = t } label: {
            Text(title).font(Theme.label(10, .heavy)).lineLimit(1).foregroundStyle(tier == t ? Color.black : c)
                .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(tier == t ? c : Color.black.opacity(0.5)))
        }
    }

    @ViewBuilder private func content(_ p: Profile) -> some View {
        switch sec {
        case .weapons:
            let ws = p.ownedWeapons.map { Catalog.weapon($0) }.filter { tier < 0 || $0.tier == tier }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 5), spacing: 7) {
                ForEach(ws) { w in
                    VStack(spacing: 3) {
                        TierWeaponCard(weapon: Weapon(id: w.id, nameEN: w.nameEN, nameAR: w.nameAR, rarity: w.rarity, damage: w.damage, interval: w.interval,
                                                      magazine: w.magazine, reload: w.reload, overheats: w.overheats, range: w.range, price: 0,
                                                      defaultSkin: p.skin(for: w.id), sound: w.sound, style: w.style, beam: w.beam, kick: w.kick, zoom: w.zoom,
                                                      descEN: w.descEN, descAR: w.descAR), level: 999, mine: true)
                        Text(w.name).font(Theme.label(9, .bold)).foregroundStyle(Theme.text).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                        equipButton(p.equipped == w.id) { store.equip(w.id, skin: p.skin(for: w.id)) }
                    }
                }
            }
        case .skins:
            let keys = p.ownedSkins.filter { k in tier < 0 || Crates.skinRarity(String(k.split(separator: ".").last ?? "")).rank == tier }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(keys, id: \.self) { k in
                    let parts = k.split(separator: ".").map(String.init)
                    let w = parts.first ?? "vex", s = parts.last ?? "factory"
                    VStack(spacing: 3) {
                        Art.image(Art.thumb(w, s)).resizable().scaledToFit().frame(height: 36)
                        Text(Catalog.skin(s).name).font(Theme.label(9, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                        equipButton(p.skin(for: w) == s && p.equipped == w) { store.equip(w, skin: s) }.disabled(!p.owns(weapon: w))
                    }
                    .padding(5).background(Plate(cut: 6).fill(Color.black.opacity(0.45)))
                }
            }
        case .cat(let c):
            let items = Cosmetics.list(c).filter { p.ownsCos($0.id) && (tier < 0 || $0.rarity.rank == tier) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(items) { i in
                    let worn = (p.wearing(c) ?? "\(c.rawValue).default") == i.id
                    VStack(spacing: 3) {
                        CosmeticCard(item: i, price: 0, owned: true, worn: worn)
                        equipButton(worn) { worn ? store.wear("\(c.rawValue).default") : store.wear(i.id) }
                    }
                }
            }
        case .history:
            VStack(alignment: .leading, spacing: 3) {
                Text(T("PURCHASES", "المشتريات")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
                if p.x.purchases.isEmpty { Text(T("Nothing bought yet.", "ما اشتريت شي بعد.")).font(Theme.label(12)).foregroundStyle(Theme.dim) }
                ForEach(p.x.purchases) { b in
                    HStack {
                        Text(b.name).font(Theme.label(11, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        Text((b.currency == "shards" ? "◆ " : "") + b.price.grouped).font(Theme.number(11)).foregroundStyle(b.currency == "shards" ? Theme.teal : Theme.amberHot)
                        Text(ProfileView.ago(b.date)).font(Theme.label(10)).foregroundStyle(Theme.dim).frame(width: 56, alignment: .trailing)
                    }
                }
                Text(T("SPARKS HISTORY", "سجل الشرارات")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot).padding(.top, 8)
                ForEach(p.sparkLog.prefix(60)) { e in
                    HStack {
                        Text(e.text + (e.test ? " · TEST" : "")).font(Theme.label(11)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        Text((e.amount > 0 ? "+" : "") + e.amount.grouped).font(Theme.number(11)).foregroundStyle(e.amount > 0 ? Theme.teal : Theme.danger)
                        Text(e.balance.grouped).font(Theme.number(10)).foregroundStyle(Theme.dim).frame(width: 64, alignment: .trailing)
                    }
                }
            }
            .padding(10).background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        }
    }

    private func equipButton(_ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.shared.tick(); action() } label: {
            Text(on ? T("UNEQUIP", "شيله") : T("EQUIP", "جهّز")).font(Theme.label(9.5, .heavy)).lineLimit(1)
                .foregroundStyle(on ? Theme.text : Color.black)
                .frame(maxWidth: .infinity, minHeight: 22)
                .background(Capsule().fill(on ? Color.black.opacity(0.55) : Theme.teal))
        }
    }
}

// MARK: - Season (o) · build 40: green hanging-gardens look, nothing clipped, big reward tiles with real art

struct SeasonView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    /// Build 43 (owner IMG_0386: "remove all of this"): missions and goals live behind the "?" button, not under the track.
    @State private var info: Bool
    /// b44: the reward close-up (index = (level - 1) * 2 + (premium ? 1 : 0)); nil = closed
    @State private var preview: Int?
    init(info: Bool = false, preview: Int? = nil) { _info = State(initialValue: info); _preview = State(initialValue: preview) }
    var body: some View {
        let p = store.profile
        let th = Season39.theme()
        let lv = Season39.level(p.x.seasonXP)
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0E3A22), Color(hex: 0x03110A)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                ScreenAmbience(kind: .season)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 10) {
                        BackButton(title: T("SEASON", "الموسم")) { app.go(.home) }
                        VStack(alignment: .leading, spacing: 1) {
                            Label(th.name, systemImage: th.symbol).font(Theme.title(16)).foregroundStyle(Color(hex: 0x8CFF9A)).lineLimit(1).minimumScaleFactor(0.7)
                            HStack(spacing: 4) { Text(T("Ends in", "ينتهي بعد")).font(Theme.label(10)).foregroundStyle(Theme.dim); Countdown(to: Season39.ends()) }
                        }
                        Spacer()
                        Button { Haptics.shared.ui(); withAnimation(.easeOut(duration: 0.2)) { info = true } } label: {
                            Image(systemName: "questionmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(Theme.text)
                                .frame(width: 38, height: 38).background(Circle().fill(Color.black.opacity(0.5))).overlay(Circle().stroke(Color(hex: 0x8CFF9A).opacity(0.6), lineWidth: 1))
                        }
                        .accessibilityIdentifier("season.info")
                        CurrencyChip(amount: p.sparks)
                    }
                    passHeader(p, lv)
                    if !p.x.seasonPremium, Season41.product(Season41.number()) != nil {
                        Text(T("Premium pass (one-time purchase): unlocks the Season 1 premium rewards. Every reward you reach is yours forever.",
                               "التذكرة المميزة (شراء مرة وحدة): تفتح جوائز الموسم ١ المميزة. كل جائزة توصلها تبقى إلك للأبد."))
                            .font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    // the reward track is the screen: two rows of big tiles filling the rest of the height
                    let cell = max(64, min(132, (g.size.height - 150) / 2 - 24))
                    track(p, lv, cell: cell)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 22).padding(.vertical, 10)
                if info { infoSheet(p, size: g.size) }
                if let sel = preview { SeasonRewardPreview44(index: sel, close: { withAnimation { preview = nil } }).transition(.opacity) }
            }
        }
        .onAppear { store.update { Season39.roll(&$0) } }
        .accessibilityIdentifier("screen.season")
    }

    /// The "?" sheet: how XP is earned (weekly + season missions, daily cap) and the pass goals.
    private func infoSheet(_ p: Profile, size: CGSize) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { withAnimation { info = false } }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(T("HOW TO LEVEL UP", "شلون تصعد مستوى")).font(Theme.title(17)).foregroundStyle(Color(hex: 0x8CFF9A))
                    Spacer()
                    Button { withAnimation { info = false } } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.text).frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    .accessibilityIdentifier("season.info.close")
                }
                seasonFacts(p)
                ScrollView(.vertical, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        missions(p)
                        ranking(p)
                    }
                }
            }
            .padding(14)
            .frame(width: min(size.width - 40, 760), height: min(size.height - 30, 430))
            .background(Plate(cut: 12).fill(Color(hex: 0x06180E)))
            .overlay(Plate(cut: 12).stroke(Color(hex: 0x8CFF9A).opacity(0.5), lineWidth: 1))
        }
        .transition(.opacity)
        .accessibilityIdentifier("season.sheet")
    }

    private func passHeader(_ p: Profile, _ lv: Int) -> some View {
        HStack(spacing: 10) {
            Text(T("PASS LEVEL ", "مستوى التذكرة ") + "\(lv)/\(Season39.levels)").font(Theme.title(16)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
            ProgressView(value: Double(p.x.seasonXP % Season39.xpPerLevel) / Double(Season39.xpPerLevel)).tint(Color(hex: 0x5BFF6A)).frame(width: 130)
            Text("\(p.x.seasonXP % Season39.xpPerLevel)/\(Season39.xpPerLevel) XP").font(Theme.number(11)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            if p.x.seasonPremium {
                Label(T("PREMIUM · OWNED", "المميزة · مملوكة"), systemImage: "crown.fill").font(Theme.label(12, .heavy)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
            } else if Season41.product(Season41.number()) == nil {
                // b43 (audit C1): only Season 1 has a pass product; later seasons show a clean state, never a dead button
                Label(T("Premium pass: Season 1 only", "التذكرة المميزة: الموسم ١ بس"), systemImage: "crown").font(Theme.label(11, .bold)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
            } else {
                // build 40 (owner IMG_0356: "PREMIUM P..."): a compact button that always shows its whole label
                // build 41 (owner 20:37 PST): the premium pass is a real-money non-consumable for this season
                Button {
                    guard let pid = Season41.product(Season41.number()) else { return }
                    Task { @MainActor in await Shop.shared.buy(pid) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "crown.fill").font(.system(size: 13, weight: .bold))
                        Text(T("PREMIUM PASS", "التذكرة المميزة")).font(Theme.title(15)).lineLimit(1).fixedSize()
                        Text(Shop.shared.passPrice).font(Theme.number(13)).lineLimit(1).fixedSize()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(Hex(cut: 8).fill(LinearGradient(colors: [Color(hex: 0xF2A23A), Color(hex: 0xB85E12)], startPoint: .top, endPoint: .bottom)))
                    .overlay(Hex(cut: 8).stroke(Theme.amberHot, lineWidth: 1.2))
                }
                .buttonStyle(PressScale())
                .fixedSize()
                .accessibilityIdentifier("season.buy")
                Button { Task { @MainActor in await Shop.shared.restore() } } label: {
                    Text(T("Restore", "استرجاع")).font(Theme.label(11, .bold)).foregroundStyle(Theme.teal).lineLimit(1).fixedSize()
                }
                .accessibilityIdentifier("season.restore.top")
            }
        }
    }

    /// Build 41: season length, end date, XP per level and today's match XP (soft cap) in one line.
    private func seasonFacts(_ p: Profile) -> some View {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
        df.locale = Locale(identifier: L.isAR ? "ar" : "en_US")
        let today = p.x41.seasonDay == SpinWheel.dayKey(TrustedClock.now()) ? p.x41.seasonDayXP : 0
        return HStack(spacing: 10) {
            Text(T("SEASON \(Season41.number())", "الموسم \(Season41.number())")).font(Theme.label(10, .heavy)).foregroundStyle(Color(hex: 0x8CFF9A)).lineLimit(1).fixedSize()
            Text(T("8 weeks · \(df.string(from: Season41.starts())) – \(df.string(from: Season41.ends()))", "٨ أسابيع · \(df.string(from: Season41.starts())) – \(df.string(from: Season41.ends()))"))
                .font(Theme.label(10)).foregroundStyle(Theme.text.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
            Text(T("\(Season41.xpPerLevel.grouped) XP a level", "\(Season41.xpPerLevel.grouped) XP للمستوى")).font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            Text(T("Match XP today \(today.grouped)/\(Season41.dayHard.grouped)", "XP الجولات اليوم \(today.grouped)/\(Season41.dayHard.grouped)"))
                .font(Theme.number(10)).foregroundStyle(today >= Season41.dayHard ? Theme.amberHot : Theme.dim).lineLimit(1).fixedSize()
            if !p.x.seasonPremium {
                Button { Task { @MainActor in await Shop.shared.restore() } } label: {
                    Text(T("Restore", "استرجاع")).font(Theme.label(10, .bold)).foregroundStyle(Theme.teal)
                }
                .accessibilityIdentifier("season.restore")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.4)))
        .accessibilityIdentifier("season.facts")
    }

    private func track(_ p: Profile, _ lv: Int, cell: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(spacing: 6) {
                Text(" ").font(Theme.number(10))
                laneLabel(T("FREE", "مجاني"), Color(hex: 0x8CFF9A), h: cell)
                laneLabel(T("PREMIUM", "مميز"), Theme.amberHot, h: cell)
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(1...Season39.levels, id: \.self) { l in
                            VStack(spacing: 6) {
                                Text("\(l)").font(Theme.number(10)).foregroundStyle(l <= lv ? Color(hex: 0x8CFF9A) : Theme.dim)
                                rewardCell(Season39.free(l), cell: cell, claimed: p.x.seasonFree.contains(l), open: l <= lv, locked: false) { withAnimation(.easeOut(duration: 0.2)) { preview = (l - 1) * 2 } }
                                rewardCell(Season39.premium(l), cell: cell, claimed: p.x.seasonPaid.contains(l), open: l <= lv, locked: !p.x.seasonPremium) { withAnimation(.easeOut(duration: 0.2)) { preview = (l - 1) * 2 + 1 } }
                            }
                            .id(l)
                        }
                    }
                    .padding(.trailing, 20)
                }
                .onAppear { proxy.scrollTo(max(1, lv - 1), anchor: .leading) }
            }
        }
        .frame(height: cell * 2 + 30)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func laneLabel(_ t: String, _ c: Color, h: CGFloat) -> some View {
        Text(t).font(Theme.label(10, .heavy)).foregroundStyle(c).rotationEffect(.degrees(-90)).fixedSize().frame(width: 16, height: h)
    }

    private func missions(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // build 41: weekly missions are the main season XP source (+ daily missions +\(Season41.dailyMissionXP) each)
            Text(T("THIS WEEK · +\(Season41.weeklyXP) XP each", "هالأسبوع · +\(Season41.weeklyXP) XP لكل وحدة")).font(Theme.label(11, .heavy)).foregroundStyle(Color(hex: 0x8CFF9A))
            ForEach(Season41.weeklies) { w in
                let cur = p.x41.weekKey == Season41.weekKey(TrustedClock.now())
                let n = cur ? (p.x41.weekly[w.id] ?? 0) : 0
                HStack {
                    Image(systemName: n >= w.goal ? "checkmark.circle.fill" : "circle").foregroundStyle(n >= w.goal ? Theme.teal : Theme.dim)
                    Text(w.title).font(Theme.label(11, .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text("\(n)/\(w.goal)").font(Theme.number(10)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
                }
            }
            Text(T("Daily missions: +\(Season41.dailyMissionXP) XP each", "المهمات اليومية: +\(Season41.dailyMissionXP) XP لكل وحدة")).font(Theme.label(9.5)).foregroundStyle(Theme.dim)
            Text(T("SEASON MISSIONS", "مهمات الموسم")).font(Theme.label(11, .heavy)).foregroundStyle(Color(hex: 0x8CFF9A)).padding(.top, 4)
            ForEach(Season39.missions) { m in
                let n = p.x.seasonMissions[m.id] ?? 0
                HStack {
                    Image(systemName: n >= m.goal ? "checkmark.circle.fill" : "circle").foregroundStyle(n >= m.goal ? Theme.teal : Theme.dim)
                    Text(m.title).font(Theme.label(11, .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text("\(n)/\(m.goal) · +\(m.xp.compact)").font(Theme.number(10)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
                }
            }
        }
        .padding(8).background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
    }

    /// Build 40 (owner: no made-up players): your own season standing and the XP each reward tier needs. Friends' season
    /// tables need Game Center boards the owner has not created yet.
    private func ranking(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(T("YOUR SEASON", "موسمك")).font(Theme.label(11, .heavy)).foregroundStyle(Color(hex: 0x8CFF9A))
            ForEach(Season39.ranking(p), id: \.name) { r in
                HStack {
                    Image(systemName: r.me ? "person.fill" : (p.x.seasonXP >= r.xp ? "checkmark.seal.fill" : "flag.fill"))
                        .font(.system(size: 10)).foregroundStyle(r.me ? Theme.amberHot : (p.x.seasonXP >= r.xp ? Theme.teal : Theme.dim)).frame(width: 14)
                    Text(r.name).font(Theme.label(11, r.me ? .heavy : .semibold)).foregroundStyle(r.me ? Theme.amberHot : Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text(r.xp.compact + " XP").font(Theme.number(10)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
                }
            }
        }
        .padding(8).frame(width: 250).background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
    }

    private func rewardCell(_ r: Season39.Reward, cell: CGFloat, claimed: Bool, open: Bool, locked: Bool, claim: @escaping () -> Void) -> some View {
        let text: String = r.item.map { Purchase39(item: $0, price: 0, currency: "", date: 0).name } ?? (r.sparks > 0 ? r.sparks.grouped : "\(r.shards)")
        let ready = open && !locked && !claimed
        let rar = r.item.flatMap { SeasonRewardArt.rarity($0) }
        let edge: Color = rar?.color ?? Color(hex: 0x5BFF6A)
        let w = cell * 1.05
        return Button { Haptics.shared.ui(); claim() } label: {   // b44: any tile opens its close-up (Claim is there)
            VStack(spacing: 3) {
                ZStack {
                    SeasonRewardArt(reward: r).frame(width: w - 12, height: cell - 30).opacity(claimed ? 0.45 : 1)
                    if claimed { Image(systemName: "checkmark.circle.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.teal) }
                    else if locked {
                        Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.text).padding(4)
                            .background(Circle().fill(Color.black.opacity(0.7))).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                }
                .frame(width: w - 12, height: cell - 30)
                .clipped()
                Text(text).font(Theme.label(cell > 90 ? 10.5 : 9, .bold)).lineLimit(1).minimumScaleFactor(0.55)
                    .foregroundStyle(ready ? Color.black : Theme.text).frame(height: 16).padding(.horizontal, 4)
            }
            .padding(.top, 6)
            .frame(width: w, height: cell)
            .background(Plate(cut: 6).fill(ready ? AnyShapeStyle(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom))
                                                   : AnyShapeStyle(LinearGradient(colors: [edge.opacity(r.item != nil ? 0.22 : 0.08), Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom))))
            .overlay(Plate(cut: 6).stroke(edge.opacity(r.item != nil ? 0.85 : 0.35), lineWidth: r.item != nil ? 1.5 : 1))
            .clipShape(Plate(cut: 6))
        }
    }
}

/// The picture of a season reward. Build 43 (owner IMG_0387-0391: empty, cropped and overflowing tiles): every item is
/// drawn at one fixed preview size (the small, non-animated version of its own art) and then scaled to the tile and
/// clipped, so banners, name colours, crosshairs, emotes and trails all read the same way and never spill out.
struct SeasonRewardArt: View {
    let reward: Season39.Reward
    static let canvas = CGSize(width: 110, height: 80)
    static func rarity(_ item: String) -> Rarity? {
        if item.hasPrefix("weapon:") { return Catalog.weapon(String(item.dropFirst(7))).tierRarity }
        if item.hasPrefix("gship:") { return .epic }
        if item.hasPrefix("skin:") { return .epic }
        return Cosmetics.item(item)?.rarity
    }
    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / Self.canvas.width, g.size.height / Self.canvas.height)
            preview
                .frame(width: Self.canvas.width, height: Self.canvas.height)
                .clipped()
                .scaleEffect(k)
                .frame(width: g.size.width, height: g.size.height)
        }
        .clipped()
    }
    @ViewBuilder private var preview: some View {
        if let it = reward.item {
            if it.hasPrefix("weapon:") || it.hasPrefix("skin:") || it.hasPrefix("gship:") {
                RewardVisual(reward: it).padding(6)
            } else if let c = Cosmetics.item(it) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35))
                    CosmeticVisual(item: c, big: false)
                        .frame(width: Self.canvas.width - 10, height: Self.canvas.height - 10)
                        .clipped()
                }
            }
        } else if reward.sparks > 0 {
            VStack(spacing: 2) { CrystalIcon(size: 44) }
        } else {
            Image(systemName: "seal.fill").font(.system(size: 40, weight: .bold)).foregroundStyle(Theme.teal)
        }
    }
}

// MARK: - Friends lobby (p)

struct LobbyView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @ObservedObject private var net = Net39.shared
    @State private var joinCode = ""
    @State private var mini: NetPlayer?
    @State private var mode: GameMode = .ffa

    var body: some View {
        let p = store.profile
        ZStack {
            MenuBackdrop(fallback: "bg_results", dim: 0.5)
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    BackButton(title: T("PLAY WITH FRIENDS", "العب ويا الأصدقاء")) { if !net.active { app.go(.home) } else { net.leave(); app.go(.home) } }
                    Spacer()
                    ForEach([GameMode.ffa, .teams]) { m in
                        Button { mode = m } label: {
                            Text(m.title).font(Theme.label(12, .heavy)).foregroundStyle(mode == m ? Color.black : Theme.text)
                                .padding(.horizontal, 12).padding(.vertical, 7).background(Capsule().fill(mode == m ? m.tint : Color.black.opacity(0.5)))
                        }
                    }
                }
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 10) {
                        GlassPanel(tint: Theme.teal) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(T("SAME ROOM", "نفس الغرفة"), systemImage: "wifi").font(Theme.title(16)).foregroundStyle(Theme.teal)
                                Text(T("Phones nearby, no internet needed.", "أجهزة قريبة، بدون إنترنت.")).font(Theme.label(10.5)).foregroundStyle(Theme.dim)
                                HStack(spacing: 8) {
                                    GlassButton(title: T("Host", "افتح غرفة"), tint: Theme.teal, height: 36, icon: "antenna.radiowaves.left.and.right") { net.host(p) }
                                        .accessibilityIdentifier("lobby.host")
                                    // build 40 (owner IMG_0359: the field said 0000 while the room was 4701): the host sees the real code
                                    if net.isHost && !net.code.isEmpty {
                                        VStack(spacing: 0) {
                                            Text(T("CODE", "الرمز")).font(Theme.label(8, .heavy)).foregroundStyle(Theme.dim)
                                            Text(net.code).font(Theme.number(16)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
                                        }
                                        .frame(width: 86).padding(.vertical, 3).background(Plate(cut: 5).fill(Color.black.opacity(0.5)))
                                        .accessibilityIdentifier("lobby.code")
                                        // b47: a fresh code at any time (the old one stops working)
                                        Button { Haptics.shared.ui(); store.update { net.newRoomCode(&$0) } } label: {
                                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.teal)
                                                .frame(width: 30, height: 30).background(Circle().fill(Color.black.opacity(0.5)))
                                        }
                                        .accessibilityLabel(T("New code", "رمز جديد"))
                                        .accessibilityIdentifier("lobby.newCode")
                                    } else {
                                        TextField(T("Code", "الرمز"), text: $joinCode).keyboardType(.asciiCapable).textInputAutocapitalization(.characters)
                                            .autocorrectionDisabled().font(Theme.number(15)).frame(width: 86)
                                            .padding(6).background(Plate(cut: 5).fill(Color.black.opacity(0.5)))
                                            .onChange(of: joinCode) { _, v in let n = Net39.normalise(v); if n != v { joinCode = n } }
                                            .environment(\.layoutDirection, .leftToRight)
                                            .accessibilityIdentifier("lobby.codeField")
                                    }
                                    GlassButton(title: T("Join", "ادخل"), tint: Theme.steel, height: 36) {
                                        let c = Net39.normalise(joinCode)
                                        if Net39.isValidCode(c) { net.join(p, code: c) } else { app.say(T("Enter the 6-character room code.", "اكتب رمز الغرفة من ٦ رموز.")) }
                                    }
                                }
                            }
                        }
                        GlassPanel(tint: Theme.amberHot) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(T("FRIENDS ANYWHERE", "أصدقاء بأي مكان"), systemImage: "globe").font(Theme.title(16)).foregroundStyle(Theme.amberHot)
                                Text(T("Invite your Game Center friends. Friends only, no strangers.", "ادعُ أصدقاءك من Game Center. أصدقاء بس، بدون غرباء.")).font(Theme.label(10.5)).foregroundStyle(Theme.dim)
                                GlassButton(title: T("Invite friends", "ادعُ الأصدقاء"), tint: Theme.amberHot, height: 36, icon: "person.crop.circle.badge.plus") { net.inviteFriends(p) }
                                    .accessibilityIdentifier("lobby.invite")
                            }
                        }
                    }
                    .frame(width: 300)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(T("PLAYERS", "اللاعبين") + " \(net.players.count)/\(Net39.maxPlayers)").font(Theme.label(12, .heavy)).foregroundStyle(Theme.text)
                            Spacer()
                            if !net.code.isEmpty { Text(T("ROOM ", "الغرفة ") + net.code).font(Theme.number(18)).foregroundStyle(Theme.amberHot) }
                        }
                        if !net.status.isEmpty { Text(net.status).font(Theme.label(11)).foregroundStyle(Theme.teal) }
                        // b47: players at the door wait for the host's answer (Let in / No)
                        if net.isHost {
                            ForEach(net.pending) { j in
                                HStack(spacing: 8) {
                                    Image(systemName: "person.crop.circle.badge.questionmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.amberHot)
                                    Text(T("\(j.name) wants to join", "\(j.name) يريد يدخل")).font(Theme.label(12, .bold)).foregroundStyle(Theme.text)
                                        .lineLimit(1).minimumScaleFactor(0.6)
                                    Spacer(minLength: 4)
                                    GlassButton(title: T("No", "لا"), tint: Theme.steel, height: 30) { net.answer(j, allow: false) }.frame(width: 60)
                                        .accessibilityIdentifier("lobby.decline")
                                    AmberButton(title: T("LET IN", "دخّله"), height: 30, minWidth: 86) { net.answer(j, allow: true) }
                                        .accessibilityIdentifier("lobby.letIn")
                                }
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Plate(cut: 6).fill(Theme.amberHot.opacity(0.14)))
                                .overlay(Plate(cut: 6).stroke(Theme.amberHot.opacity(0.7), lineWidth: 1))
                            }
                        }
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 5) {
                                ForEach(net.players) { pl in
                                    PlayerRow(player: pl, teams: mode == .teams).onTapGesture { mini = pl }
                                }
                            }
                        }
                        HStack {
                            if net.active {
                                GlassButton(title: T("Leave", "اطلع"), tint: Theme.steel, height: 40) { net.leave() }.frame(width: 120)
                            }
                            Spacer()
                            if net.isHost {
                                AmberButton(title: T("START", "ابدأ"), height: 46, minWidth: 160, enabled: net.players.count >= 2) { net.start(mode) }
                                    .accessibilityIdentifier("lobby.start")
                            } else if net.active {
                                Text(T("Waiting for the host to start…", "ننتظر صاحب الغرفة يبدي…")).font(Theme.label(12)).foregroundStyle(Theme.dim)
                            }
                        }
                    }
                    .padding(10).background(Plate(cut: 10).fill(Color.black.opacity(0.45)))
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 10)
            if let m = mini {
                // build 40 (owner IMG_0360: the popup covered Join / Invite): it opens over the player list side
                MiniProfileView(player: m, blocked: p.x.blocked.contains(m.id), isMe: m.id == p.x.playerID,
                                photo: m.id == p.x.playerID ? (p.showsPhoto ? PhotoStore40.image() : nil)
                                    : (p.x40.hiddenPhotos.contains(m.id) ? nil : net.photos[m.id].flatMap { UIImage(data: $0) }),
                                align: .trailing, onClose: { mini = nil },
                                onBlock: { store.block(m.id); net.blocked.insert(m.id); if net.isHost { net.kick(m.id) }; mini = nil },
                                onReport: { store.hidePhoto(of: m.id, report: true); Report40.open(m) })
            }
        }
        .background(ScreenAmbience(kind: .friends))
        .onAppear {
            mode = app.partyMode
            store.update { if !Net39.isValidCode($0.x40.roomCode) { $0.x40.roomCode = Net39.newCode() } }
        }
        .accessibilityIdentifier("screen.lobby")
    }
}

struct PlayerRow: View {
    let player: NetPlayer
    var teams = false
    var body: some View {
        let b = Progression.band(player.level)
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(b.gradient).frame(width: 30, height: 30)
                Image(systemName: Cosmetics.item(player.avatar ?? "")?.symbol ?? "person.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
            }
            if let code = Flags38.code(of: player.flag) { Text(Flags38.emoji(code)) }
            Text(player.name).font(Theme.label(13, .bold)).foregroundStyle(Theme.text).lineLimit(1)
            if player.host { Image(systemName: "crown.fill").font(.system(size: 10)).foregroundStyle(Theme.amberHot) }
            Spacer()
            if teams { Text(player.team == 0 ? T("BLUE", "أزرق") : T("RED", "أحمر")).font(Theme.label(10, .heavy)).foregroundStyle(player.team == 0 ? Color(hex: 0x4FA8FF) : Theme.danger) }
            Text("LV \(player.level)").font(Theme.number(11)).foregroundStyle(b.color)
            // build 41: the friend's body in the lobby
            SuitFigure(spec: Suits41.spec(player.suit)).frame(width: 18, height: 32)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Plate(cut: 6).fill(Color.black.opacity(0.4)))
        .overlay(Plate(cut: 6).stroke(b.color.opacity(0.5), lineWidth: 1))
        .contentShape(Rectangle())
        .accessibilityIdentifier("player." + player.id)
    }
}

// MARK: - Mini profile (t)

struct MiniProfileView: View {
    let player: NetPlayer
    var blocked = false
    var isMe = false
    /// Build 40: the friend's own photo (nil = drawn avatar), where the card sits, report (Apple 1.2).
    var photo: UIImage? = nil
    var align: Alignment = .center
    let onClose: () -> Void
    var onBlock: () -> Void = {}
    var onReport: () -> Void = {}
    var body: some View {
        let b = Progression.band(player.level)
        let card = player.card.flatMap { Cosmetics.item($0) }
        let w = Catalog.weapon(player.weapon)
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().stroke(b.gradient, lineWidth: 4).frame(width: 62, height: 62)
                        if let img = photo {
                            Image(uiImage: img).resizable().scaledToFill().frame(width: 52, height: 52).clipShape(Circle())
                        } else {
                            Circle().fill(Cosmetics.item(player.avatar ?? "")?.color2 ?? Theme.gunmetal).frame(width: 52, height: 52)
                            Image(systemName: Cosmetics.item(player.avatar ?? "")?.symbol ?? "person.fill").font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Cosmetics.item(player.avatar ?? "")?.color ?? Theme.text)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if let code = Flags38.code(of: player.flag) { Text(Flags38.emoji(code)) }
                            Text(player.name).font(Theme.title(20)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Text("ID " + player.id).font(Theme.number(10)).foregroundStyle(Theme.dim)
                        HStack(spacing: 5) {
                            Text("LV \(player.level)").font(Theme.number(12)).foregroundStyle(.black).padding(.horizontal, 6).background(Capsule().fill(b.gradient))
                            Text(b.name).font(Theme.label(11, .heavy)).foregroundStyle(b.color)
                            LeagueCrest(tier: player.league, size: 14)
                            Text(League.tierName(player.league)).font(Theme.label(10, .heavy)).foregroundStyle(League.color(player.league)).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    // build 41 (owner item 8): friends see the body the player picked, holding their weapon
                    SuitFigure(spec: Suits41.spec(player.suit), weapon: player.weapon)
                        .frame(width: 46, height: 80)
                    KillEmblemView(look: KillEmblem.look(player.level), size: 40)
                }
                HStack(spacing: 14) {
                    stat(T("Kills", "تدمير"), player.lifetimeKills.grouped)
                    stat(T("Played", "لعب"), Profile.timeText(player.hours * 3_600))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(T("Weapon", "السلاح")).font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim)
                        HStack(spacing: 4) {
                            Art.image(Art.thumb(w.id, w.defaultSkin)).resizable().scaledToFit().frame(width: 54, height: 22)
                            Text(w.name).font(Theme.label(10, .bold)).foregroundStyle(w.tierColor).lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                }
                HStack(spacing: 14) {
                    if !isMe && photo != nil {
                        Button(action: onReport) {
                            Label(T("Report photo", "بلّغ عن الصورة"), systemImage: "exclamationmark.bubble.fill")
                                .font(Theme.label(11, .bold)).foregroundStyle(Theme.amberHot)
                        }
                        .accessibilityIdentifier("mini.report")
                    }
                    if !isMe {
                        Button(action: onBlock) {
                            Label(blocked ? T("Blocked", "محظور") : T("Block player", "احظر اللاعب"), systemImage: "hand.raised.fill")
                                .font(Theme.label(11, .bold)).foregroundStyle(Theme.danger)
                        }
                        .disabled(blocked)
                        .accessibilityIdentifier("mini.block")
                    }
                    Spacer()
                    GlassButton(title: T("Close", "إغلاق"), tint: Theme.steel, height: 32, action: onClose).frame(width: 110)
                }
            }
            .padding(14)
            .frame(width: 400)
            .background(ZStack {
                if let c = card, !Cosmetics.isDefault(c.id) { ProfileCardArt(item: c) } else { Color(hex: 0x10161B) }
                // build 40 (owner IMG_0359: unreadable on light cards): dark scrim so every label reads
                Color.black.opacity(0.5)
            })
            .clipShape(Plate(cut: 12))
            .overlay(Plate(cut: 12).stroke(b.color.opacity(0.9), lineWidth: 1.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align)
            .padding(.horizontal, align == .center ? 0 : 22)
        }
        .accessibilityIdentifier("miniProfile")
    }
    private func stat(_ a: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim)
            Text(v).font(Theme.number(15)).foregroundStyle(Theme.text)
        }
    }
}

// MARK: - Friends board in the match

struct PartyBoard: View {
    @ObservedObject private var net = Net39.shared
    var onTap: (NetPlayer) -> Void = { _ in }
    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if net.teams {
                HStack(spacing: 8) {
                    Text(T("BLUE ", "أزرق ") + net.teamScore(0).grouped).foregroundStyle(Color(hex: 0x4FA8FF))
                    Text(T("RED ", "أحمر ") + net.teamScore(1).grouped).foregroundStyle(Theme.danger)
                }
                .font(Theme.number(11))
            }
            ForEach(Array(net.board.prefix(4).enumerated()), id: \.element.id) { i, p in
                HStack(spacing: 5) {
                    Text("\(i + 1)").font(Theme.number(10)).foregroundStyle(Theme.dim)
                    Text(p.name).font(Theme.label(10.5, .bold)).foregroundStyle(Progression.band(p.level).color).lineLimit(1).frame(maxWidth: 90, alignment: .leading)
                    Text(p.score.grouped).font(Theme.number(10.5)).foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color.black.opacity(0.45)))
                .onTapGesture { onTap(p) }
            }
            ForEach(net.feed) { f in
                HStack(spacing: 4) {
                    KillEmblemView(look: KillEmblem.look(f.level), size: 14)
                    Text(f.who + " +\(f.points)").font(Theme.label(9.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                }
            }
        }
        .accessibilityIdentifier("partyBoard")
    }
}


/// Build 44 (owner 14:20): the close-up of a season reward: big picture, name, type, rarity, level, free / premium,
/// owned / locked, and Claim when it can be claimed. Swipe left / right through every tile of the track.
struct SeasonRewardPreview44: View {
    @EnvironmentObject var store: ProfileStore
    @State var index: Int
    let close: () -> Void
    init(index: Int, close: @escaping () -> Void) { _index = State(initialValue: index); self.close = close }
    var body: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea().onTapGesture { close() }
            VStack(spacing: 8) {
                HStack {
                    Spacer()
                    Button { Haptics.shared.ui(); close() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(Theme.text)
                            .frame(width: 36, height: 36).background(Circle().fill(Color.black.opacity(0.6)))
                    }
                    .accessibilityIdentifier("season.preview.close")
                }
                TabView(selection: $index) {
                    ForEach(0..<(Season39.levels * 2), id: \.self) { i in page(i).tag(i) }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 24).padding(.vertical, 10)
        }
        .accessibilityIdentifier("season.preview")
    }

    private func page(_ i: Int) -> some View {
        let p = store.profile
        let l = i / 2 + 1
        let premium = i % 2 == 1
        let r = premium ? Season39.premium(l) : Season39.free(l)
        let lv = Season39.level(p.x.seasonXP)
        let claimed = premium ? p.x.seasonPaid.contains(l) : p.x.seasonFree.contains(l)
        let locked = premium && !p.x.seasonPremium
        let ready = l <= lv && !locked && !claimed
        let rar = r.item.flatMap { SeasonRewardArt.rarity($0) }
        let name = r.item.map { Purchase39(item: $0, price: 0, currency: "", date: 0).name } ?? "\(r.sparks.grouped) " + T("Sparks", "شرارة")
        return VStack(spacing: 8) {
            ZStack {
                RadialGradient(colors: [(rar?.color ?? Theme.amberHot).opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: 180)
                SeasonRewardArt(reward: r).frame(width: 300, height: 200)
            }
            .frame(height: 200)
            Text(name).font(Theme.title(22)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 6) {
                chip(Self.kind(r), Theme.steel)
                if let rr = rar { chip(rr.title, rr.color) }
                chip(T("Level \(l)", "المستوى \(l)"), Color(hex: 0x8CFF9A))
                chip(premium ? T("Premium", "مميز") : T("Free", "مجاني"), premium ? Theme.amberHot : Color(hex: 0x8CFF9A))
            }
            Group {
                if claimed { Label(T("Owned", "مملوك"), systemImage: "checkmark.circle.fill").foregroundStyle(Theme.teal) }
                else if ready {
                    AmberButton(title: T("CLAIM", "استلم"), height: 44, minWidth: 200) { Haptics.shared.reward(); _ = store.claimSeason(l, premium: premium) }
                        .accessibilityIdentifier("season.preview.claim")
                } else if locked { Label(T("Premium pass needed", "تحتاج التذكرة المميزة"), systemImage: "lock.fill").foregroundStyle(Theme.amberHot) }
                else { Label(T("Reach level \(l) to claim", "وصّل المستوى \(l) حتى تستلم"), systemImage: "lock.fill").foregroundStyle(Theme.dim) }
            }
            .font(Theme.label(13, .heavy))
            Text(T("Swipe for more", "اسحب للمزيد")).font(Theme.label(9)).foregroundStyle(Theme.dim)
        }
        .padding(16)
        .background(Plate(cut: 14).fill(LinearGradient(colors: [Color(hex: 0x0E3A22), Color.black.opacity(0.9)], startPoint: .top, endPoint: .bottom)))
        .overlay(Plate(cut: 14).stroke((rar?.color ?? Color(hex: 0x5BFF6A)).opacity(0.7), lineWidth: 1.5))
    }

    private func chip(_ t: String, _ c: Color) -> some View {
        Text(t).font(Theme.label(10, .heavy)).foregroundStyle(c).lineLimit(1).fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(Color.black.opacity(0.55))).overlay(Capsule().stroke(c.opacity(0.6), lineWidth: 1))
    }

    static func kind(_ r: Season39.Reward) -> String {
        guard let it = r.item else { return T("Sparks", "شرارات") }
        if it.hasPrefix("weapon:") { return T("Weapon", "سلاح") }
        if it.hasPrefix("skin:") { return T("Weapon skin", "سكن سلاح") }
        if it.hasPrefix("gship:") { return T("Ship", "سفينة") }
        if let c = Cosmetics.item(it) { return c.cat.title }
        return T("Item", "غرض")
    }
}

// MARK: - ===== from Build40Views.swift =====

// MARK: - Build 40 shared pieces

/// A Sparks price that never wraps or truncates (owner IMG_0348-0357): crystal + compact number on one line.
struct PriceTag: View {
    let price: Int
    var size: CGFloat = 12
    var color: Color = Theme.amberHot
    var full = false
    var body: some View {
        HStack(spacing: 3) {
            CrystalIcon(size: size + 1)
            Text(full ? price.grouped : price.compact)
                .font(Theme.number(size)).foregroundStyle(color)
                .lineLimit(1).fixedSize()
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Build 40 (owner: "everything looks the same"): every tier has its own frame SHAPE and effect, not only a colour.
/// Normal = plain, Special = cut corners + inner line, Pro = corner brackets, Legendary = double gold edge with a moving
/// shine, Mythic = animated rainbow edge.
struct TierFrame: ViewModifier {
    let rarity: Rarity
    var selected = false
    var cut: CGFloat = 8
    func body(content: Content) -> some View {
        content
            .background(TierFill(rarity: rarity, cut: cut))
            .overlay(TierEdge(rarity: rarity, selected: selected, cut: cut))
    }
}

extension View {
    func tierFrame(_ r: Rarity, selected: Bool = false, cut: CGFloat = 8) -> some View { modifier(TierFrame(rarity: r, selected: selected, cut: cut)) }
}

struct TierFill: View {
    let rarity: Rarity
    var cut: CGFloat = 8
    var body: some View {
        let top: Color = rarity.color.opacity(rarity == .common ? 0.08 : 0.2)
        let bottom: Color = Color(hex: 0x10161B, alpha: 0.92)
        switch rarity {
        case .common:
            RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
        case .rare:
            Plate(cut: cut).fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
        case .epic:
            Hex(cut: cut).fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
        case .legendary, .mythic:
            Hex(cut: cut).fill(LinearGradient(colors: [top, rarity.color.opacity(0.06), bottom], startPoint: .top, endPoint: .bottom))
        }
    }
}

struct TierEdge: View {
    let rarity: Rarity
    var selected = false
    var cut: CGFloat = 8
    var body: some View {
        let c: Color = selected ? Theme.teal : rarity.color
        switch rarity {
        case .common:
            RoundedRectangle(cornerRadius: 4).stroke(c.opacity(selected ? 1 : 0.45), lineWidth: selected ? 2 : 1)
        case .rare:
            ZStack {
                Plate(cut: cut).stroke(c.opacity(0.85), lineWidth: selected ? 2 : 1.2)
                Plate(cut: cut).inset(by: 3).stroke(c.opacity(0.25), lineWidth: 1)
            }
        case .epic:
            ZStack {
                Hex(cut: cut).stroke(c.opacity(0.75), lineWidth: selected ? 2 : 1.2)
                CornerBrackets().stroke(c, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        case .legendary:
            ZStack {
                Hex(cut: cut).stroke(LinearGradient(colors: [Color(hex: 0xFFF2C8), c, Color(hex: 0x9C5A0C)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                Hex(cut: cut).inset(by: 3).stroke(c.opacity(0.45), lineWidth: 1)
                ShineSweep(color: Color(hex: 0xFFF2C8)).clipShape(Hex(cut: cut)).allowsHitTesting(false)
            }
        case .mythic:
            MythicEdge(cut: cut)
        }
    }
}

extension Plate: InsettableShape {
    func inset(by amount: CGFloat) -> InsetPlate { InsetPlate(base: self, inset: amount) }
}
struct InsetPlate: InsettableShape {
    var base: Plate
    var inset: CGFloat
    func path(in r: CGRect) -> Path { base.path(in: r.insetBy(dx: inset, dy: inset)) }
    func inset(by amount: CGFloat) -> InsetPlate { InsetPlate(base: base, inset: inset + amount) }
}

/// Four short corner brackets (the Pro tier mark).
struct CornerBrackets: Shape {
    func path(in r: CGRect) -> Path {
        let l = min(r.width, r.height) * 0.16
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 2, y: r.minY + l)); p.addLine(to: CGPoint(x: r.minX + 2, y: r.minY + 2)); p.addLine(to: CGPoint(x: r.minX + l, y: r.minY + 2))
        p.move(to: CGPoint(x: r.maxX - l, y: r.minY + 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.minY + 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.minY + l))
        p.move(to: CGPoint(x: r.minX + 2, y: r.maxY - l)); p.addLine(to: CGPoint(x: r.minX + 2, y: r.maxY - 2)); p.addLine(to: CGPoint(x: r.minX + l, y: r.maxY - 2))
        p.move(to: CGPoint(x: r.maxX - l, y: r.maxY - 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.maxY - 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.maxY - l))
        return p
    }
}

/// A slow diagonal light sweep (Legendary).
struct ShineSweep: View {
    var color: Color = .white
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: q.tier == .saver || SnapshotEnv.active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let x = CGFloat((t * 0.3).truncatingRemainder(dividingBy: 1.6)) - 0.3
                LinearGradient(colors: [.clear, color.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.3)
                    .rotationEffect(.degrees(18))
                    .offset(x: x * g.size.width)
            }
        }
        .blendMode(.plusLighter)
    }
}

/// Animated rainbow edge (Mythic).
struct MythicEdge: View {
    var cut: CGFloat = 8
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: q.tier == .saver || SnapshotEnv.active)) { tl in
            let a = (tl.date.timeIntervalSinceReferenceDate * 60).truncatingRemainder(dividingBy: 360)
            Hex(cut: cut).stroke(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center, angle: .degrees(a)), lineWidth: 2.4)
                .shadow(color: Rarity.mythic.color.opacity(0.7), radius: 5)
        }
    }
}

/// Pattern drawn for banners and name cards: the pattern kind comes from the item index, so items differ in
/// shape as well as colour (owner: every item unique art).
struct Pattern40: View {
    let seed: Int
    let c1: Color
    let c2: Color
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let kind = abs(seed) % 8
            let line = GraphicsContext.Shading.color(c2.opacity(0.28))
            switch kind {
            case 0:   // chevrons
                var x: CGFloat = -h
                while x < w + h {
                    var p = Path(); p.move(to: CGPoint(x: x, y: h)); p.addLine(to: CGPoint(x: x + h * 0.5, y: h * 0.5)); p.addLine(to: CGPoint(x: x, y: 0))
                    ctx.stroke(p, with: line, lineWidth: 3); x += h * 0.45
                }
            case 1:   // diagonal stripes
                var x: CGFloat = -h
                while x < w { var p = Path(); p.move(to: CGPoint(x: x, y: h)); p.addLine(to: CGPoint(x: x + h, y: 0)); ctx.stroke(p, with: line, lineWidth: 5); x += 16 }
            case 2:   // dots
                var y: CGFloat = 6
                while y < h { var x: CGFloat = 6; while x < w { ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: line); x += 12 }; y += 12 }
            case 3:   // circuit traces
                for i in 0..<Int(max(1, h / 10)) {
                    let y = CGFloat(i) * 10 + 5
                    var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w * 0.3 + CGFloat(i % 3) * 20, y: y))
                    p.addLine(to: CGPoint(x: w * 0.3 + CGFloat(i % 3) * 20 + 8, y: y - 6)); p.addLine(to: CGPoint(x: w, y: y - 6))
                    ctx.stroke(p, with: line, lineWidth: 1.2)
                    ctx.fill(Path(ellipseIn: CGRect(x: w * 0.3 + CGFloat(i % 3) * 20 - 2, y: y - 2, width: 4, height: 4)), with: line)
                }
            case 4:   // waves
                for i in 0..<5 {
                    var p = Path()
                    let base = h * (0.2 + CGFloat(i) * 0.17)
                    p.move(to: CGPoint(x: 0, y: base))
                    var x: CGFloat = 0
                    while x <= w { p.addLine(to: CGPoint(x: x, y: base + sin(x / 18 + CGFloat(i)) * 5)); x += 6 }
                    ctx.stroke(p, with: line, lineWidth: 2)
                }
            case 5:   // hex grid
                let s: CGFloat = 12
                var row = 0
                var y: CGFloat = 0
                while y < h + s {
                    var x: CGFloat = row % 2 == 0 ? 0 : s * 0.87
                    while x < w + s {
                        var p = Path()
                        for k in 0..<6 {
                            let a = CGFloat(k) * .pi / 3
                            let pt = CGPoint(x: x + cos(a) * s * 0.5, y: y + sin(a) * s * 0.5)
                            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        }
                        p.closeSubpath()
                        ctx.stroke(p, with: line, lineWidth: 1)
                        x += s * 1.74
                    }
                    y += s * 0.75; row += 1
                }
            case 6:   // sun rays
                let c = CGPoint(x: w * 0.85, y: h * 0.5)
                for k in 0..<18 {
                    let a = CGFloat(k) * .pi / 9
                    var p = Path(); p.move(to: c); p.addLine(to: CGPoint(x: c.x + cos(a) * w, y: c.y + sin(a) * w))
                    ctx.stroke(p, with: line, lineWidth: 2)
                }
            default:  // stars
                var g = StoreRotation.Seeded(s: UInt64(abs(seed) + 7))
                for _ in 0..<40 {
                    let x = CGFloat(g.next()) * w, y = CGFloat(g.next()) * h, r = 0.6 + CGFloat(g.next()) * 1.6
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(c2.opacity(0.5)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

enum Seed40 {
    /// The number at the end of a cosmetic id ("banner.12" -> 12).
    static func of(_ id: String) -> Int { Int(id.split(separator: ".").last ?? "") ?? id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 97 }
}

/// Wide profile banner art.
struct BannerArt: View {
    let item: Cosmetic
    var body: some View {
        ZStack {
            LinearGradient(colors: [item.color, item.color2.opacity(0.75)], startPoint: .leading, endPoint: .trailing)
            Pattern40(seed: Seed40.of(item.id), c1: item.color, c2: item.color2)
            GeometryReader { g in
                Image(systemName: item.symbol).font(.system(size: g.size.height * 0.8, weight: .bold))
                    .foregroundStyle(item.color2.opacity(0.22)).position(x: g.size.width * 0.86, y: g.size.height * 0.5)
            }
            if item.rarity >= .legendary { ShineSweep(color: item.color2) }
            LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
        }
        .clipped()
    }
}

/// The player's name in the worn name colour.
struct NameText: View {
    let name: String
    let colorID: String?
    var size: CGFloat = 22
    var body: some View {
        let c = colorID.flatMap { Cosmetics.item($0) }
        let style: AnyShapeStyle = (c == nil || Cosmetics.isDefault(c!.id))
            ? AnyShapeStyle(Theme.text)
            : AnyShapeStyle(LinearGradient(colors: [c!.color, c!.color2], startPoint: .leading, endPoint: .trailing))
        Text(name).font(Theme.title(size)).foregroundStyle(style).lineLimit(1).minimumScaleFactor(0.55)
    }
}

/// Avatar circle: the own photo (when chosen) or the drawn avatar.
struct AvatarView: View {
    let profile: Profile
    var size: CGFloat = 30
    var body: some View {
        let av = Cosmetics.item(profile.wearing(.avatar) ?? "avatar.default")
        ZStack {
            if profile.showsPhoto, let img = PhotoStore40.image() {
                Image(uiImage: img).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            } else {
                Circle().fill(av?.color2 ?? Theme.gunmetal).frame(width: size, height: size)
                Image(systemName: av?.symbol ?? "person.fill").font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(av?.color ?? Theme.text)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Screen identities (owner: "everything looks the same")

enum Ambience: String { case home, store, armory, season, profile, friends, modes }

/// A tint + motif drawn over each screen's backdrop: Store = warm gold hangar light shafts, Armory = blue tech-lab
/// grid, Season = green hanging-garden vines, Profile = personal banner glow, Friends = teal signal rings.
struct ScreenAmbience: View {
    let kind: Ambience
    var body: some View {
        ZStack {
            tint
            Canvas { ctx, size in ScreenAmbience.draw(kind, ctx, size) }.allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    @ViewBuilder private var tint: some View {
        switch kind {
        case .store: LinearGradient(colors: [Color(hex: 0xFFB43C, alpha: 0.22), Color(hex: 0x3A2208, alpha: 0.35)], startPoint: .top, endPoint: .bottom)
        case .armory: LinearGradient(colors: [Color(hex: 0x0A2A5A, alpha: 0.45), Color(hex: 0x020814, alpha: 0.55)], startPoint: .top, endPoint: .bottom)
        case .season: LinearGradient(colors: [Color(hex: 0x0E5A2A, alpha: 0.55), Color(hex: 0x02140A, alpha: 0.7)], startPoint: .top, endPoint: .bottom)
        case .profile: LinearGradient(colors: [Color(hex: 0x3A0A6A, alpha: 0.3), Color(hex: 0x05070A, alpha: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .friends: LinearGradient(colors: [Color(hex: 0x0A4A4A, alpha: 0.5), Color(hex: 0x021414, alpha: 0.6)], startPoint: .top, endPoint: .bottom)
        case .home, .modes: Color.clear
        }
    }
    static func draw(_ kind: Ambience, _ ctx: GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        switch kind {
        case .store:
            for i in 0..<4 {
                let x = w * (0.15 + CGFloat(i) * 0.24)
                var p = Path(); p.move(to: CGPoint(x: x - 20, y: 0)); p.addLine(to: CGPoint(x: x + 20, y: 0))
                p.addLine(to: CGPoint(x: x + 90, y: h)); p.addLine(to: CGPoint(x: x - 60, y: h)); p.closeSubpath()
                ctx.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFD27A, alpha: 0.13), .clear]), startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x, y: h)))
            }
        case .armory:
            var x: CGFloat = 0
            while x < w { var p = Path(); p.move(to: CGPoint(x: x, y: h * 0.55)); p.addLine(to: CGPoint(x: w / 2 + (x - w / 2) * 2.2, y: h)); ctx.stroke(p, with: .color(Color(hex: 0x3F9EFF, alpha: 0.13)), lineWidth: 1); x += 44 }
            var y: CGFloat = h * 0.55
            var step: CGFloat = 6
            while y < h { var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y)); ctx.stroke(p, with: .color(Color(hex: 0x3F9EFF, alpha: 0.12)), lineWidth: 1); y += step; step *= 1.35 }
        case .season:
            for i in 0..<9 {
                let x = w * CGFloat(i) / 8
                let len = h * (0.18 + 0.2 * CGFloat((i * 37) % 5) / 5)
                var p = Path(); p.move(to: CGPoint(x: x, y: 0))
                p.addQuadCurve(to: CGPoint(x: x + 10, y: len), control: CGPoint(x: x - 18, y: len * 0.5))
                ctx.stroke(p, with: .color(Color(hex: 0x5BFF6A, alpha: 0.22)), lineWidth: 2)
                var k: CGFloat = 0.25
                while k < 1 {
                    let lx = x + (k < 0.5 ? -6 : 4), ly = len * k
                    ctx.fill(Path(ellipseIn: CGRect(x: lx, y: ly, width: 9, height: 5)), with: .color(Color(hex: 0x8CFF9A, alpha: 0.25)))
                    k += 0.22
                }
            }
        case .friends:
            let c = CGPoint(x: w * 0.78, y: h * 0.2)
            for i in 1...6 {
                let r = CGFloat(i) * 60
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: 0x45E6D6, alpha: 0.1)), lineWidth: 1.5)
            }
        case .profile:
            ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.1, y: -h * 0.4, width: w * 0.7, height: h * 0.9)),
                     with: .radialGradient(Gradient(colors: [Color(hex: 0xB77CFF, alpha: 0.16), .clear]), center: CGPoint(x: w * 0.25, y: h * 0.05), startRadius: 0, endRadius: w * 0.4))
        case .home, .modes:
            break
        }
    }
}

// MARK: - Home top tab bar (owner IMG_0347 layout idea: simple top tabs + currency chip + gear)

enum HomeTab: String, CaseIterable, Identifiable {
    case home, armory, store, season, profile, friends
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return T("HOME", "الرئيسية")
        case .armory: return T("ARMORY", "الأسلحة")
        case .store: return T("STORE", "المتجر")
        case .season: return T("SEASON", "الموسم")
        case .profile: return T("PROFILE", "الملف")
        case .friends: return T("FRIENDS", "الأصدقاء")
        }
    }
    var screen: Screen {
        switch self {
        case .home: return .home
        case .armory: return .armory
        case .store: return .store
        case .season: return .season
        case .profile: return .profile
        case .friends: return .lobby
        }
    }
}

struct TopTabBar: View {
    let current: HomeTab
    var badges: Set<HomeTab> = []
    let go: (HomeTab) -> Void
    var body: some View {
        HStack(spacing: 2) {
            // build 41 (owner IMG_0370): Season moved out of the tab bar into a card above PLAY
            ForEach(HomeTab.allCases.filter { $0 != .season }) { t in
                Button { Haptics.shared.tick(); go(t) } label: {
                    VStack(spacing: 3) {
                        // build 40 (16e snapshot: the dot sat on the letters): the dot sits after the label
                        HStack(spacing: 3) {
                            Text(t.title).font(Theme.label(12, .heavy)).tracking(L.isAR ? 0 : 0.8)
                                .foregroundStyle(t == current ? Theme.text : Theme.dim)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            if badges.contains(t) { Circle().fill(Theme.danger).frame(width: 6, height: 6).offset(y: -4) }
                        }
                        Capsule().fill(t == current ? Theme.amberHot : Color.clear).frame(height: 2.5)
                    }
                    .padding(.horizontal, 8).frame(minWidth: 56)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("tab." + t.rawValue)
            }
        }
    }
}

/// Small secondary action under the Home chip (spin, leagues, ranks, items, missions).
struct QuickPill: View {
    let icon: String
    let title: String
    var badge = false
    let action: () -> Void
    var body: some View {
        Button { Haptics.shared.ui(); action() } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(Theme.label(11, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 9).frame(height: 28)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .overlay(Capsule().stroke(Theme.steel.opacity(0.3), lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if badge { Circle().fill(Theme.danger).frame(width: 8, height: 8).offset(x: 1, y: -1) }
            }
        }
        .buttonStyle(PressScale())
    }
}

// MARK: - Crosshair themes (store visual + match)

struct Crosshair40: View {
    let kind: String
    let color: Color
    var size: CGFloat = 28
    var body: some View {
        Canvas { ctx, s in
            let c = CGPoint(x: s.width / 2, y: s.height / 2)
            let r = min(s.width, s.height) * 0.42
            let st = GraphicsContext.Shading.color(color)
            var p = Path()
            switch kind {
            case "dot":
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: st); return
            case "circle":
                p.addEllipse(in: CGRect(x: c.x - r * 0.7, y: c.y - r * 0.7, width: r * 1.4, height: r * 1.4))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 1.5, y: c.y - 1.5, width: 3, height: 3)), with: st)
            case "chevron":
                p.move(to: CGPoint(x: c.x - r * 0.6, y: c.y + r * 0.35)); p.addLine(to: c); p.addLine(to: CGPoint(x: c.x + r * 0.6, y: c.y + r * 0.35))
            case "triangle":
                p.move(to: CGPoint(x: c.x, y: c.y - r * 0.6)); p.addLine(to: CGPoint(x: c.x + r * 0.55, y: c.y + r * 0.4)); p.addLine(to: CGPoint(x: c.x - r * 0.55, y: c.y + r * 0.4)); p.closeSubpath()
            case "square":
                p.addRect(CGRect(x: c.x - r * 0.5, y: c.y - r * 0.5, width: r, height: r))
            case "star":
                for k in 0..<10 {
                    let a = CGFloat(k) * .pi / 5 - .pi / 2
                    let rr = k % 2 == 0 ? r * 0.7 : r * 0.3
                    let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                    if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
            case "brackets":
                let a = r * 0.6, l = r * 0.3
                p.move(to: CGPoint(x: c.x - a, y: c.y - a + l)); p.addLine(to: CGPoint(x: c.x - a, y: c.y - a)); p.addLine(to: CGPoint(x: c.x - a + l, y: c.y - a))
                p.move(to: CGPoint(x: c.x + a - l, y: c.y - a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y - a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y - a + l))
                p.move(to: CGPoint(x: c.x - a, y: c.y + a - l)); p.addLine(to: CGPoint(x: c.x - a, y: c.y + a)); p.addLine(to: CGPoint(x: c.x - a + l, y: c.y + a))
                p.move(to: CGPoint(x: c.x + a - l, y: c.y + a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y + a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y + a - l))
            case "ishtar":
                for k in 0..<8 {
                    let a = CGFloat(k) * .pi / 4
                    p.move(to: CGPoint(x: c.x + cos(a) * r * 0.3, y: c.y + sin(a) * r * 0.3))
                    p.addLine(to: CGPoint(x: c.x + cos(a) * r * (k % 2 == 0 ? 0.9 : 0.6), y: c.y + sin(a) * r * (k % 2 == 0 ? 0.9 : 0.6)))
                }
            case "reticle":
                p.addEllipse(in: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.8, width: r * 1.6, height: r * 1.6))
                p.move(to: CGPoint(x: c.x - r, y: c.y)); p.addLine(to: CGPoint(x: c.x - r * 0.25, y: c.y))
                p.move(to: CGPoint(x: c.x + r * 0.25, y: c.y)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                p.move(to: CGPoint(x: c.x, y: c.y - r)); p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.25))
                p.move(to: CGPoint(x: c.x, y: c.y + r * 0.25)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
            default:
                p.move(to: CGPoint(x: c.x - r, y: c.y)); p.addLine(to: CGPoint(x: c.x - r * 0.3, y: c.y))
                p.move(to: CGPoint(x: c.x + r * 0.3, y: c.y)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                p.move(to: CGPoint(x: c.x, y: c.y - r)); p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.3))
                p.move(to: CGPoint(x: c.x, y: c.y + r * 0.3)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
            }
            ctx.stroke(p, with: .color(.black.opacity(0.6)), lineWidth: 3.5)
            ctx.stroke(p, with: st, lineWidth: 1.8)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

// MARK: - Achievement medal (each one its own emblem)

struct MedalView: View {
    let a: Achievement40
    var done = true
    var size: CGFloat = 46
    var body: some View {
        let seed = a.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 4
        ZStack {
            Group {
                switch seed {
                case 0: Circle().fill(RadialGradient(colors: [a.color.opacity(0.9), a.color.opacity(0.25)], center: .top, startRadius: 0, endRadius: size * 0.6))
                case 1: Hex(cut: size * 0.28).fill(RadialGradient(colors: [a.color.opacity(0.9), a.color.opacity(0.25)], center: .top, startRadius: 0, endRadius: size * 0.6))
                case 2: Image(systemName: "shield.fill").resizable().scaledToFit().foregroundStyle(LinearGradient(colors: [a.color, a.color.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                default: Image(systemName: "seal.fill").resizable().scaledToFit().foregroundStyle(LinearGradient(colors: [a.color, a.color.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                }
            }
            .frame(width: size, height: size)
            Image(systemName: a.symbol).font(.system(size: size * 0.38, weight: .heavy)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 2)
        }
        .saturation(done ? 1 : 0)
        .opacity(done ? 1 : 0.45)
        .frame(width: size, height: size)
    }
}

// MARK: - ===== from Build41Views.swift =====

extension Notification.Name {
    /// Build 41: back to the Store tab the player was on before buying Sparks.
    static let returnStoreTab = Notification.Name("babylon.returnStoreTab")
}

// MARK: - Home Season card (owner IMG_0370: out of the tab bar, above PLAY)

struct SeasonCard41: View {
    let profile: Profile
    let open: () -> Void
    var body: some View {
        let p = profile
        let th = Season39.theme()
        let lv = Season39.level(p.x.seasonXP)
        let into = p.x.seasonXP % Season39.xpPerLevel
        let next = min(Season39.levels, lv + 1)
        let reward = Season39.free(next)
        let unclaimed = (1...max(1, lv)).contains { l in l <= lv && !p.x.seasonFree.contains(l) } && lv > 0
        Button { Haptics.shared.ui(); open() } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.45))
                    SeasonRewardArt(reward: reward).scaleEffect(0.55)
                }
                .frame(width: 38, height: 38)
                .overlay(alignment: .topTrailing) { if unclaimed { Circle().fill(Theme.danger).frame(width: 9, height: 9).offset(x: 3, y: -3) } }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: th.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(th.c2)
                        Text(th.name).font(Theme.label(10, .heavy)).foregroundStyle(th.c2).lineLimit(1).minimumScaleFactor(0.45).fixedSize(horizontal: false, vertical: true)   // b44: full season name fits
                    }
                    HStack(spacing: 4) {
                        Text(T("PASS ", "التذكرة ") + "\(lv)/\(Season39.levels)").font(Theme.label(11, .heavy)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                        if p.x.seasonPremium { Image(systemName: "crown.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.amberHot) }
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(LinearGradient(colors: [th.c2, Color(hex: 0x5BFF6A)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(3, 120 * CGFloat(into) / CGFloat(Season39.xpPerLevel)))
                    }
                    .frame(width: 120, height: 4)
                    .environment(\.layoutDirection, .leftToRight)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(width: 214)
            .background(Plate(cut: 8).fill(LinearGradient(colors: [th.c1.opacity(0.85), Color.black.opacity(0.7)], startPoint: .leading, endPoint: .trailing)))
            .overlay(Plate(cut: 8).stroke(th.c2.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("home.season")
    }
}

// MARK: - Not enough Sparks / shards (owner item 14)

struct ShortfallSheet41: View {
    let shortfall: Shortfall41
    let getSparks: () -> Void
    let openCrates: () -> Void
    let close: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: close)
            GlassPanel(tint: Theme.amber) {
                VStack(spacing: 10) {
                    if shortfall.currency == .sparks {
                        CrystalIcon(size: 44)
                        Text(T("Not enough Sparks", "ما عندك شرارات كافية")).font(Theme.title(24)).foregroundStyle(Theme.text)
                        Text(T("You need \(shortfall.need.grouped) more.", "تحتاج \(shortfall.need.grouped) زيادة.")).font(Theme.label(15, .semibold)).foregroundStyle(Theme.amberHot)
                        Text(T("Sparks come from every match, daily missions, the season pass and Sparks packs.", "الشرارات تجي من كل جولة والمهمات اليومية وتذكرة الموسم وحزم الشرارات."))
                            .font(Theme.label(12)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).frame(maxWidth: 380)
                        HStack(spacing: 10) {
                            GlassButton(title: T("Not now", "مو هسه"), tint: Theme.steel, height: 44, action: close).frame(width: 140)
                            AmberButton(title: T("GET SPARKS", "احصل على شرارات"), height: 44, minWidth: 210, action: getSparks)
                                .accessibilityIdentifier("short.get")
                        }
                    } else {
                        Image(systemName: "seal.fill").font(.system(size: 40, weight: .bold)).foregroundStyle(Theme.teal)
                        Text(T("Not enough shards", "ما عندك شظايا كافية")).font(Theme.title(24)).foregroundStyle(Theme.text)
                        Text(T("You need \(shortfall.need.grouped) more.", "تحتاج \(shortfall.need.grouped) زيادة.")).font(Theme.label(15, .semibold)).foregroundStyle(Theme.teal)
                        VStack(alignment: .leading, spacing: 4) {
                            Label(T("Duplicates from crates and spins", "المكررات من الصناديق واللفات"), systemImage: "shippingbox.fill")
                            Label(T("Weapon mastery levels", "مستويات إتقان الأسلحة"), systemImage: "medal.fill")
                            Label(T("Season pass levels", "مستويات تذكرة الموسم"), systemImage: "flag.checkered")
                        }
                        .font(Theme.label(12, .semibold)).foregroundStyle(Theme.text)
                        HStack(spacing: 10) {
                            GlassButton(title: T("Close", "سكّر"), tint: Theme.steel, height: 44, action: close).frame(width: 140)
                            AmberButton(title: T("CRATES", "الصناديق"), height: 44, minWidth: 180, action: openCrates)
                        }
                    }
                }
                .padding(6)
            }
        }
        .accessibilityIdentifier("shortfall")
    }
}

// MARK: - Profile header: banner + name card as one piece (owner IMG_0366: empty banner bar)

struct ProfileHeader41: View {
    let profile: Profile
    var body: some View {
        let p = profile
        let banner = Cosmetics.item(p.wearing(.banner) ?? "banner.default")
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let b = banner { BannerArt(item: b) } else { Color(hex: 0x143A52) }
                if banner.map({ Cosmetics.isDefault($0.id) }) ?? true { SkylineArt41().opacity(0.9) }
                HStack(spacing: 6) {
                    Wordmark(size: 14, flare: false)
                    if let t = p.wearing(.title).flatMap({ Cosmetics.item($0) }), !Cosmetics.isDefault(t.id) {
                        Text(t.name).font(Theme.label(11, .heavy)).foregroundStyle(t.color).lineLimit(1)
                            .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                    Spacer()
                    if let v = p.wearing(.victory).flatMap({ Cosmetics.item($0) }) {
                        Image(systemName: v.symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(v.color)
                            .padding(5).background(Circle().fill(Color.black.opacity(0.5)))
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
            }
            .frame(height: 44)
            .clipped()
            PlayerCard(profile: p, framed: false).frame(height: 112)
        }
        .clipShape(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true))
        .overlay(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true).stroke(p.band.color.opacity(0.8), lineWidth: 1.5))
        .accessibilityIdentifier("profile.header")
    }
}

/// The default banner: a Babylon skyline (ziggurat, gate towers) with laser lines, drawn.
struct SkylineArt41: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            var sky = Path()
            sky.move(to: CGPoint(x: 0, y: h))
            let steps: [(CGFloat, CGFloat)] = [(0, 0.78), (0.06, 0.78), (0.06, 0.55), (0.1, 0.55), (0.1, 0.78), (0.52, 0.78), (0.52, 0.66), (0.56, 0.66), (0.56, 0.5), (0.6, 0.5),
                                               (0.6, 0.34), (0.66, 0.34), (0.66, 0.5), (0.7, 0.5), (0.7, 0.66), (0.74, 0.66), (0.74, 0.78), (0.86, 0.78), (0.86, 0.48),
                                               (0.9, 0.48), (0.9, 0.78), (1, 0.78)]
            for (x, y) in steps { sky.addLine(to: CGPoint(x: x * w, y: y * h)) }
            sky.addLine(to: CGPoint(x: w, y: h))
            sky.closeSubpath()
            ctx.fill(sky, with: .color(Color.black.opacity(0.55)))
            for i in 0..<3 {
                var p = Path()
                let y = h * (0.2 + CGFloat(i) * 0.14)
                p.move(to: CGPoint(x: w * 0.12, y: y))
                p.addLine(to: CGPoint(x: w * 0.98, y: y - h * 0.08))
                ctx.stroke(p, with: .color(Color(hex: i == 1 ? 0xFFB43C : 0x45E6D6).opacity(0.5)), lineWidth: 1.2)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Share card (owner IMG_0367): a full 1200 x 630 picture, nicely framed, with share-sheet title and icon

struct ShareCard41: View {
    let profile: Profile
    static let size = CGSize(width: 1200, height: 630)
    var body: some View {
        let p = profile
        let banner = Cosmetics.item(p.wearing(.banner) ?? "banner.default")
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A222A), Color(hex: 0x05070A)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let b = banner { BannerArt(item: b).opacity(0.55) }
            SkylineArt41().opacity(0.5)
            LinearGradient(colors: [.clear, Color.black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
            HStack(spacing: 40) {
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(hex: Suits41.spec(p.wearing(.suit)).glow).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 220))
                    SuitFigure(spec: Suits41.spec(p.wearing(.suit)), weapon: p.equippedWeapon.id, skin: p.equippedSkin)
                        .frame(width: 300, height: 470)
                }
                .frame(width: 340, height: 520)
                VStack(alignment: .leading, spacing: 14) {
                    Wordmark(size: 44, flare: false)
                    HStack(spacing: 18) {
                        AvatarView(profile: p, size: 96)
                            .overlay(Circle().stroke(p.band.gradient, lineWidth: 5))
                        VStack(alignment: .leading, spacing: 6) {
                            NameText(name: p.name, colorID: p.wearing(.namecolor), size: 56)
                            HStack(spacing: 10) {
                                Text(T("LEVEL ", "المستوى ") + "\(p.level)").font(Theme.title(26)).foregroundStyle(p.band.color)
                                Text(p.band.name).font(Theme.label(22, .heavy)).foregroundStyle(p.band.color.opacity(0.85))
                                LeagueCrest(tier: p.leagueTier, size: 28)
                                Text(League.tierName(p.leagueTier)).font(Theme.label(22, .heavy)).foregroundStyle(League.color(p.leagueTier))
                            }
                            .lineLimit(1)
                        }
                    }
                    HStack(spacing: 18) {
                        stat(T("Drones", "درونات"), p.kills.compact)
                        stat(T("Matches", "جولات"), p.matches.compact)
                        stat(T("Best wave", "أعلى موجة"), "\(p.bestWave)")
                        stat(T("Badges", "أوسمة"), "\(Achievements40.unlocked(p).count)/\(Achievements40.all.count)")
                    }
                    HStack(spacing: 10) {
                        ForEach(p.x40.pins.compactMap { Achievements40.item($0) }) { a in MedalView(a: a, size: 44) }
                        Spacer()
                        Text("ID " + p.x.playerID).font(Theme.number(20)).foregroundStyle(Theme.dim)
                    }
                    Text("Babylon · " + T("laser battles in your room and in space", "معارك ليزر بغرفتك وبالفضاء")).font(Theme.label(20, .semibold)).foregroundStyle(Theme.amberHot)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 50)
            RoundedRectangle(cornerRadius: 28).stroke(p.band.gradient, lineWidth: 6).padding(14)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 36))
        .environment(\.layoutDirection, L.layout)
        .preferredColorScheme(.dark)
    }
    private func stat(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(a).font(Theme.label(18, .semibold)).foregroundStyle(Theme.dim)
            Text(b).font(Theme.number(36)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
    }

    @MainActor static func render(_ p: Profile) -> UIImage? {
        let r = ImageRenderer(content: ShareCard41(profile: p))
        r.scale = 1
        r.proposedSize = ProposedViewSize(size)
        return r.uiImage
    }
}

/// The share sheet item: the card as a PNG file plus link metadata (title, app icon, the card as preview).
final class ShareItem41: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String
    let url: URL?
    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("Babylon-Profile.png")
        if let d = image.pngData(), (try? d.write(to: u)) != nil { url = u } else { url = nil }
        super.init()
    }
    func activityViewControllerPlaceholderItem(_ c: UIActivityViewController) -> Any { image }
    func activityViewController(_ c: UIActivityViewController, itemForActivityType t: UIActivity.ActivityType?) -> Any? { url ?? image }
    func activityViewController(_ c: UIActivityViewController, subjectForActivityType t: UIActivity.ActivityType?) -> String { title }
    func activityViewControllerLinkMetadata(_ c: UIActivityViewController) -> LPLinkMetadata? {
        let m = LPLinkMetadata()
        m.title = title
        m.imageProvider = NSItemProvider(object: image)
        if let icon = UIImage(named: "AppIcon") ?? Bundle.main.icon { m.iconProvider = NSItemProvider(object: icon) }
        return m
    }

    @MainActor static func present(_ p: Profile) {
        guard let img = ShareCard41.render(p) else { return }
        let item = ShareItem41(image: img, title: p.name + " · Babylon")
        let vc = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        var top = root
        while let next = top.presentedViewController { top = next }
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.maxX - 120, y: 40, width: 1, height: 1)
        }
        top.present(vc, animated: true)
    }
}

extension Bundle {
    /// The app icon from the Info.plist (share sheet icon).
    var icon: UIImage? {
        guard let icons = infoDictionary?["CFBundleIcons"] as? [String: Any], let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let files = primary["CFBundleIconFiles"] as? [String], let last = files.last else { return nil }
        return UIImage(named: last)
    }
}

// MARK: - Per-mode chart (owner IMG_0365: one giant flat bar)

struct ModeChart41: View {
    let profile: Profile
    @State private var mode: GameMode?
    var body: some View {
        let p = profile
        let played = GameMode.allCases.filter { (p.x40.modePlays[$0.rawValue] ?? 0) > 0 || p.bests[$0.rawValue] != nil }
        let list = played.isEmpty ? [GameMode.waves, .timeAttack, .astro] : played
        let m = mode.flatMap { list.contains($0) ? $0 : nil } ?? list[0]
        let history: [Int] = Array(p.history.filter { $0.mode == m.rawValue }.map { $0.score }.reversed())
        let scores: [Int] = (p.x40.modeScores[m.rawValue] ?? []).isEmpty ? history : (p.x40.modeScores[m.rawValue] ?? [])
        let plays = max(p.x40.modePlays[m.rawValue] ?? 0, scores.count)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(T("PER MODE", "حسب الطور")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.teal).fixedSize()
                Spacer()
                Text(T("Plays ", "لعبات ") + "\(plays)").font(Theme.label(10)).foregroundStyle(Theme.dim).fixedSize()
                Text(T("Best ", "الأفضل ") + (p.bests[m.rawValue].map { m.lowerIsBetter ? Clock.text(Double($0) / 100) : $0.compact } ?? "–"))
                    .font(Theme.number(11)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
            }
            .padding(.top, 2)
            // chips wrap onto lines (nothing cut at the edge)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 5)], alignment: .leading, spacing: 5) {
                ForEach(list) { x in
                    Button { Haptics.shared.tick(); mode = x } label: {
                        Text(x.title).font(Theme.label(9.5, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(m == x ? Color.black : Theme.text)
                            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 22)
                            .background(Capsule().fill(m == x ? x.tint : Color.black.opacity(0.5)))
                    }
                    .accessibilityIdentifier("modeChart.chip." + x.rawValue)
                }
            }
            if scores.isEmpty {
                Text(T("Play this mode to see your scores over time here.", "العب هالطور حتى تشوف نتايجك مع الوقت هنا.")).font(Theme.label(11)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else if scores.count == 1 {
                HStack(spacing: 10) {
                    statBox(T("Only run", "الجولة الوحيدة"), scores[0].compact, m.tint)
                    statBox(T("Best", "الأفضل"), (p.bests[m.rawValue] ?? scores[0]).compact, Theme.amberHot)
                    Text(T("Play again to draw your trend line.", "العب مرة ثانية حتى ينرسم خط تقدمك."))
                        .font(Theme.label(10.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 60)
            } else {
                LineChart41(values: scores, tint: m.tint).frame(height: 96)
                let avg = scores.reduce(0, +) / max(1, scores.count)
                HStack(spacing: 10) {
                    statBox(T("Last", "الأخيرة"), (scores.last ?? 0).compact, m.tint)
                    statBox(T("Average", "المعدل"), avg.compact, Theme.text)
                    statBox(T("Best run", "أفضل جولة"), (scores.max() ?? 0).compact, Theme.amberHot)
                    statBox(T("Trend", "الاتجاه"), trend(scores), trendColor(scores))
                }
            }
            // compact comparison of the modes played (best score, scaled)
            if played.count >= 2 {
                let bests = played.compactMap { x -> (GameMode, Int)? in
                    guard !x.lowerIsBetter, let b = p.bests[x.rawValue] ?? p.x40.modeScores[x.rawValue]?.max() else { return nil }
                    return (x, b)
                }.sorted { $0.1 > $1.1 }.prefix(5)
                let top = max(1, bests.first?.1 ?? 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("BEST BY MODE", "الأفضل بكل طور")).font(Theme.label(9.5, .heavy)).foregroundStyle(Theme.dim)
                    ForEach(Array(bests), id: \.0) { x, b in
                        HStack(spacing: 6) {
                            Text(x.title).font(Theme.label(9.5, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6).frame(width: 104, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(x.tint.opacity(0.85)).frame(width: max(4, g.size.width * CGFloat(b) / CGFloat(top)))
                            }
                            .frame(height: 6)
                            Text(b.compact).font(Theme.number(9.5)).foregroundStyle(Theme.dim).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("modeChart")
    }

    private func statBox(_ a: String, _ b: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(Theme.label(9, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            Text(b).font(Theme.number(14)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(Plate(cut: 5).fill(Color.white.opacity(0.05)))
    }
    private func trend(_ s: [Int]) -> String {
        guard s.count >= 2 else { return "–" }
        let half = s.count / 2
        let a = s.prefix(half).reduce(0, +) / max(1, half), b = s.suffix(s.count - half).reduce(0, +) / max(1, s.count - half)
        if a == 0 { return b > 0 ? "▲" : "–" }
        let pct = (b - a) * 100 / a
        return pct >= 0 ? "▲ \(pct)%" : "▼ \(-pct)%"
    }
    private func trendColor(_ s: [Int]) -> Color { trend(s).hasPrefix("▼") ? Theme.danger : Color(hex: 0x5BFF6A) }
}

/// Score line over the last runs: grid, average line, best point, axis labels.
struct LineChart41: View {
    let values: [Int]
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 34, h = g.size.height - 14
            let lo = Double(max(0, (values.min() ?? 0) - ((values.max() ?? 0) - (values.min() ?? 0)) / 6))
            let hi = Double(max((values.max() ?? 1), Int(lo) + 1))
            let pts: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(x: 34 + w * CGFloat(i) / CGFloat(max(1, values.count - 1)), y: h - h * CGFloat((Double(v) - lo) / (hi - lo)))
            }
            let avg = Double(values.reduce(0, +)) / Double(values.count)
            let ay = h - h * CGFloat((avg - lo) / (hi - lo))
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    Path { p in let y = h * CGFloat(i) / 2; p.move(to: CGPoint(x: 34, y: y)); p.addLine(to: CGPoint(x: 34 + w, y: y)) }
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                }
                Text(Int(hi).compact).font(Theme.number(8)).foregroundStyle(Theme.dim).frame(width: 30, alignment: .trailing).offset(y: -5)
                Text(Int(lo).compact).font(Theme.number(8)).foregroundStyle(Theme.dim).frame(width: 30, alignment: .trailing).offset(y: h - 5)
                Path { p in p.move(to: CGPoint(x: 34, y: ay)); p.addLine(to: CGPoint(x: 34 + w, y: ay)) }
                    .stroke(Theme.text.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: CGPoint(x: f.x, y: h)); p.addLine(to: f)
                    for q in pts.dropFirst() { p.addLine(to: q) }
                    p.addLine(to: CGPoint(x: pts.last?.x ?? f.x, y: h)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f)
                    for q in pts.dropFirst() { p.addLine(to: q) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                ForEach(Array(pts.enumerated()), id: \.offset) { i, q in
                    let best = values[i] == values.max()
                    Circle().fill(best ? Theme.amberHot : tint).frame(width: best ? 8 : 5, height: best ? 8 : 5).position(q)
                }
                HStack {
                    Text(T("oldest", "الأقدم")).font(Theme.label(8)).foregroundStyle(Theme.dim)
                    Spacer()
                    Text(T("latest", "الأحدث")).font(Theme.label(8)).foregroundStyle(Theme.dim)
                }
                .frame(width: w).offset(x: 34, y: h + 2)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Mode intro card (owner item 10): twist + the enemies of this mode

struct ModeIntro41: View {
    let mode: GameMode
    var body: some View {
        VStack(alignment: .center, spacing: 6) {
            Text(Foes41.twist(mode)).font(Theme.label(12, .semibold)).foregroundStyle(Color(hex: Foes41.mood(mode)))
                .multilineTextAlignment(.center).frame(maxWidth: 520).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(Foes41.roster(mode), id: \.self) { f in FoeChip(foe: f) }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .accessibilityIdentifier("modeIntro")
    }
}

// MARK: - Premium spin (owner IMG_0368)

/// Slowly turning glow ring behind the premium wheel (still in snapshots / battery saver).
struct WheelGlow41: View {
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: q.tier == .saver || SnapshotEnv.active)) { tl in
            let a = (tl.date.timeIntervalSinceReferenceDate * 25).truncatingRemainder(dividingBy: 360)
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.amberHot.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 240))
                Circle().stroke(AngularGradient(colors: [Theme.amberHot, .clear, Color(hex: 0xFF6FCF), .clear, Theme.amberHot], center: .center, angle: .degrees(a)), lineWidth: 5)
                    .blur(radius: 2)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Odds in a small box: the three most likely rows and the rarest, with a button for the full table.
struct OddsCompact41: View {
    let rows: [(String, Color, Double)]
    @State private var all = false
    var body: some View {
        let total = rows.reduce(0) { $0 + $1.2 }
        let shown = all ? Array(rows.indices) : Array(rows.indices.prefix(3)) + (rows.count > 3 ? [rows.count - 1] : [])
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(T("ODDS", "الاحتمالات")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                Spacer()
                Button { withAnimation(.easeOut(duration: 0.2)) { all.toggle() } } label: {
                    Text(all ? T("Less", "أقل") : T("All odds", "كل الاحتمالات")).font(Theme.label(10, .bold)).foregroundStyle(Theme.teal)
                }
                .accessibilityIdentifier("odds.all")
            }
            ForEach(shown, id: \.self) { i in
                HStack(spacing: 6) {
                    Circle().fill(rows[i].1).frame(width: 6, height: 6)
                    Text(rows[i].0).font(Theme.label(10.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer()
                    Text(OddsTable.pct(rows[i].2, total: total)).font(Theme.number(10.5)).foregroundStyle(rows[i].1)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: 240)
        .background(Plate(cut: 6).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("odds")
    }
}

// MARK: - Profile Cards tab (owner IMG_0369: "heavy here")

/// A still, cheap preview of a name card (no live player card, no animation); drawn once into a bitmap.
struct CardThumb41: View {
    let item: Cosmetic
    let profile: Profile
    var body: some View {
        ZStack(alignment: .leading) {
            ProfileCardArt(item: item, animate: false)
            LinearGradient(colors: [Color.black.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
            HStack(spacing: 8) {
                Circle().fill(Color.black.opacity(0.45)).frame(width: 34, height: 34)
                    .overlay(Image(systemName: "bolt.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.teal))
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.name).font(Theme.title(13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text(profile.band.name).font(Theme.label(9, .heavy)).foregroundStyle(profile.band.color).lineLimit(1)
                }
            }
            .padding(.leading, 8)
        }
        .drawingGroup()
    }
}

struct ProfileCardsTab41: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var picked: String?
    var body: some View {
        let p = store.profile
        let cards = Cosmetics.list(.card).filter { !Cosmetics.isDefault($0.id) && !p.ownsCos($0.id) }.sorted { $0.rarity > $1.rarity }
        let sel = cards.first { $0.id == picked } ?? cards.first
        VStack(alignment: .leading, spacing: 8) {
            Text(T("PROFILE CARDS · shown on your profile and to friends", "بطاقات الحساب · تنعرض بملفك وللأصدقاء")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
            if let c = sel {
                // the one live (animated) preview: the card you picked on your own player card
                HStack(alignment: .center, spacing: 12) {
                    PlayerCard(profile: p, override: c).frame(height: 112).frame(maxWidth: 380).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(c.name).font(Theme.title(16)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        RarityTag(r: c.rarity)
                        if c.price > 0 {
                            PriceButton(title: T("BUY", "اشترِ"), price: c.price, afford: p.sparks >= c.price) { buy(c, p) }
                                .scaleEffect(0.85, anchor: .leading)
                                .accessibilityIdentifier("store.card.buy")
                        } else {
                            Text(T("From crates or the Shard shop", "من الصناديق أو متجر الشظايا")).font(Theme.label(10, .bold)).foregroundStyle(Theme.dim)
                        }
                    }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(cards) { c in
                    VStack(alignment: .leading, spacing: 3) {
                        CardThumb41(item: c, profile: p).frame(height: 54).clipShape(RoundedRectangle(cornerRadius: 5))
                        HStack(spacing: 4) {
                            Text(c.name).font(Theme.label(10, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            if c.price > 0 { PriceTag(price: c.price, size: 10) } else { Text(T("Crates", "صناديق")).font(Theme.label(9, .bold)).foregroundStyle(Theme.dim) }
                        }
                    }
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.4)))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(sel?.id == c.id ? Theme.amberHot : c.rarity.color.opacity(0.45), lineWidth: sel?.id == c.id ? 2 : 1))
                    .contentShape(Rectangle())
                    .onTapGesture { Haptics.shared.tick(); store.noteLooked(c.id); picked = c.id }
                    .accessibilityIdentifier("store.card." + c.id)
                }
            }
        }
    }

    private func buy(_ c: Cosmetic, _ p: Profile) {
        if p.level < c.unlockLevel { app.say(T("Reach level \(c.unlockLevel) to buy this.", "وصل المستوى \(c.unlockLevel) حتى تشتريه.")); return }
        if store.buyCosmetic(c.id, price: c.price) { Haptics.shared.reward(); store.wear(c.id); app.say(c.name); picked = nil }
        else { app.needSparks(c.price, have: store.profile.sparks) }
    }
}

// MARK: - iPad menus (build 41 fix: menus looked tiny on iPad)

/// Lays the menus out at an iPhone-like size and scales them up on big screens (iPad), so text and buttons are
/// not lost in the space. Only switched on for iPad menus (RootView; the snapshot sheets for the iPad size); matches
/// (Camera / Galaxy Play) never use it. Small iPad windows (height under 600 pt) keep the factor at 1.
struct PadMenuScale: ViewModifier {
    var on = true
    static func factor(_ s: CGSize) -> CGFloat {
        guard s.height >= 600, s.width >= 600 else { return 1 }
        return max(1, min(s.width / 900, s.height / 600, 1.5))
    }
    @ViewBuilder func body(content: Content) -> some View {
        if on {
            GeometryReader { g in
                let k = Self.factor(g.size)
                content
                    .frame(width: g.size.width / k, height: g.size.height / k)
                    .scaleEffect(k)
                    .frame(width: g.size.width, height: g.size.height)
            }
            .ignoresSafeArea()
        } else {
            content
        }
    }
}

extension View {
    func padMenuScale(_ on: Bool = true) -> some View { modifier(PadMenuScale(on: on)) }
}
