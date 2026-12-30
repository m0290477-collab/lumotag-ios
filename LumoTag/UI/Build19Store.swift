import SwiftUI

// Build 19 Store: clear Free vs Pro split, one card size everywhere, rarity colours, and one detail panel with the
// preview and a single action. Sparks are only spent after a confirmation; Pro items go through Apple's own sheet.

struct StoreItem: Identifiable {
    enum Kind {
        case finish(WeaponSkin), tracer(BeamColor), effect(TagEffect), proEffect(ProPack), charm(Charm), proSet(ProPack), look(ProfileLook)
    }
    let kind: Kind
    var id: String {
        switch kind {
        case .finish(let s): return "finish_" + s.id
        case .tracer(let c): return "tracer_" + c.id
        case .effect(let e): return "effect_" + e.rawValue
        case .proEffect(let p): return "proeffect_" + p.key
        case .charm(let c): return "charm_" + c.id
        case .proSet(let p): return "proset_" + p.key
        case .look(let l): return "look_" + l.id
        }
    }
    var name: String {
        switch kind {
        case .finish(let s): return s.name
        case .tracer(let c): return c.name
        case .effect(let e): return e.name
        case .proEffect(let p), .proSet(let p): return p.name
        case .charm(let c): return c.name
        case .look(let l): return l.name
        }
    }
    var isPro: Bool {
        switch kind {
        case .finish(let s): return s.isPro
        case .tracer(let c): return c.isPro
        case .effect: return false
        case .proEffect, .proSet: return true
        case .charm(let c): return c.isPro
        case .look(let l): return l.isPro
        }
    }
    var product: String? {
        switch kind {
        case .finish(let s): return s.product
        case .tracer(let c): return c.product
        case .effect: return nil
        case .proEffect(let p), .proSet(let p): return p.product
        case .charm(let c): return c.product
        case .look(let l): return l.product
        }
    }
    /// Free items: by price / level. Pro: legendary.
    var rarity: Rarity {
        if isPro { return .legendary }
        switch kind {
        case .finish(let s): return s.unlockLevel >= 16 ? .legendary : (s.unlockLevel >= 10 ? .epic : (s.unlockLevel >= 4 ? .rare : .common))
        case .tracer(let c): return BeamColor.starter.contains(c.id) ? .common : .rare
        case .effect(let e): return e.price >= 900 ? .legendary : (e.price >= 650 ? .epic : (e.price > 0 ? .rare : .common))
        case .charm(let c): return c.price >= 1100 ? .legendary : (c.price >= 600 ? .epic : .rare)
        case .look(let l): return l.price >= 4000 ? .legendary : (l.price >= 2000 ? .epic : (l.price >= 600 ? .rare : .common))
        default: return .common
        }
    }
}

struct Offer: Identifiable {
    let item: StoreItem
    var deal: Int? = nil
    var id: String { item.id }
}

enum ItemState: Equatable { case equipped, owned, buy(Int), locked(Int), pro(String), shop, needs(String) }

extension ProfileStore {
    /// Spends Sparks and grants in one save. Callers confirm with the player first.
    @discardableResult
    func spendSparks(_ cost: Int, grant: (inout Profile) -> Void) -> Bool {
        guard cost >= 0, profile.sparks >= cost else { return false }
        var p = profile
        p.sparks -= cost
        grant(&p)
        profile = p
        return true
    }

    func state(of it: StoreItem, deal: Int? = nil) -> ItemState {
        switch it.kind {
        case .finish(let sk):
            if ownsSkin(sk) { return skin(for: blaster).id == sk.id ? .equipped : .owned }
            if let pr = sk.product { return .buy(SparkStore25.price(product: pr)) }   // build 25: Sparks only
            if level < sk.unlockLevel { return .locked(sk.unlockLevel) }
            return .buy(deal ?? sk.price)
        case .tracer(let c):
            if ownsColor(c.id) { return profile.colorID == c.id ? .equipped : .owned }
            if let pr = c.product { return .buy(SparkStore25.price(product: pr)) }
            return .buy(deal ?? Self.colorPrice(c))
        case .effect(let e):
            if profile.ownedEffects.contains(e.rawValue) { return profile.tagEffect == e.rawValue ? .equipped : .owned }
            return .buy(deal ?? e.price)
        case .proEffect(let p):
            if ownsPro(p.product) { return profile.tagEffect == p.effectID ? .equipped : .owned }
            return .buy(deal ?? SparkStore25.price(product: p.product))
        case .charm(let c):
            if ownsCharm(c) { return profile.charmID == c.id ? .equipped : .owned }
            if let pr = c.product { return .buy(deal ?? SparkStore25.price(product: pr)) }
            if level < c.unlockLevel { return .locked(c.unlockLevel) }
            return .buy(deal ?? c.price)
        case .proSet(let p):
            if ownsPro(p.product) { return skin(for: blaster).id == p.finishID ? .equipped : .owned }
            return .buy(deal ?? SparkStore25.price(product: p.product))
        case .look(let l):
            if ownsLook(l) { return equippedLook(l.kind)?.id == l.id ? .equipped : .owned }
            if let pr = l.product { return .pro(pr) }   // comes with its Pro set (bought with Sparks)
            if !l.req.met(profile) { return .needs(l.req.text) }
            return .buy(deal ?? l.price)
        }
    }

    /// Equip an owned item (a Pro set puts on its finish, tracer, hit effect and charm together).
    func equip(_ it: StoreItem) {
        switch it.kind {
        case .finish(let sk): applySkin(sk, to: blaster)
        case .tracer(let c): selectColor(c.id)
        case .effect(let e): selectEffect(e)
        case .proEffect(let p):
            if let e = p.effectID { selectProEffect(e) }
            if let t = p.tracerID { selectColor(t) }
        case .charm(let c): equipCharm(c)
        case .proSet(let p):
            guard ownsPro(p.product) else { return }
            if let f = p.finishID { applySkin(WeaponSkin.by(f), to: blaster) }
            if let t = p.tracerID { selectColor(t) }
            if let e = p.effectID { selectProEffect(e) }
            equipCharm(ProCatalog.charm(p))
            for k in LookKind.allCases {
                let pre = k == .frame ? "fr_pro_" : (k == .background ? "bg_pro_" : "av_pro_")
                if let l = LookCatalog.by(pre + p.key) { equipLook(l) }
            }
        case .look(let l): equipLook(l)
        }
    }

    /// Buys a free item with Sparks (after the player confirmed). Level locks still apply.
    @discardableResult
    func buyWithSparks(_ it: StoreItem, price: Int) -> Bool {
        guard case .buy = state(of: it, deal: price) else { return false }
        switch it.kind {
        case .finish(let sk):
            if let pr = sk.product { return spendSparks(price) { if !$0.ownedPro.contains(pr) { $0.ownedPro.append(pr) } } }
            return spendSparks(price) { $0.ownedSkins.append(sk.id) }
        case .tracer(let c):
            if let pr = c.product { return spendSparks(price) { if !$0.ownedPro.contains(pr) { $0.ownedPro.append(pr) } } }
            return spendSparks(price) { $0.ownedColors.append(c.id) }
        case .effect(let e): return spendSparks(price) { $0.ownedEffects.append(e.rawValue) }
        case .charm(let c):
            if let pr = c.product { return spendSparks(price) { if !$0.ownedPro.contains(pr) { $0.ownedPro.append(pr) } } }
            return spendSparks(price) { $0.ownedCharms.append(c.id) }
        case .proSet(let p), .proEffect(let p):
            // build 25: Pro sets / effects are bought with Sparks (money buys Spark packs only)
            return spendSparks(price) { if !$0.ownedPro.contains(p.product) { $0.ownedPro.append(p.product) } }
        case .look(let l): return buyLook(l, price: price)
        }
    }
}

enum StoreCatalog {
    static var finishes: [StoreItem] { WeaponSkin.all.filter { $0.product == nil }.map { StoreItem(kind: .finish($0)) } }
    static var tracers: [StoreItem] { BeamColor.all.map { StoreItem(kind: .tracer($0)) } }
    static var effects: [StoreItem] { TagEffect.allCases.map { StoreItem(kind: .effect($0)) } }
    static var charms: [StoreItem] { Charm.free.map { StoreItem(kind: .charm($0)) } }
    static var proSets: [StoreItem] { ProCatalog.sets.map { StoreItem(kind: .proSet($0)) } }
    static var proEffects: [StoreItem] { ProCatalog.fx.map { StoreItem(kind: .proEffect($0)) } }
    static var proCharms: [StoreItem] { ProCatalog.charms.map { StoreItem(kind: .charm(ProCatalog.charm($0))) } }
    static func looks(_ k: LookKind) -> [StoreItem] { LookCatalog.list(k).map { StoreItem(kind: .look($0)) } }

    /// Today's featured offers (same for everyone on a date): one Pro set and two free items at 25% off.
    static func featured(day: String) -> [Offer] {
        var h: UInt64 = 1469598103934665603
        for b in ("featured-" + day).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        var g = SeededRandom(seed: h)
        let set = proSets.randomElement(using: &g)!
        var pool: [StoreItem] = Array(finishes.dropFirst())
        pool += tracers.filter { item in
            if case .tracer(let c) = item.kind { return !BeamColor.starter.contains(c.id) }
            return false
        }
        pool += Array(effects.dropFirst())
        pool += charms
        let free = Array(pool.shuffled(using: &g).prefix(2))
        return [Offer(item: set)] + free.map { Offer(item: $0, deal: dealPrice(for: $0)) }
    }
    static func basePrice(_ it: StoreItem) -> Int {
        switch it.kind {
        case .finish(let s): return s.price
        case .tracer(let c): return ProfileStore.colorPrice(c)
        case .effect(let e): return e.price
        case .charm(let c): return c.price
        case .look(let l): return l.isPro ? 0 : l.price
        default: return 0
        }
    }
    static func dealPrice(for it: StoreItem) -> Int { Int((Double(basePrice(it)) * 0.75).rounded()) }
}

struct StoreView: View {
    var spin: () -> Void
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var shop = PurchaseStore.shared
    @State private var section: Section
    @State private var proTab = 0
    @State private var selectedID: String?
    @State private var message: String?
    @State private var spend: SpendRequest?
    @State private var tryItem: StoreItem?

    enum Section: String, CaseIterable { case featured, pro, finishes, tracers, effects, charms, frames, backgrounds, avatars, rewards, shop }

    init(spin: @escaping () -> Void, initialSection: Section = .featured) {
        self.spin = spin
        _section = State(initialValue: initialSection)
    }

    private var ar: Bool { L.lang == .ar }

    private func title(_ s: Section) -> String {
        switch s {
        case .featured: return ar ? "عروض اليوم" : L.tr("Featured")
        case .pro: return ar ? "أطقم برو" : L.tr("Pro sets")
        case .finishes: return L.t("store.finishes")
        case .tracers: return L.t("store.tracers")
        case .effects: return L.t("store.effects")
        case .charms: return ar ? "الميداليات" : L.tr("Charms")
        case .frames: return ar ? "الإطارات" : L.tr("Frames")
        case .backgrounds: return ar ? "الخلفيات" : L.tr("Backgrounds")
        case .avatars: return ar ? "الصور الشخصية" : L.tr("Avatars")
        case .rewards: return L.t("store.rewards")
        case .shop: return ar ? "شحن الشرارات" : L.tr("Get Sparks")
        }
    }
    private func symbol(_ s: Section) -> String {
        switch s {
        case .featured: return "flame.fill"
        case .pro: return "crown.fill"
        case .finishes: return "paintbrush.pointed.fill"
        case .tracers: return "line.diagonal"
        case .effects: return "burst.fill"
        case .charms: return "rosette"
        case .frames: return "person.crop.square"
        case .backgrounds: return "photo.fill"
        case .avatars: return "person.crop.circle.fill"
        case .rewards: return "gift.fill"
        case .shop: return "bag.fill"
        }
    }

    private var items: [Offer] {
        switch section {
        case .featured:
            // build 20: today's Pro set + six picks for this player, 10-40% off (never owned, never Pro)
            let day = Progression.dayKey(Date())
            return [StoreCatalog.featured(day: day)[0]] + LiveOps.picks(day: day, store: store)
        case .pro: return [StoreCatalog.proSets, StoreCatalog.proEffects, StoreCatalog.proCharms][proTab].map { Offer(item: $0) }
        case .finishes: return StoreCatalog.finishes.map { Offer(item: $0) }
        case .tracers: return StoreCatalog.tracers.map { Offer(item: $0) }
        case .effects: return StoreCatalog.effects.map { Offer(item: $0) }
        case .charms: return StoreCatalog.charms.map { Offer(item: $0) }
        case .frames: return StoreCatalog.looks(.frame).map { Offer(item: $0) }
        case .backgrounds: return StoreCatalog.looks(.background).map { Offer(item: $0) }
        case .avatars: return StoreCatalog.looks(.avatar).map { Offer(item: $0) }
        case .rewards, .shop: return []
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            rail
            Group {
                switch section {
                case .rewards:
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 10) {
                            Button { spin() } label: {
                                Label(store.canSpin() ? L.t("spin.ready") : L.t("spin.done"), systemImage: "gift.fill").font(Theme.body(14, .heavy))
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing)))
                                    .foregroundStyle(.black)
                            }
                            .buttonStyle(.plain)
                            RewardsPanel()
                        }
                        .padding(10)
                    }
                    .background(MenuPanel())
                case .shop:
                    ScrollView(showsIndicators: false) { LumoShop().padding(10) }.background(MenuPanel())
                default:
                    gridAndDetail
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .spendConfirm($spend, balance: store.profile.sparks)
        .fullScreenCover(item: $tryItem) { it in
            TryItView(item: it) { tryItem = nil }
                .environmentObject(store)
        }
        .onChange(of: section) { _, _ in message = nil; selectedID = nil }
        .onChange(of: proTab) { _, _ in selectedID = nil }
        .onChange(of: message) { _, m in
            guard let m else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + MessageRule.showFor) { if message == m { message = nil } }
        }
        .accessibilityIdentifier("storeView")
    }

    private var rail: some View {
        // build 26: the section list scrolls; Get Sparks is pinned under it (it was cut off at the bottom on iPhone)
        VStack(spacing: 6) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(Section.allCases.filter { $0 != .shop }, id: \.self) { s in railRow(s) }
                }
                .padding(.bottom, 8)
            }
            .mask(ScrollFade())
            shopRow
        }
        .frame(width: 132)
    }

    private func railRow(_ s: Section) -> some View {
        Button { section = s; Haptics.shared.tap() } label: {
            let on = section == s
            HStack(spacing: 7) {
                Image(systemName: symbol(s)).font(.system(size: 10.5, weight: .bold)).frame(width: 20, height: 20)
                    .foregroundStyle(s == .pro ? Theme.amber : .white)
                    .background(Circle().fill(Color.white.opacity(on ? 0.18 : 0.08)))
                Text(title(s)).font(Theme.body(MenuMetrics.tab, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(on ? .white : .white.opacity(0.75))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).frame(height: 30)
            .glass26(radius: 9, tint: Theme.amber, selected: on)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityIdentifier("store_\(s.rawValue)")
    }

    /// Get Sparks: always visible, amber, under the list.
    private var shopRow: some View {
        let on = section == .shop
        return Button { section = .shop; Haptics.shared.tap() } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol(.shop)).font(.system(size: 11, weight: .black))
                Text(title(.shop)).font(Theme.body(MenuMetrics.tab, .black)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "plus").font(.system(size: 10, weight: .black))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 10).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFD66B), Theme.amber], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(on ? 0.9 : 0.25), lineWidth: on ? 1.5 : 1))
            .shadow(color: Theme.amber.opacity(on ? 0.6 : 0.3), radius: on ? 8 : 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("store_shop")
    }

    private var gridAndDetail: some View {
        let list = items
        let sel = list.first { $0.id == selectedID } ?? list.first
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                header
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100, maximum: 160), spacing: 8)], spacing: 8) {
                        ForEach(list) { o in card(o.item, deal: o.deal, on: o.id == sel?.id) }
                    }
                    .padding(.bottom, 6)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(MenuPanel())
            if let sel { detail(sel.item, deal: sel.deal).frame(width: 236) }
        }
    }

    @ViewBuilder private var header: some View {
        if let message {
            Text(message).font(Theme.body(MenuMetrics.body, .heavy)).foregroundStyle(Theme.lime).accessibilityIdentifier("rewardMessage")
        }
        switch section {
        case .featured:
            HStack {
                let n = max(0, items.count - 1)
                Text(ar ? "عروض اليوم: طقم برو + \(n) اختيارات تقدر تشتريها هسه، خصم 10–40%" : L.trf("Today: a Pro set + {0} picks you can buy now, 10–40% off", "\(n)")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Label(ResetClock.format(ResetClock.nextDaily(after: ctx.date).timeIntervalSince(ctx.date), ar: ar), systemImage: "clock")
                        .font(Theme.num(10)).foregroundStyle(Theme.amber).environment(\.layoutDirection, .leftToRight)
                }
                .accessibilityIdentifier("featuredReset")
            }
        case .pro:
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    // build 26: Pro items are bought with Sparks (build 25); the tabs showed old dollar prices
                    let names = ar ? ["أطقم ✦3500", "تأثيرات ✦1800", "ميداليات ✦1200"] : ["Sets ✦3,500", "Effects ✦1,800", "Charms ✦1,200"].map(L.tr)
                    Button { proTab = i; Haptics.shared.tap() } label: {
                        Text(names[i]).font(Theme.body(10.5, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(proTab == i ? .black : .white)
                            .frame(maxWidth: .infinity).frame(height: 26)
                            .background(Capsule().fill(proTab == i ? Theme.amber : Color.black.opacity(0.35)))
                            .overlay(Capsule().strokeBorder(proTab == i ? .clear : Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("proTab_\(i)")
                }
            }
            Text(ar ? "برو = أشكال بس، ما تعطي أي قوة. تنشرى بالشرارات." : L.tr("Pro is looks only, never power. Bought with Sparks."))
                .font(Theme.body(9.5)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 2)
                .accessibilityIdentifier("proNote")
        case .finishes:
            Text(ar ? "على سلاحك: \(store.blaster.name)" : L.trf("On your weapon: {0}", "\(store.blaster.name)")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim)
        case .frames, .backgrounds, .avatars:
            Text(ar ? "تنكسب باللعب (شرط + شرارات) · البرو تجي ويه أطقم برو" : L.tr("Earned by playing (a goal + Sparks) · Pro ones come with Pro sets"))
                .font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
        default:
            Text(ar ? "مجاني: تحصّله بالشرارات من اللعب" : L.tr("Free: earned with Sparks from playing")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim)
        }
    }

    // MARK: card

    private func cardFill(_ r: Rarity, pro: Bool) -> LinearGradient {
        LinearGradient(colors: [r.color.opacity(pro ? 0.32 : 0.16), Color.white.opacity(0.04)], startPoint: .top, endPoint: .bottom)
    }
    private func cardEdge(_ r: Rarity, pro: Bool, on: Bool) -> Color {
        if on { return Theme.amber }
        return pro ? Color(hex: 0xE2B04A).opacity(0.8) : Color.white.opacity(0.1)
    }

    static func offPercent(_ it: StoreItem, deal: Int?) -> Int? {
        guard let d = deal else { return nil }
        let base = StoreCatalog.basePrice(it)
        guard base > 0, d < base else { return nil }
        let off: Double = 100.0 - Double(d) * 100.0 / Double(base)
        return Int(off.rounded())
    }

    private func card(_ it: StoreItem, deal: Int?, on: Bool) -> some View {
        let st = store.state(of: it, deal: deal)
        let r = it.rarity
        return Button { selectedID = it.id; Haptics.shared.tap(); LiveOps.noteViewed(it, store: store) } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    preview(it, big: false).frame(height: 44).frame(maxWidth: .infinity).padding(.top, 6)
                        .overlay { CardHint(item: it) }
                    if it.isPro { ProBadge() }
                    else if let off = Self.offPercent(it, deal: deal) { OffBadge(off: off) }
                }
                Text(it.name).font(Theme.body(10.5, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                stateLabel(st).font(Theme.body(9.5, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 86).padding(.horizontal, 5)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
            .background(RoundedRectangle(cornerRadius: 10).fill(cardFill(r, pro: it.isPro)))
            .overlay(alignment: .top) { Capsule().fill(r.color).frame(height: 2).padding(.horizontal, 14).shadow(color: r.color, radius: 3) }
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(cardEdge(r, pro: it.isPro, on: on), lineWidth: on || it.isPro ? 1.6 : 1))
            .shimmer(it.isPro || r == .legendary)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("item_\(it.id)")
    }

    @ViewBuilder private func stateLabel(_ st: ItemState) -> some View {
        switch st {
        case .equipped: Label(L.t("common.equipped"), systemImage: "checkmark").foregroundStyle(Theme.teal)
        case .owned: Text(ar ? "عندك" : L.tr("Owned")).foregroundStyle(.white.opacity(0.8))
        case .buy(let p): Text("✦ \(p)").foregroundStyle(store.profile.sparks >= p ? Theme.amber : Theme.dim)
        case .locked(let l): Label(L.f("home.level", l), systemImage: "lock.fill").foregroundStyle(Theme.dim)
        case .pro(let id): Text("✦ \(SparkStore25.price(product: id))").foregroundStyle(Color(hex: 0xFFE7A0))
        case .shop: Label(L.t("store.shop"), systemImage: "bag.fill").foregroundStyle(Theme.gold)
        case .needs: Label(ar ? "مقفول" : L.tr("Locked"), systemImage: "lock.fill").foregroundStyle(Theme.dim)
        }
    }

    @ViewBuilder private func preview(_ it: StoreItem, big: Bool) -> some View {
        switch it.kind {
        case .finish(let sk):
            FinishThumb(model: store.blaster.gearKey, skin: sk, height: big ? 70 : 30)
        case .proSet(let p):
            FinishThumb(model: store.blaster.gearKey, skin: WeaponSkin.by(p.finishID ?? ""), height: big ? 70 : 30)
        case .tracer(let c):
            Capsule().fill(LinearGradient(colors: [.white, c.color, c.color.opacity(0.05)], startPoint: .leading, endPoint: .trailing))
                .frame(width: big ? 150 : 70, height: big ? 10 : 6).shadow(color: c.color, radius: big ? 10 : 5)
        case .effect(let e):
            // build 22: each hit effect has its own drawn burst (was an SF Symbol)
            EmblemCanvas(art: EmblemArt.id(for: e), hex: BeamColor.by(store.profile.colorID).hex, medallion: false).frame(width: big ? 64 : 32, height: big ? 64 : 32)
        case .proEffect(let p):
            ZStack {
                Circle().strokeBorder(Color(hex: p.c).opacity(0.8), lineWidth: big ? 2 : 1.2).frame(width: big ? 74 : 36, height: big ? 74 : 36)
                EmblemCanvas(art: EmblemArt.id(fx: p), hex: p.b, medallion: false).frame(width: big ? 58 : 28, height: big ? 58 : 28)
            }
            .shadow(color: Color(hex: p.b), radius: big ? 12 : 5)
        case .charm(let c):
            CharmChip(charm: c, size: big ? 70 : 32)
        case .look(let l):
            switch l.kind {
            case .background: BackgroundArt(look: l).frame(width: big ? 180 : 70, height: big ? 90 : 34).clipShape(RoundedRectangle(cornerRadius: 6))
            case .frame:
                // build 26b: a soft player silhouette inside, so a frame never reads as an empty box
                ZStack {
                    RoundedRectangle(cornerRadius: (big ? 80 : 34) * 0.2).fill(Color.white.opacity(0.06)).padding((big ? 80 : 34) * 0.08)
                    Image(systemName: "person.fill").font(.system(size: (big ? 80 : 34) * 0.42, weight: .bold)).foregroundStyle(.white.opacity(0.4))
                    FrameArt(look: l, size: big ? 80 : 34)
                }
            case .avatar: AvatarArt(look: l, size: big ? 70 : 32)
            }
        }
    }

    // MARK: detail

    private func detail(_ it: StoreItem, deal: Int?) -> some View {
        let st = store.state(of: it, deal: deal)
        let r = it.rarity
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(RadialGradient(colors: [r.color.opacity(it.isPro ? 0.45 : 0.25), .clear], center: .center, startRadius: 4, endRadius: 120))
                // build 20: every item plays its real look (3D on iPhone, animated 2D in the Simulator)
                LivePreview(item: it).id(it.id)
            }
            // build 21: the preview fills the panel (it was a small dark strip with empty space under the text)
            .frame(minHeight: 40, maxHeight: .infinity).frame(maxWidth: .infinity).clipped()
            .accessibilityIdentifier("storePreview")
            // build 20: the PRO badge sits on its own line (it overlapped long titles)
            Text(it.name.uppercased()).font(Theme.display(MenuMetrics.heading)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("detailTitle")
            HStack(spacing: 5) {
                if it.isPro { ProBadge().fixedSize() }
                Text(it.isPro ? (ar ? "برو · أشكال بس" : L.tr("Pro · looks only")) : r.name).font(Theme.body(9.5, .heavy)).foregroundStyle(it.isPro ? Color(hex: 0xFFE7A0) : r.color)
                Spacer(minLength: 0)
                if CosmeticPreview.renderer(it) != nil, !(st == .owned || st == .equipped) {
                    Button { tryItem = it } label: {
                        Label(ar ? "جرّبه" : L.tr("Try it"), systemImage: "play.fill").font(Theme.body(9.5, .heavy))
                            .padding(.horizontal, 7).frame(height: 20)
                            .background(Capsule().fill(Theme.cyan.opacity(0.18))).foregroundStyle(Theme.cyan)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tryIt")
                }
            }
            if case .look(let l) = it.kind, !l.isPro, !store.ownsLook(l) {
                let pg = l.req.progress(store.profile)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.req.text).font(Theme.body(9.5, .heavy)).foregroundStyle(l.req.met(store.profile) ? Theme.lime : Theme.amber)
                    HStack(spacing: 5) {
                        NumberBar(value: Double(min(pg.now, pg.goal)), total: Double(pg.goal), tint: l.req.met(store.profile) ? Theme.lime : Theme.amber)
                        Text("\(min(pg.now, pg.goal))/\(pg.goal)").font(Theme.num(9)).foregroundStyle(Theme.dim).environment(\.layoutDirection, .leftToRight).fixedSize()
                    }
                }
                .accessibilityIdentifier("lookRequirement")
            }
            let ls = lines(it)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(ls, id: \.self) { l in
                        Label(l, systemImage: it.isPro ? "checkmark.seal.fill" : "circle.fill")
                            .font(Theme.body(9, .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                            .labelStyle(DotLabelStyle(pro: it.isPro))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // build 26: every line fits (a 7-line Pro set list was cut mid-line); the preview gives up the room
            // build 26b: the list takes the room it needs first; the preview shrinks (to 40 pt) before a line is cut
            .frame(minHeight: 28, maxHeight: min(CGFloat(ls.count) * 13 + 2, 106))
            .layoutPriority(1)
            action(it, st)
            needMore(st)
        }
        .padding(10)
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(MenuPanel(tint: it.isPro ? Color(hex: 0xE2B04A) : r.color))
    }

    private func lines(_ it: StoreItem) -> [String] {
        switch it.kind {
        case .finish(let sk): return [sk.look, ar ? "يتركب على سلاحك المجهّز" : L.tr("Goes on your equipped weapon")]
        case .tracer: return [ar ? "لون شعاع طلقاتك" : L.tr("The colour of your shots"), ar ? "يبين لأصدقائك باللعب الجماعي" : L.tr("Your friends see it in party matches")]
        case .effect: return [ar ? "شكل الضوء لما تصيب" : L.tr("The light burst when you land a hit")]
        case .charm(let c): return c.isPro ? (ProCatalog.pack(product: c.product ?? "")?.contents ?? []) : [ar ? "ميدالية تتعلق على سلاحك وتبين على بطاقتك" : L.tr("A charm on your weapon, shown on your card")]
        case .look(let l):
            let what: String
            switch l.kind {
            case .frame: what = ar ? "إطار يبين حول صورتك ببطاقة اللاعب" : L.tr("A frame around your picture on your player card")
            case .background: what = ar ? "خلفية بطاقة اللاعب" : L.tr("Your player card background")
            case .avatar: what = ar ? "صورتك الشخصية ببطاقة اللاعب" : L.tr("Your picture on your player card")
            }
            var out = [what]
            if l.animated { out.append(ar ? "متحركة" : L.tr("Animated")) }
            if l.isPro { out.append(ar ? "تجي ويه طقم برو: \(l.name)" : L.trf("Comes with the Pro set: {0}", "\(l.name)")) }
            return out
        case .proEffect(let p), .proSet(let p): return p.contents
        }
    }

    /// Build 21: when Sparks are short, say how many more and where to earn them (the grey button had no reason).
    @ViewBuilder private func needMore(_ st: ItemState) -> some View {
        if case .buy(let p) = st, let label = SparkRule.needLabel(price: p, balance: store.profile.sparks, ar: ar) {
            HStack(spacing: 6) {
                Text(label).font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.amber).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("needMore")
                Spacer(minLength: 0)
                Button { section = .rewards; Haptics.shared.tap() } label: {
                    Label(ar ? "اكسب ✦" : L.tr("Earn ✦"), systemImage: "sparkles").font(Theme.body(9.5, .heavy))
                        .padding(.horizontal, 7).frame(height: 20)
                        .background(Capsule().fill(Theme.amber.opacity(0.18))).foregroundStyle(Theme.amber)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("earnSparks")
            }
        }
    }

    private func action(_ it: StoreItem, _ st: ItemState) -> some View {
        let title: String
        var enabled = true
        var tint = Theme.teal
        switch st {
        case .equipped: title = L.t("common.equipped"); enabled = false
        case .owned: title = L.t("common.equip")
        case .buy(let p): title = (ar ? "اشتري " : L.tr("Buy ")) + "✦ \(p)"; tint = Theme.amber; enabled = store.profile.sparks >= p
        case .locked(let l): title = L.f("common.locked", l); enabled = false
        case .pro(let id):
            // build 20: a Pro look is bought through its Pro set (no new purchases)
            title = (ar ? "يجي ويه طقم برو ✦" : L.tr("Comes with a Pro set ✦")) + "\(SparkStore25.price(product: id))"
            tint = Color(hex: 0xE2B04A)
        case .shop: title = ar ? "بسوق بابل" : L.tr("In the Babylon Shop"); tint = Theme.gold
        case .needs: title = ar ? "خلّص الشرط أول" : L.tr("Meet the goal first"); enabled = false
        }
        return Button {
            switch st {
            case .owned:
                store.equip(it); Haptics.shared.success(); SFX.shared.play(.perk)
            case .buy(let p):
                spend = SpendRequest(what: it.name, cost: p) {
                    if store.buyWithSparks(it, price: p) {
                        store.equip(it); SFX.shared.play(.cache); Haptics.shared.success(); message = L.f("store.got", it.name)
                    } else { Haptics.shared.warning() }
                }
            case .pro: section = .pro; proTab = 0   // build 26: take the player to the Pro sets (it was a dead button)
            case .shop: section = .shop
            default: break
            }
        } label: {
            Text(title).font(Theme.body(MenuMetrics.body, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity).frame(height: 34)
                .background(Capsule().fill(enabled ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.75)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.06))))
                .foregroundStyle(enabled ? .black : Theme.dim)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier("storeAction")
    }
}

struct DotLabelStyle: LabelStyle {
    var pro: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            configuration.icon.font(.system(size: pro ? 9 : 4)).foregroundStyle(pro ? Color(hex: 0xE2B04A) : Theme.dim)
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
    }
}


/// "-25%" chip on discounted cards.
struct OffBadge: View {
    let off: Int
    var body: some View {
        Text("-\(off)%").font(.system(size: 8.5, weight: .black)).foregroundStyle(.black)
            .padding(.horizontal, 4).background(Capsule().fill(Theme.lime))
            .environment(\.layoutDirection, .leftToRight)
    }
}
