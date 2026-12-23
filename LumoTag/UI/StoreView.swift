import SwiftUI

/// Store: Sparks items (earned by playing) plus the Lumo Shop (real money via Apple, direct items only:
/// Spark packs, premium finishes, Founder Pack — no random rewards for money, no ads).
struct StoreView: View {
    var spin: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var section: Section = .finishes
    @State private var message: String?

    enum Section: String, CaseIterable { case finishes, tracers, effects, rewards, shop }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                ForEach(Section.allCases, id: \.self) { s in
                    Button { section = s; Haptics.shared.tap() } label: {
                        Text(L.t("store.\(s.rawValue)")).font(Theme.body(13, .heavy))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 8).fill(section == s ? Theme.teal.opacity(0.3) : Color.white.opacity(0.06)))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(section == s ? Theme.teal : .clear))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("store_\(s.rawValue)")
                }
                Spacer()
                Text(L.t("store.free")).font(Theme.body(10)).foregroundStyle(Theme.dim)
            }
            .frame(width: 150)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let message {
                        Text(message).font(Theme.body(13, .heavy)).foregroundStyle(Theme.lime)
                            .accessibilityIdentifier("rewardMessage")
                    }
                    switch section {
                    case .finishes: finishes
                    case .tracers: tracers
                    case .effects: effects
                    case .shop:
                        LumoShop()
                    case .rewards:
                        Button { spin() } label: {
                            Label(store.canSpin() ? L.t("spin.ready") : L.t("spin.done"), systemImage: "gift.fill").font(Theme.body(15, .heavy))
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing)))
                                .foregroundStyle(.black)
                        }
                        RewardsPanel()
                    }
                }
                .padding(12)
            }
            .background(MenuPanel())
        }
        .padding(.horizontal, 22).padding(.vertical, 12)
    }

    private var finishes: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
            ForEach(WeaponSkin.all) { sk in
                let owned = store.ownsSkin(sk)
                VStack(spacing: 6) {
                    WeaponThumb(model: store.blaster.model, height: 42)
                        .colorMultiply(sk.tint.map { Color(hex: $0) } ?? .white)
                    Text(sk.name).font(Theme.body(12, .heavy))
                    if owned {
                        Button(store.skin(for: store.blaster).id == sk.id ? L.t("common.equipped") : L.t("common.equip")) {
                            store.applySkin(sk, to: store.blaster); Haptics.shared.tap()
                        }
                        .font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
                    } else if sk.isPremium {
                        Button(L.t("store.shop")) { section = .shop }
                            .font(Theme.body(11, .heavy)).foregroundStyle(Theme.magenta)
                    } else if store.level < sk.unlockLevel {
                        Text(L.f("common.locked", sk.unlockLevel)).font(Theme.body(10)).foregroundStyle(Theme.dim)
                    } else {
                        Button("✦ \(sk.price)") {
                            if store.buySkin(sk) { SFX.shared.play(.cache); Haptics.shared.success(); message = L.f("store.got", sk.name) }
                            else { Haptics.shared.warning() }
                        }
                        .font(Theme.body(12, .heavy)).foregroundStyle(store.profile.sparks >= sk.price ? Theme.amber : Theme.dim)
                        .accessibilityIdentifier("buy_\(sk.id)")
                    }
                }
                .frame(maxWidth: .infinity).padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        }
    }

    private var tracers: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
            ForEach(BeamColor.all) { c in
                let owned = store.profile.ownedColors.contains(c.id)
                VStack(spacing: 6) {
                    Capsule().fill(LinearGradient(colors: [.white, c.color, c.color.opacity(0.1)], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 8).shadow(color: c.color, radius: 6)
                    Text(c.name).font(Theme.body(11, .heavy))
                    if owned {
                        Button(store.profile.colorID == c.id ? L.t("common.equipped") : L.t("common.equip")) { store.selectColor(c.id) }
                            .font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
                    } else {
                        Button("✦ \(ProfileStore.colorPrice(c))") {
                            if store.buyColor(c) { SFX.shared.play(.cache); message = L.f("store.got", c.name) } else { Haptics.shared.warning() }
                        }
                        .font(Theme.body(11, .heavy)).foregroundStyle(Theme.amber)
                    }
                }
                .padding(8).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        }
    }

    private var effects: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
            ForEach(TagEffect.allCases) { e in
                let owned = store.profile.ownedEffects.contains(e.rawValue)
                VStack(spacing: 6) {
                    Image(systemName: e.symbol).font(.system(size: 30, weight: .bold)).foregroundStyle(BeamColor.by(store.profile.colorID).color)
                    Text(e.name).font(Theme.body(12, .heavy))
                    if owned {
                        Button(store.profile.tagEffect == e.rawValue ? L.t("common.equipped") : L.t("common.equip")) { store.selectEffect(e) }
                            .font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
                    } else {
                        Button("✦ \(e.price)") {
                            if store.buyEffect(e) { store.selectEffect(e); SFX.shared.play(.cache); message = L.f("store.got", e.name) } else { Haptics.shared.warning() }
                        }
                        .font(Theme.body(11, .heavy)).foregroundStyle(Theme.amber)
                    }
                }
                .padding(10).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        }
    }
}

/// Daily streak + Prism caches + achievements (compact, inside the store).
struct RewardsPanel: View {
    @EnvironmentObject var store: ProfileStore
    @State private var message: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L.t("rewards.daily")).font(Theme.title(16))
            let next = store.nextDayIndex()
            let can = store.canClaim()
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let r = Progression.daily[i]
                    let done = can ? i < next : i <= next
                    VStack(spacing: 2) {
                        Text(L.f("rewards.day", i + 1)).font(Theme.body(9, .heavy)).foregroundStyle(Theme.dim)
                        Image(systemName: r.cache > 0 ? "shippingbox.fill" : "sparkles").foregroundStyle(r.cache > 0 ? Theme.magenta : Theme.amber)
                        Text("\(r.sparks)").font(Theme.body(11, .heavy))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(done ? Theme.lime.opacity(0.18) : (i == next && can ? Theme.amber.opacity(0.18) : Color.white.opacity(0.05))))
                }
            }
            HStack {
                Button(can ? L.t("rewards.claim") : L.t("rewards.claimed")) {
                    if let r = store.claimDaily() {
                        SFX.shared.play(.cache); Haptics.shared.success()
                        message = L.f("rewards.got.sparks", r.sparks) + " · " + L.f("rewards.got.xp", r.xp)
                    }
                }
                .font(Theme.body(13, .heavy)).padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(can ? Theme.amber : Color.white.opacity(0.1))).foregroundStyle(can ? .black : Theme.dim)
                .disabled(!can)
                .accessibilityIdentifier("claimDaily")
                Spacer()
                Text(L.f("rewards.caches", store.profile.caches)).font(Theme.body(13, .heavy))
                Button(L.t("rewards.open")) {
                    if let r = store.openCache() {
                        SFX.shared.play(.cache); Haptics.shared.success()
                        switch r {
                        case .sparks(let s): message = L.f("rewards.got.sparks", s)
                        case .color(let c): message = L.f("rewards.got.color", BeamColor.by(c).name)
                        case .xp(let x): message = L.f("rewards.got.xp", x)
                        }
                    }
                }
                .font(Theme.body(13, .heavy)).padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(store.profile.caches > 0 ? Theme.magenta : Color.white.opacity(0.1)))
                .foregroundStyle(store.profile.caches > 0 ? .black : Theme.dim)
                .disabled(store.profile.caches == 0)
                .accessibilityIdentifier("openCache")
            }
            Text(L.t("rewards.odds")).font(Theme.body(10)).foregroundStyle(Theme.dim)
            if let message { Text(message).font(Theme.body(13, .heavy)).foregroundStyle(Theme.lime) }
        }
    }
}

/// One free spin a day, on a Babylonian rosette wheel. Rewards are shown on the wheel; nothing is sold.
struct DailySpinView: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var angle: Double = 0
    @State private var result: Int?
    @State private var spinning = false
    @State private var lights = false
    private let layout = WheelLayout(count: SpinReward.wheel.count, radius: 128)

    var body: some View {
        let n = SpinReward.wheel.count
        ZStack {
            ArenaBackdrop()
            HStack(spacing: 34) {
                ZStack {
                    // outer gold ring with bulbs
                    Circle().fill(LinearGradient(colors: [Theme.goldHi, Color(hex: 0x8C5E1A)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 288, height: 288)
                        .shadow(color: Theme.gold.opacity(0.5), radius: 18)
                    ForEach(0..<16, id: \.self) { i in
                        Circle().fill((i % 2 == 0) == lights ? Theme.goldHi : Color(hex: 0x5A3A10))
                            .frame(width: 7, height: 7)
                            .shadow(color: Theme.goldHi.opacity((i % 2 == 0) == lights ? 0.9 : 0), radius: 4)
                            .offset(y: -137)
                            .rotationEffect(.degrees(Double(i) / 16 * 360))
                    }
                    ZStack {
                        ForEach(0..<n, id: \.self) { i in
                            let a0 = Double(i) * layout.sweep - 90, a1 = Double(i + 1) * layout.sweep - 90
                            Path { p in
                                p.move(to: CGPoint(x: 128, y: 128))
                                p.addArc(center: CGPoint(x: 128, y: 128), radius: 126, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
                                p.closeSubpath()
                            }
                            .fill(LinearGradient(colors: i % 2 == 0 ? [Theme.lapis, Theme.lapisDeep] : [Color(hex: 0x14245E), Color(hex: 0x0A1238)], startPoint: .top, endPoint: .bottom))
                            Path { p in
                                p.move(to: CGPoint(x: 128, y: 128))
                                p.addLine(to: CGPoint(x: 128 + cos(a0 * .pi / 180) * 126, y: 128 + sin(a0 * .pi / 180) * 126))
                            }
                            .stroke(Theme.gold.opacity(0.85), lineWidth: 1.5)
                            segmentLabel(SpinReward.wheel[i])
                                .offset(y: -layout.labelRadius)
                                .rotationEffect(.degrees(layout.centre(i)))
                        }
                        // bevel
                        Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 6)
                        Rosette(petals: 8).fill(LinearGradient(colors: [Theme.goldHi, Theme.gold], startPoint: .top, endPoint: .bottom))
                            .frame(width: 62, height: 62)
                            .shadow(color: .black.opacity(0.6), radius: 4)
                        Circle().fill(Theme.lapisDeep).frame(width: 18).overlay(Circle().strokeBorder(Theme.goldHi, lineWidth: 2))
                    }
                    .frame(width: 256, height: 256)
                    .clipShape(Circle())
                    .rotationEffect(.degrees(angle))
                }
                .overlay(alignment: .top) {
                    Image(systemName: "arrowtriangle.down.fill").font(.system(size: 28)).foregroundStyle(Theme.goldHi)
                        .shadow(color: .black, radius: 3).offset(y: -12)
                }
                .accessibilityIdentifier("spinWheel")
                VStack(alignment: .leading, spacing: 14) {
                    Text(L.t("spin.title")).font(Theme.display(28)).foregroundStyle(Theme.goldHi)
                    CuneiformRule().frame(width: 220)
                    Text(L.t("spin.body")).font(Theme.body(13)).foregroundStyle(Theme.dim)
                    if let r = result {
                        HStack(spacing: 8) {
                            rewardIcon(SpinReward.wheel[r]).font(.system(size: 22))
                            Text(L.f("spin.won", SpinReward.wheel[r].label)).font(Theme.title(20)).foregroundStyle(Theme.teal)
                        }
                        .accessibilityIdentifier("spinResult")
                    }
                    Button(spinning ? L.t("spin.spinning") : (store.canSpin() ? L.t("spin.go") : L.t("spin.done"))) { go() }
                        .buttonStyle(PlayButtonStyle(enabled: store.canSpin() && !spinning))
                        .disabled(!store.canSpin() || spinning)
                        .accessibilityIdentifier("spinGo")
                    Button(L.t("common.close")) { dismiss() }.font(Theme.body(14, .heavy)).foregroundStyle(.white)
                        .accessibilityIdentifier("closeSheet")
                }
                .frame(width: 280)
            }
        }
    }

    private func segmentLabel(_ r: SpinReward) -> some View {
        VStack(spacing: 1) {
            rewardIcon(r).font(.system(size: 15, weight: .bold))
            Text(WheelLayout.shortLabel(r.label)).font(Theme.num(15)).foregroundStyle(.white)
                .lineLimit(1).fixedSize()
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private func rewardIcon(_ r: SpinReward) -> some View {
        switch r {
        case .sparks: Image(systemName: "sparkles").foregroundStyle(Theme.goldHi)
        case .xp: Image(systemName: "bolt.fill").foregroundStyle(Theme.teal)
        case .cache: Image(systemName: "seal.fill").foregroundStyle(Color(hex: 0xE58A5A))
        }
    }

    private func go() {
        guard let i = store.spin() else { return }
        spinning = true
        SFX.shared.play(.drumDum)
        let target = layout.target(for: i, turns: 5)
        let start = angle.truncatingRemainder(dividingBy: 360)
        angle = start
        let duration = 3.2
        withAnimation(.timingCurve(0.15, 0.9, 0.25, 1, duration: duration)) { angle = target }
        // drum tick each time a segment boundary passes the pointer (times from the same easing curve)
        for t in WheelTicks.times(from: start, to: target, sweep: layout.sweep, duration: duration) {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { SFX.shared.play(.drumTek, volume: 0.6); Haptics.shared.tap() }
        }
        for k in 0..<12 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.27) { lights.toggle() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1) {
            spinning = false
            result = i
            SFX.shared.play(.drumDum)
            SFX.shared.play(.cache)
            Haptics.shared.success()
        }
    }
}

/// When the wheel's segment edges pass the pointer, for SwiftUI's timingCurve(0.15, 0.9, 0.25, 1).
enum WheelTicks {
    static func bezier(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
    }
    /// Progress (0...1) of the curve at time fraction x.
    static func progress(_ x: Double) -> Double {
        var lo = 0.0, hi = 1.0
        for _ in 0..<30 { let m = (lo + hi) / 2; if bezier(m, 0.15, 0.25) < x { lo = m } else { hi = m } }
        return bezier((lo + hi) / 2, 0.9, 1)
    }
    static func times(from a: Double, to b: Double, sweep: Double, duration: Double, maxTicks: Int = 60) -> [Double] {
        var out: [Double] = []
        var last = floor(a / sweep)
        let steps = 400
        for k in 1...steps {
            let x = Double(k) / Double(steps)
            let ang = a + (b - a) * progress(x)
            let seg = floor(ang / sweep)
            if seg != last { out.append(x * duration); last = seg }
        }
        // keep at most maxTicks, evenly thinned (fast start)
        if out.count > maxTicks { let stride = Double(out.count) / Double(maxTicks); out = (0..<maxTicks).map { out[Int(Double($0) * stride)] } }
        return out
    }
}

/// Standings: kept on this iPhone only (no server, no accounts).
struct StandingsView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var squads = false
    @State private var soloMode: SoloModeKind = .waves

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                seg(L.t("standings.solo"), !squads) { squads = false }
                seg(L.t("standings.squads"), squads) { squads = true }
                Spacer()
                Text(L.t("standings.local")).font(Theme.body(11)).foregroundStyle(Theme.dim)
            }
            ScrollView {
                VStack(spacing: 4) {
                    if !squads {
                        HStack(spacing: 6) {
                            ForEach(SoloModeKind.allCases) { m in
                                Button { soloMode = m; Haptics.shared.tap() } label: {
                                    Label(m.title, systemImage: m.symbol).font(Theme.body(11, .heavy)).lineLimit(1)
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(Capsule().fill(soloMode == m ? Color(hex: m.hex) : Color.white.opacity(0.08)))
                                        .foregroundStyle(soloMode == m ? .black : .white)
                                }
                                .accessibilityIdentifier("standings_" + m.rawValue)
                            }
                            Spacer()
                        }
                        let runs = modeRuns(soloMode)
                        header(L.t("standings.player"), columnB(soloMode), L.t("standings.score"))
                        if runs.isEmpty { empty }
                        ForEach(Array(runs.enumerated()), id: \.element.id) { i, r in
                            row(i + 1, store.profile.name + " " + flag, valueB(r), "\(r.score)", sub: r.date.formatted(date: .abbreviated, time: .omitted), me: true)
                        }
                    } else {
                        header(L.t("standings.player"), L.t("stats.wins"), L.t("stats.tags"))
                        let me = BoardEntry(id: store.profile.playerID, name: store.profile.name + " " + flag, matches: store.profile.stats.matches,
                                            wins: store.profile.stats.wins, tags: store.profile.stats.tags)
                        let all = (store.profile.board + [me]).sorted { ($0.wins, $0.tags) > ($1.wins, $1.tags) }
                        ForEach(Array(all.enumerated()), id: \.element.id) { i, e in
                            row(i + 1, e.name, "\(e.wins)", "\(e.tags)", sub: L.f("standings.matches", e.matches), me: e.id == store.profile.playerID)
                        }
                    }
                }
            }
            .padding(10)
            .background(MenuPanel())
        }
        .padding(.horizontal, 22).padding(.vertical, 12)
        .accessibilityIdentifier("standings")
    }

    private func modeRuns(_ m: SoloModeKind) -> [RunRecord] {
        let mine = store.profile.runs.filter { $0.modeKind == m }
        switch m {
        case .waves: return mine.sorted { ($0.wave, $0.score) > ($1.wave, $1.score) }
        case .bossRush: return mine.sorted { ProfileStore.rushRank($0) > ProfileStore.rushRank($1) }
        default: return mine.sorted { $0.score > $1.score }
        }
    }

    private func columnB(_ m: SoloModeKind) -> String {
        let ar = L.lang == .ar
        switch m {
        case .waves: return L.t("stats.bestWave")
        case .defend: return ar ? "موجات" : "Waves"
        case .timeAttack: return ar ? "تاغ" : "Tags"
        case .bossRush: return ar ? "الوقت" : "Time"
        }
    }

    private func valueB(_ r: RunRecord) -> String {
        switch r.modeKind {
        case .waves: return "W\(r.wave)"
        case .defend: return (r.won ?? false) ? "\(r.wave)/\(DefendRules.waves) ✓" : "\(r.wave)/\(DefendRules.waves)"
        case .timeAttack: return "\(r.tags ?? 0)"
        case .bossRush: return (r.won ?? false) ? SoloModeMenu.clock(r.seconds ?? 0) : "\(r.wave)/5"
        }
    }

    private var flag: String {
        guard let r = Locale.current.region?.identifier, r.count == 2 else { return "" }
        return r.unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map { String($0) }.joined()
    }

    private var empty: some View {
        Text(L.t("standings.empty")).font(Theme.body(13)).foregroundStyle(Theme.dim).padding(20)
    }

    private func seg(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button { a(); Haptics.shared.tap() } label: {
            Text(t.uppercased()).font(Theme.display(12))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(on ? Theme.teal : Color.white.opacity(0.1)))
                .foregroundStyle(on ? .black : .white)
        }
    }

    private func header(_ a: String, _ b: String, _ c: String) -> some View {
        HStack {
            Text("#").frame(width: 30, alignment: .leading)
            Text(a.uppercased())
            Spacer()
            Text(b.uppercased()).frame(width: 80, alignment: .trailing)
            Text(c.uppercased()).frame(width: 80, alignment: .trailing)
        }
        .font(Theme.body(10, .heavy)).foregroundStyle(Theme.dim)
        .padding(.horizontal, 10)
    }

    private func row(_ rank: Int, _ name: String, _ b: String, _ c: String, sub: String, me: Bool) -> some View {
        HStack {
            Text("\(rank)").font(Theme.body(14, .black)).foregroundStyle(rank <= 3 ? Theme.amber : .white).frame(width: 30, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(Theme.body(14, .heavy)).foregroundStyle(me ? Theme.teal : .white).lineLimit(1)
                Text(sub).font(Theme.body(10)).foregroundStyle(Theme.dim)
            }
            Spacer()
            Text(b).font(Theme.body(14, .heavy)).frame(width: 80, alignment: .trailing)
            Text(c).font(Theme.body(14, .heavy)).foregroundStyle(Theme.amber).frame(width: 80, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(me ? 0.09 : 0.04)))
    }
}


/// Lumo Shop: real-money items through Apple (StoreKit 2). Every item is shown with exactly what it gives.
struct LumoShop: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var shop = PurchaseStore.shared
    private var ar: Bool { L.lang == .ar }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L.t("store.shop"), systemImage: "bag.fill").font(Theme.title(20)).foregroundStyle(Theme.gradient)
                Spacer()
                Label("\(store.profile.sparks)", systemImage: "sparkles").font(Theme.body(14, .heavy)).foregroundStyle(Theme.amber)
            }
            if let m = shop.message {
                Text(m).font(Theme.body(12, .heavy)).foregroundStyle(Theme.lime).accessibilityIdentifier("shopMessage")
            }
            Text(ar ? "حزم شرارات" : "Spark packs").font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
            HStack(spacing: 10) {
                ForEach([PurchaseIDs.sparks500, PurchaseIDs.sparks1200, PurchaseIDs.sparks3000], id: \.self) { id in
                    card(id, symbol: "sparkles", tint: Theme.amber, detail: ar ? "+\(PurchaseIDs.sparks(for: id)) شرارة" : "+\(PurchaseIDs.sparks(for: id)) Sparks", owned: false)
                }
            }
            Text(ar ? "أشكال مميزة (لكل الأسلحة)" : "Premium finishes (every weapon)").font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
            HStack(spacing: 10) {
                ForEach([PurchaseIDs.midnight, PurchaseIDs.inferno, PurchaseIDs.founder], id: \.self) { id in
                    let skins = WeaponSkin.all.filter { $0.product == id }
                    let names = skins.map(\.name).joined(separator: " · ")
                    let extra = id == PurchaseIDs.founder ? (ar ? " + ٢٠٠٠ شرارة" : " + 2,000 Sparks") : ""
                    card(id, symbol: id == PurchaseIDs.founder ? "crown.fill" : "paintpalette.fill", tint: id == PurchaseIDs.founder ? Theme.cyan : Theme.magenta,
                         detail: names + extra, owned: Entitlements.shared.owns(id), swatches: skins.map { $0.tint ?? 0x3A3D45 })
                }
            }
            Text(ar ? "المشتريات تتم عن طريق Apple ومتأكد منها على جهازك. ما اكو إعلانات، وما اكو صناديق عشوائية للبيع. كل شي باللعبة يتحصّل باللعب؛ المدفوع أشكال واختصارات بس. بنسخة TestFlight الشراء تجريبي وما ينسحب فلوس." :
                    "Purchases are handled by Apple and verified on this iPhone. No ads, no random boxes for money. Everything in the game can be earned by playing; paid items are looks and shortcuts only. In TestFlight purchases are sandbox tests with no charge.")
                .font(Theme.body(10)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Button(ar ? "استرجاع المشتريات" : "Restore Purchases") { Task { await shop.restore() } }
                .font(Theme.body(12, .heavy)).foregroundStyle(Theme.teal)
                .accessibilityIdentifier("shopRestore")
        }
    }

    private func card(_ id: String, symbol: String, tint: Color, detail: String, owned: Bool, swatches: [UInt32] = []) -> some View {
        let busy = shop.phase == .buying(id)
        return VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 24, weight: .bold)).foregroundStyle(tint)
            Text(PurchaseIDs.title(id)).font(Theme.body(13, .heavy)).multilineTextAlignment(.center).lineLimit(2)
            if !swatches.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(swatches.enumerated()), id: \.offset) { _, c in
                        RoundedRectangle(cornerRadius: 3).fill(Color(hex: c)).frame(width: 18, height: 10)
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.4)))
                    }
                }
            }
            Text(detail).font(Theme.body(10)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).lineLimit(3)
            Button {
                Task { await shop.buy(id) }
            } label: {
                Text(owned ? (ar ? "مملوك" : "Owned") : (busy ? "…" : shop.price(id)))
                    .font(Theme.body(13, .heavy)).frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(owned ? Color.white.opacity(0.08) : tint.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(owned ? .clear : tint))
            }
            .foregroundStyle(owned ? Theme.dim : .white)
            .disabled(owned || busy)
            .accessibilityIdentifier("iap_\(id.split(separator: ".").last ?? "")")
        }
        .padding(10).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }
}
