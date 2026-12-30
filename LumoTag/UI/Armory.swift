import SwiftUI

/// Armory: big 3D weapon with stat bars, Primary / Secondary / Field-kit slots, weapon strip with rarity colours,
/// finishes (skins) and tuning. Everything unlocks by levelling up or with Sparks earned in play.
struct ArmoryView: View {
    var isSheet: Bool
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var slot: Slot = .primary
    @State private var selected: String = ""
    @State private var inspect = false
    /// Build 9: an attachment being previewed on the 3D model before buying.
    @State private var preview: Attachment?
    /// Build 19: a finish being previewed (Pro or not yet bought) and the Spark spend waiting for a yes.
    @State private var previewSkin: WeaponSkin?
    @State private var spend: SpendRequest?
    /// Build 21: first tile shown in the weapon strip (whole tiles only, arrows page through).
    @State private var stripPos: Int?
    @ObservedObject private var shop = PurchaseStore.shared

    enum Slot: String, CaseIterable { case primary, secondary, kit, emotes }
    /// Build 28: weapon family filter for the strip.
    @State private var cat: ArmoryCat28 = .all

    init(isSheet: Bool, initialSlot: Slot = .primary, initialWeapon: String? = nil) {
        self.isSheet = isSheet
        _slot = State(initialValue: initialSlot)
        if let w = initialWeapon { _selected = State(initialValue: w) }
    }

    private var weapon: Blaster {
        if Blaster.exists(selected) { return Blaster.by(selected) }
        return slot == .secondary ? store.secondary : store.blaster
    }

    var body: some View {
        VStack(spacing: 8) {
            if isSheet {
                HStack {
                    Text(L.t("home.armory").uppercased()).font(Theme.display(MenuMetrics.title))
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.12))) }
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("closeSheet")
                }
            }
            // build 28: organised Armory: a side rail (Primary / Secondary / Field kit / Emotes), a lit 3D stage,
            // weapon families with rarity, stat bars, the upgrade track that shows on the weapon, and emotes
            HStack(alignment: .top, spacing: 8) {
                sectionRail
                VStack(spacing: 6) {
                    switch slot {
                    case .kit: fieldKit
                    case .emotes: Armory28Emotes()
                    default:
                        weaponPanel
                        categoryBar
                        strip
                    }
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        // build 25: the Armory never grows taller than the space under the top bar (Field Kit pushed the whole
        // menu, top bar included, off the top of the screen); panels scroll inside instead
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .background(isSheet ? AnyView(ArenaBackdrop()) : AnyView(Color.clear))
        .spendConfirm($spend, balance: store.profile.sparks)
    }

    // MARK: top: showcase + stats

    private var weaponPanel: some View {
        let base = weapon
        var chosen = store.attachments(for: base)
        if let p = preview, p.fits(base) { chosen.removeAll { $0.slot == p.slot }; chosen.append(p) }
        let b = base.modded(chosen)
        let unlocked = store.isUnlocked(b)
        let equippedHere = (slot == .primary ? store.profile.blasterID : store.profile.secondaryID) == b.id
        let tune = store.tune(b.id)
        let shownSkin = previewSkin ?? store.skin(for: b)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // build 29: name, rarity and how it fires sit in their own row ABOVE the stage (build 28 drew them on
                // top of the weapon picture, so long names and the description covered the gun)
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(b.name.uppercased()).font(Theme.display(17)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                            Text(b.rarity.name).font(Theme.body(10, .heavy)).foregroundStyle(b.rarity.color).lineLimit(1).fixedSize()
                            if shownSkin.isPro { ProBadge() }
                        }
                        ArchetypeTag27(blaster: b, showLine: true, oneLine: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("armoryWeaponTitle")
                    Button { inspect.toggle(); Haptics.shared.tap(); SFX.shared.play(.whoosh, volume: 0.4) } label: {
                        Label(inspect ? (L.lang == .ar ? "رجوع" : L.tr("Back")) : (L.lang == .ar ? "تفحّص" : L.tr("Inspect")), systemImage: inspect ? "arrow.uturn.backward" : "eye.fill")
                            .font(Theme.body(11, .heavy)).lineLimit(1).fixedSize().padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                            .overlay(Capsule().strokeBorder(Theme.teal.opacity(0.7)))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("inspectWeapon")
                }
                ZStack {
                    WeaponShowcase(blaster: b, skin: shownSkin, inspect: inspect, live: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(ArmoryStage28(tint: b.rarity.color, accent: Color(hex: GearCatalog.design(b.gearKey)?.accent ?? 0x3DF5FF)))
                        .padding(.bottom, 26)
                        .overlay(alignment: .bottom) { UpgradeTrack28(level: Blaster.level(tune: tune), accent: Color(hex: GearCatalog.design(b.gearKey)?.accent ?? 0x3DF5FF)).padding(.bottom, 2) }
                    // build 29: preview banners float over the top of the stage instead of adding rows (on 16e the
                    // extra rows pushed the strip off the screen)
                    VStack(spacing: 4) {
                        if let p = preview { previewBar(p, base) }
                        if let ps = previewSkin { skinBar(ps, b) }
                        Spacer(minLength: 0)
                    }
                }
                .frame(minHeight: 64)
                .layoutPriority(1)
                attachmentsRow(base)
                skins(for: b)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 6) {
                // build 29: the stats scroll inside the panel and the buttons stay pinned at its foot, so the panel can
                // never grow taller than the screen and push the weapon strip off the bottom (17 Pro Max in build 28)
                // build 30: all six stat rows fit on small phones (iPhone SE cut the Handling row in half): normal
                // spacing when there is room, tight spacing next, scrolling only as a last resort
                ViewThatFits(in: .vertical) {
                    statsBlock30(5, b, tune)
                    statsBlock30(1, b, tune)
                    ScrollView(showsIndicators: false) { statsBlock30(1, b, tune) }.scrollBounceBehavior(.basedOnSize)
                }
                if unlocked {
                    let cost = Blaster.tuneCost(next: tune + 1)
                    Button {
                        // build 19: spending Sparks always asks first (one tap used to spend it straight away)
                        spend = SpendRequest(what: L.lang == .ar ? "تطوير \(b.name) للمستوى \(Blaster.level(tune: tune) + 1)" : L.trf("Upgrade {0} to Lv {1}", "\(b.name)", "\(Blaster.level(tune: tune) + 1)"), cost: cost) {
                            if store.tuneUp(base) { SFX.shared.play(.perk); Haptics.shared.success() } else { Haptics.shared.warning() }
                        }
                    } label: {
                        Text(tune >= Blaster.maxTune ? L.t("loadout.tune.max") : (L.lang == .ar ? "طوّر للمستوى \(Blaster.level(tune: tune) + 1) · ✦\(cost)" : L.trf("Upgrade to Lv {0} · ✦{1}", "\(Blaster.level(tune: tune) + 1)", "\(cost)")))
                            .font(Theme.body(12, .heavy)).frame(maxWidth: .infinity).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.amber.opacity(0.7)))
                            .foregroundStyle(tune >= Blaster.maxTune || store.profile.sparks < cost ? Theme.dim : Theme.amber)
                    }
                    .disabled(tune >= Blaster.maxTune || store.profile.sparks < cost)
                    .accessibilityIdentifier("tune_\(b.id)")
                    Button(equippedHere ? L.t("common.equipped") : L.t("common.equip")) {
                        store.equip(b, secondary: slot == .secondary)
                        Haptics.shared.tap(); SFX.shared.play(.tap)
                    }
                    .buttonStyle(PlayButtonStyle(enabled: !equippedHere))
                    .accessibilityIdentifier("equip_\(b.id)")
                } else {
                    Label(L.f("common.locked", b.unlockLevel), systemImage: "lock.fill").font(Theme.body(13, .heavy)).foregroundStyle(Theme.dim)
                    // build 28: unlock now with Sparks (asks first)
                    let early = Arsenal28.earlyPrice(b)
                    Button {
                        spend = SpendRequest(what: L.lang == .ar ? "فتح \(b.name) هسه" : L.trf("Unlock {0} now", b.name), cost: early) {
                            if store.unlockEarly(b) { SFX.shared.play(.perk); Haptics.shared.success() } else { Haptics.shared.warning() }
                        }
                    } label: {
                        Text(L.lang == .ar ? "افتحه هسه · ✦\(early)" : L.trf("Unlock now · ✦{0}", "\(early)"))
                            .font(Theme.body(12, .heavy)).frame(maxWidth: .infinity).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.amber.opacity(0.16)))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.amber.opacity(0.7)))
                            .foregroundStyle(store.profile.sparks >= early ? Theme.amber : Theme.dim)
                    }
                    .disabled(store.profile.sparks < early)
                    .accessibilityIdentifier("unlockEarly_\(b.id)")
                }
            }
            .padding(10)
            .frame(width: 240)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(MenuPanel())
        }
        .frame(maxHeight: .infinity)
    }

    /// Attachments for this weapon: fit / take off owned ones, buy others with Sparks (needs the weapon level).
    private func attachmentsRow(_ b: Blaster) -> some View {
        let fitted = b.fitted(store.attachments(for: b))
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Attachment.allCases.filter { $0.fits(b) }) { a in
                    let owned = store.ownsAttachment(a, for: b)
                    let on = fitted.contains(a)
                    let builtIn = b.builtIn.contains(a)
                    let lvOK = Blaster.level(tune: store.tune(b.id)) >= a.needsLevel
                    Button {
                        if builtIn { Haptics.shared.tap(); return }
                        if owned { preview = nil; store.toggleAttachment(a, for: b); SFX.shared.play(.tap); Haptics.shared.tap() }
                        else { preview = preview == a ? nil : a; SFX.shared.play(.whoosh, volume: 0.4); Haptics.shared.tap() }
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: a.symbol).font(.system(size: 14, weight: .bold))
                            Text(a.name).font(Theme.body(9, .heavy)).lineLimit(1).minimumScaleFactor(0.65)
                            Text(builtIn ? (L.lang == .ar ? "مدمج" : L.tr("Built-in")) : (owned ? (on ? (L.lang == .ar ? "مركّب" : L.tr("Fitted")) : (L.lang == .ar ? "ركّب" : L.tr("Fit")))
                                 : (lvOK ? "✦\(a.price)" : L.f("common.lv", a.needsLevel))))
                                .font(Theme.body(9, .bold)).foregroundStyle(on ? Theme.teal : (lvOK || owned ? Theme.amber : Theme.dim))
                        }
                        .frame(width: 66).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 5).fill(on ? Theme.teal.opacity(0.2) : Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(preview == a ? Theme.gold : (on ? Theme.teal : Color.white.opacity(0.12)), lineWidth: preview == a ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("att_\(a.rawValue)")
                }
            }
            .padding(.horizontal, 12)   // build 29: the first tile sat under the edge fade ("Glow Damper" cut on the left)
        }
        .frame(height: 50)
        .mask(EdgeFade())
    }

    /// Preview banner: the part is shown on the 3D weapon; buy it or put it back.
    private func previewBar(_ a: Attachment, _ b: Blaster) -> some View {
        let can = store.canBuyAttachment(a, for: b)
        let lvOK = Blaster.level(tune: store.tune(b.id)) >= a.needsLevel
        return HStack(spacing: 10) {
            Image(systemName: "eye.fill").foregroundStyle(Theme.gold)
            Text(L.lang == .ar ? "معاينة: \(a.name)" : L.trf("Preview: {0}", "\(a.name)")).font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1)
            Spacer()
            if !lvOK { Text(L.f("common.lv", a.needsLevel)).font(Theme.body(11, .bold)).foregroundStyle(Theme.dim) }
            Button(L.lang == .ar ? "اشتري ✦\(a.price)" : L.trf("Buy ✦{0}", "\(a.price)")) {
                spend = SpendRequest(what: "\(a.name) · \(b.name)", cost: a.price) {
                    if store.buyAttachment(a, for: b) { preview = nil; SFX.shared.play(.cache); Haptics.shared.success() } else { Haptics.shared.warning() }
                }
            }
            .font(Theme.body(12, .heavy)).foregroundStyle(can ? Color.black : Theme.dim)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(can ? Theme.gold : Color.white.opacity(0.08)))
            .disabled(!can)
            .accessibilityIdentifier("buyPreview")
            Button { preview = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.dim) }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.4)))
    }

    /// Build 28: segmented stat bar (10 cells, lit cells glow in the weapon's rarity colour).
    /// Build 30: the six stat rows (shared by the roomy and tight layouts).
    private func statsBlock30(_ sp: CGFloat, _ b: Blaster, _ tune: Int) -> some View {
                VStack(alignment: .leading, spacing: sp) {
                HStack(spacing: 4) {
                    Text((L.lang == .ar ? "المستوى " : L.tr("LEVEL ")) + "\(Blaster.level(tune: tune))/5").font(Theme.body(11, .heavy)).foregroundStyle(Theme.amber)
                    Spacer()
                    ForEach(1...5, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2).fill(i <= Blaster.level(tune: tune) ? Theme.amber : Color.white.opacity(0.15)).frame(width: 18, height: 6)
                    }
                }
                .accessibilityIdentifier("weaponLevel")
                bar(L.t("stat.damage"), b.statDamage * (1 + 0.06 * Double(tune)), "\(b.damage(tune: tune))\(b.pellets > 1 ? "×\(b.pellets)" : "")")
                bar(L.t("stat.rate"), b.statRate, "\(Int(60 / b.interval)) rpm")
                bar(L.t("stat.range"), b.statRange, "\(Int((b.statRange * 100).rounded()))")
                bar(L.t("stat.reload"), b.statReload, String(format: "%.1fs", b.reload(tune: tune)))
                bar(L.t("stat.mag"), b.statMag, "\(b.mag)")
                bar(L.t("stat.handling"), b.statHandling, "\(Int((b.statHandling * 100).rounded()))")
                }
    }

    private func bar(_ name: String, _ v: Double, _ value: String) -> some View {
        let lit = Int((min(1, max(0, v)) * 10).rounded())
        let c = weapon.rarity.color
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name.uppercased()).font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim)
                Spacer()
                Text(value).font(Theme.num(10.5)).foregroundStyle(.white).environment(\.layoutDirection, .leftToRight)
            }
            HStack(spacing: 2) {
                ForEach(0..<10, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(i < lit ? AnyShapeStyle(LinearGradient(colors: [c, c.opacity(0.7)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.1)))
                        .frame(height: 5)
                        .shadow(color: i < lit ? c.opacity(0.7) : .clear, radius: 2)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .animation(.easeOut(duration: 0.35), value: lit)
        }
    }

    private func skins(for b: Blaster) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(WeaponSkin.unlockOrder) { sk in
                    let owned = store.ownsSkin(sk)
                    let on = (previewSkin ?? store.skin(for: b)).id == sk.id
                    Button {
                        Haptics.shared.tap()
                        if owned {
                            previewSkin = nil
                            store.applySkin(sk, to: b)
                            SFX.shared.play(.perk)
                        } else {
                            previewSkin = previewSkin?.id == sk.id ? nil : sk
                            SFX.shared.play(.whoosh, volume: 0.4)
                        }
                    } label: {
                        VStack(spacing: 2) {
                            ZStack(alignment: .topTrailing) {
                                SkinSwatch(skin: sk)
                                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(sk.isPro ? Color(hex: 0xE2B04A) : (sk.glow.map { Color(hex: $0) } ?? Color.white.opacity(0.15)), lineWidth: sk.isPro || sk.glow != nil ? 2 : 1))
                                    .frame(width: 46, height: 22)
                                    .shimmer(sk.isPro)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay { if !owned && !sk.isPro { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.white) } }
                                if sk.isPro { ProBadge().scaleEffect(0.8).offset(x: 6, y: -6) }
                            }
                            Text(owned ? sk.name : (sk.isPro ? shop.price(sk.product ?? "") : (sk.isPremium ? L.t("store.shop") : (store.level < sk.unlockLevel ? L.f("common.lv", sk.unlockLevel) : "✦\(sk.price)"))))
                                .font(Theme.body(9, .bold)).foregroundStyle(on ? Theme.teal : (sk.isPro ? Color(hex: 0xFFE7A0) : Theme.dim)).lineLimit(1)
                                .frame(maxWidth: 64)
                        }
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 5).strokeBorder(on ? Theme.teal : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("skin_\(sk.id)")
                }
            }
            .padding(.horizontal, 14)
        }
        .frame(height: 46)
        .mask(EdgeFade())
    }

    /// Preview banner for a finish you don't own yet.
    private func skinBar(_ sk: WeaponSkin, _ b: Blaster) -> some View {
        let ar = L.lang == .ar
        let st = FinishState.of(sk, owned: store.ownsSkin(sk), equipped: false, level: store.level)
        return HStack(spacing: 8) {
            Image(systemName: "eye.fill").foregroundStyle(Theme.gold)
            Text(sk.isPro ? (ar ? "طقم برو: \(sk.name) (شكل + طلقة + إصابة + ميدالية)" : L.trf("Pro set: {0} (finish + tracer + hit + charm)", "\(sk.name)")) : (ar ? "معاينة: \(sk.name)" : L.trf("Preview: {0}", "\(sk.name)")))
                .font(Theme.body(11, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            switch st {
            case .buy(let p):
                Button(ar ? "اشتري ✦\(p)" : L.trf("Buy ✦{0}", "\(p)")) {
                    spend = SpendRequest(what: sk.name, cost: p) {
                        if store.buySkin(sk) { store.applySkin(sk, to: b); previewSkin = nil; SFX.shared.play(.cache); Haptics.shared.success() } else { Haptics.shared.warning() }
                    }
                }
                .font(Theme.body(11, .heavy)).foregroundStyle(store.profile.sparks >= p ? Color.black : Theme.dim)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(store.profile.sparks >= p ? Theme.gold : Color.white.opacity(0.08)))
                .disabled(store.profile.sparks < p)
            case .locked(let l):
                Text(L.f("common.locked", l)).font(Theme.body(10, .bold)).foregroundStyle(Theme.dim)
            case .shop:
                if let pr = sk.product {
                    // build 25: premium / Pro finishes cost Sparks (money buys Spark packs only)
                    let price = SparkStore25.price(product: pr)
                    Button((ar ? "اشتري ✦" : L.tr("Buy ✦")) + "\(price)") {
                        spend = SpendRequest(what: sk.name, cost: price) {
                            if store.spendSparks(price, grant: { if !$0.ownedPro.contains(pr) { $0.ownedPro.append(pr) } }) {
                                store.applySkin(sk, to: b); previewSkin = nil; SFX.shared.play(.cache); Haptics.shared.success()
                            } else { Haptics.shared.warning() }
                        }
                    }
                    .disabled(store.profile.sparks < price)
                        .font(Theme.body(11, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color(hex: 0xE2B04A)))
                        .accessibilityIdentifier("buyProSkin")
                }
            default: EmptyView()
            }
            Button { previewSkin = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.dim) }
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.4)))
    }

    // MARK: slot tabs + weapon strip

    /// Build 28: vertical section rail.
    private var sectionRail: some View {
        VStack(spacing: 6) {
            ForEach(Slot.allCases, id: \.self) { s in
                Button {
                    slot = s
                    if s == .primary || s == .secondary { selected = s == .secondary ? store.profile.secondaryID : store.profile.blasterID }
                    Haptics.shared.tap()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: railSymbol(s)).font(.system(size: 16, weight: .bold))
                        Text(railName(s)).font(Theme.body(8.5, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(width: 66, height: 50)
                    .background(RoundedRectangle(cornerRadius: 6).fill(slot == s ? Theme.teal : Color.white.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(slot == s ? Color.white.opacity(0.6) : Color.white.opacity(0.08)))
                    .foregroundStyle(slot == s ? .black : .white)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("slot_\(s.rawValue)")
            }
            Spacer(minLength: 4)
            VStack(spacing: 1) {
                Image(systemName: "sparkles").font(.system(size: 12, weight: .bold))
                Text("\(store.profile.sparks)").font(Theme.num(11)).lineLimit(1).minimumScaleFactor(0.5)
            }
            .foregroundStyle(Theme.amber)
            .frame(width: 66, height: 40)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.3)))
            .accessibilityIdentifier("armorySparks")
        }
        .frame(width: 66)
    }

    private func railSymbol(_ s: Slot) -> String {
        switch s {
        case .primary: return "1.circle.fill"
        case .secondary: return "2.circle.fill"
        case .kit: return "shippingbox.fill"
        case .emotes: return "face.smiling.inverse"
        }
    }

    private func railName(_ s: Slot) -> String {
        if s == .emotes { return L.lang == .ar ? "حركات" : L.tr("Emotes") }
        return L.t("armory.\(s.rawValue)")
    }

    /// Build 28: weapon families (counts in each).
    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ArmoryCat28.allCases) { c in
                    let n = ArmoryCat28.list(c).count
                    Button {
                        cat = c; stripPos = 0; Haptics.shared.tap()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: c.symbol).font(.system(size: 10, weight: .bold))
                            Text(c.name).font(Theme.body(10.5, .heavy))
                            Text("\(n)").font(Theme.num(9)).opacity(0.7)
                        }
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(cat == c ? Theme.cyan.opacity(0.9) : Color.white.opacity(0.08)))
                        .foregroundStyle(cat == c ? .black : .white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cat_\(c.rawValue)")
                }
            }
        }
        .frame(height: 26)
    }

    /// Build 21: the weapon strip shows only whole tiles (the last one used to be cut at the edge, e.g. SHIMAS),
    /// snaps tile by tile, and has page arrows that dim at the ends. Works the same way in Arabic (mirrored).
    private var strip: some View {
        GeometryReader { g in
            let all = ArmoryCat28.list(cat)
            let gap: CGFloat = 8, arrow: CGFloat = 26
            let avail = max(200, g.size.width - arrow * 2 - 8)
            let n = max(3, Int((avail + gap) / (96 + gap)))
            let w = (avail - gap * CGFloat(n - 1)) / CGFloat(n)
            let first = stripPos ?? 0
            let maxFirst = max(0, all.count - n)
            HStack(spacing: 4) {
                stripArrow("chevron.backward", enabled: first > 0) { withAnimation(.easeOut(duration: 0.25)) { stripPos = max(0, first - n) } }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: gap) {
                        ForEach(Array(all.enumerated()), id: \.offset) { i, b in
                            weaponTile(b, width: w).id(i)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $stripPos, anchor: .leading)
                .frame(width: avail)
                stripArrow("chevron.forward", enabled: first < maxFirst) { withAnimation(.easeOut(duration: 0.25)) { stripPos = min(maxFirst, first + n) } }
            }
            .frame(width: g.size.width, height: 66)
        }
        .frame(height: 66)
        .accessibilityIdentifier("weaponStrip")
    }

    private func stripArrow(_ symbol: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: { if enabled { Haptics.shared.tap(); action() } }) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.25))
                .frame(width: 26, height: 62)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(enabled ? 0.1 : 0.03)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(symbol == "chevron.forward" ? "stripNext" : "stripPrev")
    }

    private func weaponTile(_ b: Blaster, width: CGFloat) -> some View {
        let unlocked = store.isUnlocked(b)
        let isSel = weapon.id == b.id
        let eqP = store.profile.blasterID == b.id, eqS = store.profile.secondaryID == b.id
        return Button { selected = b.id; preview = nil; previewSkin = nil; Haptics.shared.tap() } label: {
            VStack(alignment: .leading, spacing: 2) {
                WeaponThumb(model: b.gearKey, height: 30).frame(maxWidth: .infinity).opacity(unlocked ? 1 : 0.35)
                HStack(spacing: 3) {
                    Text(b.name.uppercased()).font(Theme.display(9)).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    if !unlocked { Image(systemName: "lock.fill").font(.system(size: 8)) }
                    if eqP { Text("1").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.lime) }
                    if eqS { Text("2").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.cyan) }
                }
                .foregroundStyle(.white)
                // build 27: the archetype under every name (no two weapons are the same kind)
                Text(b.archLabel).font(Theme.body(7.5, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(Color(hex: GearCatalog.design(b.gearKey)?.accent ?? 0x3DF5FF))
            }
            .padding(5)
            .frame(width: width, height: 62)
            .background(RoundedRectangle(cornerRadius: 5).fill(LinearGradient(colors: [b.rarity.color.opacity(0.32), Color(hex: 0x141A33)], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(isSel ? Color.white : b.rarity.color.opacity(0.6), lineWidth: isSel ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weapon_\(b.id)")
    }

    // MARK: gadgets (build 25)

    private func gadgetRow(_ g: Gadget) -> some View {
        let owned = store.ownsGadget(g)
        let on = owned && store.gadget == g
        let lvl = GadgetRules.unlockLevel(g)
        let locked = !owned && store.level < lvl
        let price = GadgetRules.price(g)
        let ar = L.lang == .ar
        return Button {
            Haptics.shared.tap()
            if owned { store.equipGadget(g) }
            else if !locked {
                spend = SpendRequest(what: g.name, cost: price) { if store.buyGadget(g) { Haptics.shared.success() } }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: g.symbol).font(.title3).foregroundStyle(Color(hex: g.hex).opacity(owned ? 1 : 0.5)).frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(g.name).font(Theme.body(14, .heavy)).foregroundStyle(.white)
                    Text(g.detail).font(Theme.body(11, .medium)).foregroundStyle(Theme.dim).lineLimit(2).minimumScaleFactor(0.85)
                    Text((ar ? "شحنات: " : L.tr("Charges: ")) + "\(GadgetRules.charges(g))").font(Theme.body(10, .semibold)).foregroundStyle(Theme.dim)
                }
                Spacer()
                if owned {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Theme.lime : Theme.dim)
                } else if locked {
                    Label(L.f("common.locked", lvl), systemImage: "lock.fill").font(Theme.body(11, .heavy)).foregroundStyle(Theme.dim).labelStyle(.titleAndIcon)
                } else {
                    Text("✦\(price)").font(Theme.body(13, .heavy)).foregroundStyle(Theme.amber)
                }
            }
            .padding(9)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(on ? 0.1 : 0.04)))
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityIdentifier("gadget_\(g.rawValue)")
    }

    // MARK: field kit (power cores) + tracer colour

    private var fieldKit: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L.t("loadout.cores")).font(Theme.title(16))
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(PowerCore.allCases) { c in
                            let unlocked = store.isUnlocked(c)
                            let on = store.profile.cores.contains(c)
                            Button { Haptics.shared.tap(); store.toggleCore(c) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: c.symbol).font(.title3).foregroundStyle(on ? Theme.lime : Theme.dim).frame(width: 28)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.name).font(Theme.body(14, .heavy)).foregroundStyle(.white)
                                        Text(unlocked ? c.detail : L.f("common.locked", c.unlockLevel)).font(Theme.body(11, .medium)).foregroundStyle(Theme.dim)
                                    }
                                    Spacer()
                                    Image(systemName: unlocked ? (on ? "checkmark.circle.fill" : "circle") : "lock.fill").foregroundStyle(on ? Theme.lime : Theme.dim)
                                }
                                .padding(9)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(on ? 0.1 : 0.04)))
                            }
                            .buttonStyle(.plain)
                            .disabled(!unlocked)
                            .accessibilityIdentifier("core_\(c.rawValue)")
                        }
                        // build 25: gadgets (one is carried into robot / drone matches)
                        Text(L.lang == .ar ? "الأدوات" : L.tr("Gadgets")).font(Theme.title(16))
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                        Text(L.lang == .ar ? "وحدة تنشال للمباراة، بشحنات قليلة. ضوء بس، بدون دم. بأوضاع الروبوتات والدرونات." :
                                L.tr("One goes into each robot / drone match with a few charges. Light effects only."))
                            .font(Theme.body(11, .medium)).foregroundStyle(Theme.dim)
                            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        ForEach(Gadget.allCases) { g in gadgetRow(g) }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MenuPanel())
            VStack(alignment: .leading, spacing: 8) {
                Text(L.t("loadout.colors")).font(Theme.title(16))
                // build 25: distinct swatches only (near-identical colours removed), scrolling inside the panel
                ScrollView(showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                    ForEach(TracerSwatches.distinct(BeamColor.all + ProCatalog.tracers.filter { store.ownsColor($0.id) }, keep: store.profile.colorID)) { c in
                        let owned = store.ownsColor(c.id)
                        Button { store.selectColor(c.id); Haptics.shared.tap() } label: {
                            ZStack {
                                Circle().fill(c.color.opacity(owned ? 1 : 0.25)).frame(width: 32, height: 32)
                                if !owned { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.white) }
                                if store.profile.colorID == c.id { Circle().strokeBorder(.white, lineWidth: 3).frame(width: 40, height: 40) }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(!owned)
                        .accessibilityIdentifier("tracer_\(c.id)")
                    }
                }
                .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)
                Text(L.t("armory.colors.hint")).font(Theme.body(11)).foregroundStyle(Theme.dim)
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(width: 280)
            .frame(maxHeight: .infinity)
            .background(MenuPanel())
        }
        .frame(maxHeight: .infinity)
    }
}
