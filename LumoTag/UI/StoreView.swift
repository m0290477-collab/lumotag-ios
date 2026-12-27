import SwiftUI

/// Daily streak + Prism caches + achievements (compact, inside the store).
struct RewardsPanel: View {
    @EnvironmentObject var store: ProfileStore
    @State private var message: String?
    @State private var cacheAsk = false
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
                Button(L.t("rewards.open")) { cacheAsk = true }
                .font(Theme.body(13, .heavy)).padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(store.profile.caches > 0 ? Theme.magenta : Color.white.opacity(0.1)))
                .foregroundStyle(store.profile.caches > 0 ? .black : Theme.dim)
                .disabled(store.profile.caches == 0)
                .accessibilityIdentifier("openCache")
                .cacheOdds($cacheAsk, missingColors: store.missingCacheColors) {
                    if let r = store.openCache() {
                        SFX.shared.play(.cache); Haptics.shared.success()
                        switch r {
                        case .sparks(let s): message = L.f("rewards.got.sparks", s)
                        case .color(let c): message = L.f("rewards.got.color", BeamColor.by(c).name)
                        case .xp(let x): message = L.f("rewards.got.xp", x)
                        }
                    }
                }
            }
            Text(L.t("rewards.odds")).font(Theme.body(10)).foregroundStyle(Theme.dim)
            if let message { Text(message).font(Theme.body(13, .heavy)).foregroundStyle(Theme.lime) }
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
        .padding(.horizontal, 8).padding(.vertical, 8)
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
                Label(L.t("store.shop"), systemImage: "bag.fill").font(Theme.display(MenuMetrics.title)).foregroundStyle(Theme.gold)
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
            Text(ar ? "بالفلوس تنشرى حزم الشرارات بس. كل الأطقم والتأثيرات والميداليات (وتشطيبات ليل اللازورد ولهب عشتار) تنشرى بالشرارات من المتجر، أو تكسب الشرارات باللعب، التحديات والعجلة اليومية. ما اكو إعلانات وما اكو جوائز عشوائية مدفوعة. بالأونلاين ولوحات الصدارة الكل يلعب بقوة العتاد الأساسية. المشتريات عن طريق Apple ومتأكد منها على جهازك؛ بنسخة TestFlight الشراء تجريبي وما ينسحب فلوس." :
                    "Money buys Spark packs only. Every Pro set, effect and medal (and the Lapis Night and Ishtar Flame finishes) is bought with Sparks in the store, and Sparks are earned by playing, challenges and the daily wheel. No ads and no paid random rewards. Online and on leaderboards everyone plays with base gear stats. Purchases are handled by Apple and verified on this device; in TestFlight they are sandbox tests with no charge.")
                .font(Theme.body(10)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Text(ar ? "«استرجاع المشتريات» يرجّع أي طقم Pro اشتريته بالفلوس قبل. حزم الشرارات تنضاف وقت الشراء وما تحتاج استرجاع." :
                    "Restore Purchases brings back any Pro item you bought with money before. Spark packs are added when bought and don't need restoring.")
                .font(Theme.body(10)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Button(ar ? "استرجاع المشتريات" : "Restore Purchases") { Task { await shop.restore() } }
                .font(Theme.body(12, .heavy)).foregroundStyle(Theme.teal)
                .accessibilityIdentifier("shopRestore")
        }
    }

    private func card(_ id: String, symbol: String, tint: Color, detail: String, owned: Bool, skins: [WeaponSkin] = []) -> some View {
        let busy = shop.phase == .buying(id)
        return VStack(spacing: 6) {
            if skins.isEmpty {
                Image(systemName: symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(tint)
            } else {
                // build 17: the real finishes on your weapon, not plain colour chips
                HStack(spacing: 2) {
                    ForEach(skins) { sk in FinishThumb(model: store.blaster.model, skin: sk, height: 20) }
                }
                .frame(height: 24)
            }
            Text(PurchaseIDs.title(id)).font(Theme.body(MenuMetrics.body, .heavy)).multilineTextAlignment(.center).lineLimit(2)
            Text(detail).font(Theme.body(10)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).lineLimit(3)
            Button {
                Task { await shop.buy(id) }
            } label: {
                Text(owned ? (ar ? "مملوك" : "Owned") : (busy ? "…" : shop.price(id)))
                    .font(Theme.body(MenuMetrics.body, .heavy)).frame(maxWidth: .infinity).padding(.vertical, 7)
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
