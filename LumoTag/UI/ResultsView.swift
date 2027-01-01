import SwiftUI

/// D10: title plate, weapon over the podium, count-up stats, Sparks reward that flies into the counter.
struct ResultsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var t: Double = 0
    @State private var flying = false
    @State private var shownSparks: Int?
    @State private var appear = false

    var body: some View {
        let r = app.lastResult ?? MatchResult(mode: .waves, score: 0, shots: 0, hits: 0, kills: 0, wave: 1, seconds: 0, victory: false, sparks: 0, xp: 0, ranked: false)
        let p = store.profile
        let podium = p.top3[r.mode.rawValue] ?? []
        GeometryReader { g in
            let map = ArtMap(size: g.size)
            // build 37: on short phones (16e) the stats panel is scaled to fit under the title and never hides the podium numbers
            let panelW = min(270, g.size.width * 0.27) + 28
            let top: CGFloat = g.size.height < 420 ? 92 : g.size.height * 0.2
            let k = min(1, (g.size.height - top - 8) / 335)
            let panelLeft = g.size.width - 34 - panelW * k
            ZStack {
                Backdrop(name: "bg_results")
                Embers()
                // podium numbers + the run on each step
                ForEach(0..<3, id: \.self) { i in
                    let c = Self.faces[i]
                    let pt = map.point(c.x, c.y)
                    VStack(spacing: 2) {
                        Text("\(i + 1)").font(.system(size: 40 * map.scale * 1.4, weight: .heavy).width(.condensed))
                            .foregroundStyle(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom))
                            .shadow(color: Theme.amber.opacity(0.9), radius: 8)
                        if i < podium.count {
                            Text(r.mode.lowerIsBetter ? Clock.text(Double(podium[i]) / 100) : podium[i].grouped)
                                .font(Theme.number(13)).foregroundStyle(app.lastPlace == i ? Theme.teal : Theme.text.opacity(0.8))
                        }
                    }
                    .position(x: min(pt.x, panelLeft - 34), y: pt.y)
                    .opacity(appear ? 1 : 0)
                }
                // weapon floating over the winning step
                WeaponHero(weapon: p.equippedWeapon.id, skin: p.equippedSkin, glow: Theme.amberHot)
                    .frame(width: g.size.width * 0.36, height: g.size.height * 0.36)
                    .scaleEffect(appear ? 1 : 0.6)
                    .opacity(appear ? 1 : 0)
                    .position(x: min(map.point(688, 380).x, panelLeft - g.size.width * 0.19), y: map.point(688, 380).y)
                // build 40: the victory pose the player picked celebrates a win
                if r.isWin, let v = p.wearing(.victory).flatMap({ Cosmetics.item($0) }) {
                    VictorySwatch(item: v, big: true).frame(width: 130, height: 130)
                        .position(x: min(map.point(688, 380).x, panelLeft - g.size.width * 0.19) - g.size.width * 0.17, y: map.point(688, 380).y + 30)
                        .opacity(appear ? 1 : 0)
                }
                VStack {
                    HStack {
                        Spacer()
                        CurrencyChip(amount: shownSparks ?? p.sparks)
                    }
                    Spacer()
                }
                .padding(.horizontal, 22).padding(.top, 12)
                // title plate
                TitlePlate(text: title(r))
                    .scaleEffect(appear ? 1 : 1.4).opacity(appear ? 1 : 0)
                    .position(x: g.size.width / 2, y: g.size.height * 0.15)
                // stats
                VStack(alignment: .trailing, spacing: 14) {
                    GlassPanel(tint: Theme.amber) {
                        VStack(spacing: 10) {
                            StatRow(label: T("Score", "النقاط"), amount: Double(r.score) * t) { Int($0).grouped }
                            Divider().background(Theme.steel.opacity(0.3))
                            if r.mode == .bossRush && r.victory {
                                StatRow(label: T("Time", "الوقت"), amount: r.seconds * t) { Clock.text($0) }
                                Divider().background(Theme.steel.opacity(0.3))
                            } else if r.mode == .waves {
                                StatRow(label: T("Wave", "الموجة"), amount: Double(r.wave) * t) { "\(Int($0))" }
                                Divider().background(Theme.steel.opacity(0.3))
                            }
                            StatRow(label: T("Hits", "الإصابات"), amount: Double(r.hits) * t) { "\(Int($0))" }
                            Divider().background(Theme.steel.opacity(0.3))
                            StatRow(label: T("Accuracy", "الدقة"), amount: Double(r.accuracy) * t) { "\(Int($0))%" }
                            HStack {
                                CrystalIcon(size: 30)
                                CountUp(value: Double(r.sparks) * t) { "+\(Int($0))" }.font(Theme.number(26)).foregroundStyle(Theme.text)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 0) {
                                    Text("+\(store.profile.x.lastXP) XP").font(Theme.label(13, .bold)).foregroundStyle(Theme.teal)
                                    if app.lastLP > 0 && store.profile.settings.leagueNotes { Text("+\(app.lastLP) LP").font(Theme.label(12, .bold)).foregroundStyle(Theme.amberHot) }
                                }
                            }
                            .padding(10)
                            .background(Plate(cut: 6).fill(Theme.amber.opacity(0.12)))
                            .overlay(Plate(cut: 6).stroke(Theme.amber.opacity(0.6), lineWidth: 1))
                            .environment(\.layoutDirection, .leftToRight)
                            LevelBar(level: p.level, progress: p.levelProgress)
                        }
                        .frame(width: min(270, g.size.width * 0.27))
                    }
                    AmberButton(title: T("CONTINUE", "استمرار"), height: 52, minWidth: min(270, g.size.width * 0.27) + 28) { app.go(.home) }
                        .accessibilityIdentifier("results.continue")
                }
                .scaleEffect(k, anchor: .topTrailing)
                .offset(x: appear ? 0 : 60).opacity(appear ? 1 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, top).padding(.trailing, 34)
                // reward fly-to-counter
                if flying {
                    ForEach(0..<min(8, max(1, r.sparks / 20)), id: \.self) { i in
                        FlyingCrystal(from: CGPoint(x: g.size.width - 230, y: g.size.height * 0.62), to: CGPoint(x: g.size.width - 120, y: 32), delay: Double(i) * 0.06)
                    }
                }
            }
        }
        .onAppear { run(r) }
        .accessibilityIdentifier("screen.results")
    }

    /// Podium faces in backdrop pixels (2, 1, 3 in the art; index = place).
    static let faces: [CGPoint] = [CGPoint(x: 688, y: 612), CGPoint(x: 408, y: 636), CGPoint(x: 960, y: 644)]

    private func title(_ r: MatchResult) -> String {
        if r.victory { return T("VICTORY", "نصر") }
        if app.lastNewBest { return T("NEW RECORD", "رقم جديد") }
        if r.mode == .waves { return T("WAVE ", "موجة ") + "\(r.wave)" }
        return T("DEFEATED", "خسرت")
    }

    private func run(_ r: MatchResult) {
        if SnapshotEnv.active { t = 1; appear = true; return }
        shownSparks = app.lastSparksBefore
        withAnimation(.spring(duration: 0.6)) { appear = true }
        SFX.shared.play(r.victory ? "spin_win" : "ability_on", volume: 0.8)
        withAnimation(.easeOut(duration: 1.4).delay(0.4)) { t = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            guard r.sparks > 0 else { shownSparks = nil; return }
            flying = true
            Haptics.shared.reward()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                withAnimation(.easeOut(duration: 0.4)) { shownSparks = nil }
                SFX.shared.play("spin_tick", volume: 0.6)
            }
        }
    }
}

enum SnapshotEnv { static var active = false }

struct StatRow: View {
    let label: String
    let amount: Double
    let format: (Double) -> String
    var body: some View {
        HStack {
            Text(label).font(Theme.label(17, .medium)).foregroundStyle(Theme.text.opacity(0.9))
            Spacer()
            CountUp(value: amount, make: format).font(Theme.number(20)).foregroundStyle(Theme.amberHot)
        }
    }
}

/// A number that counts up when its value animates.
struct CountUp: View, Animatable {
    var value: Double
    let make: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(make(value)) }
}

struct LevelBar: View {
    let level: Int
    let progress: Double
    var body: some View {
        HStack(spacing: 8) {
            Text(T("LV ", "مستوى ") + "\(level)").font(Theme.label(12, .bold)).foregroundStyle(Theme.text)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                GeometryReader { g in Capsule().fill(Theme.teal).frame(width: max(4, g.size.width * CGFloat(progress))) }
            }
            .frame(height: 6)
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

struct TitlePlate: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 54, weight: .black).width(.expanded))
            .foregroundStyle(LinearGradient(colors: [Theme.amberHot, Color(hex: 0xF28A1E), Color(hex: 0xB8540E)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Theme.amber.opacity(0.8), radius: 10)
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 34).padding(.vertical, 8)
            .background(Hex(cut: 16).fill(LinearGradient(colors: [Color(hex: 0x22292F), Color(hex: 0x0D1114)], startPoint: .top, endPoint: .bottom)))
            .overlay(Hex(cut: 16).stroke(Theme.amber, lineWidth: 2))
            .overlay(Hex(cut: 16).inset(by: -6).stroke(Theme.steel.opacity(0.35), lineWidth: 1))
            .frame(maxWidth: 560)
    }
}

struct FlyingCrystal: View {
    let from: CGPoint
    let to: CGPoint
    let delay: Double
    @State private var go = false
    var body: some View {
        CrystalIcon(size: 28)
            .position(go ? to : from)
            .scaleEffect(go ? 0.6 : 1.1)
            .opacity(go ? 0 : 1)
            .onAppear { withAnimation(.easeIn(duration: 0.6).delay(delay)) { go = true } }
            .allowsHitTesting(false)
    }
}
