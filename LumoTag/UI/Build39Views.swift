import SwiftUI
import UIKit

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
            // b47: players at the door wait for the host's answer
            if net.isHost, let j = net.pending.first {
                VStack {
                    HStack(spacing: 10) {
                        Image(systemName: "person.crop.circle.badge.questionmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.amberHot)
                        Text(T("\(j.name) wants to join", "\(j.name) يريد يدخل")).font(Theme.label(13, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 6)
                        GlassButton(title: T("No", "لا"), tint: Theme.steel, height: 34) { net.answer(j, allow: false) }.frame(width: 70)
                            .accessibilityIdentifier("lobby.decline")
                        AmberButton(title: T("LET IN", "دخّله"), height: 34, minWidth: 100) { net.answer(j, allow: true) }
                            .accessibilityIdentifier("lobby.letIn")
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Plate(cut: 8).fill(Color.black.opacity(0.85)))
                    .overlay(Plate(cut: 8).stroke(Theme.amberHot.opacity(0.7), lineWidth: 1))
                    .frame(maxWidth: 520)
                    Spacer()
                }
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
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
