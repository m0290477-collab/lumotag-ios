import SwiftUI

// MARK: - D6 Armory

struct ArmoryView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var index = 0
    @State private var skin = "factory"

    private var weapon: Weapon { Catalog.weapons[index] }

    var body: some View {
        let p = store.profile
        GeometryReader { g in
            let map = ArtMap(size: g.size)
            ZStack {
                Backdrop(name: "bg_armory")
                    .overlay(weapon.rarity.color.opacity(weapon.rarity == .legendary ? 0 : 0.55).blendMode(.color).ignoresSafeArea())
                    .overlay(Color.black.opacity(0.12).ignoresSafeArea())
                Embers(tint: weapon.rarity.color, smoke: false)
                WeaponHero(weapon: weapon.id, skin: skin, glow: weapon.rarity.color)
                    .frame(width: g.size.width * 0.44, height: g.size.height * 0.46)
                    .id(weapon.id + skin)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .position(x: map.point(688, 0).x, y: min(map.point(688, 420).y, g.size.height * 0.56))
                // weapon switch arrows
                HStack {
                    arrow(-1)
                    Spacer()
                    arrow(1)
                }
                .frame(width: g.size.width * 0.52)
                .position(x: g.size.width * 0.5, y: g.size.height * 0.55)
                .environment(\.layoutDirection, .leftToRight)
                VStack(spacing: 6) {
                    Text(weapon.name).font(Theme.title(min(50, g.size.width * 0.05))).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 6)
                    Text(weapon.rarity.title).font(Theme.label(15, .bold)).foregroundStyle(weapon.rarity.color)
                        .padding(.horizontal, 18).padding(.vertical, 4)
                        .background(Hex(cut: 7).fill(Color.black.opacity(0.55)))
                        .overlay(Hex(cut: 7).stroke(weapon.rarity.color, lineWidth: 1.2))
                    HStack(spacing: 6) {
                        ForEach(Catalog.weapons.indices, id: \.self) { i in
                            Capsule().fill(i == index ? weapon.rarity.color : Color.white.opacity(0.3)).frame(width: i == index ? 18 : 7, height: 7)
                        }
                    }
                }
                .position(x: g.size.width / 2, y: g.size.height * 0.17)
                VStack {
                    HStack(alignment: .top) {
                        BackButton(title: T("ARMORY", "الأسلحة")) { app.go(.home) }
                        Spacer()
                        CurrencyChip(amount: p.sparks)
                    }
                    Spacer()
                }
                .padding(.horizontal, 22).padding(.top, 12)
                // stats (leading)
                GlassPanel(tint: Theme.teal) {
                    VStack(alignment: .leading, spacing: 12) {
                        StatBar(label: T("Power", "القوة"), value: weapon.power, tint: weapon.rarity.color)
                        StatBar(label: T("Speed", "السرعة"), value: weapon.speed, tint: weapon.rarity.color)
                        StatBar(label: T("Range", "المدى"), value: weapon.range, tint: weapon.rarity.color)
                    }
                    .frame(width: min(230, g.size.width * 0.22))
                }
                .position(x: 30 + min(230, g.size.width * 0.22) / 2 + 14, y: g.size.height * 0.52)
                // skins (trailing) + action
                VStack(spacing: 12) {
                    GlassPanel(tint: Theme.teal) {
                        VStack(spacing: 8) {
                            Text(T("SKINS", "الأشكال")).font(Theme.title(22)).foregroundStyle(Theme.text)
                            ScrollView(.vertical, showsIndicators: false) {
                                LazyVGrid(columns: [GridItem(.fixed(96), spacing: 8), GridItem(.fixed(96), spacing: 8)], spacing: 8) {
                                    ForEach(Catalog.skins) { s in
                                        SkinCell(weapon: weapon.id, skin: s, owned: p.owns(skin: s.id, of: weapon.id), selected: s.id == skin)
                                            .onTapGesture { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.2)) { skin = s.id } }
                                    }
                                }
                            }
                            .frame(height: max(150, g.size.height * 0.44))
                        }
                        .frame(width: 200)
                    }
                    action(p)
                }
                .position(x: g.size.width - 30 - 114, y: g.size.height * 0.58)
            }
        }
        .onAppear {
            index = Catalog.weapons.firstIndex { $0.id == store.profile.equippedWeapon.id } ?? 0
            skin = store.profile.equippedSkin
        }
        .accessibilityIdentifier("screen.armory")
    }

    private func arrow(_ d: Int) -> some View {
        Button {
            Haptics.shared.tick()
            withAnimation(.spring(duration: 0.35)) {
                index = (index + d + Catalog.weapons.count) % Catalog.weapons.count
                skin = store.profile.skin(for: weapon.id)
            }
        } label: {
            Image(systemName: d < 0 ? "chevron.left" : "chevron.right").font(.system(size: 26, weight: .bold)).foregroundStyle(.white.opacity(0.85))
                .frame(width: 44, height: 64).background(Plate(cut: 8).fill(Color.black.opacity(0.35)))
        }
        .buttonStyle(PressScale())
    }

    @ViewBuilder private func action(_ p: Profile) -> some View {
        let w = weapon
        if !p.owns(weapon: w.id) {
            PriceButton(title: T("UNLOCK", "افتح"), price: w.price, afford: p.sparks >= w.price) {
                if store.buyWeapon(w.id) { Haptics.shared.reward(); SFX.shared.play("spin_win", volume: 0.6); skin = w.defaultSkin; store.equip(w.id, skin: w.defaultSkin) }
                else { app.say(T("You need more Sparks.", "تحتاج شرارات أكثر.")) }
            }
        } else if !p.owns(skin: skin, of: w.id) {
            let s = Catalog.skin(skin)
            PriceButton(title: T("BUY", "اشترِ"), price: s.price, afford: p.sparks >= s.price) {
                if store.buySkin(skin, for: w.id) { Haptics.shared.reward(); store.equip(w.id, skin: skin) }
                else { app.say(T("You need more Sparks.", "تحتاج شرارات أكثر.")) }
            }
        } else if p.equippedWeapon.id == w.id && p.equippedSkin == skin {
            AmberButton(title: T("EQUIPPED", "مجهّز"), height: 56, minWidth: 228, enabled: false) {}
        } else {
            AmberButton(title: T("EQUIP", "جهّز"), height: 56, minWidth: 228) {
                store.equip(w.id, skin: skin)
                SFX.shared.play("foley_charge", volume: 0.7)
            }
            .accessibilityIdentifier("armory.equip")
        }
    }
}

struct PriceButton: View {
    let title: String
    let price: Int
    let afford: Bool
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 8) {
                Text(title).font(Theme.title(24))
                CrystalIcon(size: 22)
                Text(price.grouped).font(Theme.number(20))
            }
            .foregroundStyle(afford ? .white : Theme.dim)
            .frame(minWidth: 228, minHeight: 56)
            .background(Hex(cut: 12).fill(LinearGradient(colors: afford ? [Color(hex: 0xF2A23A), Color(hex: 0xB85E12)] : [Color(hex: 0x3A3F44), Color(hex: 0x24282C)], startPoint: .top, endPoint: .bottom)))
            .overlay(Hex(cut: 12).stroke(afford ? Theme.amberHot : Theme.dim.opacity(0.4), lineWidth: 2))
            .environment(\.layoutDirection, .leftToRight)
        }
        .buttonStyle(PressScale())
    }
}

struct StatBar: View {
    let label: String
    let value: Int
    let tint: Color
    @State private var shown: Double = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label).font(Theme.label(17, .medium)).foregroundStyle(Theme.text)
                Spacer()
                Text("\(value)").font(Theme.number(17)).foregroundStyle(Theme.amberHot)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.12))
                    HStack(spacing: 2) {
                        ForEach(0..<10, id: \.self) { i in
                            Rectangle().fill(Double(i) < shown / 10 ? tint : Color.clear).frame(width: (g.size.width - 18) / 10)
                        }
                    }
                }
            }
            .frame(height: 9)
            .environment(\.layoutDirection, .leftToRight)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { shown = Double(value) } }
        .onChange(of: value) { _, v in withAnimation(.easeOut(duration: 0.4)) { shown = Double(v) } }
    }
}

struct SkinCell: View {
    let weapon: String
    let skin: Skin
    let owned: Bool
    let selected: Bool
    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.05))
            Art.image(Art.thumb(weapon, skin.id)).resizable().scaledToFit().padding(6)
                .opacity(owned ? 1 : 0.75)
            if !owned {
                HStack(spacing: 3) {
                    Image(systemName: "lock.fill").font(.system(size: 9))
                    CrystalIcon(size: 12)
                    Text(skin.price.grouped).font(Theme.label(10, .bold))
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.6)))
                .padding(4)
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .frame(width: 96, height: 76)
        .overlay(Rectangle().stroke(selected ? Theme.amberHot : Theme.steel.opacity(0.25), lineWidth: selected ? 2.5 : 1))
        .shadow(color: selected ? Theme.amber.opacity(0.6) : .clear, radius: 8)
        .accessibilityIdentifier("skin." + skin.id)
    }
}

// MARK: - D7 Store

struct StoreView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @ObservedObject private var shop = Shop.shared
    @State private var appear = false

    var body: some View {
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_store")
                Embers(smoke: false)
                VStack(spacing: 10) {
                    HStack(alignment: .top) {
                        BackButton(title: T("STORE", "المتجر")) { app.go(.home) }
                        Spacer()
                        CurrencyChip(amount: store.profile.sparks)
                    }
                    Spacer(minLength: 0)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 26) {
                            ForEach(Array(SparkPacks.all.enumerated()), id: \.offset) { i, pack in
                                PackCard(id: pack.id, sparks: pack.sparks, price: shop.price(pack.id), best: pack.id == SparkPacks.bestID,
                                         busy: shop.buying == pack.id, height: min(300, g.size.height * 0.62)) {
                                    Task { await shop.buy(pack.id) }
                                }
                                .opacity(appear ? 1 : 0)
                                .offset(y: appear ? 0 : 24)
                                .animation(.spring(duration: 0.5).delay(Double(i) * 0.04), value: appear)
                            }
                        }
                        .padding(.horizontal, max(20, g.size.width * 0.1))
                        .padding(.vertical, 18)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    Text(T("Sparks unlock weapons and skins. Everything can also be earned by playing.", "الشرارات تفتح الأسلحة والأشكال. وكل شي تكدر تحصله باللعب هم."))
                        .font(Theme.label(12)).foregroundStyle(Theme.dim)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            }
        }
        .onAppear { appear = true; Task { await shop.load() } }
        .onChange(of: shop.message) { _, m in if let m { app.say(m); shop.message = nil } }
        .accessibilityIdentifier("screen.store")
    }
}

struct PackCard: View {
    let id: String
    let sparks: Int
    let price: String
    let best: Bool
    let busy: Bool
    let height: CGFloat
    let buy: () -> Void
    var body: some View {
        let w = height * 0.66
        VStack(spacing: 14) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    HStack(spacing: 5) {
                        Text(sparks.grouped).font(.system(size: w * 0.15, weight: .heavy).width(.condensed)).foregroundStyle(Theme.amberHot)
                    }
                    .padding(.top, 12)
                    Art.image(SparkPacks.art(id)).resizable().scaledToFit()
                        .padding(.horizontal, 10)
                        .saturation(1.1)
                        .shadow(color: Theme.amber.opacity(best ? 0.6 : 0.3), radius: best ? 18 : 8)
                }
                .frame(width: w, height: height * 0.78)
                .background(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true).fill(Color(hex: 0x14181C, alpha: 0.92)))
                .overlay(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true)
                    .stroke(best ? Theme.amberHot : Theme.steel.opacity(0.55), lineWidth: best ? 3 : 2))
                .shadow(color: best ? Theme.amber.opacity(0.55) : .clear, radius: 16)
                if best {
                    Text(T("BEST", "الأفضل")).font(Theme.label(13, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 18).padding(.vertical, 3)
                        .background(Rectangle().fill(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom)))
                        .rotationEffect(.degrees(-45))
                        .offset(x: -14, y: 14)
                }
            }
            Button(action: { Haptics.shared.ui(); buy() }) {
                Group {
                    if busy { ProgressView().tint(.white) } else { Text(price).font(Theme.number(20)).foregroundStyle(.white) }
                }
                .frame(width: w * 0.92, height: 42)
                .background(Hex(cut: 10).fill(LinearGradient(colors: [Color(hex: 0xC97A28), Color(hex: 0x7A3E0E)], startPoint: .top, endPoint: .bottom)))
                .overlay(Hex(cut: 10).stroke(Theme.amberHot, lineWidth: 1.5))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("pack." + id)
        }
    }
}
