import SwiftUI

// Game-feel overlays shared by Solo and Party: score popups, damage direction, streak banners, combo meter,
// power-up chips, mission toasts, the match-intro countdown, letterbox, screen shake and the cinematic results.

struct ScorePopup: Equatable, Identifiable {
    var id: Int
    var text: String
    var color: UInt32
    var x: CGFloat      // 0...1 of the screen
    var y: CGFloat
    var big: Bool
}

struct DamageMark: Equatable, Identifiable {
    var id: Int
    var angle: Double   // radians, 0 = ahead, + = to your right
}

struct StreakCall: Equatable {
    var id: Int
    var title: String
    var sub: String?
    var color: UInt32 = 0xFFB547
}

struct ActivePower: Equatable, Identifiable {
    var kind: PowerUp
    var frac: Double
    var id: String { kind.rawValue }
}

struct ToastNote: Equatable {
    var id: Int
    var title: String
    var detail: String
}

/// Screen shake: bump `animatableData` by 1 with an animation to shake once.
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 7
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        let t = animatableData - floor(animatableData)
        let decay = 1 - t
        let x = amount * decay * sin(t * .pi * 9)
        let y = amount * 0.6 * decay * cos(t * .pi * 7)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }
}

/// "+120" / "CORE ×2" rising from where it happened.
struct PopupLayer: View {
    var popups: [ScorePopup]
    var body: some View {
        GeometryReader { g in
            ForEach(popups) { p in
                PopupText(p: p).position(x: p.x * g.size.width, y: p.y * g.size.height)
            }
        }
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct PopupText: View {
    var p: ScorePopup
    @State private var up = false
    var body: some View {
        Text(p.text)
            .font(Obsidian33.serif(p.big ? 26 : 16, .semibold))
            .foregroundStyle(Color(hex: p.color))
            // one cheap shadow (build 7: the extra coloured glow blur was re-rendered every animation frame)
            .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
            .scaleEffect(up ? 1 : 1.7)
            .offset(y: up ? -46 : 0)
            .opacity(up ? 0 : 1)
            .onAppear {
                withAnimation(.spring(response: 0.18, dampingFraction: 0.55)) { }
                withAnimation(.easeOut(duration: 0.95)) { up = true }
            }
    }
}

/// Red arcs around the crosshair pointing to where a hit came from (build 21: red again, PUBG-style).
struct DamageIndicatorLayer: View {
    var marks: [DamageMark]
    var body: some View {
        ZStack {
            ForEach(marks) { m in DamageArc(angle: m.angle) }
        }
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct DamageArc: View {
    var angle: Double
    @State private var fade = false
    var body: some View {
        // build 21: PUBG-style red arc + chevron pointing at whoever hit you (drone or rival), gone in ~0.6 s
        let red = RedFlash.energy
        ZStack {
            Path { p in
                p.addArc(center: CGPoint(x: 130, y: 130), radius: 118, startAngle: .degrees(-90 - 24), endAngle: .degrees(-90 + 24), clockwise: false)
            }
            .stroke(red, style: StrokeStyle(lineWidth: 9, lineCap: .round))
            Path { p in
                p.move(to: CGPoint(x: 130, y: 0)); p.addLine(to: CGPoint(x: 116, y: 15)); p.addLine(to: CGPoint(x: 130, y: 10)); p.addLine(to: CGPoint(x: 144, y: 15)); p.closeSubpath()
            }
            .fill(red)
        }
        .shadow(color: red.opacity(0.8), radius: 6)
        .frame(width: 260, height: 260)
        .rotationEffect(.radians(angle))
        .opacity(fade ? 0 : 1)
        .onAppear { if !SnapshotEnv.active { withAnimation(.easeIn(duration: HurtLook.arcLife * 0.75).delay(HurtLook.arcLife * 0.25)) { fade = true } } }
    }
}

/// Big centre banner: DOUBLE TAG, ON FIRE, BOSS DOWN ...
struct StreakBannerView: View {
    var call: StreakCall
    @State private var shown = false
    var body: some View {
        let c = Color(hex: call.color)
        VStack(spacing: 2) {
            HStack(spacing: 10) {
                Chevrons(color: c).scaleEffect(x: -1)
                Text(call.title)
                    .font(Obsidian33.serif(34, .semibold))
                    .foregroundStyle(LinearGradient(colors: [.white, c], startPoint: .top, endPoint: .bottom))
                    .shadow(color: c.opacity(0.9), radius: 14)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 2)
                Chevrons(color: c)
            }
            if let s = call.sub {
                Text(s).font(Theme.body(13, .heavy)).foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 10).padding(.vertical, 2)
                    .background(Capsule().fill(c.opacity(0.35)))
            }
        }
        .scaleEffect(shown ? 1 : 1.8)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.28, dampingFraction: 0.6)) { shown = true } }
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("streakBanner")
    }
}

private struct Chevrons: View {
    var color: Color
    var body: some View {
        HStack(spacing: -6) {
            ForEach(0..<3) { i in
                Image(systemName: "chevron.right").font(.system(size: 20, weight: .bold)).foregroundStyle(color.opacity(0.4 + 0.3 * Double(i)))
            }
        }
    }
}

/// ×3 combo badge with a draining bar.
struct ComboMeter: View {
    var combo: Int
    var mult: Int
    var frac: Double
    var body: some View {
        if combo >= 3 {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("×\(mult)").font(Obsidian33.serif(24, .semibold)).foregroundStyle(Theme.amber)
                    Text(L.lang == .ar ? "كومبو \(combo)" : L.trf("COMBO {0}", "\(combo)")).font(Theme.body(11, .heavy)).foregroundStyle(.white.opacity(0.85))
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(LinearGradient(colors: [Theme.amber, Color(hex: 0x8A6A2E)], startPoint: .leading, endPoint: .trailing)).frame(width: g.size.width * frac)
                    }
                }
                .frame(width: 96, height: 4)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.35)))
            .transition(.scale.combined(with: .opacity))
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityIdentifier("combo")
        }
    }
}

struct PowerChips: View {
    var powers: [ActivePower]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(powers) { p in
                let c = Color(hex: p.kind.hex)
                HStack(spacing: 4) {
                    ZStack {
                        Circle().trim(from: 0, to: p.frac).stroke(c, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                        Image(systemName: p.kind.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(c)
                    }
                    .frame(width: 22, height: 22)
                    Text(p.kind.name).font(Theme.body(10, .heavy)).foregroundStyle(.white)
                }
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.45)))
                .overlay(Capsule().strokeBorder(c.opacity(0.6)))
                .shadow(color: c.opacity(0.6), radius: 6)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityIdentifier("powerChips")
    }
}

struct MissionToastView: View {
    var toast: ToastNote
    @State private var shown = false
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 22)).foregroundStyle(Theme.lime)
            VStack(alignment: .leading, spacing: 1) {
                Text(toast.title).font(Theme.body(11, .heavy)).foregroundStyle(Theme.lime)
                Text(toast.detail).font(Theme.body(13, .heavy)).foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(ChamferRect33(cut: 3.6).fill(Theme.navy.opacity(0.85)))
        .overlay(ChamferRect33(cut: 3.6).strokeBorder(Theme.lime.opacity(0.7)))
        .shadow(color: Theme.lime.opacity(0.4), radius: 10)
        .offset(x: shown ? 0 : -260)
        .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { shown = true } }
        .allowsHitTesting(false)
        .accessibilityIdentifier("missionToast")
    }
}

/// Black bars top and bottom (match intro, slow-motion final tag, results).
struct Letterbox: View {
    var on: Bool
    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Rectangle().fill(Color.black).frame(height: on ? g.size.height * 0.11 : 0)
                Spacer()
                Rectangle().fill(Color.black).frame(height: on ? g.size.height * 0.11 : 0)
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: on)
        .allowsHitTesting(false)
    }
}

/// 3 · 2 · 1 · GO with ring bursts.
struct CountdownCinematic: View {
    var value: Int?
    var body: some View {
        ZStack {
            if let v = value {
                CountdownNumber(value: v).id(v)
            }
        }
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct CountdownNumber: View {
    var value: Int
    @State private var t = false
    var body: some View {
        let go = value <= 0
        let c = go ? Theme.lime : Theme.cyan
        ZStack {
            Circle().strokeBorder(c.opacity(t ? 0 : 0.9), lineWidth: t ? 1 : 6)
                .frame(width: t ? 330 : 110, height: t ? 330 : 110)
            Circle().strokeBorder(Color.white.opacity(t ? 0 : 0.6), lineWidth: 2)
                .frame(width: t ? 240 : 80, height: t ? 240 : 80)
            Text(go ? (L.lang == .ar ? "يلا!" : L.tr("GO!")) : "\(value)")
                .font(Obsidian33.serif(go ? 96 : 120, .semibold))
                .foregroundStyle(LinearGradient(colors: [.white, c], startPoint: .top, endPoint: .bottom))
                .shadow(color: c, radius: 24)
                .scaleEffect(t ? 1 : 2.2)
                .opacity(t ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { t = true } }
        .accessibilityIdentifier("countdown")
    }
}

// MARK: - Results cinematic

struct ResultModel {
    var title: String
    var win: Bool
    var subtitle: String
    var mvpName: String?
    var mvpLine: String?
    var stats: [(String, String)]
    var award: ProfileStore.Award?
    var xpBefore: Int
    var xpAfter: Int
    /// Build 25: the weapon you finished with, rendered on the results card.
    var weaponModel: String? = nil
}

/// Victory / defeat screen: letterbox, title slam, MVP card, stats counting in, XP bar filling (level-ups burst),
/// then a weapon-unlock reveal if you reached a weapon's level.
struct ResultCinematic: View {
    var model: ResultModel
    var primary: (String, () -> Void)
    var secondary: (String, () -> Void)?
    // snapshot/UI tests start at the end state so the first frame is never the empty backdrop
    @State private var phase = (ResultCinematic.instant || AppEnv.uiTest) ? 20 : 0
    @State private var xpShown: Int = 0
    @State private var levelFlash: Int? = nil
    @State private var reveal: Blaster? = nil
    @State private var shake: CGFloat = 0

    /// Snapshot tests jump straight to the end state.
    static var instant = false

    var body: some View {
        let c: Color = model.win ? Theme.amber : Color(hex: 0xB8AE9C)   // build 33: gold win, warm stone-grey loss (b20 blue)
        let ar = L.lang == .ar
        // build 20: a clean full-screen results layout. The backdrop is opaque enough that no HUD piece (radar,
        // mission chip, ammo, buttons) can show through; hero on one side, stats + XP + rewards + buttons on the other.
        GeometryReader { geo in
            let compact = geo.size.height < 400
            ZStack {
                // build 33: obsidian results screen (b20: warm brown); still opaque so no HUD shows through
                ObsidianBackdrop33(scene: "results")
                Color.black.opacity(0.45).ignoresSafeArea()
                RadialGradient(colors: [c.opacity(phase >= 1 ? 0.28 : 0), .clear], center: ar ? .trailing : .leading, startRadius: 0, endRadius: geo.size.width * 0.55)
                    .ignoresSafeArea()
                HStack(alignment: .center, spacing: compact ? 16 : 26) {
                    hero(c, compact: compact)
                        .frame(maxWidth: .infinity)
                    panel(c, compact: compact)
                        .frame(width: min(400, geo.size.width * 0.5))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, compact ? 10 : 16)
                .modifier(ShakeEffect(amount: MotionRule.shake(6, reduced: MotionRule.current), animatableData: shake))
                // build 29: the results stay hidden while a new-weapon reveal is up; they show only after it closes
                .opacity(reveal == nil ? 1 : 0)
                .allowsHitTesting(reveal == nil)
                if let lv = levelFlash { LevelUpBurst(level: lv).id(lv) }
                if let b = reveal {
                    UnlockReveal(blaster: b) { withAnimation(.easeOut(duration: 0.3)) { reveal = nil } }
                        .transition(.opacity)
                }
            }
        }
        .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
        .task { await run() }
        .accessibilityIdentifier("overCard")
    }

    private func hero(_ c: Color, compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 10) {
            if let w = model.weaponModel, !w.isEmpty, UIImage(named: "gthumb_" + w) != nil {
                // build 25: clean card with the weapon you finished with
                WeaponThumb(model: w, height: compact ? 54 : 78)
                    .padding(.horizontal, 18).padding(.vertical, 8)
                    .background(
                        LinearGradient(colors: [Color(hex: 0x1C1C20), Color(hex: 0x0A0A0C)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            .clipShape(ChamferRect33(cut: 3.6))
                            .overlay(ChamferRect33(cut: 3.6).strokeBorder(Obsidian33.line, lineWidth: 1))
                            .rotation3DEffect(.degrees(-8), axis: (x: 0, y: 1, z: 0))
                    )
                    .shadow(color: c.opacity(0.5), radius: 10)
                    .opacity(phase >= 2 ? 1 : 0)
                    .accessibilityIdentifier("resultWeapon")
            } else {
                Image(systemName: model.win ? "trophy.fill" : "flag.checkered")
                    .font(.system(size: compact ? 26 : 34, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [.white, c], startPoint: .top, endPoint: .bottom))
                    .shadow(color: c.opacity(0.8), radius: 12)
                    .opacity(phase >= 2 ? 1 : 0)
            }
            Text(model.title)
                .font(Obsidian33.serif(compact ? 40 : 50, .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.5)
                .foregroundStyle(LinearGradient(colors: [.white, c], startPoint: .top, endPoint: .bottom))
                .shadow(color: c.opacity(0.7), radius: 16)
                .scaleEffect(phase >= 2 ? 1 : 1.3)
                .opacity(phase >= 2 ? 1 : 0)
                .accessibilityIdentifier("resultTitle")
            Text(model.subtitle).font(Theme.body(compact ? 13 : 15, .heavy)).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .opacity(phase >= 2 ? 1 : 0)
            if let a = model.award {
                HStack(spacing: 8) {
                    RewardChip(symbol: "bolt.fill", value: a.xp, unit: "XP", color: Theme.violet)
                    RewardChip(symbol: "sparkles", value: a.sparks, unit: L.lang == .ar ? "شرارة" : L.tr("Sparks"), color: Theme.amber)
                    if a.caches > 0 { RewardChip(symbol: "shippingbox.fill", value: a.caches, unit: "", color: Theme.magenta) }
                }
                .opacity(phase >= 3 ? 1 : 0)
                .accessibilityIdentifier("resultRewards")
            }
            if let n = model.mvpName {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill").font(.system(size: 20)).foregroundStyle(Theme.amber)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("MVP").font(Theme.body(10, .black)).foregroundStyle(Theme.amber)
                        Text(n).font(Theme.title(18)).foregroundStyle(.white).lineLimit(1)
                        if let l = model.mvpLine { Text(l).font(Theme.body(11, .bold)).foregroundStyle(Theme.dim) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(ChamferRect33(cut: 3.6).fill(Theme.amber.opacity(0.16)))
                .overlay(ChamferRect33(cut: 3.6).strokeBorder(Theme.amber.opacity(0.6)))
                .opacity(phase >= 3 ? 1 : 0)
                .accessibilityIdentifier("mvpCard")
            }
        }
    }

    private func panel(_ c: Color, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 9) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: compact ? 6 : 8) {
                ForEach(Array(model.stats.enumerated()), id: \.offset) { i, s in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.0).font(Theme.body(10.5, .bold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                        CountUpText(text: s.1, progress: phase >= 4 + i ? 1 : 0)
                            .font(Theme.num(compact ? 17 : 20)).foregroundStyle(.white)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 9).padding(.vertical, compact ? 4 : 6)
                    .background(ChamferRect33(cut: 3.6).fill(Color.white.opacity(0.06)))
                    .opacity(phase >= 4 + i ? 1 : 0.25)
                }
            }
            xpBar.opacity(phase >= 4 ? 1 : 0)
            HStack(spacing: 10) {
                Button { Haptics.shared.tap(); primary.1() } label: {
                    // build 33: gold-rimmed black plate (b20: lime capsule)
                    Text(primary.0).font(Obsidian33.serif(compact ? 15 : 17, .semibold)).textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.6)
                        .goldText33()
                        .frame(maxWidth: .infinity).frame(height: compact ? 40 : 46)
                        .background(GoldPlateBackground33())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("resultPrimary")
                if let s = secondary {
                    Button { Haptics.shared.tap(); s.1() } label: {
                        Text(s.0).font(Theme.body(compact ? 14 : 16, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity).frame(height: compact ? 40 : 46)
                            .background(ChamferRect33(cut: 5).fill(Color.white.opacity(0.03)))
                            .overlay(ChamferRect33(cut: 5).strokeBorder(Obsidian33.line, lineWidth: 1)).foregroundStyle(Theme.text)   // build 33
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("resultSecondary")
                }
            }
            .padding(.top, 2)
            .opacity(phase >= 4 ? 1 : 0)
        }
        .padding(compact ? 12 : 16)
        .background(ChamferRect33(cut: 4.8).fill(Color.black.opacity(0.32)))
        .overlay(ChamferRect33(cut: 4.8).strokeBorder(c.opacity(0.5)))
        .opacity(phase >= 3 ? 1 : 0)
    }

    private var xpBar: some View {
        let lv = Progression.level(for: xpShown)
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(L.f("home.level", lv.level)).font(Theme.body(12, .black)).foregroundStyle(Theme.teal)
                Spacer()
                Text(XPText25.line(level: lv.level, into: lv.into, needed: lv.needed)).font(Theme.body(10, .bold)).foregroundStyle(Theme.dim)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(LinearGradient(colors: [Theme.teal, Theme.cyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(Double(lv.into) / Double(max(1, lv.needed))))
                        .shadow(color: Theme.cyan, radius: 6)
                }
            }
            .frame(height: 8)
        }
        .accessibilityIdentifier("xpBar")
    }

    private func step(_ p: Int, _ wait: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { phase = p }
    }

    private func run() async {
        xpShown = model.xpBefore
        if AppEnv.uiTest || Self.instant { phase = 20; xpShown = model.xpAfter; return }
        await step(1, 0.05)
        await step(2, 0.35)
        SFX.shared.play(model.win ? .win : .lose)
        Haptics.shared.heavy()
        withAnimation(.linear(duration: 0.45)) { shake += 1 }
        await step(3, 0.55)
        SFX.shared.play(.whoosh, volume: 0.6)
        for i in 0..<max(1, model.stats.count) {
            await step(4 + i, 0.22)
            SFX.shared.play(.xpTick, volume: 0.6)
        }
        // XP fill, with a burst at every level reached
        let from = model.xpBefore, to = model.xpAfter
        guard to > from else { return }
        let steps = 40
        var lastLevel = Progression.level(for: from).level
        var unlocked: [Blaster] = []
        for k in 1...steps {
            try? await Task.sleep(nanoseconds: 28_000_000)
            xpShown = from + (to - from) * k / steps
            if k % 4 == 0 { SFX.shared.play(.xpTick, volume: 0.35) }
            let lv = Progression.level(for: xpShown).level
            if lv > lastLevel {
                for l in (lastLevel + 1)...lv { unlocked += Blaster.all.filter { $0.unlockLevel == l } }
                lastLevel = lv
                levelFlash = lv
                SFX.shared.play(.levelup)
                Haptics.shared.success()
                withAnimation(.linear(duration: 0.4)) { shake += 1 }
                try? await Task.sleep(nanoseconds: 900_000_000)
            }
        }
        if let b = unlocked.last {
            try? await Task.sleep(nanoseconds: 500_000_000)
            withAnimation(.easeOut(duration: 0.35)) { reveal = b }
        }
    }
}

/// "LEVEL 5" burst with rays.
struct LevelUpBurst: View {
    var level: Int
    @State private var t = false
    var body: some View {
        ZStack {
            ForEach(0..<16) { i in
                Capsule().fill(LinearGradient(colors: [Theme.cyan.opacity(0.9), .clear], startPoint: .bottom, endPoint: .top))
                    .frame(width: 4, height: t ? 160 : 20)
                    .offset(y: t ? -120 : -30)
                    .rotationEffect(.degrees(Double(i) * 22.5))
            }
            VStack(spacing: 0) {
                Text(L.lang == .ar ? "مستوى جديد!" : L.tr("LEVEL UP!")).font(Theme.body(15, .black)).foregroundStyle(Theme.cyan)
                Text("\(level)").font(Obsidian33.serif(80, .semibold)).foregroundStyle(.white)
                    .shadow(color: Theme.cyan, radius: 20)
            }
            .scaleEffect(t ? 1 : 2)
        }
        .opacity(t ? 0 : 1)
        .onAppear { withAnimation(.easeOut(duration: 1.3)) { t = true } }
        .allowsHitTesting(false)
        .accessibilityIdentifier("levelUp")
    }
}

/// New weapon reveal (build 29 redo, owner: flat grey rays, tiny weapon, name cut off, results showing through).
/// Fully opaque sunset stage, the weapon's own model large and centred on a slow turntable with a glow in its rarity
/// colour, name / rarity / one-line description inside the safe area (long names shrink), Equip + Continue.
struct UnlockReveal: View {
    var blaster: Blaster
    var done: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var t = (ResultCinematic.instant || AppEnv.uiTest) ? 3 : 0
    var body: some View {
        let c = blaster.rarity.color
        let glowC = Color(hex: Obsidian33.gold)
        let ar = L.lang == .ar
        GeometryReader { g in
            let compact = g.size.height < 400
            ZStack {
                SunsetBackdrop29(scene: "armory", animated: false)
                Color.black.opacity(0.35).ignoresSafeArea()
                // build 33: warm gold light (b20: the rarity colour, e.g. bright blue for Rare); rarity stays in the label
                RadialGradient(colors: [glowC.opacity(0.40), glowC.opacity(0.08), .clear], center: UnitPoint(x: 0.5, y: 0.44),
                               startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.42)
                    .ignoresSafeArea()
                    .opacity(t >= 1 ? 1 : 0)
                VStack(spacing: compact ? 4 : 8) {
                    Text(ar ? "سلاح جديد انفتح" : L.tr("NEW WEAPON UNLOCKED"))
                        .font(Theme.body(compact ? 12 : 14, .black)).foregroundStyle(Color(hex: Sunset29.amber))
                        .tracking(1.5)
                        .opacity(t >= 1 ? 1 : 0)
                    ZStack {
                        Ellipse().fill(RadialGradient(colors: [glowC.opacity(0.6), .clear], center: .center, startRadius: 2, endRadius: 160))
                            .frame(width: min(420, g.size.width * 0.5), height: 46)
                            .offset(y: g.size.height * 0.17)
                        WeaponShowcase(blaster: blaster, skin: nil, live: true)
                            .shadow(color: glowC.opacity(0.5), radius: 18)
                    }
                    .frame(maxWidth: min(680, g.size.width * 0.78), maxHeight: .infinity)
                    .scaleEffect(t >= 1 ? 1 : 0.6)
                    .opacity(t >= 1 ? 1 : 0)
                    .accessibilityIdentifier("revealModel_" + WeaponShowcase.modelKey(for: blaster))
                    Text(blaster.name.uppercased())
                        .font(Obsidian33.serif(compact ? 30 : 38, .semibold))
                        .lineLimit(1).minimumScaleFactor(0.45)
                        .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE2A8)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: c, radius: 10)
                        .padding(.horizontal, 24)
                        .opacity(t >= 2 ? 1 : 0)
                        .accessibilityIdentifier("revealName")
                    HStack(spacing: 8) {
                        Text(blaster.rarity.name.uppercased()).font(Theme.body(12, .black)).foregroundStyle(c)
                        Text("·").foregroundStyle(Theme.dim)
                        Text(blaster.archLabel).font(Theme.body(12, .heavy)).foregroundStyle(Color(hex: Sunset29.teal))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .opacity(t >= 2 ? 1 : 0)
                    Text(blaster.kindLine).font(Theme.body(12, .semibold)).foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 30)
                        .opacity(t >= 2 ? 1 : 0)
                    HStack(spacing: 12) {
                        Button { store.equip(blaster, secondary: false); Haptics.shared.success(); SFX.shared.play(.perk); done() } label: {
                            Text(ar ? "جهّزه هسه" : L.tr("Equip now")).font(Obsidian33.serif(15, .semibold)).textCase(.uppercase).goldText33()
                                .frame(width: 170, height: 40)
                                .background(GoldPlateBackground33())   // build 33: the gold-rimmed black plate
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("revealEquip")
                        Button { Haptics.shared.tap(); done() } label: {
                            Text(ar ? "كمّل" : L.tr("Continue")).font(Theme.body(14, .semibold)).foregroundStyle(Theme.text)
                                .frame(width: 140, height: 40)
                                .background(HexPlate29().fill(Color.black.opacity(0.45)))
                                .overlay(HexPlate29().stroke(Obsidian33.lineSoft, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("revealContinue")
                    }
                    .padding(.top, compact ? 2 : 6)
                    .opacity(t >= 3 ? 1 : 0)
                    .allowsHitTesting(t >= 2)
                }
                .padding(.vertical, compact ? 10 : 18)
                .padding(.horizontal, 16)
                .frame(width: g.size.width, height: g.size.height)
                Sparkles(color: Color(hex: 0xFFD7A0)).opacity(t >= 1 ? 0.6 : 0)
            }
        }
        .environment(\.layoutDirection, ar ? .rightToLeft : .leftToRight)
        .task {
            guard t == 0 else { return }
            SFX.shared.play(.unlock)
            Haptics.shared.heavy()
            try? await Task.sleep(nanoseconds: 250_000_000)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) { t = 1 }
            try? await Task.sleep(nanoseconds: 550_000_000)
            Haptics.shared.success()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { t = 2 }
            try? await Task.sleep(nanoseconds: 600_000_000)
            withAnimation { t = 3 }
        }
        .accessibilityIdentifier("unlockReveal")
    }
}

struct Sparkles: View {
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: AppEnv.uiTest)) { ctx in
            let time = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                for i in 0..<46 {
                    let seed = Double(i) * 12.9898
                    let x = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let speed = 0.05 + abs(sin(seed * 3.1)) * 0.12
                    let y = 1 - ((time * speed + abs(cos(seed))).truncatingRemainder(dividingBy: 1))
                    let r = 1.5 + abs(sin(seed * 7)) * 2.5
                    let tw = 0.5 + 0.5 * sin(time * 4 + seed)
                    let p = CGPoint(x: abs(x) * size.width, y: y * size.height)
                    g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(0.35 + 0.6 * tw)))
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

/// Fine animated film grain + edge vignette for the menus (same look as the in-game post-processing).
struct CinematicOverlay: View {
    var animated = true
    /// Build 16: the menu film grain stops while a match is on screen (it kept ticking behind the game).
    @ObservedObject private var activity = AppActivity.shared
    var body: some View {
        ZStack {
            RadialGradient(colors: [.clear, Color.black.opacity(0.55)], center: .center, startRadius: 220, endRadius: 720)
            // build 30: the film grain no longer animates (it redrew the whole menu 12x a second); one still layer
            if false && animated && !AppEnv.uiTest && !activity.inMatch && !MotionRule.current {
                TimelineView(.animation(minimumInterval: 1.0 / 12)) { ctx in
                    let k = Int(ctx.date.timeIntervalSinceReferenceDate * 12) % 4
                    GrainTile.shared.image(k).resizable(resizingMode: .tile).opacity(0.05).blendMode(.overlay)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

final class GrainTile {
    static let shared = GrainTile()
    private var cache: [Int: Image] = [:]
    func image(_ k: Int) -> Image {
        if let i = cache[k] { return i }
        let n = 128
        var g = SeededRandom(seed: UInt64(k + 11))
        var bytes = [UInt8](repeating: 255, count: n * n * 4)
        for i in 0..<(n * n) {
            let v = UInt8(truncatingIfNeeded: g.next() % 256)
            bytes[i * 4] = v; bytes[i * 4 + 1] = v; bytes[i * 4 + 2] = v; bytes[i * 4 + 3] = 255
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        var img = Image(systemName: "circle")
        let cg: CGImage? = bytes.withUnsafeMutableBytes { buf -> CGImage? in
            guard let ctx = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            return ctx.makeImage()
        }
        if let cg { img = Image(decorative: cg, scale: 1) }
        cache[k] = img
        return img
    }
}


/// Build 20: a stat that counts up from 0 to its number ("62%", "2/3", "550") as `progress` goes 0 → 1.
struct CountUpText: View, Animatable {
    var text: String
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View { Text(CountUp.partial(text, progress)) }
}

enum CountUp {
    /// The first number in `s` scaled by `p` (0...1), the rest unchanged. Text without a number is returned as is.
    static func partial(_ s: String, _ p: Double) -> String {
        guard let r = s.range(of: "[0-9]+", options: .regularExpression), let n = Int(s[r]) else { return s }
        let v = Int((Double(n) * max(0, min(1, p))).rounded())
        return s.replacingCharacters(in: r, with: String(v))
    }
}

/// Icon + amount reward chip (XP, Sparks, caches).
struct RewardChip: View {
    var symbol: String
    var value: Int
    var unit: String
    var color: Color
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text("+\(value)").font(Theme.num(13))
            if !unit.isEmpty { Text(unit).font(Theme.body(10, .heavy)).opacity(0.85) }
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Capsule().fill(color.opacity(0.15)))
        .overlay(Capsule().strokeBorder(color.opacity(0.6)))
        .environment(\.layoutDirection, .leftToRight)
        .fixedSize()
    }
}
