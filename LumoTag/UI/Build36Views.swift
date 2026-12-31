import SwiftUI
import UIKit

/// Build 36 (owner 2026-12-31 00:30-00:38): layout bugs on Progress (clipped columns, duplicated challenges), one place
/// for every piece of info, no loading screen on mode entry, a Home weapon with life, a ring-style level card, a richer
/// Standings, a Daily Spin that always shows what you won, and one Sparks icon everywhere.
enum Build36 {
    /// Progress: width of the profile + ranks + stats column for a tab width (the rest is Today + This week).
    static func progressSide(width w: CGFloat) -> CGFloat { min(232, max(176, w * 0.27)) }
    /// Ranks ladder columns in the Progress side column (3 squeezed the names: "Sumeri an S…").
    static let rankColumns = 2
    /// What lives where (each piece of info has one home).
    static let homes: [String: String] = [
        "profileCard": "home", "weapon": "home", "play": "home",
        "challenges": "progress", "season": "progress", "ranks": "progress", "stats": "progress",
        "weapons": "armory", "competitiveBests": "standings", "sparksBalance": "topBar",
    ]
    /// Store rail row height that fits every section without scrolling (min 22, max 30).
    static func railRow(height h: CGFloat, rows: Int, spacing: CGFloat = 3) -> CGFloat {
        guard rows > 0 else { return 30 }
        return max(22, min(30, (h - spacing * CGFloat(rows - 1)) / CGFloat(rows)))
    }
}

// MARK: - One Sparks icon

/// The Sparks currency gem (the faceted gold crystal from the store packs). Used for the balance, prices, rewards,
/// the spin wheel and the pack art, so the "coin" is the same everywhere (owner 00:37).
struct SparkGemShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.42))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.42))
        p.closeSubpath()
        return p
    }
}

/// The darker right-hand facet of the gem.
struct SparkFacet36: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.42))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// The bright girdle line across the gem.
struct SparkGirdle36: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.12, y: r.minY + r.height * 0.42))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.12, y: r.minY + r.height * 0.42))
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        return p
    }
}

struct SparkIcon36: View {
    /// Height in points (the gem is 0.64 as wide).
    var size: CGFloat = 12
    var glow = false
    static let colors: [UInt32] = [0xFFF3C4, 0xFFC13D, 0xE07A10]
    var body: some View {
        ZStack {
            SparkGemShape().fill(LinearGradient(colors: Self.colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            SparkFacet36().fill(Color(hex: 0x9A4E06).opacity(0.32))
            SparkGirdle36().stroke(Color.white.opacity(0.55), lineWidth: max(0.5, size * 0.035))
            SparkGemShape().stroke(Color(hex: 0xFFF3C4).opacity(0.75), lineWidth: max(0.5, size * 0.04))
        }
        .frame(width: size * 0.64, height: size)
        .shadow(color: Color(hex: 0xFFC13D).opacity(glow ? 0.85 : 0), radius: glow ? size * 0.25 : 0)
        .accessibilityHidden(true)
    }
}

/// An SF Symbol, except "sparkles" (the currency), which is drawn as the Sparks gem.
struct Glyph36: View {
    let symbol: String
    var size: CGFloat = 11
    var body: some View {
        if symbol == "sparkles" {
            SparkIcon36(size: size * 1.3)
        } else {
            Image(systemName: symbol).font(.system(size: size, weight: .bold))
        }
    }
}

// MARK: - Home: weapon with life

enum HomeLife36 {
    /// Idle motion runs only on Home, with motion allowed, no Battery saver, no match on screen, no snapshot.
    static func active(inMatch: Bool) -> Bool {
        !inMatch && !MotionRule.current && !SnapshotEnv.active && !GameConfig.settings.batterySaver
    }
    static let bobPeriod = 4.2, yawPeriod = 9.0, pulsePeriod = 2.6, glintPeriod = 5.5
    static let bobPoints: Double = 5, yawDegrees: Double = 8
    static func bob(_ t: Double) -> Double { sin(t * 2 * .pi / bobPeriod) * bobPoints }
    static func yaw(_ t: Double) -> Double { sin(t * 2 * .pi / yawPeriod) * yawDegrees }
    static func pulse(_ t: Double) -> Double { 0.5 + 0.5 * sin(t * 2 * .pi / pulsePeriod) }
    /// 0…1 position of the light sweep (it crosses during the first 45 % of each cycle, then rests off the weapon).
    static func glint(_ t: Double) -> Double {
        let p = (t.truncatingRemainder(dividingBy: glintPeriod)) / glintPeriod
        return min(1, p / 0.45)
    }
}

/// Floats and turns the weapon picture a little, pulses its gold (screen blend leaves the black untouched), passes a
/// light sweep over the gloss and gives it a soft gold rim light.
struct WeaponLife36<Art: View>: View {
    var t: Double
    @ViewBuilder var art: () -> Art
    var body: some View {
        let pulse = HomeLife36.pulse(t)
        art()
            .overlay(art().blendMode(.screen).opacity(0.08 + 0.2 * pulse))
            .overlay(GlintSweep36(phase: HomeLife36.glint(t)).mask(art()))
            .shadow(color: Color(hex: Obsidian33.gold).opacity(0.22 + 0.18 * pulse), radius: 12)
            .rotation3DEffect(.degrees(HomeLife36.yaw(t)), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
            .offset(y: HomeLife36.bob(t))
    }
}

struct GlintSweep36: View {
    var phase: Double
    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [.clear, Color.white.opacity(0.5), Color(hex: Obsidian33.goldHi).opacity(0.35), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * 0.16, height: g.size.height * 1.4)
                .rotationEffect(.degrees(20))
                .position(x: CGFloat(phase * 1.5 - 0.25) * g.size.width, y: g.size.height / 2)
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
    }
}

/// Warm gold motes rising from the pedestal (fixed seed, so the same pattern every launch).
struct PedestalMotes36: View {
    var t: Double
    var count = 22
    var body: some View {
        Canvas { ctx, size in
            var rng = SplitMix35(seed: 36)
            let gold = Color(hex: Obsidian33.goldHi)
            for _ in 0..<count {
                let x0 = Double(rng.next() % 1000) / 1000
                let speed = 0.05 + Double(rng.next() % 100) / 1400
                let off = Double(rng.next() % 1000) / 1000
                let r = 0.7 + Double(rng.next() % 100) / 70
                let p = (t * speed + off).truncatingRemainder(dividingBy: 1)
                let x = (x0 + 0.035 * sin(t * 1.3 + off * 6.28)) * Double(size.width)
                let y = (1 - p) * Double(size.height)
                let a = sin(p * .pi) * 0.7
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(gold.opacity(a)))
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Three short gold bars under the weapon name (damage, fire rate, range).
struct HomeWeaponStats36: View {
    var blaster: Blaster
    var body: some View {
        HStack(spacing: 10) {
            bar(L.t("stat.damage"), blaster.statDamage)
            bar(L.t("stat.rate"), blaster.statRate)
            bar(L.t("stat.range"), blaster.statRange)
        }
        .accessibilityIdentifier("home36_weaponStats")
    }
    private func bar(_ name: String, _ v: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name.uppercased()).font(Theme.body(7.5, .heavy)).foregroundStyle(Color(hex: Obsidian33.gold).opacity(0.85))
                .lineLimit(1).minimumScaleFactor(0.6)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(Obsidian33.goldMetal).frame(width: max(3, g.size.width * CGFloat(min(1, max(0, v)))))
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(height: 3)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Gold XP ring around the rank emblem / avatar (Home card and Progress), level number in a small gold badge.
struct LevelRing36: View {
    var size: CGFloat = 62
    var showBadge = true
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let rank = RankStep.current(level: lv.level)
        let frac = XPText25.frac(level: lv.level, into: lv.into, needed: lv.needed)
        let inner = size * 0.7
        ZStack {
            Circle().fill(Color.black.opacity(0.45))
            Circle().stroke(Color.white.opacity(0.09), lineWidth: size * 0.055)
            Circle().trim(from: 0, to: CGFloat(max(0.02, min(1, frac))))
                .stroke(Obsidian33.goldMetal, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Color(hex: Obsidian33.gold).opacity(0.5), radius: 3)
            Circle().stroke(Obsidian33.lineSoft, lineWidth: 0.8).padding(size * 0.1)
            Group {
                if let av = store.equippedLook(.avatar) { AvatarArt(look: av, size: inner * 0.92) } else { RankEmblem(step: rank, size: inner) }
            }
            if let fr = store.equippedLook(.frame) { FrameArt(look: fr, size: inner * 1.12) }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottom) {
            if showBadge {
                Text("\(lv.level)").font(Theme.num(size * 0.17)).foregroundStyle(.black)
                    .padding(.horizontal, 6).frame(minWidth: size * 0.34).frame(height: size * 0.26)
                    .background(Capsule().fill(Obsidian33.goldMetal))
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.4), lineWidth: 0.8))
                    .environment(\.layoutDirection, .leftToRight)
                    .offset(y: size * 0.1)
                    .accessibilityIdentifier("levelBadge36")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.f("home.level", lv.level))
    }
}

// MARK: - Match entry without a loading screen

/// Builds the match models (equipped weapons, drones) quietly while you are on Home / the mode picker, so a match
/// opens straight into the camera.
enum MatchPreload36 {
    private(set) static var lastKey = ""
    static var isTesting: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || SnapshotEnv.active }
    static func key(_ store: ProfileStore) -> String {
        [store.blaster, store.secondary].map { b in b.id + ":" + store.skin(for: b).id }.joined(separator: "|")
    }
    static func warm(_ store: ProfileStore) {
        guard !isTesting, !AppActivity.shared.inMatch else { return }
        let k = key(store)
        guard k != lastKey else { return }
        lastKey = k
        let list = [store.blaster, store.secondary]
        ModelLibrary.lowResWeapons = WeaponTextureBudget25.lowRes(all: list.map(\.model), equipped: list.map(\.model))
        ModelLibrary.chooseTier(primaryModel: store.blaster.model)
        let weapons = list.map { (model: $0.model, skin: store.skin(for: $0), gear: Optional($0.gearKey)) }
        ModelLibrary.preloadAsync(DroneFactory.soloModels, weapons: weapons) { StartupLog.mark("b36 menu preload done") }
    }
}

/// The "check your surroundings" card is agreed once per app launch (it repeated before every match).
enum SurroundingsOnce36 {
    static var agreed = false
}

/// Small gold hint in a corner while the camera starts (replaces the full-screen black "Getting ready…" curtain).
struct ScanningChip36: View {
    @State private var on = false
    var body: some View {
        let ar = L.lang == .ar
        VStack {
            Spacer()
            HStack {
                HStack(spacing: 7) {
                    Circle().fill(Color(hex: Obsidian33.goldHi)).frame(width: 7, height: 7)
                        .opacity(on ? 1 : 0.35)
                    Text(ar ? "نفحص الغرفة…" : L.tr("Scanning your room…"))
                        .font(Theme.body(11, .heavy)).foregroundStyle(Color(hex: Obsidian33.goldHi)).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 11).frame(height: 28)
                .background(Capsule().fill(Color.black.opacity(0.6)))
                .overlay(Capsule().strokeBorder(Obsidian33.line, lineWidth: 1))
                Spacer()
            }
        }
        .padding(.leading, 28).padding(.bottom, 18)
        .allowsHitTesting(false)
        .onAppear { if !MotionRule.current { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { on = true } } }
        .accessibilityIdentifier("loading")
    }
}

// MARK: - Daily spin memory (the reveal survives the sheet closing mid-spin)

enum SpinMemory36 {
    static let key = "b36.spinResult"
    struct Entry: Equatable { var day: String; var index: Int; var note: String?; var seen: Bool }
    static func save(_ e: Entry, defaults: UserDefaults = .standard) {
        defaults.set([e.day, "\(e.index)", e.note ?? "", e.seen ? "1" : "0"], forKey: key)
    }
    static func load(defaults: UserDefaults = .standard) -> Entry? {
        guard let a = defaults.stringArray(forKey: key), a.count == 4, let i = Int(a[1]) else { return nil }
        return Entry(day: a[0], index: i, note: a[2].isEmpty ? nil : a[2], seen: a[3] == "1")
    }
    /// Today's spin, if any (so the wheel shows where it landed and an unseen reward is revealed).
    static func today(_ day: String, defaults: UserDefaults = .standard) -> Entry? {
        guard let e = load(defaults: defaults), e.day == day else { return nil }
        return e
    }
    static func markSeen(defaults: UserDefaults = .standard) {
        guard var e = load(defaults: defaults) else { return }
        e.seen = true
        save(e, defaults: defaults)
    }
}

/// The prize card after a spin: big icon, what you got, gold burst, Collect.
struct SpinReveal36: View {
    let reward: SpinReward
    var note: String?
    var big: Bool
    var collect: () -> Void
    @State private var shown = false
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            SpinBurst28(key: 1).allowsHitTesting(false)
            VStack(spacing: 10) {
                Text(big ? (ar ? "فوز كبير!" : L.tr("BIG WIN!")) : (ar ? "ربحت!" : L.tr("YOU WON!")))
                    .font(Obsidian33.serif(20, .semibold)).goldText33()
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(hex: Obsidian33.gold).opacity(0.45), .clear], center: .center, startRadius: 2, endRadius: 60))
                        .frame(width: 120, height: 120)
                    icon.scaleEffect(shown ? 1 : 0.4)
                }
                .frame(height: 96)
                Text(Self.title(reward, note: note)).font(Theme.title(18)).foregroundStyle(.white)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("spinRevealTitle")
                Text(Self.subtitle(reward)).font(Theme.body(10.5, .semibold)).foregroundStyle(Theme.dim)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button(ar ? "استلم" : L.tr("Collect")) { collect() }
                    .buttonStyle(PlayButtonStyle())
                    .frame(width: 200)
                    .accessibilityIdentifier("spinCollect")
            }
            .padding(20)
            .frame(maxWidth: 340)
            .background(ObsidianPanel33(emphasis: true))
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            if SnapshotEnv.active { shown = true; return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { shown = true }
            SFX.shared.play(big ? .spinWin : .cache)
            Haptics.shared.success()
        }
        .accessibilityIdentifier("spinReveal")
    }

    @ViewBuilder private var icon: some View {
        switch reward {
        case .sparks: SparkIcon36(size: 64, glow: true)
        case .xp: Image(systemName: "bolt.fill").font(.system(size: 54, weight: .bold)).foregroundStyle(Theme.teal)
        case .cache: Image(systemName: "shippingbox.fill").font(.system(size: 54, weight: .bold)).foregroundStyle(Theme.magenta)
        case .gift: Image(systemName: "gift.fill").font(.system(size: 54, weight: .bold)).foregroundStyle(Color(hex: Obsidian33.goldHi))
        }
    }

    static func title(_ r: SpinReward, note: String?) -> String {
        let ar = L.lang == .ar
        switch r {
        case .sparks(let n): return ar ? "+\(n) شرارة" : L.trf("+{0} Sparks", "\(n)")
        case .xp(let n): return "+\(n) XP"
        case .cache: return ar ? "صندوق جديد" : L.tr("A new cache")
        case .gift: return note ?? (ar ? "هدية" : L.tr("Gift"))
        }
    }

    static func subtitle(_ r: SpinReward) -> String {
        let ar = L.lang == .ar
        switch r {
        case .sparks: return ar ? "انضافت لرصيدك." : L.tr("Added to your balance.")
        case .xp: return ar ? "انضافت لمستواك." : L.tr("Added to your level.")
        case .cache: return ar ? "تفتحه من المتجر › المكافآت." : L.tr("Open it in Store › Rewards.")
        case .gift: return ar ? "صار عندك، تلگاه بالأسلحة والمتجر." : L.tr("It's yours: find it in the Armory and Store.")
        }
    }
}

// MARK: - Standings

/// Your bests for the Standings card, from the saved runs as well as the counters (a 550-point Waves run showed
/// "Best score 0" because the counters had been reset while the runs were kept).
struct StandingsBests36: Equatable {
    var bestWave: Int
    var bestScore: Int
    var defend: Int?
    var timeAttack: Int?
    var bossRushWave: Int?
    var recentWaves: [Int]
    static func of(_ p: Profile) -> StandingsBests36 {
        let waves = p.runs.filter { $0.modeKind == .waves }
        let all = p.runs
        let defend = [p.modeBest["defend"], all.filter { $0.modeKind == .defend }.map(\.score).max()].compactMap { $0 }.max()
        let ta = [p.modeBest["timeAttack"], all.filter { $0.modeKind == .timeAttack }.map(\.score).max()].compactMap { $0 }.max()
        let rush = all.filter { $0.modeKind == .bossRush }.map(\.wave).max()
        let recent = waves.sorted { $0.date < $1.date }.suffix(8).map(\.score)
        return StandingsBests36(bestWave: max(p.stats.bestWave, waves.map(\.wave).max() ?? 0),
                                bestScore: max(p.stats.bestScore, all.map(\.score).max() ?? 0),
                                defend: defend, timeAttack: ta, bossRushWave: rush, recentWaves: Array(recent))
    }
}

/// Medallion for a podium place: gold / silver / bronze rim, your own emblem for you, a laurel for others.
struct PodiumMedal36: View {
    var place: Int
    var me: Bool
    var name: String
    var size: CGFloat = 46
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var gc = GameCenter.shared
    static func rim(_ place: Int) -> [UInt32] {
        switch place {
        case 1: return [0xF0D592, 0xD4AF5A, 0x8A6A2E]
        case 2: return [0xF2F4F7, 0xB9C0CB, 0x6E7580]
        default: return [0xE8B48A, 0xB57A4C, 0x6E4426]
        }
    }
    var body: some View {
        let rank = RankStep.current(level: Progression.level(for: store.profile.xp).level)
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: 0x1D1D21), Color(hex: 0x0A0A0C)], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(LinearGradient(colors: Self.rim(place).map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom), lineWidth: size * 0.07)
            if me, let photo = gc.avatar {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: size * 0.82, height: size * 0.82).clipShape(Circle())
            } else if me {
                if let av = store.equippedLook(.avatar) { AvatarArt(look: av, size: size * 0.7) } else { RankEmblem(step: rank, size: size * 0.74) }
            } else {
                Image(systemName: "laurel.leading").font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(Color(hex: Self.rim(place)[1]))
                    .offset(x: -size * 0.12)
                Image(systemName: "laurel.trailing").font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(Color(hex: Self.rim(place)[1]))
                    .offset(x: size * 0.12)
                Text(String(name.prefix(1)).uppercased()).font(Obsidian33.serif(size * 0.3, .bold)).foregroundStyle(Color(hex: Obsidian33.ivory))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color(hex: Self.rim(place)[1]).opacity(0.35), radius: 6)
    }
}

/// Top three on stone steps (2 · 1 · 3), empty places shown as open spots.
struct StandingsPodium36: View {
    /// (rank, name, score, me)
    var entries: [(Int, String, String, Bool)]
    var body: some View {
        let ar = L.lang == .ar
        HStack(alignment: .bottom, spacing: 10) {
            ForEach([2, 1, 3], id: \.self) { place in
                let e = entries.first { $0.0 == place }
                VStack(spacing: 4) {
                    if let e {
                        PodiumMedal36(place: place, me: e.3, name: e.1, size: place == 1 ? 52 : 42)
                        Text(e.1).font(Theme.body(place == 1 ? 12 : 10.5, .heavy)).foregroundStyle(e.3 ? Color(hex: Obsidian33.goldHi) : .white)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(e.2).font(Theme.num(place == 1 ? 13 : 11)).foregroundStyle(Color(hex: Obsidian33.ivory).opacity(0.85))
                            .environment(\.layoutDirection, .leftToRight).lineLimit(1).minimumScaleFactor(0.6)
                    } else {
                        ZStack {
                            Circle().strokeBorder(Obsidian33.lineSoft, style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                            Image(systemName: "person.fill.questionmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Obsidian33.line)
                        }
                        .frame(width: place == 1 ? 52 : 42, height: place == 1 ? 52 : 42)
                        Text(ar ? "مكان فاضي" : L.tr("Open spot")).font(Theme.body(10, .heavy)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                        Text("—").font(Theme.num(11)).foregroundStyle(Theme.dim)
                    }
                    ZStack {
                        ChamferRect33(cut: 4).fill(LinearGradient(colors: [Color(hex: 0x1E1E22), Color(hex: 0x0B0B0D)], startPoint: .top, endPoint: .bottom))
                        ChamferRect33(cut: 4).strokeBorder(Color(hex: PodiumMedal36.rim(place)[1]).opacity(e == nil ? 0.25 : 0.7), lineWidth: 1)
                        Text("\(place)").font(Obsidian33.serif(place == 1 ? 20 : 16, .bold)).foregroundStyle(Color(hex: PodiumMedal36.rim(place)[0]).opacity(e == nil ? 0.4 : 1))
                    }
                    .frame(height: place == 1 ? 40 : (place == 2 ? 28 : 20))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityIdentifier("standingsPodium")
    }
}

/// Tiny bar chart of your last Waves scores.
struct MiniBars36: View {
    var values: [Int]
    var body: some View {
        let top = max(1, values.max() ?? 1)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                ChamferRect33(cut: 1.5)
                    .fill(i == values.count - 1 ? AnyShapeStyle(Obsidian33.goldMetal) : AnyShapeStyle(Color(hex: Obsidian33.gold).opacity(0.38)))
                    .frame(height: max(3, 30 * CGFloat(v) / CGFloat(top)))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 30, alignment: .bottom)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("standingsChart")
    }
}
