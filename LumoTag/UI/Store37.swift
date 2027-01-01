import SwiftUI

// MARK: - Build 37 Store: 11 tabs, everything in Sparks except Coins (the 10 App Store packs)

enum StoreTab: String, CaseIterable, Identifiable {
    case featured, weapons, skins, effects, backgrounds, frames, emotes, crates, spins, bundles, coins
    // build 39
    case deals, cards
    // build 40: crosshairs, HUD themes, calm music
    case hud
    var id: String { rawValue }
    /// Build 39 PUBG-style left category list: sections with their sub-sections.
    static let sections: [(String, String, [StoreTab])] = [
        ("SHOP", "المتجر", [.featured, .deals, .weapons, .skins]),
        ("STYLE", "الستايل", [.effects, .backgrounds, .frames, .cards, .emotes, .hud]),
        ("LUCK", "الحظ", [.crates, .spins]),
        ("OFFERS", "العروض", [.bundles, .coins]),
    ]
    var title: String {
        switch self {
        case .featured: return T("Featured", "مميز")
        case .weapons: return T("Weapons", "الأسلحة")
        case .skins: return T("Skins", "الأشكال")
        case .effects: return T("Effects", "المؤثرات")
        case .backgrounds: return T("Backgrounds", "الخلفيات")
        case .frames: return T("Profile look", "مظهر الملف")
        case .emotes: return T("Emotes", "الحركات")
        case .crates: return T("Crates", "الصناديق")
        case .spins: return T("Spins", "اللفات")
        case .bundles: return T("Bundles", "الباقات")
        case .coins: return T("Sparks", "الشرارات")
        case .deals: return T("Deals for you", "عروضك")
        case .cards: return T("Profile Cards", "بطاقات الحساب")
        case .hud: return T("HUD & Music", "الواجهة والموسيقى")
        }
    }
    var icon: String {
        switch self {
        case .featured: return "star.fill"
        case .weapons: return "scope"
        case .skins: return "paintpalette.fill"
        case .effects: return "sparkles"
        case .backgrounds: return "photo.fill"
        case .frames: return "person.crop.square.fill"
        case .emotes: return "hand.wave.fill"
        case .crates: return "shippingbox.fill"
        case .spins: return "dial.medium.fill"
        case .bundles: return "gift.fill"
        case .coins: return "bolt.circle.fill"
        case .deals: return "tag.fill"
        case .cards: return "person.text.rectangle.fill"
        case .hud: return "plus.viewfinder"
        }
    }
}

/// What the preview overlay shows before a purchase.
enum PreviewItem: Identifiable, Equatable {
    case cosmetic(String, Int)          // id, price
    case weapon(String)
    case skin(String, String)           // weapon, skin
    var id: String {
        switch self {
        case .cosmetic(let i, _): return "c." + i
        case .weapon(let w): return "w." + w
        case .skin(let w, let s): return "s." + w + "." + s
        }
    }
}

struct StoreView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @ObservedObject private var shop = Shop.shared
    @ObservedObject private var loot = LootRules.shared
    @State var tab: StoreTab = .featured
    @State private var sub = 0
    @State private var skinWeapon = "vex"
    @State private var preview: PreviewItem?
    @State private var confirmCrate: (CrateDef, Int)?
    @State private var opened: [CrateResult] = []
    @State private var openCrate: CrateDef?
    @State private var confirmSpin: Int?
    @State private var spinRotation: Double = 0
    @State private var spinResult: (segment: Int, result: CrateResult?, sparks: Int, shards: Int)?
    @State private var spinning = false
    @State private var spinReveal = false

    var body: some View {
        let p = store.profile
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_store", dim: 0.35)
                // build 40: the Store has its own look (warm gold hangar)
                ScreenAmbience(kind: .store)
                VStack(spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        BackButton(title: T("STORE", "المتجر")) { app.go(.home) }
                        Spacer()
                        ShardChip(amount: p.shards)
                        CurrencyChip(amount: p.sparks)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        sidebar
                        ScrollView(.vertical, showsIndicators: false) {
                            tabContent(g.size)
                                .padding(.bottom, 16)
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 10)
                if let pv = preview {
                    PreviewOverlay(item: pv) { preview = nil }
                }
                if let c = confirmCrate {
                    OddsConfirm(crate: c.0, count: c.1, profile: p, cancel: { confirmCrate = nil }) {
                        confirmCrate = nil
                        open(c.0, count: c.1)
                    }
                }
                if let c = openCrate, !opened.isEmpty {
                    CrateOpenOverlay(crate: c, results: opened, skipIntro: spinReveal) { openCrate = nil; opened = []; spinReveal = false }
                }
                if let n = confirmSpin {
                    SpinOddsConfirm(count: n, cancel: { confirmSpin = nil }) { confirmSpin = nil; premiumSpin(n) }
                }
            }
        }
        .onAppear {
            if let t = app.storeTab, let st = StoreTab(rawValue: t) { tab = st; app.storeTab = nil }
            app.currentStoreTab = tab.rawValue
            skinWeapon = store.profile.equippedWeapon.id
            Task { await shop.load(); await loot.check() }
        }
        .onChange(of: shop.message) { _, m in if let m { app.say(m); shop.message = nil } }
        .onReceive(NotificationCenter.default.publisher(for: .openSparks)) { _ in tab = .coins; app.storeTab = nil }
        // build 41: after buying Sparks for an item, back to the tab it was on
        .onReceive(NotificationCenter.default.publisher(for: .returnStoreTab)) { _ in
            if let t = app.storeTab, let st = StoreTab(rawValue: t) { tab = st; app.storeTab = nil }
        }
        .onChange(of: tab) { _, t in app.currentStoreTab = t.rawValue; store.update { Deals39.markSeen(&$0) } }
        .accessibilityIdentifier("screen.store")
    }

    /// Build 39 (owner IMG_0344/0345: "like PUBG"): a narrow vertical category list on the left, grouped in sections.
    private var sidebar: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(StoreTab.sections, id: \.0) { sec in
                    Text(T(sec.0, sec.1)).font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim).padding(.top, 5).padding(.leading, 4)
                    ForEach(sec.2) { t in
                        Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.15)) { tab = t; sub = 0 } } label: {
                            HStack(spacing: 6) {
                                Image(systemName: t.icon).font(.system(size: 11, weight: .bold)).frame(width: 16)
                                Text(t.title).font(Theme.label(11, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                                Spacer(minLength: 0)
                                if t == .deals, Deals39.special(store.profile) != nil { Circle().fill(Theme.danger).frame(width: 6, height: 6) }
                            }
                            .foregroundStyle(tab == t ? Color.black : Theme.text)
                            .padding(.horizontal, 7).frame(height: 27)
                            .background(Plate(cut: 4).fill(tab == t ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("store.tab." + t.rawValue)
                    }
                }
            }
        }
        .frame(width: 128)
    }

    private var tabStrip: some View {
        HStack(spacing: 4) {
            ForEach(StoreTab.allCases) { t in
                Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.15)) { tab = t; sub = 0 } } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.icon).font(.system(size: 12, weight: .bold))
                        Text(t.title).font(Theme.label(9.5, .bold)).lineLimit(1).minimumScaleFactor(0.55)
                    }
                    .foregroundStyle(tab == t ? Color.black : Theme.text)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(Plate(cut: 5).fill(tab == t ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                    .overlay(Plate(cut: 5).stroke(Theme.steel.opacity(tab == t ? 0 : 0.3), lineWidth: 1))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("store.tab." + t.rawValue)
            }
        }
    }

    @ViewBuilder private func tabContent(_ size: CGSize) -> some View {
        switch tab {
        case .featured: FeaturedTab(preview: $preview)
        case .weapons: TierWeaponsTab(preview: $preview)
        case .deals: DealsTab(preview: $preview)
        case .cards: ProfileCardsTab41()
        case .skins: SkinsTab(weapon: $skinWeapon, preview: $preview)
        case .effects: CosmeticGridTab(cats: [.beam, .trail, .hit, .kill, .muzzle], sub: $sub, preview: $preview)
        case .backgrounds: CosmeticGridTab(cats: [.background], sub: $sub, preview: $preview)
        case .frames: CosmeticGridTab(cats: [.suit, .avatar, .frame, .banner, .namecolor], sub: $sub, preview: $preview)
        case .emotes: CosmeticGridTab(cats: [.emote, .victory, .glove, .charm], sub: $sub, preview: $preview)
        case .hud: CosmeticGridTab(cats: [.crosshair, .hud, .music], sub: $sub, preview: $preview)
        case .crates: CratesTab(allowed: loot.allowed(store.profile), blockedCountry: loot.blockedCountry) { c, n in confirmCrate = (c, n) }
        case .spins: spinsTab(size)
        case .bundles: BundlesTab()
        case .coins: CoinsTab()
        }
    }

    private func open(_ c: CrateDef, count: Int) {
        guard let r = store.openCrates(c, count: count, allowed: loot.allowed(store.profile)) else {
            app.needSparks(count >= 10 ? c.priceTen : c.price * count, have: store.profile.sparks); return
        }
        SFX.shared.play("foley_charge", volume: 0.8)
        openCrate = c
        opened = r
    }

    // MARK: premium spin

    @ViewBuilder private func spinsTab(_ size: CGSize) -> some View {
        let allowed = loot.allowed(store.profile)
        // build 41 (owner IMG_0368: "wheel small, table big"): the wheel is the hero (~55% of the width), the odds a
        // compact list that opens for the full table (always visible before buying, Apple 3.1.1)
        // build 41 fix: `size` is the whole screen; the tab gets what the sidebar (128 + 10) and padding (44) leave.
        // The buttons go side by side, then compact side by side, then stacked, so nothing runs off the right edge
        // (iPhone SE / 16e cut the ×5 button).
        let cw = max(300, size.width - 182)
        let wheel = max(140, min(size.height * 0.62, cw * 0.5 / 1.12, 420))
        let right = max(200, cw - wheel * 1.12 - 18)
        HStack(alignment: .top, spacing: 18) {
            ZStack {
                WheelGlow41().frame(width: wheel * 1.12, height: wheel * 1.12)
                PremiumWheel(rotation: spinRotation, highlight: spinning ? nil : spinResult?.segment)
                    .frame(width: wheel, height: wheel)
            }
            .frame(width: wheel * 1.12, height: wheel * 1.12)
            VStack(alignment: .leading, spacing: 10) {
                Text(T("PREMIUM SPIN", "اللفة المميزة")).font(Theme.title(22)).foregroundStyle(Theme.amberHot)
                    .lineLimit(1).minimumScaleFactor(0.7)
                OddsCompact41(rows: PremiumSpin.segments.indices.map { i in (PremiumSpin.label(PremiumSpin.segments[i]), PremiumSpin.color(PremiumSpin.segments[i]), PremiumSpin.weights[i]) })
                if let r = spinResult, !spinning {
                    Text(resultText(r)).font(Theme.label(15, .bold)).foregroundStyle(Theme.teal)
                        .lineLimit(2).minimumScaleFactor(0.7)
                }
                if allowed {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { spinButtons(minWidth: 228, compact: false) }
                        HStack(spacing: 8) { spinButtons(minWidth: 0, compact: true) }
                        VStack(alignment: .leading, spacing: 8) { spinButtons(minWidth: min(228, right), compact: true) }
                    }
                    .disabled(spinning)
                } else {
                    LootBlockedNote(blockedCountry: loot.blockedCountry)
                }
                GlassButton(title: T("Free daily spin", "اللفة اليومية المجانية"), tint: Theme.teal, height: 40, icon: "gift.fill") { app.go(.spin) }
                    .frame(maxWidth: min(280, right))
            }
            .frame(width: right, alignment: .leading)
        }
    }

    @ViewBuilder private func spinButtons(minWidth: CGFloat, compact: Bool) -> some View {
        PriceButton(title: T("SPIN", "لِف"), price: PremiumSpin.price, afford: store.profile.sparks >= PremiumSpin.price,
                    minWidth: minWidth, compact: compact) { confirmSpin = 1 }
            .accessibilityIdentifier("store.spin1")
        PriceButton(title: "×5", price: PremiumSpin.priceFive, afford: store.profile.sparks >= PremiumSpin.priceFive,
                    minWidth: minWidth, compact: compact) { confirmSpin = 5 }
    }

    private func resultText(_ r: (segment: Int, result: CrateResult?, sparks: Int, shards: Int)) -> String {
        if let c = r.result { return (c.duplicate ? T("Duplicate → +\(c.shards) shards: ", "مكرر ← +\(c.shards) شظية: ") : T("You won: ", "ربحت: ")) + c.name }
        if r.sparks > 0 { return T("You won +\(r.sparks.grouped) Sparks", "ربحت +\(r.sparks.grouped) شرارة") }
        return T("You won +\(r.shards) shards", "ربحت +\(r.shards) شظية")
    }

    private func premiumSpin(_ n: Int) {
        guard let res = store.premiumSpin(count: n, allowed: loot.allowed(store.profile)), let last = res.last else {
            app.needSparks(n >= 5 ? PremiumSpin.priceFive : PremiumSpin.price * n, have: store.profile.sparks); return
        }
        spinning = true
        spinResult = last
        let target = SpinWheel.rotation(toLand: last.segment, from: spinRotation, turns: 5, jitter: Double.random(in: -1...1))
        SFX.shared.play("spin_tick", volume: 0.7)
        withAnimation(.timingCurve(0.12, 0.7, 0.18, 1, duration: 3.6)) { spinRotation = target }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.7) {
            spinning = false
            SFX.shared.play("spin_win", volume: 0.9)
            Haptics.shared.reward()
            var items = res.compactMap { $0.result }
            if items.isEmpty {
                var sp = 0, sh = 0
                for x in res { sp += x.sparks; sh += x.shards }
                let rr: Rarity = sp >= 2_000 ? .legendary : .rare
                let rw: String = sp > 0 ? "sparks:\(sp)" : "shards:\(sh)"
                items = [CrateResult(rarity: rr, reward: rw, duplicate: false, shards: sh)]
            }
            spinReveal = true
            openCrate = Crates.crate("premium"); opened = items
        }
    }
}

// MARK: - shared pieces

struct ShardChip: View {
    let amount: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "seal.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.teal)
            Text(amount.grouped).font(Theme.number(16)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.55)))
        .overlay(Plate(cut: 8).stroke(Theme.teal.opacity(0.35), lineWidth: 1))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("shardChip")
    }
}

/// Draws any cosmetic from its colours / symbol (no pictures needed).
struct CosmeticSwatch: View {
    let item: Cosmetic
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack {
                switch item.cat {
                case .beam:
                    Capsule().fill(item.color).frame(width: g.size.width * 0.85, height: s * 0.16).blur(radius: s * 0.05)
                    Capsule().fill(item.color2).frame(width: g.size.width * 0.8, height: s * 0.05)
                case .background:
                    LinearGradient(colors: [item.color, item.color2.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    Image(systemName: item.symbol).font(.system(size: s * 0.4)).foregroundStyle(item.color2.opacity(0.55))
                case .frame:
                    Circle().fill(Color.black.opacity(0.5)).frame(width: s * 0.62, height: s * 0.62)
                    Image(systemName: "person.fill").font(.system(size: s * 0.3)).foregroundStyle(Theme.dim)
                    Circle().stroke(AngularGradient(colors: [item.color, item.color2, item.color], center: .center), lineWidth: s * 0.08).frame(width: s * 0.7, height: s * 0.7)
                case .avatar:
                    Circle().fill(item.color2).frame(width: s * 0.7, height: s * 0.7)
                    Image(systemName: item.symbol).font(.system(size: s * 0.34, weight: .bold)).foregroundStyle(item.color)
                case .card:
                    RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [item.color, item.color2], startPoint: .leading, endPoint: .trailing))
                        .overlay(Pattern40(seed: Seed40.of(item.id), c1: item.color, c2: item.color2).clipShape(RoundedRectangle(cornerRadius: 6)))
                        .frame(width: g.size.width * 0.9, height: s * 0.4)
                    Image(systemName: item.symbol).font(.system(size: s * 0.2)).foregroundStyle(.white.opacity(0.6)).offset(x: g.size.width * 0.28)
                case .suit:
                    if let card = Art.ui(Realism42.cardName(item.id)) {
                        Image(uiImage: card).resizable().interpolation(.high).scaledToFit()
                            .frame(height: g.size.height * 0.98)
                            .shadow(color: item.color2.opacity(0.35), radius: 5)
                    } else {
                        Image(systemName: item.symbol).font(.system(size: s * 0.4)).foregroundStyle(item.color)
                    }
                case .title:
                    Text(item.name).font(Theme.title(s * 0.2)).foregroundStyle(item.color).multilineTextAlignment(.center).minimumScaleFactor(0.5).padding(4)
                case .glove:
                    Image(systemName: "hand.raised.fill").font(.system(size: s * 0.5)).foregroundStyle(LinearGradient(colors: [item.color, item.color2], startPoint: .top, endPoint: .bottom))
                case .charm:
                    Path { p in p.move(to: CGPoint(x: g.size.width / 2, y: s * 0.04)); p.addLine(to: CGPoint(x: g.size.width / 2, y: s * 0.2)) }
                        .stroke(Theme.steel.opacity(0.6), lineWidth: 1.5)
                    SpaceArt(kind: item.symbol, c1: item.color, c2: item.color2).frame(width: s * 0.62, height: s * 0.62).offset(y: s * 0.08)
                case .flag:
                    if Cosmetics.isDefault(item.id) {
                        Image(systemName: "flag.slash").font(.system(size: s * 0.36)).foregroundStyle(Theme.dim)
                    } else {
                        Text(item.symbol).font(.system(size: s * 0.5))
                    }
                default:
                    Circle().fill(RadialGradient(colors: [item.color.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: s * 0.45))
                    Image(systemName: item.symbol).font(.system(size: s * 0.4, weight: .bold)).foregroundStyle(item.color)
                        .shadow(color: item.color, radius: s * 0.06)
                }
                if item.rarity == .mythic {
                    Rectangle().fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                        .opacity(0.22).blendMode(.plusLighter).allowsHitTesting(false)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .clipped()
    }
}

struct RarityTag: View {
    let r: Rarity
    var body: some View {
        Text(r.title).font(Theme.label(9, .heavy)).foregroundStyle(r.color)
            .lineLimit(1).minimumScaleFactor(0.6).fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .overlay(Capsule().stroke(r.color.opacity(0.8), lineWidth: 1))
    }
}

struct CosmeticCard: View {
    let item: Cosmetic
    let price: Int
    var discount: Int?
    let owned: Bool
    let worn: Bool
    /// Build 38: level needed (0 = none), on sale only this week, not in today's rotation.
    var lockLevel = 0
    var limited = false
    var offToday = false
    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                CosmeticVisual(item: item).frame(height: 52).frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [item.rarity.color.opacity(0.16), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                    .clipped()
                if limited {
                    Text(T("LIMITED", "محدود")).font(Theme.label(8, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(Theme.danger)).padding(3)
                }
            }
            Text(item.name).font(Theme.label(12, .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            RarityTag(r: item.rarity)
            Group {
                if worn {
                    Text(T("EQUIPPED", "مجهّز")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.teal).lineLimit(1).minimumScaleFactor(0.5)
                } else if owned {
                    Text(T("OWNED", "مملوك")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.5)
                } else if offToday && price > 0 {
                    Text(T("IN ROTATION", "بالتدوير")).font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim)
                } else if lockLevel > 0 && price > 0 {
                    Label(T("LEVEL", "مستوى") + " \(lockLevel)", systemImage: "lock.fill").font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim)
                } else if price > 0 {
                    // build 40 (owner IMG_0351: "11... -2..."): compact price on one line, discount as a small badge
                    HStack(spacing: 3) {
                        PriceTag(price: price, size: 12)
                        if let d = discount { Text("-\(d)%").font(Theme.label(9, .heavy)).foregroundStyle(.black).lineLimit(1).fixedSize()
                            .padding(.horizontal, 3).background(Capsule().fill(Theme.danger)) }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                } else {
                    Text(item.source == .league ? T("LEAGUE", "الدوري") : (item.cat == .title ? T("EARN", "اكسبه") : T("CRATES", "صناديق")))
                        .font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                }
            }
            .frame(height: 16)
        }
        .padding(6)
        // build 40: each tier has its own frame shape / effect
        .tierFrame(item.rarity, selected: worn)
        .rarityLife(item.rarity, float: false)
        .opacity(offToday && !owned ? 0.6 : 1)
        .accessibilityIdentifier("cos." + item.id)
    }
}

struct OddsTable: View {
    let rows: [(String, Color, Double)]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(T("ODDS", "الاحتمالات")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.dim)
            ForEach(rows.indices, id: \.self) { i in
                HStack {
                    Circle().fill(rows[i].1).frame(width: 8, height: 8)
                    Text(rows[i].0).font(Theme.label(12, .semibold)).foregroundStyle(Theme.text)
                    Spacer()
                    Text(Self.pct(rows[i].2, total: rows.reduce(0) { $0 + $1.2 })).font(Theme.number(12)).foregroundStyle(rows[i].1)
                }
            }
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        .frame(maxWidth: 300)
        .accessibilityIdentifier("odds")
    }
    static func pct(_ w: Double, total: Double) -> String {
        let p = total > 0 ? w / total * 100 : 0
        return p < 1 ? String(format: "%.1f%%", p) : (p.rounded() == p ? String(format: "%.0f%%", p) : String(format: "%.1f%%", p))
    }
}

struct LootBlockedNote: View {
    let blockedCountry: Bool
    var body: some View {
        Text(blockedCountry ? T("Crates and premium spins are not available in your country.", "الصناديق واللفات المميزة مو متوفرة ببلدك.")
                            : T("Crates and premium spins are for players 18 and over.", "الصناديق واللفات المميزة بس للي عمرهم ١٨ وفوق."))
            .font(Theme.label(13, .semibold)).foregroundStyle(Theme.amberHot)
            .padding(10).background(Plate(cut: 8).fill(Color.black.opacity(0.5)))
            .accessibilityIdentifier("loot.blocked")
    }
}

// MARK: - tabs

struct FeaturedTab: View {
    @EnvironmentObject var store: ProfileStore
    @Binding var preview: PreviewItem?
    var body: some View {
        let f = StoreRotation.featured()
        let p = store.profile
        let bundle = Bundle37.all[abs(StoreRotation.weekIndex(Date())) % Bundle37.all.count]
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(T("TODAY'S ITEMS", "أغراض اليوم")).font(Theme.title(20)).foregroundStyle(Theme.text)
                Spacer()
                ResetTimer()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(Array(f.items.enumerated()).filter { !p.ownsCos($0.element.id) }, id: \.element.id) { i, c in
                    let price = i == 0 ? StoreRotation.price(c, discount: f.discount) : c.price
                    CosmeticCard(item: c, price: price, discount: i == 0 ? f.discount : nil, owned: p.ownsCos(c.id), worn: p.wearing(c.cat) == c.id)
                        .onTapGesture { preview = .cosmetic(c.id, price) }
                }
            }
            Text(T("THIS WEEK ONLY", "هذا الأسبوع فقط")).font(Theme.title(18)).foregroundStyle(Theme.danger)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(StoreRotation.weeklyLimited().filter { !p.ownsCos($0.id) }) { c in
                    CosmeticCard(item: c, price: c.price, owned: p.ownsCos(c.id), worn: p.wearing(c.cat) == c.id,
                                 lockLevel: p.level >= c.unlockLevel ? 0 : c.unlockLevel, limited: true)
                        .onTapGesture { preview = .cosmetic(c.id, c.price) }
                }
            }
            Text(T("WEEKLY BUNDLE", "باقة الأسبوع")).font(Theme.title(18)).foregroundStyle(Theme.text)
            BundleCard(bundle: bundle)
        }
    }
}

struct ResetTimer: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let s = max(0, Int(StoreRotation.nextReset(tl.date).timeIntervalSince(tl.date)))
            Text(T("New items in ", "أغراض جديدة بعد ") + String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60))
                .font(Theme.number(13)).foregroundStyle(Theme.amberHot)
        }
    }
}

struct WeaponsTab: View {
    @EnvironmentObject var store: ProfileStore
    @Binding var preview: PreviewItem?
    var body: some View {
        let p = store.profile
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
            ForEach(Catalog.weapons) { w in
                VStack(spacing: 4) {
                    Art.image(Art.thumb(w.id, w.defaultSkin)).resizable().scaledToFit().frame(height: 70)
                        .shadow(color: w.beamColor.opacity(0.6), radius: 8)
                        .rarityLife(w.rarity)
                    Text(w.name).font(Theme.label(12, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    Text(w.styleName).font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                    HStack(spacing: 6) {
                        Capsule().fill(w.beamColor).frame(width: 26, height: 5).shadow(color: w.beamColor, radius: 3)
                        RarityTag(r: w.rarity)
                    }
                    if p.owns(weapon: w.id) {
                        Text(p.equippedWeapon.id == w.id ? T("EQUIPPED", "مجهّز") : T("OWNED", "مملوك")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.teal)
                    } else {
                        HStack(spacing: 3) { CrystalIcon(size: 13); Text(w.price.grouped).font(Theme.number(12)).foregroundStyle(Theme.amberHot) }
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .padding(8)
                .background(Plate(cut: 8).fill(Color(hex: 0x10161B, alpha: 0.9)))
                .overlay(Plate(cut: 8).stroke(w.rarity.color.opacity(0.6), lineWidth: 1))
                .onTapGesture { preview = .weapon(w.id) }
                .accessibilityIdentifier("store.weapon." + w.id)
            }
        }
    }
}

struct SkinsTab: View {
    @EnvironmentObject var store: ProfileStore
    @Binding var weapon: String
    @Binding var preview: PreviewItem?
    /// Build 40 (owner IMG_0353: a tiny strip and a huge empty space): weapon picker with pictures, then a proper grid
    /// of every finish with its name, tier frame and price.
    var body: some View {
        let p = store.profile
        let owned = Catalog.weapons.filter { p.owns(weapon: $0.id) }
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(owned) { w in
                        Button { Haptics.shared.tick(); weapon = w.id } label: {
                            VStack(spacing: 2) {
                                Art.image(Art.thumb(w.id, p.skin(for: w.id))).resizable().scaledToFit().frame(width: 74, height: 28)
                                Text(w.name).font(Theme.label(9, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                                    .foregroundStyle(weapon == w.id ? Color.black : Theme.text)
                            }
                            .padding(5).frame(width: 96)
                            .background(Plate(cut: 6).fill(weapon == w.id ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                        }
                        .buttonStyle(PressScale())
                    }
                }
            }
            Text(Catalog.weapon(weapon).name + " · " + T("FINISHES", "الأشكال")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Catalog.skins) { s in
                    SkinTile40(weapon: weapon, skin: s, owned: p.owns(skin: s.id, of: weapon), selected: p.skin(for: weapon) == s.id)
                        .onTapGesture { preview = .skin(weapon, s.id) }
                }
            }
        }
    }
}

struct SkinTile40: View {
    let weapon: String
    let skin: Skin
    let owned: Bool
    let selected: Bool
    var body: some View {
        let r = Crates.skinRarity(skin.id)
        VStack(spacing: 3) {
            Art.image(Art.thumb(weapon, skin.id)).resizable().scaledToFit().frame(height: 52)
                .shadow(color: r.color.opacity(0.5), radius: 6)
            Text(skin.name).font(Theme.label(12, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 6) {
                RarityTag(r: r)
                if selected {
                    Text(T("EQUIPPED", "مجهّز")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.teal).lineLimit(1).minimumScaleFactor(0.5)
                } else if owned {
                    Text(T("OWNED", "مملوك")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.5)
                } else {
                    PriceTag(price: skin.price, size: 11)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .tierFrame(r, selected: selected)
        .accessibilityIdentifier("skin." + skin.id)
    }
}

struct CosmeticGridTab: View {
    @EnvironmentObject var store: ProfileStore
    let cats: [Cosmetic.Cat]
    @Binding var sub: Int
    @Binding var preview: PreviewItem?
    var body: some View {
        let p = store.profile
        let cat = cats[min(max(0, sub), cats.count - 1)]
        VStack(alignment: .leading, spacing: 8) {
            if cats.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(cats.indices, id: \.self) { i in
                            Button { Haptics.shared.tick(); sub = i } label: {
                                Label(cats[i].title, systemImage: cats[i].icon).font(Theme.label(12, .bold)).lineLimit(1)
                                    .foregroundStyle(sub == i ? Color.black : Theme.text)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(sub == i ? Theme.teal : Color.black.opacity(0.5)))
                            }
                        }
                    }
                }
            }
            let gone = p.soldOut.union(Deals39.specials)
            let today = StoreRotation.daily(cat, skip: gone)
            let limited = StoreRotation.weeklyLimited().filter { $0.cat == cat && !p.ownsCos($0.id) }
            let rest = Cosmetics.list(cat).filter { c in !today.contains(c) && !limited.contains(c) && !p.ownsCos(c.id) && !Deals39.specials.contains(c.id) }
            HStack {
                Text(T("ON SALE TODAY", "معروض اليوم")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
                Spacer()
                ResetTimer()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(limited + today) { c in card(c, p, limited: limited.contains(c), off: false) }
            }
            Text(T("NOT ON SALE TODAY · owned items are in My Items", "مو معروض اليوم · أغراضك بصفحة أغراضي")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.dim).padding(.top, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(rest) { c in card(c, p, limited: false, off: c.sellable) }
            }
        }
    }
}

extension CosmeticGridTab {
    func card(_ c: Cosmetic, _ p: Profile, limited: Bool, off: Bool) -> some View {
        CosmeticCard(item: c, price: c.price, owned: p.ownsCos(c.id), worn: (p.wearing(c.cat) ?? "\(c.cat.rawValue).default") == c.id,
                     lockLevel: p.level >= c.unlockLevel ? 0 : c.unlockLevel, limited: limited, offToday: off)
            .onTapGesture { preview = .cosmetic(c.id, off ? 0 : c.price) }
    }
}

struct BundleCard: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    let bundle: Bundle37
    /// Build 40 (owner / shots39: bundles ran off the right edge): fixed-size pictures (at most 4), text that scales,
    /// a compact buy button that always fits.
    var body: some View {
        let owned = store.bundleOwned(bundle)
        HStack(spacing: 8) {
            if let w = bundle.weapon {
                Art.image(Art.thumb(w, Catalog.weapon(w).defaultSkin)).resizable().scaledToFit().frame(width: 84, height: 52)
            }
            ForEach(Array(bundle.items.prefix(bundle.weapon == nil ? 4 : 3)), id: \.self) { i in
                if let c = Cosmetics.item(i) {
                    CosmeticVisual(item: c).frame(width: 46, height: 46).background(Color.white.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 5))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(bundle.name).font(Theme.title(17)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                Text(contents).font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(2).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if owned {
                Text(T("OWNED", "مملوك")).font(Theme.label(12, .heavy)).foregroundStyle(Theme.teal).lineLimit(1).fixedSize()
            } else {
                Button {
                    Haptics.shared.ui()
                    if store.buyBundle(bundle) { Haptics.shared.reward(); SFX.shared.play("spin_win", volume: 0.7); app.say(T("Bundle unlocked", "انفتحت الباقة")) }
                    else { app.needSparks(bundle.price, have: store.profile.sparks) }
                } label: {
                    HStack(spacing: 5) {
                        Text(T("BUY", "اشترِ")).font(Theme.title(16)).lineLimit(1).fixedSize()
                        PriceTag(price: bundle.price, size: 13, color: .white)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 38)
                    .background(Hex(cut: 8).fill(LinearGradient(colors: store.profile.sparks >= bundle.price ? [Color(hex: 0xF2A23A), Color(hex: 0xB85E12)] : [Color(hex: 0x3A3F44), Color(hex: 0x24282C)], startPoint: .top, endPoint: .bottom)))
                    .overlay(Hex(cut: 8).stroke(Theme.amberHot.opacity(0.8), lineWidth: 1.2))
                }
                .buttonStyle(PressScale())
                .fixedSize()
            }
        }
        .padding(8)
        .background(Plate(cut: 10).fill(Color(hex: 0x10161B, alpha: 0.9)))
        .overlay(Plate(cut: 10).stroke(Theme.amber.opacity(0.5), lineWidth: 1))
        .accessibilityIdentifier("bundle." + bundle.id)
    }
}

extension BundleCard {
    var contents: String {
        let head: String = bundle.weapon.map { Catalog.weapon($0).name + " + " } ?? ""
        return head + "\(bundle.items.count) " + T("items", "أغراض")
    }
}

struct BundlesTab: View {
    var body: some View {
        VStack(spacing: 10) { ForEach(Bundle37.all) { b in BundleCard(bundle: b) } }
    }
}

struct CoinsTab: View {
    @ObservedObject private var shop = Shop.shared
    var body: some View {
        VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5), spacing: 12) {
                ForEach(Array(SparkPacks.all.enumerated()), id: \.offset) { _, pack in
                    PackCard(id: pack.id, sparks: pack.sparks, price: shop.price(pack.id), best: pack.id == SparkPacks.bestID,
                             busy: shop.buying == pack.id, height: 118) {
                        Task { await shop.buy(pack.id) }
                    }
                }
            }
            if Shop.sandboxBuild {
                Text(T("TEST build: purchases here use Apple's sandbox. No money is charged and they are marked TEST in Settings > Account > Sparks history.",
                       "نسخة تجريبية: الشراء هنا من بيئة Apple التجريبية. ما ينسحب أي مبلغ وينكتب TEST بالإعدادات > الحساب > سجل الشرارات."))
                    .font(Theme.label(12, .semibold)).foregroundStyle(Theme.amberHot).multilineTextAlignment(.center)
                    .accessibilityIdentifier("coins.test")
            }
            Text(T("Sparks buy everything in the store. Everything can also be earned by playing. Sparks are used up when spent and are not restored.",
                   "الشرارات تشتري كل شي بالمتجر. وكل شي تكدر تحصله باللعب هم. الشرارات تنصرف لما تستعملها وما ترجع."))
                .font(Theme.label(12)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
        }
    }
}

struct CratesTab: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    let allowed: Bool
    let blockedCountry: Bool
    let open: (CrateDef, Int) -> Void
    @State private var odds: CrateDef?
    @State private var shardsPage = false
    var body: some View {
        let p = store.profile
        VStack(alignment: .leading, spacing: 8) {
            // build 40 (owner IMG_0349/0350: the crate art scrolled away and only the buttons stayed): crates and the
            // Shard shop are two pages, so the crates never scroll
            HStack(spacing: 6) {
                pageChip(T("CRATES", "الصناديق"), "shippingbox.fill", !shardsPage) { shardsPage = false }
                pageChip(T("SHARD SHOP", "متجر الشظايا"), "seal.fill", shardsPage) { shardsPage = true }
                Spacer()
                if !shardsPage {
                    Text(T("Odds always shown before you pay · 10 cost 9", "النسب تنعرض قبل الدفع · العشرة بسعر تسعة")).font(Theme.label(9.5)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            if shardsPage {
                ShardShop()
            } else {
                if !allowed { LootBlockedNote(blockedCountry: blockedCountry) }
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Crates.all) { c in crateCard(c, p) }
                }
            }
        }
        .overlay {
            if let c = odds {
                ZStack {
                    Color.black.opacity(0.6).onTapGesture { odds = nil }
                    GlassPanel(tint: Color(hex: c.tint)) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(c.name).font(Theme.title(18)).foregroundStyle(Color(hex: c.tint))
                            OddsTable(rows: c.oddsRows.map { ($0.0.title, $0.0.color, $0.1) })
                            Text(fillerText(c)).font(Theme.label(10)).foregroundStyle(Theme.dim)
                            GlassButton(title: T("Close", "إغلاق"), tint: Theme.steel, height: 34) { odds = nil }
                        }
                        .frame(width: 250)
                    }
                }
            }
        }
    }

    private func pageChip(_ title: String, _ icon: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.shared.tick(); action() } label: {
            Label(title, systemImage: icon).font(Theme.label(11, .heavy)).lineLimit(1)
                .foregroundStyle(on ? Color.black : Theme.text)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(on ? Theme.teal : Color.black.opacity(0.5)))
        }
    }

    private func crateCard(_ c: CrateDef, _ p: Profile) -> some View {
        let tint = Color(hex: c.tint)
        return VStack(spacing: 4) {
            CrateArt(tint: tint).frame(width: 120, height: 84)
                .onTapGesture { if allowed { open(c, 1) } }
                .accessibilityIdentifier("crate.art." + c.id)
            Text(c.name).font(Theme.title(15)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
            Text(pityText(c, p)).font(Theme.label(9.5, .semibold)).foregroundStyle(Theme.teal).lineLimit(1).minimumScaleFactor(0.6)
            Button { odds = c } label: {
                Label(T("Odds", "النسب"), systemImage: "percent").font(Theme.label(10.5, .bold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 9).padding(.vertical, 3).background(Capsule().fill(Color.black.opacity(0.55)))
            }
            .accessibilityIdentifier("crate.odds." + c.id)
            if allowed {
                HStack(spacing: 5) {
                    MiniPrice(title: "×1", price: c.price, afford: p.sparks >= c.price) { open(c, 1) }
                        .accessibilityIdentifier("crate.\(c.id).1")
                    MiniPrice(title: "×10", price: c.priceTen, afford: p.sparks >= c.priceTen) { open(c, 10) }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(Plate(cut: 10).fill(LinearGradient(colors: [tint.opacity(0.22), Color(hex: 0x10161B, alpha: 0.92)], startPoint: .top, endPoint: .bottom)))
        .overlay(Plate(cut: 10).stroke(tint.opacity(0.8), lineWidth: 1.2))
    }

    private func fillerText(_ c: CrateDef) -> String {
        let share = ((c.odds[.common] ?? 0) + (c.odds[.rare] ?? 0)) * Crates.fillerShare
        return T("Includes small Sparks / shards drops: ", "يشمل جوائز صغيرة شرارات / شظايا: ") + OddsTable.pct(share, total: 100)
    }

    private func pityText(_ c: CrateDef, _ p: Profile) -> String {
        var parts: [String] = []
        if let n = c.pityEpic { parts.append(T("Pro+ in ", "برو+ بعد ") + "\(max(1, n - (p.pity[c.id + ".epic"] ?? 0)))") }
        if let n = c.pityLegendary { parts.append(T("Legendary in ", "أسطوري بعد ") + "\(max(1, n - (p.pity[c.id + ".leg"] ?? 0)))") }
        return parts.joined(separator: " · ")
    }
}

struct MiniPrice: View {
    let title: String
    let price: Int
    let afford: Bool
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 4) {
                Text(title).font(Theme.title(15)).lineLimit(1).fixedSize()
                CrystalIcon(size: 13)
                Text(price.compact).font(Theme.number(12)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(afford ? .white : Theme.dim)
            .padding(.horizontal, 8).frame(minHeight: 34)
            .background(Hex(cut: 7).fill(LinearGradient(colors: afford ? [Color(hex: 0xF2A23A), Color(hex: 0xB85E12)] : [Color(hex: 0x3A3F44), Color(hex: 0x24282C)], startPoint: .top, endPoint: .bottom)))
            .overlay(Hex(cut: 7).stroke(afford ? Theme.amberHot : Theme.dim.opacity(0.4), lineWidth: 1.2))
            .environment(\.layoutDirection, .leftToRight)
        }
        .buttonStyle(PressScale())
    }
}

struct CrateIcon: View {
    let tint: Color
    var open: Double = 0
    var body: some View { CrateArt(tint: tint, open: open) }
}

struct ShardShop: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    var body: some View {
        let p = store.profile
        let picks = Array(Cosmetics.all.filter { $0.inCrates && !Cosmetics.isDefault($0.id) && !p.ownsCos($0.id) && $0.cat != .flag }
            .sorted { Crates.shardPrice($0) < Crates.shardPrice($1) }.prefix(16))
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(T("SHARD SHOP", "متجر الشظايا")).font(Theme.title(18)).foregroundStyle(Theme.teal)
                Spacer()
                ShardChip(amount: p.shards)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                ForEach(picks) { c in
                    VStack(spacing: 3) {
                        CosmeticSwatch(item: c).frame(height: 50)
                        Text(c.name).font(Theme.label(10, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        HStack(spacing: 3) {
                            Image(systemName: "seal.fill").font(.system(size: 10)).foregroundStyle(Theme.teal)
                            Text("\(Crates.shardPrice(c))").font(Theme.number(11)).foregroundStyle(Theme.teal)
                        }
                    }
                    .padding(5)
                    .background(Plate(cut: 6).fill(Color.black.opacity(0.45)))
                    .onTapGesture {
                        if store.buyWithShards(c.id) { Haptics.shared.reward(); app.say(c.name) } else { app.needShards(Crates.shardPrice(c), have: store.profile.shards) }
                    }
                }
            }
        }
    }
}

// MARK: - overlays

struct PreviewOverlay: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    let item: PreviewItem
    let close: () -> Void
    /// Build 40 try before buy: turn the weapon 360 on the stand and test fire it.
    @State private var fireTick = 0
    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea().onTapGesture(perform: close)
            GlassPanel(tint: Theme.amber) {
                HStack(spacing: 18) {
                    visual.frame(width: 300, height: 200)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(title).font(Theme.title(26)).foregroundStyle(Theme.text).lineLimit(2).minimumScaleFactor(0.6)
                        Text(subtitle).font(Theme.label(13)).foregroundStyle(Theme.dim)
                        if let w = weaponID {
                            Button {
                                let x = Catalog.weapon(w)
                                Haptics.shared.shot(heavy: x.kick >= 1.3)
                                SFX.shared.play(x.sound, volume: 0.9)
                                fireTick += 1
                            } label: {
                                Label(T("TEST FIRE · drag to turn 360°", "جرّب الرمي · اسحب للتدوير ٣٦٠°"), systemImage: "scope").font(Theme.label(11, .heavy)).foregroundStyle(.black)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .padding(.horizontal, 10).frame(height: 30).background(Capsule().fill(Catalog.weapon(w).beamColor))
                            }
                            .buttonStyle(PressScale())
                            .accessibilityIdentifier("preview.testfire")
                        }
                        action
                        GlassButton(title: T("Close", "إغلاق"), tint: Theme.steel, height: 40, action: close).frame(width: 200)
                    }
                    .frame(width: 270)
                }
            }
        }
        .accessibilityIdentifier("store.preview")
    }

    @ViewBuilder private var visual: some View {
        switch item {
        case .cosmetic(let id, _):
            if let c = Cosmetics.item(id) {
                if c.cat == .background {
                    BackgroundArt(item: c).clipShape(RoundedRectangle(cornerRadius: 8)).overlay(alignment: .bottom) {
                        PlayerCard(profile: store.profile, override: c).scaleEffect(0.6).frame(height: 80)
                    }
                } else if [Cosmetic.Cat.frame, .avatar, .card, .title].contains(c.cat) {
                    PlayerCard(profile: store.profile, override: c).padding(10)
                } else {
                    CosmeticVisual(item: c, big: true)
                }
            }
        case .weapon(let w):
            ZStack {
                WeaponStage(weapon: Catalog.weapon(w), skin: Catalog.weapon(w).defaultSkin, fireTick: fireTick)
                if WeaponStage.twoD && fireTick > 0 { BeamPreview(core: .white, glow: Catalog.weapon(w).beamColor).frame(width: 120, height: 20).offset(x: -150).id(fireTick) }
            }
        case .skin(let w, let s):
            WeaponStage(weapon: Catalog.weapon(w), skin: s, fireTick: fireTick)
        }
    }

    private var weaponID: String? {
        switch item {
        case .weapon(let w): return w
        case .skin(let w, _): return w
        case .cosmetic: return nil
        }
    }

    private var title: String {
        switch item {
        case .cosmetic(let id, _): return Cosmetics.item(id)?.name ?? ""
        case .weapon(let w): return Catalog.weapon(w).name
        case .skin(let w, let s): return Catalog.weapon(w).name + " · " + Catalog.skin(s).name
        }
    }

    private var subtitle: String {
        switch item {
        case .cosmetic(let id, _):
            guard let c = Cosmetics.item(id) else { return "" }
            return c.cat.title + " · " + c.rarity.title
        case .weapon(let w):
            let x = Catalog.weapon(w)
            let a: String = x.styleName + "\n" + T("Damage", "الضرر") + " \(x.damage)"
            let b: String = " · " + T("Cell", "الخلية") + " \(x.magazine)"
            let c: String = x.overheats ? T(" · overheats", " · يسخن") : ""
            return a + b + c
        case .skin(let w, _): return Catalog.weapon(w).rarity.title
        }
    }

    @ViewBuilder private var action: some View {
        let p = store.profile
        switch item {
        case .cosmetic(let id, let price):
            if let c = Cosmetics.item(id) {
                if p.ownsCos(id) {
                    if p.wearing(c.cat) == id || (p.wearing(c.cat) == nil && Cosmetics.isDefault(id)) {
                        AmberButton(title: T("EQUIPPED", "مجهّز"), height: 48, minWidth: 200, enabled: false) {}
                    } else {
                        AmberButton(title: T("EQUIP", "جهّز"), height: 48, minWidth: 200) { store.wear(id); close() }
                            .accessibilityIdentifier("preview.equip")
                    }
                } else if c.sellable && !StoreRotation.onSale(c) {
                    Text(T("Not on sale today. The store changes every day at 00:00 UTC.", "مو معروض اليوم. المتجر يتغير كل يوم الساعة ٠٠:٠٠ UTC."))
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.amberHot)
                } else if p.level < c.unlockLevel {
                    Text(T("Reach level \(c.unlockLevel) to buy this.", "وصل المستوى \(c.unlockLevel) حتى تشتريه."))
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.amberHot)
                } else if price > 0 {
                    PriceButton(title: T("BUY", "اشترِ"), price: price, afford: p.sparks >= price) {
                        if store.buyCosmetic(id, price: price) { Haptics.shared.reward(); SFX.shared.play("spin_win", volume: 0.6); store.wear(id) }
                        else { app.needSparks(price, have: store.profile.sparks) }
                    }
                    .accessibilityIdentifier("preview.buy")
                } else {
                    Text(c.source == .league ? T("Earned in leagues.", "تحصله بالدوري.") : (c.cat == .title ? T("Earned by playing.", "تحصله باللعب.") : T("From crates or the Shard shop.", "من الصناديق أو متجر الشظايا.")))
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.amberHot)
                }
            }
        case .weapon(let w):
            let x = Catalog.weapon(w)
            if p.owns(weapon: w) {
                AmberButton(title: p.equippedWeapon.id == w ? T("EQUIPPED", "مجهّز") : T("EQUIP", "جهّز"), height: 48, minWidth: 200, enabled: p.equippedWeapon.id != w) {
                    store.equip(w, skin: p.skin(for: w)); close()
                }
            } else {
                PriceButton(title: T("UNLOCK", "افتح"), price: x.price, afford: p.sparks >= x.price) {
                    if store.buyWeapon(w) { Haptics.shared.reward(); store.equip(w, skin: x.defaultSkin) } else { app.needSparks(x.price, have: store.profile.sparks) }
                }
            }
        case .skin(let w, let s):
            if p.owns(skin: s, of: w) {
                AmberButton(title: T("EQUIP", "جهّز"), height: 48, minWidth: 200, enabled: p.owns(weapon: w)) { store.equip(w, skin: s); close() }
            } else {
                PriceButton(title: T("BUY", "اشترِ"), price: Catalog.skin(s).price, afford: p.sparks >= Catalog.skin(s).price) {
                    if store.buySkin(s, for: w) { Haptics.shared.reward(); store.equip(w, skin: s) } else { app.say(T("Unlock the weapon and earn more Sparks first.", "افتح السلاح واجمع شرارات أول.")) }
                }
            }
        }
    }
}

struct OddsConfirm: View {
    let crate: CrateDef
    let count: Int
    let profile: Profile
    let cancel: () -> Void
    let confirm: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.93).ignoresSafeArea()
            GlassPanel(tint: Color(hex: crate.tint)) {
                HStack(spacing: 18) {
                    CrateIcon(tint: Color(hex: crate.tint)).frame(width: 140, height: 140)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(crate.name + (count >= 10 ? " ×10" : "")).font(Theme.title(24)).foregroundStyle(Theme.text)
                        OddsTable(rows: crate.oddsRows.map { ($0.0.title, $0.0.color, $0.1) })
                        HStack(spacing: 10) {
                            GlassButton(title: T("Cancel", "إلغاء"), tint: Theme.steel, height: 44, action: cancel).frame(width: 130)
                            PriceButton(title: T("OPEN", "افتح"), price: count >= 10 ? crate.priceTen : crate.price, afford: profile.sparks >= (count >= 10 ? crate.priceTen : crate.price), action: confirm)
                                .accessibilityIdentifier("crate.confirm")
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("crate.odds")
    }
}

struct SpinOddsConfirm: View {
    let count: Int
    let cancel: () -> Void
    let confirm: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.93).ignoresSafeArea()
            GlassPanel(tint: Theme.amber) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(T("PREMIUM SPIN", "اللفة المميزة") + (count >= 5 ? " ×5" : "")).font(Theme.title(24)).foregroundStyle(Theme.text)
                    OddsTable(rows: PremiumSpin.segments.indices.map { i in (PremiumSpin.label(PremiumSpin.segments[i]), PremiumSpin.color(PremiumSpin.segments[i]), PremiumSpin.weights[i]) })
                    HStack(spacing: 10) {
                        GlassButton(title: T("Cancel", "إلغاء"), tint: Theme.steel, height: 44, action: cancel).frame(width: 130)
                        PriceButton(title: T("SPIN", "لِف"), price: count >= 5 ? PremiumSpin.priceFive : PremiumSpin.price, afford: true, action: confirm)
                            .accessibilityIdentifier("spin.confirm")
                    }
                }
                .frame(width: 330)
            }
        }
    }
}

/// Cinematic crate opening: pedestal glow, shake, burst, rarity wordmark; ten at once end on a grid.
struct CrateOpenOverlay: View {
    let crate: CrateDef
    let results: [CrateResult]
    /// Premium spin wins skip the crate drop and go straight to the reveal.
    var skipIntro = false
    let done: () -> Void
    @State private var stage = 0     // 0 drop + shake + charge, 1 burst + reveal
    @State private var index = 0
    @State private var shake = false
    @State private var dropped = false
    @State private var charge = 0.0
    @State private var spin = false
    @State private var flash = 0.0
    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            if stage == 0 {
                let tint = Color(hex: crate.tint)
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        Capsule().fill(LinearGradient(colors: [tint.opacity(0), tint.opacity(0.55)], startPoint: .bottom, endPoint: .top))
                            .frame(width: 12, height: 230).offset(y: -115)
                            .rotationEffect(.degrees(Double(i) * 30 + (spin ? 40 : 0)))
                    }
                    .opacity(charge)
                    VStack(spacing: 10) {
                        CrateIcon(tint: tint).frame(width: 200, height: 160)
                            .scaleEffect(1 + charge * 0.18)
                            .rotationEffect(.degrees(shake ? 3 + charge * 6 : -3 - charge * 6))
                            .animation(.easeInOut(duration: 0.07).repeatForever(autoreverses: true), value: shake)
                            .offset(y: dropped ? 0 : -400)
                        Ellipse().fill(RadialGradient(colors: [tint.opacity(0.6 + charge * 0.4), .clear], center: .center, startRadius: 0, endRadius: 120))
                            .frame(width: 260, height: 40)
                        Text(T("Tap to open", "اضغط للفتح")).font(Theme.label(12, .semibold)).foregroundStyle(Theme.dim)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { burst() }
            } else if results.count > 1 && index >= results.count {
                VStack(spacing: 12) {
                    Text(T("YOUR DROPS", "اللي طلعلك")).font(Theme.title(28)).foregroundStyle(Theme.text)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(118), spacing: 8), count: 5), spacing: 8) {
                        ForEach(results) { r in ResultTile(r: r) }
                    }
                    AmberButton(title: T("COLLECT", "استلم"), height: 48, minWidth: 220, action: done)
                }
            } else {
                let r = results[min(index, results.count - 1)]
                VStack(spacing: 10) {
                    ZStack {
                        Circle().fill(RadialGradient(colors: [r.rarity.color.opacity(0.8), r.rarity.color.opacity(0.15), .clear], center: .center, startRadius: 0, endRadius: 160))
                            .frame(width: 320, height: 320).blendMode(.plusLighter)
                        RewardVisual(reward: r.reward).frame(width: 220, height: 150)
                    }
                    .frame(height: 200)
                    Text(r.rarity.title).font(.system(size: 40, weight: .black).width(.expanded)).foregroundStyle(r.rarity.color)
                        .shadow(color: r.rarity.color, radius: 10)
                    Text(r.name).font(Theme.title(22)).foregroundStyle(Theme.text)
                    if r.duplicate {
                        Text(T("Duplicate → +\(r.shards) shards", "مكرر ← +\(r.shards) شظية")).font(Theme.label(14, .bold)).foregroundStyle(Theme.teal)
                    }
                    AmberButton(title: results.count > 1 ? T("NEXT", "التالي") : T("COLLECT", "استلم"), height: 48, minWidth: 220) {
                        if results.count > 1 { withAnimation(.spring(duration: 0.35)) { index += 1 } } else { done() }
                    }
                    .accessibilityIdentifier("crate.collect")
                    if results.count > 1 {
                        Button(T("Show all", "اعرض الكل")) { withAnimation { index = results.count } }.foregroundStyle(Theme.dim)
                    }
                }
                .id(index)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay(Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false))
        .onAppear {
            if SnapshotEnv.active { stage = 1; return }
            if skipIntro {
                flash = 0.8
                withAnimation(.easeOut(duration: 0.5)) { flash = 0 }
                stage = 1
                return
            }
            withAnimation(.spring(duration: 0.45, bounce: 0.35)) { dropped = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                shake = true
                Haptics.shared.tick()
                withAnimation(.easeIn(duration: 1.3)) { charge = 1 }
                withAnimation(.linear(duration: 1.3)) { spin = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.75) { burst() }
        }
        .accessibilityIdentifier("crate.open")
    }
}

extension CrateOpenOverlay {
    /// The lid blows: a white flash, the burst sound, then the reveal.
    func burst() {
        guard stage == 0 else { return }
        flash = 0.9
        withAnimation(.easeOut(duration: 0.5)) { flash = 0 }
        withAnimation(.spring(duration: 0.45)) { stage = 1 }
        SFX.shared.play("explosion", volume: 0.6)
        Haptics.shared.kill()
    }
}

struct RewardVisual: View {
    let reward: String
    var body: some View {
        if reward.hasPrefix("sparks:") {
            CrystalIcon(size: 64)
        } else if reward.hasPrefix("shards:") {
            Image(systemName: "seal.fill").font(.system(size: 56, weight: .bold)).foregroundStyle(Theme.teal)
        } else if reward.hasPrefix("skin:") {
            let k = reward.dropFirst(5).split(separator: ".").map(String.init)
            Art.image(Art.thumb(k.first ?? "vex", k.last ?? "factory")).resizable().scaledToFit()
        } else if reward.hasPrefix("weapon:") {
            let w = Catalog.weapon(String(reward.dropFirst(7)))
            Art.image(Art.thumb(w.id, w.defaultSkin)).resizable().scaledToFit().shadow(color: w.tierColor, radius: 10)
        } else if reward.hasPrefix("gship:"), let sh = Ship43(rawValue: String(reward.dropFirst(6))), let img = Art.ui(sh.portrait) {
            Image(uiImage: img).resizable().scaledToFit().shadow(color: Color(hex: 0x6FD3FF).opacity(0.6), radius: 8)
        } else if let c = Cosmetics.item(reward) {
            CosmeticVisual(item: c, big: true)
        }
    }
}

struct ResultTile: View {
    let r: CrateResult
    var body: some View {
        VStack(spacing: 3) {
            RewardVisual(reward: r.reward).frame(height: 56)
            Text(r.name).font(Theme.label(10, .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(r.duplicate ? "+\(r.shards)" : r.rarity.title).font(Theme.label(9, .heavy)).foregroundStyle(r.duplicate ? Theme.teal : r.rarity.color)
        }
        .padding(5)
        .frame(width: 118)
        .background(Plate(cut: 6).fill(r.rarity.color.opacity(0.12)))
        .overlay(Plate(cut: 6).stroke(r.rarity.color.opacity(0.7), lineWidth: 1))
    }
}

struct PremiumWheel: View {
    let rotation: Double
    let highlight: Int?
    var body: some View {
        GeometryReader { g in
            let s = g.size.width
            ZStack {
                Circle().fill(AngularGradient(colors: [Color(hex: 0x6B5A2A), Color(hex: 0x2A2210), Color(hex: 0x9A7A3A), Color(hex: 0x2A2210), Color(hex: 0x6B5A2A)], center: .center))
                ZStack {
                    ForEach(0..<PremiumSpin.count, id: \.self) { i in
                        WheelView.Slice(index: i, count: PremiumSpin.count).fill(PremiumSpin.color(PremiumSpin.segments[i]).opacity(i % 2 == 0 ? 0.55 : 0.4))
                        WheelView.Slice(index: i, count: PremiumSpin.count).stroke(Color.black.opacity(0.5), lineWidth: 1)
                        if highlight == i { WheelView.Slice(index: i, count: PremiumSpin.count).fill(Color.white.opacity(0.3)) }
                        PremiumPrizeLabel(prize: PremiumSpin.segments[i], size: s)
                            .offset(y: -s * 0.3)
                            .rotationEffect(.degrees(Double(i) * 360 / Double(PremiumSpin.count) + 180 / Double(PremiumSpin.count)))
                    }
                }
                .padding(s * 0.05)
                .rotationEffect(.degrees(rotation))
                Circle().fill(Color(hex: 0x1A1408)).frame(width: s * 0.18, height: s * 0.18)
                Image(systemName: "crown.fill").font(.system(size: s * 0.07)).foregroundStyle(Theme.amberHot)
                WheelView.Pointer().fill(Theme.amberHot).frame(width: s * 0.08, height: s * 0.09).offset(y: -s * 0.47)
            }
            .frame(width: s, height: s)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("premiumWheel")
    }
}

/// Build 38 (owner IMG_0332: labels collided, some upside down): an icon + a short number / rarity word stacked along
/// the slice, small enough for the narrowest slice.
struct PremiumPrizeLabel: View {
    let prize: PremiumSpin.Prize
    let size: CGFloat
    var body: some View {
        VStack(spacing: 1) {
            switch prize {
            case .sparks(let n):
                CrystalIcon(size: size * 0.07)
                Text(n.grouped).font(.system(size: size * 0.038, weight: .heavy)).foregroundStyle(.white)
            case .shards(let n):
                Image(systemName: "seal.fill").font(.system(size: size * 0.055, weight: .bold)).foregroundStyle(Theme.teal)
                Text("\(n)").font(.system(size: size * 0.038, weight: .heavy)).foregroundStyle(.white)
            case .item(let r):
                Image(systemName: "shippingbox.fill").font(.system(size: size * 0.055, weight: .bold)).foregroundStyle(r.color)
                Text(r.title).font(.system(size: size * 0.03, weight: .heavy)).foregroundStyle(r.color).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: size * 0.16)
            }
        }
        .shadow(color: .black, radius: 2)
    }
}
