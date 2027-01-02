import SwiftUI
import UIKit
import simd

/// Build 47: Galaxy Play menus, play screen and shared pieces (was Galaxy43Views + GalaxyShared43).

// MARK: - ===== from Galaxy43Views.swift =====

// MARK: - Galaxy Play screens (build 43, owner spec: 13 screens)
//
// 1 main menu · 2 mission select · 3 galaxy select · 4 ship select (hangar) · 5 weapon customise · 6 gameplay ·
// 7 pause · 8 victory · 9 defeat · 10 rewards · 11 upgrade · 12 achievements · 13 settings.
// Menus live in Galaxy43Hub (Screen.galaxy); a run is Screen.match(<galaxy mode>) with app.galaxyConfig.

enum GalaxyPage43: Equatable {
    case menu, galaxies(GalaxyMode43), missions(World43), ships, weapons, upgrades, achievements, settings
}

/// Galaxy Play palette and small parts.
enum G43 {
    static let bg = Color(hex: 0x05070D)
    static let panel = Color(hex: 0x0E141C)
    static let line = Color(hex: 0x3A5068)
    static let gold = Color(hex: 0xE2B85A)
    static let cyan = Color(hex: 0x6FD3FF)
    static func title(_ s: CGFloat) -> Font { .system(size: s, weight: .black).width(.expanded) }
}

struct CreditsChip43: View {
    let amount: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "seal.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(G43.gold)
            Text(amount.grouped).font(Theme.number(17)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.6)))
        .overlay(Plate(cut: 8).stroke(G43.gold.opacity(0.45), lineWidth: 1))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("galaxy.credits")
    }
}

/// Deep-space backdrop for the Galaxy menus (the galaxy's own panorama, darkened, slow drift).
struct SpaceBackdrop43: View {
    var world: World43 = .tigris
    var body: some View {
        GeometryReader { g in
            ZStack {
                G43.bg
                if let img = Art.ui(world.view) ?? Art.ui(world.sky) {
                    Image(uiImage: img).resizable().interpolation(.high).scaledToFill()
                        .frame(width: g.size.width * 1.6, height: g.size.height * 1.2)
                        .frame(width: g.size.width, height: g.size.height).clipped()
                        .opacity(0.55)
                }
                LinearGradient(colors: [Color.black.opacity(0.75), .clear, Color.black.opacity(0.8)], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, Color.black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct TopBar43: View {
    let title: String
    let credits: Int
    let back: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button(action: { Haptics.shared.ui(); back() }) {
                Image(systemName: L.isRTL ? "chevron.right" : "chevron.left").font(.system(size: 18, weight: .heavy)).foregroundStyle(G43.gold)
                    .frame(width: 46, height: 38).background(Plate(cut: 8).fill(Color.black.opacity(0.55)))
                    .overlay(Plate(cut: 8).stroke(G43.line, lineWidth: 1))
            }
            .accessibilityIdentifier("galaxy.back")
            Text(title).font(G43.title(20)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 8)
            CreditsChip43(amount: credits)
        }
    }
}

struct Stat43: View {
    let label: String
    let value: Double
    var tint: Color = G43.cyan
    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(Theme.label(10, .bold)).foregroundStyle(Theme.dim).frame(width: 64, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                GeometryReader { g in Capsule().fill(tint).frame(width: max(3, g.size.width * CGFloat(min(1, max(0, value))))) }
            }
            .frame(height: 5)
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

// MARK: hub (menus)

struct Galaxy43Hub: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State var page: GalaxyPage43 = .menu
    @State private var note: String?

    init(page: GalaxyPage43 = .menu) { _page = State(initialValue: page) }

    var x: Extras43 { store.profile.x43 }

    var body: some View {
        GeometryReader { g0 in
            // b45 (iPad: Galaxy menus were drawn small): on iPad the pages are laid out at a phone-like size and the
            // whole page is scaled up to fill the screen (same PadMenuScale factor the play view uses)
            let k: CGFloat = Device41.pad ? PadMenuScale.factor(g0.size) : 1
            let gs = CGSize(width: g0.size.width / k, height: g0.size.height / k)
            ZStack {
                SpaceBackdrop43(world: backdropWorld)
                Group {
                    switch page {
                    case .menu: menu(gs)
                    case .galaxies(let m): galaxies(m, gs)
                    case .missions(let w): missions(w, gs)
                    case .ships: Hangar43(back: { go(.menu) })
                    case .weapons: Weapons43(back: { go(.menu) })
                    case .upgrades: Upgrades43(back: { go(.menu) })
                    case .achievements: Achievements43(back: { go(.menu) })
                    case .settings: GalaxySettings43(back: { go(.menu) }, tall: gs.width / max(1, gs.height) < 1.6)
                    }
                }
                // b44 iPad fix: on a tall (4:3) screen the pages keep a phone-like shape and sit centred
                .frame(maxWidth: .infinity, maxHeight: min(gs.height, max(360, gs.width * 0.56)))
                .padding(.horizontal, 20).padding(.vertical, 10)
                .frame(width: gs.width, height: gs.height)
                .scaleEffect(k)
                .frame(width: g0.size.width, height: g0.size.height)
                if let n = note {
                    VStack { Spacer(); Text(n).font(Theme.label(13, .bold)).foregroundStyle(Theme.text).padding(10).background(Capsule().fill(Color.black.opacity(0.75))).padding(.bottom, 14) }
                        .transition(.opacity).allowsHitTesting(false)
                }
            }
        }
        .onAppear {
            store.update { $0.x43.rollDaily() }
            if let p = app.galaxyPage { page = p; app.galaxyPage = nil }
        }
        .accessibilityIdentifier("screen.galaxyHub")
    }

    private var backdropWorld: World43 {
        switch page {
        case .missions(let w): return w
        default: return World43.allCases.last { x.unlocked($0) } ?? .tigris
        }
    }

    private func go(_ p: GalaxyPage43) { withAnimation(.easeOut(duration: 0.2)) { page = p } }
    private func say(_ s: String) {
        withAnimation { note = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { withAnimation { if note == s { note = nil } } }
    }

    // MARK: 1 main menu

    private func menu(_ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: T("GALAXY PLAY", "لعب المجرة"), credits: x.credits) { app.go(.modes) }
            HStack(alignment: .top, spacing: 14) {
                shipPanel(size)
                    .frame(width: min(300, size.width * 0.34))
                VStack(spacing: 8) {
                    let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                    LazyVGrid(columns: cols, spacing: 8) {
                        ForEach(GalaxyMode43.allCases) { m in
                            modeCard(m, height: max(64, min(118, (size.height - 150) / 2)))
                        }
                    }
                    daily
                }
            }
        }
    }

    private func shipPanel(_ size: CGSize) -> some View {
        let s = x.selectedShip
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RadialGradient(colors: [Color(hex: s.glowHex).opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: 140)
                if let img = Art.ui(s.portrait) { Image(uiImage: img).resizable().scaledToFit() }
                else { Image(systemName: "airplane").font(.system(size: 60)).foregroundStyle(Theme.dim) }
            }
            .frame(height: max(70, min(150, size.height * 0.3)))
            Text(s.title.uppercased()).font(G43.title(17)).foregroundStyle(Theme.text).lineLimit(1)
            Text(x.selectedWeapon.title).font(Theme.label(11, .semibold)).foregroundStyle(G43.cyan).lineLimit(1)
            HStack(spacing: 6) {
                menuButton(T("HANGAR", "الحظيرة"), "airplane.circle.fill") { go(.ships) }
                menuButton(T("WEAPONS", "الأسلحة"), "bolt.circle.fill") { go(.weapons) }
            }
            HStack(spacing: 6) {
                menuButton(T("UPGRADES", "التطوير"), "arrow.up.circle.fill") { go(.upgrades) }
                menuButton(T("AWARDS", "الإنجازات"), "rosette") { go(.achievements) }
            }
            menuButton(T("SETTINGS", "الإعدادات"), "gearshape.fill") { go(.settings) }
        }
        .padding(10)
        .background(Plate(cut: 12).fill(Color.black.opacity(0.5)))
        .overlay(Plate(cut: 12).stroke(G43.line, lineWidth: 1))
    }

    private func menuButton(_ t: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(G43.gold)
                Text(t).font(Theme.label(11, .heavy)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(Plate(cut: 6).fill(G43.panel.opacity(0.9)))
            .overlay(Plate(cut: 6).stroke(G43.line, lineWidth: 1))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("galaxy.menu." + icon)
    }

    private func modeCard(_ m: GalaxyMode43, height: CGFloat) -> some View {
        Button(action: {
            Haptics.shared.ui()
            go(.galaxies(m))
        }) {
            ZStack(alignment: .bottomLeading) {
                if let img = Art.ui(m.poster) {
                    Image(uiImage: img).resizable().scaledToFill().frame(height: height).frame(maxWidth: .infinity).clipped()
                } else { m.tint.opacity(0.25) }
                LinearGradient(colors: [.clear, Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: m.symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(m.tint)
                        Text(m.title).font(G43.title(14)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    Text(best(m)).font(Theme.label(10, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(8)
            }
            .frame(height: height)
            .clipShape(Plate(cut: 10))
            .overlay(Plate(cut: 10).stroke(m.tint.opacity(0.7), lineWidth: 1.2))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("galaxy.mode." + m.rawValue)
    }

    private func best(_ m: GalaxyMode43) -> String {
        switch m {
        case .survival: return x.bestWave > 0 ? T("BEST WAVE \(x.bestWave)", "أفضل موجة \(x.bestWave)") : m.line
        case .mission: return T("\(Mission43.all.filter { x.cleared($0) }.count)/30 cleared · \(x.totalStars)★", "\(Mission43.all.filter { x.cleared($0) }.count)/٣٠ مخلّصة · \(x.totalStars)★")
        case .boss: return T("\(x.bosses.count)/5 bosses down", "\(x.bosses.count)/٥ زعماء طاحوا")
        case .endless: return x.endlessBest > 0 ? T("BEST ", "الأفضل ") + x.endlessBest.grouped : m.line
        }
    }

    private var daily: some View {
        HStack(spacing: 6) {
            Image(systemName: "calendar").font(.system(size: 12, weight: .bold)).foregroundStyle(G43.gold)
            ForEach(Daily43.today(), id: \.key) { t in
                let have = x.daily[t.key] ?? 0
                let done = have >= t.target
                let claimed = x.dailyClaimed.contains(t.key)
                Button {
                    var ok = false
                    store.update { ok = $0.x43.claimDaily(t) }
                    if ok { Haptics.shared.reward(); say(T("+\(t.reward) credits", "+\(t.reward) رصيد")) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(Theme.label(9, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        Text(claimed ? T("CLAIMED", "مستلمة") : (done ? T("CLAIM +\(t.reward)", "استلم +\(t.reward)") : "\(min(have, t.target).grouped)/\(t.target.grouped)"))
                            .font(Theme.label(9, .heavy)).foregroundStyle(done && !claimed ? G43.gold : Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(.horizontal, 6).padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Plate(cut: 5).fill(Color.black.opacity(0.55)))
                    .overlay(Plate(cut: 5).stroke(done && !claimed ? G43.gold : G43.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(!done || claimed)
            }
        }
    }

    // MARK: 3 galaxy select (also the Boss Battle picker)

    private func galaxies(_ m: GalaxyMode43, _ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: m.title + " · " + T("GALAXY", "المجرة"), credits: x.credits) { go(.menu) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(World43.allCases) { w in galaxyCard(w, m, size) }
                }
                .padding(.vertical, 4)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func galaxyCard(_ w: World43, _ m: GalaxyMode43, _ size: CGSize) -> some View {
        let open = m == .boss ? x.unlocked(w.boss) : x.unlocked(w)
        let h = max(150, size.height - 80)
        let cw = min(230, max(150, (size.width - 80) / 3.2))
        return Button {
            Haptics.shared.ui()
            guard open else { say(m == .boss ? T("Reach this boss in Missions first.", "وصل لهذا الزعيم بالمهمات أول.") : w.unlockRule); return }
            switch m {
            case .mission: go(.missions(w))
            case .boss: launch(.make(.boss, world: w, boss: w.boss, x: x, level: store.profile.level))
            default: launch(.make(m, world: w, x: x, level: store.profile.level))
            }
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let img = Art.ui("world45_\(w.rawValue)") ?? Art.ui("world43_\(w.rawValue)") ?? Art.ui(w.view) {
                    Image(uiImage: img).resizable().scaledToFill().frame(width: cw, height: h).clipped()
                }
                if m == .boss, let bi = Art.ui("boss43p_\(w.boss.rawValue)") {
                    Image(uiImage: bi).resizable().scaledToFit().frame(width: cw * 0.95).padding(.bottom, h * 0.3)
                }
                LinearGradient(colors: [.clear, Color.black.opacity(0.9)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 3) {
                    Text(m == .boss ? w.boss.title : w.title).font(G43.title(15)).foregroundStyle(w.color).lineLimit(2).minimumScaleFactor(0.6)
                    Text(m == .boss ? w.boss.line : w.line).font(Theme.label(10)).foregroundStyle(Theme.text).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    if m == .mission {
                        let ms = Mission43.of(w)
                        Text("\(ms.filter { x.cleared($0) }.count)/6 · \(ms.reduce(0) { $0 + (x.stars[$1.id] ?? 0) })★").font(Theme.label(10, .heavy)).foregroundStyle(G43.gold)
                    } else if m == .boss && x.bosses.contains(w.rawValue) {
                        Text(T("DEFEATED", "مهزوم")).font(Theme.label(10, .heavy)).foregroundStyle(G43.gold)
                    }
                }
                .padding(10)
                if !open {
                    Color.black.opacity(0.55)
                    VStack(spacing: 4) {
                        Image(systemName: "lock.fill").font(.system(size: 26, weight: .bold)).foregroundStyle(Theme.dim)
                        Text(w.unlockRule).font(Theme.label(10, .bold)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).lineLimit(2)
                    }
                    .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: cw, height: h)
            .clipShape(Plate(cut: 12))
            .overlay(Plate(cut: 12).stroke(open ? w.color.opacity(0.8) : G43.line, lineWidth: 1.2))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("galaxy.world.\(w.rawValue)")
    }

    // MARK: 2 mission select

    private func missions(_ w: World43, _ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: w.title, credits: x.credits) { go(.galaxies(.mission)) }
            let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(Mission43.of(w)) { m in missionTile(m, height: max(56, min(size.width / max(1, size.height) < 1.6 ? 210 : 110, (size.height - 90) / 2))) }   // b46: iPad tiles fill the page
            }
            Spacer(minLength: 0)
        }
    }

    private func missionTile(_ m: Mission43, height: CGFloat) -> some View {
        let open = x.unlocked(m)
        let st = x.stars[m.id] ?? 0
        return Button {
            Haptics.shared.ui()
            guard open else { say(T("Clear the mission before it first.", "خلّص المهمة اللي قبلها أول.")); return }
            launch(.make(.mission, world: m.world, mission: m, x: x, level: store.profile.level))
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(m.isBoss ? T("BOSS", "زعيم") : T("MISSION \(m.index + 1)", "مهمة \(m.index + 1)")).font(Theme.label(10, .heavy)).foregroundStyle(m.isBoss ? Theme.danger : G43.gold)
                    Spacer()
                    HStack(spacing: 1) { ForEach(0..<3, id: \.self) { i in Image(systemName: i < st ? "star.fill" : "star").font(.system(size: 10, weight: .bold)).foregroundStyle(i < st ? G43.gold : Theme.dim) } }
                        .environment(\.layoutDirection, .leftToRight)
                }
                Text(m.title).font(Theme.label(12, .heavy)).foregroundStyle(open ? Theme.text : Theme.dim).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: open ? "seal.fill" : "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(open ? G43.gold : Theme.dim)
                    // b46 (audit M2): the reward this run would really pay (difficulty; a fifth once cleared)
                    Text(open ? "+\(Int((Double(m.reward) * GameDifficulty.current.creditK * (st > 0 ? 0.2 : 1)).rounded()).grouped)" : T("LOCKED", "مقفولة")).font(Theme.label(10, .bold)).foregroundStyle(Theme.dim)
                    // b47: replaying a cleared mission has a small price
                    if open && st > 0 {
                        Spacer(minLength: 2)
                        Text(T("Replay \(Extras43.replayPrice(mission: m))", "إعادة \(Extras43.replayPrice(mission: m))")).font(Theme.label(9, .heavy)).foregroundStyle(G43.gold.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .background(Plate(cut: 8).fill(Color.black.opacity(open ? 0.6 : 0.4)))
            .overlay(Plate(cut: 8).stroke(m.isBoss ? Theme.danger.opacity(0.7) : (open ? m.world.color.opacity(0.7) : G43.line), lineWidth: 1))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("galaxy.mission.\(m.id)")
    }

    private func launch(_ c: GalaxyConfig43) {
        if let msg = app.startGalaxy(c, store: store) { say(msg) }
    }
}

// MARK: 4 ship select (hangar)

struct Hangar43: View {
    @EnvironmentObject var store: ProfileStore
    let back: () -> Void
    @State private var pick: Ship43 = .shedu
    @State private var msg: String?
    init(back: @escaping () -> Void) { self.back = back }
    var x: Extras43 { store.profile.x43 }
    var body: some View {
        GeometryReader { g in
            VStack(alignment: .leading, spacing: 8) {
                TopBar43(title: T("HANGAR", "الحظيرة"), credits: x.credits, back: back)
                HStack(alignment: .top, spacing: 12) {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 6) { ForEach(Ship43.allCases) { s in row(s) } }
                    }
                    .frame(width: min(230, g.size.width * 0.3))
                    detail(g.size)
                }
            }
        }
        .onAppear { pick = x.selectedShip }
    }
    private func row(_ s: Ship43) -> some View {
        Button { Haptics.shared.ui(); pick = s } label: {
            HStack(spacing: 6) {
                if let img = Art.ui(s.portrait) { Image(uiImage: img).resizable().scaledToFit().frame(width: 56, height: 34) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.title).font(Theme.label(12, .heavy)).foregroundStyle(Theme.text).lineLimit(1)
                    Text(x.owns(s) ? (x.ship == s.rawValue ? T("FLYING", "قيد الطيران") : T("OWNED", "مملوكة")) : s.price.grouped)
                        .font(Theme.label(9, .bold)).foregroundStyle(x.owns(s) ? G43.cyan : G43.gold).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(5)
            .background(Plate(cut: 6).fill(pick == s ? Color(hex: s.glowHex).opacity(0.18) : Color.black.opacity(0.5)))
            .overlay(Plate(cut: 6).stroke(pick == s ? Color(hex: s.glowHex) : G43.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("galaxy.ship." + s.rawValue)
    }
    private func detail(_ size: CGSize) -> some View {
        let s = pick
        let maxHull = Double(Ship43.allCases.map { $0.hull }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 5) {
            ZStack {
                RadialGradient(colors: [Color(hex: s.glowHex).opacity(0.3), .clear], center: .center, startRadius: 4, endRadius: 160)
                if let img = Art.ui(s.portrait) { Image(uiImage: img).resizable().scaledToFit() }
            }
            .frame(height: max(60, min(160, size.height * 0.32)))
            HStack {
                Text(s.title.uppercased()).font(G43.title(18)).foregroundStyle(Theme.text)
                Spacer()
                if let m = msg { Text(m).font(Theme.label(10, .bold)).foregroundStyle(G43.gold).lineLimit(1) }
            }
            Text(s.line).font(Theme.label(11)).foregroundStyle(Theme.dim).lineLimit(2)
            Stat43(label: T("HULL", "الهيكل"), value: Double(s.hull) / maxHull)
            Stat43(label: T("SHIELD", "الدرع"), value: Double(s.shield) / 90)
            Stat43(label: T("FIRE RATE", "سرعة الرمي"), value: 0.8 / s.rate)
            Stat43(label: T("POWER", "القوة"), value: s.power / 1.35)
            Stat43(label: T("AGILITY", "الرشاقة"), value: s.agility / 1.35)
            HStack(spacing: 6) {
                ForEach(Ship43.skins.indices, id: \.self) { i in skinChip(s, i) }
            }
            action(s)
        }
        .padding(10)
        .background(Plate(cut: 12).fill(Color.black.opacity(0.5)))
        .overlay(Plate(cut: 12).stroke(G43.line, lineWidth: 1))
    }
    private func skinChip(_ s: Ship43, _ i: Int) -> some View {
        let sk = Ship43.skins[i]
        let owned = x.ownsSkin(s, i)
        let on = x.skin(s) == i
        return Button {
            guard x.owns(s) else { msg = T("Get the ship first", "اشتري السفينة أول"); return }
            var err: Extras43.BuyError?
            store.update { err = $0.x43.buySkin(s, i) }
            if case .credits(let n)? = err { msg = T("Need \(n.grouped) more", "تحتاج \(n.grouped) بعد") } else { Haptics.shared.reward(); msg = nil }
        } label: {
            VStack(spacing: 1) {
                Circle().fill(Color(hex: sk.hull ?? s.hullHex)).frame(width: 16, height: 16).overlay(Circle().stroke(Color(hex: sk.glow ?? s.glowHex), lineWidth: 2))
                Text(owned ? T(sk.en, sk.ar) : sk.price.compact).font(Theme.label(8, .bold)).foregroundStyle(on ? G43.gold : Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 3)
            .background(Plate(cut: 4).fill(Color.black.opacity(0.5)))
            .overlay(Plate(cut: 4).stroke(on ? G43.gold : G43.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
    @ViewBuilder private func action(_ s: Ship43) -> some View {
        if x.owns(s) {
            AmberButton(title: x.ship == s.rawValue ? T("FLYING", "قيد الطيران") : T("FLY THIS SHIP", "طيّر هذي السفينة"), height: 36, minWidth: 160, enabled: x.ship != s.rawValue) {
                store.update { $0.x43.ship = s.rawValue }
            }
        } else {
            AmberButton(title: T("BUY ", "اشتري ") + s.price.grouped, height: 36, minWidth: 160) {
                var err: Extras43.BuyError?
                let lv = store.profile.level
                store.update { err = $0.x43.buy(s, playerLevel: lv) }
                switch err {
                case .credits(let n)?: msg = T("Need \(n.grouped) more credits", "تحتاج \(n.grouped) رصيد بعد")
                case .level(let l)?: msg = T("Reach level \(l)", "وصل المستوى \(l)")
                default: Haptics.shared.reward(); msg = T("New ship!", "سفينة جديدة!")
                }
            }
        }
    }
}

// MARK: 5 weapon customise

struct Weapons43: View {
    @EnvironmentObject var store: ProfileStore
    let back: () -> Void
    @State private var msg: String?
    init(back: @escaping () -> Void) { self.back = back }
    var x: Extras43 { store.profile.x43 }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: T("WEAPONS", "الأسلحة"), credits: x.credits, back: back)
            HStack(spacing: 10) { ForEach(ShipWeapon43.allCases) { w in card(w) } }
            if let m = msg { Text(m).font(Theme.label(11, .bold)).foregroundStyle(G43.gold) }
            Text(T("Tap the weapon icon in a run to switch between the weapons you own.", "اضغط أيقونة السلاح باللعب حتى تبدّل بين أسلحتك."))
                .font(Theme.label(10)).foregroundStyle(Theme.dim)
            Spacer(minLength: 0)
        }
    }
    private func card(_ w: ShipWeapon43) -> some View {
        let lv = x.level(w)
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: w.symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(Color(hex: w.beamHex))
                Spacer()
                HStack(spacing: 2) { ForEach(1...5, id: \.self) { i in Capsule().fill(i <= lv ? Color(hex: w.beamHex) : Color.white.opacity(0.12)).frame(width: 10, height: 5) } }
                    .environment(\.layoutDirection, .leftToRight)
            }
            Text(w.title).font(Theme.label(13, .heavy)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(w.line).font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Text(T("Damage ", "الضرر ") + "\(w.damage(level: max(1, lv)))").font(Theme.label(10, .bold)).foregroundStyle(G43.cyan)
            Spacer(minLength: 0)
            if lv >= 5 {
                Text(T("MAX", "أقصى")).font(Theme.label(12, .heavy)).foregroundStyle(G43.gold).frame(maxWidth: .infinity, minHeight: 32)
            } else {
                let price = lv == 0 ? w.unlockPrice : ShipWeapon43.upgradePrice(lv + 1)
                AmberButton(title: (lv == 0 ? T("UNLOCK ", "افتح ") : T("LEVEL \(lv + 1) · ", "مستوى \(lv + 1) · ")) + price.grouped, height: 32, minWidth: 100) {
                    var err: Extras43.BuyError?
                    store.update { err = $0.x43.upgrade(w) }
                    if case .credits(let n)? = err { msg = T("Need \(n.grouped) more credits", "تحتاج \(n.grouped) رصيد بعد") } else { Haptics.shared.reward(); msg = nil }
                }
            }
            if lv > 0 {
                Button { store.update { $0.x43.weapon = w.rawValue } } label: {
                    Text(x.weapon == w.rawValue ? T("FIRST WEAPON", "السلاح الأول") : T("SET AS FIRST", "خليه الأول")).font(Theme.label(10, .heavy))
                        .foregroundStyle(x.weapon == w.rawValue ? G43.gold : Theme.text).frame(maxWidth: .infinity, minHeight: 26)
                        .background(Plate(cut: 5).stroke(G43.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Plate(cut: 10).fill(Color.black.opacity(0.55)))
        .overlay(Plate(cut: 10).stroke(Color(hex: w.beamHex).opacity(lv > 0 ? 0.7 : 0.25), lineWidth: 1))
        .accessibilityIdentifier("galaxy.weapon." + w.rawValue)
    }
}

// MARK: 11 upgrade

struct Upgrades43: View {
    @EnvironmentObject var store: ProfileStore
    let back: () -> Void
    @State private var msg: String?
    init(back: @escaping () -> Void) { self.back = back }
    var x: Extras43 { store.profile.x43 }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: T("UPGRADES", "التطوير"), credits: x.credits, back: back)
            let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
            LazyVGrid(columns: cols, spacing: 8) { ForEach(Upgrade43.allCases) { u in tile(u) } }
            if let m = msg { Text(m).font(Theme.label(11, .bold)).foregroundStyle(G43.gold) }
            Spacer(minLength: 0)
        }
    }
    private func tile(_ u: Upgrade43) -> some View {
        let lv = x.level(u)
        return HStack(spacing: 10) {
            Image(systemName: u.symbol).font(.system(size: 22, weight: .bold)).foregroundStyle(G43.cyan).frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(u.title).font(Theme.label(13, .heavy)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                Text(u.line).font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 2) { ForEach(1...5, id: \.self) { i in Capsule().fill(i <= lv ? G43.cyan : Color.white.opacity(0.12)).frame(width: 14, height: 5) } }
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer(minLength: 4)
            if lv >= 5 { Text(T("MAX", "أقصى")).font(Theme.label(12, .heavy)).foregroundStyle(G43.gold) }
            else {
                AmberButton(title: Upgrade43.price(lv + 1).compact, height: 32, minWidth: 74) {
                    var err: Extras43.BuyError?
                    store.update { err = $0.x43.upgrade(u) }
                    if case .credits(let n)? = err { msg = T("Need \(n.grouped) more credits", "تحتاج \(n.grouped) رصيد بعد") } else { Haptics.shared.reward(); msg = nil }
                }
            }
        }
        .padding(10)
        .background(Plate(cut: 10).fill(Color.black.opacity(0.55)))
        .overlay(Plate(cut: 10).stroke(G43.line, lineWidth: 1))
        .accessibilityIdentifier("galaxy.upgrade." + u.rawValue)
    }
}

// MARK: 12 achievements

struct Achievements43: View {
    @EnvironmentObject var store: ProfileStore
    let back: () -> Void
    var x: Extras43 { store.profile.x43 }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: T("ACHIEVEMENTS", "الإنجازات") + " \(x.achievements.count)/\(Achievement43.all.count)", credits: x.credits, back: back)
            ScrollView(.vertical, showsIndicators: false) {
                let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
                LazyVGrid(columns: cols, spacing: 6) {
                    ForEach(Achievement43.all) { a in
                        let got = x.achievements.contains(a.id)
                        HStack(spacing: 6) {
                            Image(systemName: a.symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(got ? G43.gold : Theme.dim).frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.title).font(Theme.label(11, .heavy)).foregroundStyle(got ? Theme.text : Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                                Text(got ? T("DONE", "تم") : "+\(a.reward.grouped)").font(Theme.label(9, .bold)).foregroundStyle(got ? G43.cyan : G43.gold)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(7)
                        .background(Plate(cut: 6).fill(Color.black.opacity(got ? 0.6 : 0.4)))
                        .overlay(Plate(cut: 6).stroke(got ? G43.gold.opacity(0.7) : G43.line, lineWidth: 1))
                    }
                }
            }
        }
    }
}

// MARK: 13 settings

struct GalaxySettings43: View {
    @EnvironmentObject var store: ProfileStore
    let back: () -> Void
    /// b46: a 4:3 screen (iPad): roomier layout so the page is filled.
    var tall = false
    @AppStorage("babylon.galaxy.firstPerson.v44") private var firstPerson = false
    var x: Extras43 { store.profile.x43 }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TopBar43(title: T("GALAXY SETTINGS", "إعدادات المجرة"), credits: x.credits, back: back)
            ScrollView(.vertical, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: tall ? 20 : 8) {
                        Text(T("DIFFICULTY", "الصعوبة")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                        DifficultyPicker44()
                        Picker(T("View", "العرض"), selection: $firstPerson) {
                            Text(T("First person", "منظور أول")).tag(true)
                            Text(T("Ship view", "منظور السفينة")).tag(false)
                        }
                        .pickerStyle(.segmented)
                        Toggle(T("Aim assist", "مساعدة التصويب"), isOn: Binding(get: { store.profile.x43.aimAssist }, set: { v in store.update { $0.x43.aimAssist = v } }))
                        Toggle(T("Motion aim (gyro)", "التصويب بالحركة"), isOn: Binding(get: { store.profile.x43.motionAim }, set: { v in store.update { $0.x43.motionAim = v } }))
                        Toggle(T("Invert up / down", "اعكس فوق / جوه"), isOn: Binding(get: { store.profile.x43.invertY }, set: { v in store.update { $0.x43.invertY = v } }))
                    }
                    VStack(alignment: .leading, spacing: tall ? 20 : 8) {
                        slider(T("Aim sensitivity", "حساسية التصويب"), Binding(get: { store.profile.x43.sensitivity }, set: { v in store.update { $0.x43.sensitivity = v } }), 0.4...2.5)
                        slider(T("Music volume", "صوت الموسيقى"), Binding(get: { store.profile.settings.musicVolume }, set: { v in store.update { $0.settings.musicVolume = v }; SFX.shared.musicVolume = Float(v) }), 0...1)
                        slider(T("Sound effects volume", "صوت المؤثرات"), Binding(get: { store.profile.settings.sfxVolume }, set: { v in store.update { $0.settings.sfxVolume = v }; SFX.shared.sfxVolume = Float(v) }), 0...1)
                        Toggle(T("Music in runs", "موسيقى باللعب"), isOn: Binding(get: { store.profile.settings.musicInMatch }, set: { v in store.update { $0.settings.musicInMatch = v } }))
                    }
                }
                .font(Theme.label(tall ? 15 : 13)).foregroundStyle(Theme.text).tint(G43.cyan)
                .padding(tall ? 20 : 12)
                // b46 (b45 leftover): on iPad the settings plate fills the page instead of the top third
                .frame(minHeight: tall ? 400 : 0, alignment: .top)
                .background(Plate(cut: 12).fill(Color.black.opacity(0.55)))
                .overlay(Plate(cut: 12).stroke(G43.line, lineWidth: 1))
            }
        }
    }
    private func slider(_ t: String, _ b: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(Theme.label(12, .semibold))
            Slider(value: b, in: r)
        }
    }
}

// MARK: - 6 gameplay + 7 pause + 8 victory + 9 defeat + 10 rewards

struct Galaxy43PlayView: View {
    let config: GalaxyConfig43
    var preview = false
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @StateObject private var scene: GalaxyScene43
    enum Phase: Equatable { case intro, countdown, playing, paused, victory, defeat, rewards }
    @State private var phase: Phase
    @State private var count = 3
    @State private var opened = Date()
    @State private var flash = false
    @State private var lastDrag: CGSize = .zero
    @State private var unlocked: [Achievement43] = []
    @State private var earned = 0
    @State private var result: MatchResult?
    @State private var stars = 0
    @State private var hints = false

    /// Scale the controls and sheets up as a whole (iPad). nil = decide by device.
    var padScaleOverride: Bool?
    private var padScale: Bool { padScaleOverride ?? Device41.pad }

    init(config: GalaxyConfig43, preview: Bool = false, startPhase: Phase = .intro, padScale: Bool? = nil) {
        self.config = config
        self.preview = preview
        self.padScaleOverride = padScale
        _scene = StateObject(wrappedValue: GalaxyScene43(config: config))
        _phase = State(initialValue: startPhase)
    }

    private var drawn: Bool { preview || SnapshotEnv.active || WeaponStage.simulator }

    var body: some View {
        GeometryReader { g in
            ZStack {
                GalaxySky(mode: config.mode.gameMode, world: config.world, preview: drawn)
                if !drawn {
                    Galaxy43Container(scene: scene).ignoresSafeArea()
                        .onAppear { scene.setAspect(g.size) }
                } else if scene.cockpit {
                    CockpitFrame43().allowsHitTesting(false)
                }
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 2)
                        .onChanged { v in
                            let d = CGSize(width: v.translation.width - lastDrag.width, height: v.translation.height - lastDrag.height)
                            lastDrag = v.translation
                            scene.drag(d, in: g.size)
                        }
                        .onEnded { _ in lastDrag = .zero })
                    .simultaneousGesture(TapGesture(count: 2).onEnded { scene.recentre() })
                // b45: the HUD (and its Shield / Pulse hint bubbles) never shows behind the results / rewards sheets
                let showHUD = phase == .playing || phase == .paused || (preview && phase != .intro && phase != .victory && phase != .defeat && phase != .rewards)
                if showHUD { Galaxy43Aim(scene: scene, size: g.size) }
                if flash {
                    // b44: hits flash the screen EDGES red (the middle stays clear so you can still see)
                    RadialGradient(colors: [.clear, .clear, Color.red.opacity(0.55)], center: .center, startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.62)
                        .ignoresSafeArea().allowsHitTesting(false)
                }
                if scene.hud.shieldOn { RoundedRectangle(cornerRadius: 30).stroke(Color(hex: 0x6FB8FF).opacity(0.7), lineWidth: 10).blur(radius: 6).ignoresSafeArea().allowsHitTesting(false) }
                // b44 iPad fix: the HUD controls and the briefing / pause / result sheets are laid out at an iPhone-like
                // size and scaled up as a whole on iPad (they were drawn small, off in a corner); the aim layer above
                // stays at full size because it lines up with the 3D view.
                ZStack {
                    if showHUD { Galaxy43HUD(scene: scene, size: g.size, pause: pause, hints: hints) }
                    switch phase {
                    case .intro: intro
                    case .countdown:
                        Text("\(count)").font(.system(size: 110, weight: .black).width(.condensed)).foregroundStyle(config.world.color).shadow(color: .black, radius: 8)
                    case .paused: pauseSheet
                    case .victory, .defeat: endSheet
                    case .rewards: rewardsSheet
                    default: EmptyView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padMenuScale(padScale)
            }
        }
        .onAppear {
            opened = Date()
            let x = store.profile.x43
            // b44: chase view with the ship visible by default; first person only when the player picks it again
            scene.cockpit = UserDefaults.standard.bool(forKey: "babylon.galaxy.firstPerson.v44")
            hints = preview || UserDefaults.standard.integer(forKey: "babylon.galaxy.hints.v44") < 3
            scene.motionOn = x.motionAim
            scene.invertY = x.invertY
            scene.sens = Float(x.sensitivity)
            scene.aimAssist = x.aimAssist
            scene.onHit = { kill in if !kill { withAnimation(.easeOut(duration: 0.1)) { flash = true }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { flash = false } } }
            SFX.shared.preload(ShipWeapon43.allCases.map { $0.sound } + ["explosion", "explosion_big", "drone_shot", "tagged_hit", "empty", "ability_on", "foley_charge", "impact", "foley_mag_in"])
        }
        .onDisappear { scene.stop() }
        .onChange(of: scene.over) { _, v in if v { finish() } }
        .onChange(of: scene.hud.caption) { _, c in if c != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { scene.clearCaption() } } }
        .accessibilityIdentifier("screen.galaxy43")
    }

    private var objective: String {
        if let m = config.mission { return m.title }
        if let b = config.boss { return b.title }
        return config.mode.line
    }

    // MARK: intro (briefing)

    private var intro: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            GlassPanel(tint: config.world.color) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(config.mode.title + " · " + config.world.title).font(Theme.label(11, .heavy)).foregroundStyle(Theme.dim).lineLimit(1)
                    Text(objective).font(Theme.title(26)).foregroundStyle(config.world.color).lineLimit(2).minimumScaleFactor(0.6)
                    HStack(alignment: .top, spacing: 10) {
                        if let b = config.boss, let img = Art.ui("boss43p_\(b.rawValue)") {
                            Image(uiImage: img).resizable().scaledToFit().frame(width: 120, height: 80)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.4)))
                        }
                        Text(config.boss?.line ?? config.world.line).font(Theme.label(12)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 5) {
                        ForEach(introFoes, id: \.self) { f in
                            HStack(spacing: 3) {
                                Image(systemName: f.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(f.color)
                                Text(f.title).font(Theme.label(9, .bold)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3).background(Capsule().fill(Color.black.opacity(0.5)))
                        }
                    }
                    HStack(spacing: 12) {
                        Label(T("Stick: move + dodge", "العصا: تحرك وتفادى"), systemImage: "circle.grid.cross.fill")
                        Label(T("Hold FIRE", "اضغط مطوّل على إطلاق"), systemImage: "hand.tap.fill")
                        Label(T("Shield blocks shots", "الدرع يصد الطلقات"), systemImage: "shield.lefthalf.filled")
                        Label(T("Pulse clears shots", "النبضة تمسح الطلقات"), systemImage: "hurricane")
                    }
                    .font(Theme.label(10, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                    DifficultyPicker44().frame(maxWidth: 320)
                    HStack(spacing: 10) {
                        GlassButton(title: T("Back", "رجوع"), tint: Theme.steel, height: 42) { app.go(.galaxy) }.frame(width: 130)
                        AmberButton(title: T("LAUNCH", "انطلق"), height: 42, minWidth: 190) { begin() }
                            .accessibilityIdentifier("galaxy43.launch")
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: 560, alignment: .leading)
            }
            .padding(.horizontal, 40)
        }
    }

    private var introFoes: [Foe43] {
        switch config.mode {
        case .boss: return [.swift, .diver]
        case .survival: return [.raider, .swift, .swarm, .diver, .aegis]
        case .endless: return [.raider, .swift, .swarm, .aegis, .lancer]
        case .mission:
            if case .destroyKind(let f, _)? = config.mission?.goal { return [f, .raider, .swift] }
            return [.raider, .swift, .diver, .lancer]
        }
    }

    private func begin() {
        Haptics.shared.ui()
        phase = .countdown
        count = 3
        for i in 1...3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.6) {
                guard phase == .countdown else { return }
                if i < 3 { count = 3 - i; Haptics.shared.tick() } else {
                    phase = .playing
                    scene.start()
                    if hints {
                        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "babylon.galaxy.hints.v44") + 1, forKey: "babylon.galaxy.hints.v44")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { withAnimation { hints = false } }
                    }
                    if store.profile.settings.musicInMatch { SFX.shared.inMatch = true; SFX.shared.playMusic(config.boss != nil ? "music_boss" : "music_calm3") }
                    Haptics.shared.reward()
                }
            }
        }
    }

    // MARK: pause

    private func pause() {
        guard phase == .playing else { return }
        scene.setPaused(true)
        phase = .paused
    }

    private var pauseSheet: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            GlassPanel(tint: G43.cyan) {
                VStack(spacing: 9) {
                    Text(T("PAUSED", "متوقف")).font(Theme.title(26)).foregroundStyle(Theme.text)
                    Picker("", selection: Binding(get: { scene.cockpit }, set: { v in scene.cockpit = v; UserDefaults.standard.set(v, forKey: "babylon.galaxy.firstPerson.v44") })) {
                        Text(T("Cockpit", "قمرة القيادة")).tag(true)
                        Text(T("Third person", "من ورا")).tag(false)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text(T("Sensitivity", "الحساسية")).font(Theme.label(12)).frame(width: 110, alignment: .leading)
                        Slider(value: Binding(get: { store.profile.x43.sensitivity }, set: { v in store.update { $0.x43.sensitivity = v }; scene.sens = Float(v) }), in: 0.4...2.5)
                    }
                    HStack {
                        Text(T("Music", "الموسيقى")).font(Theme.label(12)).frame(width: 110, alignment: .leading)
                        Slider(value: Binding(get: { store.profile.settings.musicVolume }, set: { v in store.update { $0.settings.musicVolume = v }; SFX.shared.musicVolume = Float(v) }), in: 0...1)
                    }
                    HStack {
                        Text(T("Effects", "المؤثرات")).font(Theme.label(12)).frame(width: 110, alignment: .leading)
                        Slider(value: Binding(get: { store.profile.settings.sfxVolume }, set: { v in store.update { $0.settings.sfxVolume = v }; SFX.shared.sfxVolume = Float(v) }), in: 0...1)
                    }
                    HStack(spacing: 10) {
                        GlassButton(title: T("Quit", "اطلع"), tint: Theme.danger, height: 40) { scene.logic.leave(); finish() }.frame(width: 130)
                        AmberButton(title: T("RESUME", "كمّل"), height: 40, minWidth: 170) { phase = .playing; scene.setPaused(false) }
                    }
                }
                .foregroundStyle(Theme.text).tint(G43.cyan)
                .frame(width: 380)
            }
        }
    }

    // MARK: finish -> victory / defeat -> rewards

    private func finish() {
        guard phase != .victory && phase != .defeat && phase != .rewards else { return }
        scene.setFire(false)
        let l = scene.logic
        let r = l.result()
        result = r
        stars = l.stars
        l.repeatClear = store.profile.x43.isRepeat(l)
        l.dailyMult = store.profile.x43.nextRunMultiplier()
        earned = l.credits
        app.lastSparksBefore = store.profile.sparks
        let rec = store.record(r, difficulty: l.difficulty)
        store.after40(r, weapon: "galaxy", wallSeconds: Date().timeIntervalSince(opened))
        app.lastResult = r
        app.lastPlace = rec.place
        app.lastNewBest = rec.newBest
        app.lastLP = store.afterMatch(r)
        var got: [Achievement43] = []
        store.update { got = $0.x43.apply(l) }
        unlocked = got
        // b46 (audit C2): only a plausible non-Easy run backed by a run record reaches Game Center
        if let v = store.lastRankedBest { GameCenter.shared.submit(v, mode: r.mode) }
        SFX.shared.inMatch = false
        SFX.shared.play(l.victory ? "spin_win" : "explosion", volume: 0.8)
        phase = l.victory ? .victory : .defeat
        DispatchQueue.main.async { scene.stop() }
    }

    private var endSheet: some View {
        let win = phase == .victory
        return ZStack {
            (win ? Color(hex: 0x0A1A10) : Color(hex: 0x1A0808)).opacity(0.75).ignoresSafeArea()
            VStack(spacing: 10) {
                Text(win ? T("VICTORY", "نصر") : T("DEFEAT", "هزيمة")).font(G43.title(44)).foregroundStyle(win ? G43.gold : Theme.danger)
                    .shadow(color: (win ? G43.gold : Theme.danger).opacity(0.6), radius: 14)
                Text(objective).font(Theme.label(13, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                if win && config.mission != nil {
                    HStack(spacing: 6) { ForEach(0..<3, id: \.self) { i in Image(systemName: i < stars ? "star.fill" : "star").font(.system(size: 26, weight: .bold)).foregroundStyle(i < stars ? G43.gold : Theme.dim) } }
                        .environment(\.layoutDirection, .leftToRight)
                }
                HStack(spacing: 18) {
                    stat(T("SCORE", "النقاط"), (result?.score ?? 0).grouped)
                    stat(T("KILLS", "التدمير"), "\(result?.kills ?? 0)")
                    stat(T("ACCURACY", "الدقة"), "\(result?.accuracy ?? 0)%")
                    stat(config.mode == .survival ? T("WAVE", "الموجة") : T("TIME", "الوقت"), config.mode == .survival ? "\(result?.wave ?? 1)" : Clock.text(result?.seconds ?? 0))
                }
                // b44: one results screen: rewards, a tip, and Retry / Upgrade / Menu right here
                HStack(spacing: 18) {
                    reward("sparkles", "+\((result?.sparks ?? 0).grouped)", T("Sparks", "شرارات"), Theme.amberHot)
                    reward("arrow.up.circle.fill", "+\((result?.xp ?? 0).grouped)", "XP", G43.cyan)
                    // b45: no "+0 credits" line
                    if earned > 0 { reward("seal.fill", "+\(earned.grouped)", T("credits", "رصيد"), G43.gold) }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
                if !unlocked.isEmpty {
                    Text(unlocked.prefix(2).map { $0.title }.joined(separator: " · ")).font(Theme.label(11, .bold)).foregroundStyle(G43.gold).lineLimit(1)
                }
                if !win {
                    Text(tip).font(Theme.label(11)).foregroundStyle(Theme.text).multilineTextAlignment(.center).frame(maxWidth: 460)
                }
                HStack(spacing: 8) {
                    GlassButton(title: T("Menu", "القائمة"), tint: Theme.steel, height: 40) { app.galaxyConfig = nil; app.go(.galaxy) }.frame(width: 110)
                    GlassButton(title: T("Upgrade", "طوّر"), tint: G43.gold, height: 40) { app.galaxyConfig = nil; app.galaxyPage = .upgrades; app.go(.galaxy) }.frame(width: 120)
                    if let n = nextMission, win {
                        AmberButton(title: T("NEXT", "التالي"), height: 40, minWidth: 150) {
                            if let msg = app.startGalaxy(GalaxyConfig43.make(.mission, world: n.world, mission: n, x: store.profile.x43, level: store.profile.level), store: store) { app.say(msg) }
                        }
                    } else {
                        AmberButton(title: T("RETRY", "إعادة"), height: 40, minWidth: 150) {
                            if let msg = app.startGalaxy(GalaxyConfig43.make(config.mode, world: config.world, mission: config.mission, boss: config.boss, x: store.profile.x43, level: store.profile.level), store: store) { app.say(msg) }
                        }
                        .accessibilityIdentifier("galaxy43.continue")
                    }
                }
            }
            .padding(20)
        }
    }

    /// A short tip after a loss, from what happened in the run.
    private var tip: String {
        let l = scene.logic
        if l.pulsesUsed == 0 && l.pulse >= GalaxyLogic43.pulseCost { return T("Tip: your PULSE was ready. It clears every shot near you.", "نصيحة: النبضة كانت جاهزة. تمسح كل الطلقات القريبة.") }
        if l.blocked == 0 { return T("Tip: tap SHIELD when red shots come: it blocks everything for 3 s.", "نصيحة: اضغط الدرع لما تجي الطلقات الحمر: يصد كلشي ٣ ثواني.") }
        if config.boss != nil { return T("Tip: shoot the gold marks on the boss and move when it glows red.", "نصيحة: اضرب العلامات الذهبية على الزعيم وتحرك لما يتوهج أحمر.") }
        return T("Tip: move with the stick when an enemy glows red, and shoot its shot down.", "نصيحة: تحرك بالعصا لما العدو يتوهج أحمر، واضرب طلقته.")
    }

    private func stat(_ t: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(Theme.number(22)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
            Text(t).font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim).lineLimit(1)
        }
    }

    private var nextMission: Mission43? {
        guard let m = config.mission, phase == .rewards || phase == .victory else { return nil }
        let nxt = Mission43.all.first { $0.id == m.id + 1 }
        return (nxt.map { store.profile.x43.unlocked($0) } ?? false) ? nxt : nil
    }

    private var rewardsSheet: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            GlassPanel(tint: G43.gold) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(T("REWARDS", "الجوائز")).font(G43.title(24)).foregroundStyle(G43.gold)
                    HStack(spacing: 16) {
                        if earned > 0 { reward("seal.fill", "+\(earned.grouped)", T("credits", "رصيد"), G43.gold) }
                        reward("sparkles", "+\((result?.sparks ?? 0).grouped)", T("Sparks", "شرارات"), Theme.amberHot)
                        reward("arrow.up.circle.fill", "+\((result?.xp ?? 0).grouped)", "XP", G43.cyan)
                    }
                    if !unlocked.isEmpty {
                        Text(T("ACHIEVEMENTS", "إنجازات")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                        ForEach(unlocked.prefix(3)) { a in
                            Label(a.title + "  +\(a.reward.grouped)", systemImage: a.symbol).font(Theme.label(12, .bold)).foregroundStyle(Theme.text)
                        }
                    }
                    if let b = config.boss, phase == .rewards, store.profile.x43.bosses.contains(b.rawValue), b.rawValue < 4 {
                        Text(T("New galaxy open: ", "انفتحت مجرة جديدة: ") + (World43(rawValue: b.rawValue + 1)?.title ?? "")).font(Theme.label(12, .heavy)).foregroundStyle(G43.cyan)
                    }
                    HStack(spacing: 8) {
                        GlassButton(title: T("Menu", "القائمة"), tint: Theme.steel, height: 40) { app.galaxyConfig = nil; app.go(.galaxy) }.frame(width: 120)
                        GlassButton(title: T("Retry", "إعادة"), tint: G43.cyan, height: 40) {
                            if let msg = app.startGalaxy(GalaxyConfig43.make(config.mode, world: config.world, mission: config.mission, boss: config.boss, x: store.profile.x43, level: store.profile.level), store: store) { app.say(msg) }
                        }.frame(width: 120)
                        if let n = nextMission {
                            AmberButton(title: T("NEXT MISSION", "المهمة الجاية"), height: 40, minWidth: 170) {
                                if let msg = app.startGalaxy(GalaxyConfig43.make(.mission, world: n.world, mission: n, x: store.profile.x43, level: store.profile.level), store: store) { app.say(msg) }
                            }
                        }
                    }
                }
                .frame(maxWidth: 520, alignment: .leading)
            }
            .padding(.horizontal, 40)
        }
        .accessibilityIdentifier("galaxy43.rewards")
    }

    private func reward(_ icon: String, _ v: String, _ t: String, _ c: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(c)
            VStack(alignment: .leading, spacing: 0) {
                Text(v).font(Theme.number(18)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                Text(t).font(Theme.label(9, .bold)).foregroundStyle(Theme.dim)
            }
        }
    }
}

// MARK: HUD

/// Build 44: the aim layer at full screen size (never scaled on iPad because it lines up with the 3D view): the
/// crosshair, red arrows at the screen edge for enemies off screen, orange chevrons for enemy shots closing in from
/// outside the view, and a red wedge on the edge showing where the last hit came from.
struct Galaxy43Aim: View {
    @ObservedObject var scene: GalaxyScene43
    let size: CGSize
    @State private var hitFade = 0.0
    @State private var hitAngle = 0.0
    var body: some View {
        let h = scene.hud
        return ZStack {
            Galaxy43Crosshair(aim: scene.aimBox, size: size, lock: h.lancerLock)
            ForEach(Array(h.indicators.enumerated()), id: \.offset) { _, a in
                ZStack {
                    Circle().fill(Color.black.opacity(0.45)).frame(width: 30, height: 30)
                    Image(systemName: "arrowtriangle.right.fill").font(.system(size: 17, weight: .black)).foregroundStyle(Color(hex: 0xFF3B30))
                        .rotationEffect(.radians(-a))
                }
                .shadow(color: Color(hex: 0xFF3B30).opacity(0.7), radius: 6)
                .position(edge(a, inset: 34))
            }
            ForEach(Array(h.incoming.enumerated()), id: \.offset) { _, a in
                Image(systemName: "chevron.compact.right").font(.system(size: 30, weight: .black)).foregroundStyle(Color(hex: 0xFF7A3C))
                    .rotationEffect(.radians(-a + .pi))
                    .shadow(color: Color(hex: 0xFF2A48), radius: 6)
                    .position(edge(a, inset: 62))
            }
            if hitFade > 0.01 {
                Galaxy43HitWedge(angle: hitAngle).opacity(hitFade)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .onChange(of: h.hitSerial) { _, _ in
            hitAngle = scene.hud.hitDir
            hitFade = 1
            withAnimation(.easeOut(duration: 0.9)) { hitFade = 0 }
        }
    }
    private func edge(_ a: Double, inset: CGFloat) -> CGPoint {
        // the point where the ray from the centre at angle a meets the screen border (minus inset)
        let hw = size.width / 2 - inset, hh = size.height / 2 - inset
        let c = cos(a), s = sin(a)
        let k = min(hw / max(0.001, abs(c)), hh / max(0.001, abs(s)))
        return CGPoint(x: size.width / 2 + CGFloat(c) * k, y: size.height / 2 - CGFloat(s) * k)
    }
}

/// A red glow on the screen edge toward the hit.
struct Galaxy43HitWedge: View {
    let angle: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let c = cos(angle), s = sin(angle)
            let k = min(w / 2 / max(0.001, abs(c)), h / 2 / max(0.001, abs(s)))
            let p = CGPoint(x: w / 2 + CGFloat(c) * k, y: h / 2 - CGFloat(s) * k)
            RadialGradient(colors: [Color(hex: 0xFF2A2A).opacity(0.85), Color(hex: 0xFF2A2A).opacity(0)], center: .center, startRadius: 0, endRadius: min(w, h) * 0.42)
                .frame(width: min(w, h) * 0.84, height: min(w, h) * 0.84)
                .position(p)
        }
        .ignoresSafeArea()
    }
}

/// Build 44 HUD (owner spec 8): joystick bottom-left, big FIRE bottom-right with SHIELD and PULSE beside it,
/// health + shield bars top-left, score + kills top-centre, boss health + phase top-right. Big buttons with press
/// feedback, cooldown rings and seconds; the overheat gauge wraps FIRE and turns red.
struct Galaxy43HUD: View {
    @ObservedObject var scene: GalaxyScene43
    let size: CGSize
    let pause: () -> Void
    var hints = false
    var body: some View {
        let h = scene.hud
        return ZStack {
            VStack(spacing: 6) {
                top(h)
                if let c = h.caption {
                    Text(c).font(G43.title(15)).foregroundStyle(G43.gold).shadow(color: .black, radius: 4).transition(.opacity)
                }
                Spacer()
                bottom(h)
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
        }
        // b44 spec: joystick bottom-left, FIRE bottom-right, HP top-left, boss top-right in every language (no RTL mirroring)
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: top

    private func top(_ h: GalaxyScene43.HUD) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: pause) {
                Image(systemName: "pause.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.text)
                    .frame(width: 38, height: 32).background(Plate(cut: 7).fill(Color.black.opacity(0.45)))
            }
            .accessibilityIdentifier("galaxy43.pause")
            VStack(alignment: .leading, spacing: 4) {
                bar(icon: "heart.fill", value: h.hull, color: h.hull > 0.3 ? Color(hex: 0x5CFF9A) : Color(hex: 0xFF3B30), width: 150, height: 9)
                    .accessibilityIdentifier("galaxy43.health")
                bar(icon: "shield.fill", value: h.shieldOn ? 1 : h.shield, color: Color(hex: 0x6FB8FF), width: 150, height: 6, glow: h.shieldOn)
                if let r = h.relay { bar(icon: "building.columns.fill", value: Double(r) / 100, color: G43.gold, width: 150, height: 5) }
            }
            .padding(.top, 4)
            .frame(width: 190, alignment: .leading)
            Spacer(minLength: 6)
            VStack(spacing: 1) {
                Text(h.score.grouped).font(Theme.number(22)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                    .shadow(color: .black.opacity(0.8), radius: 3)
                Text(T("\(h.kills) KILLS", "\(h.kills) تدمير") + " · " + objectiveLine(h)).font(Theme.label(10, .heavy)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
                    .shadow(color: .black.opacity(0.8), radius: 3)
            }
            Spacer(minLength: 6)
            Group {
                if let b = h.bossHP, let boss = scene.cfg.boss {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(boss.title.uppercased() + " · " + T("PHASE \(h.phase)/3", "المرحلة \(h.phase)/٣")).font(Theme.label(10, .heavy)).foregroundStyle(Color(hex: 0xFF5A4E)).lineLimit(1).minimumScaleFactor(0.7)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF2A2A), Color(hex: 0xFF8A3C)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(3, 220 * CGFloat(b)))
                                .animation(.easeOut(duration: 0.15), value: b)
                        }
                        .frame(width: 220, height: 10)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityIdentifier("galaxy43.bossbar")
                        if h.bossWarn {
                            Label(T("INCOMING ATTACK", "هجوم قادم"), systemImage: "exclamationmark.triangle.fill")
                                .font(Theme.label(10, .heavy)).foregroundStyle(Color(hex: 0xFFD24A))
                        }
                    }
                } else {
                    Color.clear.frame(height: 10)
                }
            }
            .frame(width: 230, alignment: .trailing)
        }
    }

    private func objectiveLine(_ h: GalaxyScene43.HUD) -> String {
        let c = scene.cfg
        if let r = h.relay, c.mission != nil { return T("relay \(r)%", "المحطة \(r)%") }
        if let t = h.timeLeft { return String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
        if let m = c.mission, !m.isBoss { return "\(Int(h.progress))/\(Int(m.target))" }
        switch c.mode {
        case .survival: return T("WAVE \(h.wave)", "الموجة \(h.wave)")
        case .endless: return String(format: "%d:%02d", Int(h.elapsed) / 60, Int(h.elapsed) % 60)
        default: return c.boss?.title ?? ""
        }
    }

    private func bar(icon: String, value: Double, color: Color, width: CGFloat, height: CGFloat, glow: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(color).frame(width: 14)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(color).frame(width: max(2, width * CGFloat(min(1, max(0, value)))))
            }
            .frame(width: width, height: height)
            .shadow(color: glow ? color : .clear, radius: 6)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    // MARK: bottom

    private func bottom(_ h: GalaxyScene43.HUD) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Button { scene.dash() } label: {
                    Label(T("DASH", "اندفاع"), systemImage: "wind").font(Theme.label(11, .heavy))
                        .foregroundStyle(h.dashCool <= 0 ? Theme.text : Theme.dim)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(Color.black.opacity(0.5)))
                        .overlay(Capsule().trim(from: 0, to: CGFloat(1 - h.dashCool)).stroke(G43.cyan, lineWidth: 2))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("galaxy43.dash")
                Galaxy43Joystick(scene: scene)
                    .accessibilityIdentifier("galaxy43.stick")
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                if let pu = h.powerUp {
                    HStack(spacing: 5) {
                        Image(systemName: h.powerSymbol).font(.system(size: 12, weight: .bold))
                        Text(pu + " \(Int(h.powerLeft.rounded(.up)))s").font(Theme.label(10, .heavy)).lineLimit(1).fixedSize()
                    }
                    .foregroundStyle(Color(hex: 0xFFD24A))
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                }
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(spacing: 4) {
                        if hints { hint(T("Shield: blocks all shots \(Int(GalaxyLogic43.shieldTime)) s", "الدرع: يصد كل الطلقات \(Int(GalaxyLogic43.shieldTime)) ث")) }
                        ability(icon: "shield.lefthalf.filled", label: T("SHIELD", "درع"),
                                fill: h.shieldOn ? h.shieldLeft / GalaxyLogic43.shieldTime : 1 - h.shieldCool,
                                ready: h.shieldCool <= 0 && !h.shieldOn, active: h.shieldOn,
                                seconds: h.shieldOn ? h.shieldLeft : h.shieldCool * GalaxyLogic43.shieldCooldownTime,
                                tint: Color(hex: 0x6FB8FF)) { scene.raiseShield() }
                            .accessibilityIdentifier("galaxy43.shield")
                    }
                    VStack(spacing: 4) {
                        if hints { hint(T("Pulse: clears nearby shots + enemies", "النبضة: تمسح الطلقات والأعداء القريبين")) }
                        ability(icon: "hurricane", label: T("PULSE", "نبضة"), fill: h.pulse, ready: h.pulse >= 1, active: false,
                                seconds: nil, tint: Color(hex: 0xB77CFF)) { scene.gravityPulse() }
                            .accessibilityIdentifier("galaxy43.pulse")
                    }
                    ZStack {
                        // overheat gauge around FIRE: amber while heating, red + OVERHEAT while cooling down
                        Circle().trim(from: 0, to: CGFloat(min(1, h.heat)))
                            .stroke(h.overheated ? Color(hex: 0xFF3B30) : Theme.amberHot, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 122, height: 122)
                            .opacity(h.heat > 0.03 ? 1 : 0)
                        FireButton(title: T("FIRE", "إطلاق"), enabled: true) { down in scene.setFire(down) }
                            .frame(width: 108, height: 108)
                            .accessibilityIdentifier("galaxy43.fire")
                        if h.overheated {
                            Text(T("OVERHEAT", "سخونة")).font(Theme.label(10, .heavy)).foregroundStyle(Color(hex: 0xFF3B30))
                                .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color.black.opacity(0.7)))
                                .offset(y: -70)
                        }
                    }
                    .frame(width: 124, height: 124)
                    .accessibilityIdentifier("galaxy43.heat")
                }
            }
        }
    }

    private func hint(_ t: String) -> some View {
        Text(t).font(Theme.label(9, .bold)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            .frame(width: 96).fixedSize(horizontal: false, vertical: true)
            .padding(5).background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.7)))
    }

    private func ability(icon: String, label: String, fill: Double, ready: Bool, active: Bool, seconds: Double?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(active ? tint.opacity(0.35) : Color.black.opacity(0.5))
                Circle().stroke(Color.white.opacity(0.12), lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(min(1, max(0, fill)))).stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Image(systemName: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(ready || active ? tint : Theme.dim)
                    Text(label).font(Theme.label(10, .heavy)).foregroundStyle(ready || active ? Theme.text : Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                    if let sec = seconds, sec > 0.05 {
                        Text("\(Int(sec.rounded(.up)))s").font(Theme.number(10)).foregroundStyle(active ? tint : Theme.dim)
                    } else if ready {
                        Text(T("READY", "جاهز")).font(Theme.label(8, .heavy)).foregroundStyle(tint)
                    }
                }
            }
            .frame(width: 80, height: 80)
            .shadow(color: (ready || active) ? tint.opacity(0.7) : .clear, radius: active ? 14 : 8)
        }
        .buttonStyle(PressScale())
    }
}

/// Build 44: the left virtual joystick (360 degrees). Drag from anywhere on it; the knob follows the thumb.
struct Galaxy43Joystick: View {
    @ObservedObject var scene: GalaxyScene43
    @State private var knob: CGSize = .zero
    let radius: CGFloat = 62
    var body: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.35)).overlay(Circle().stroke(G43.cyan.opacity(0.45), lineWidth: 2))
            ForEach(0..<4, id: \.self) { i in
                Image(systemName: "chevron.up").font(.system(size: 11, weight: .heavy)).foregroundStyle(G43.cyan.opacity(0.5))
                    .offset(y: -radius + 12).rotationEffect(.degrees(Double(i) * 90))
            }
            Circle().fill(RadialGradient(colors: [G43.cyan.opacity(0.9), G43.cyan.opacity(0.35)], center: .center, startRadius: 2, endRadius: 30))
                .frame(width: 54, height: 54)
                .offset(knob)
        }
        .frame(width: radius * 2, height: radius * 2)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                var d = CGSize(width: v.location.x - radius, height: v.location.y - radius)
                let l = sqrt(d.width * d.width + d.height * d.height)
                if l > radius { d = CGSize(width: d.width / l * radius, height: d.height / l * radius) }
                knob = d
                scene.setStick(SIMD2<Float>(Float(d.width / radius), Float(-d.height / radius)))
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.2)) { knob = .zero }
                scene.setStick(.zero)
            })
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct Galaxy43Crosshair: View {
    @ObservedObject var aim: AimBox43
    let size: CGSize
    var lock = false
    var body: some View {
        Crosshair40(kind: "plus.viewfinder", color: lock ? Color(hex: 0xFF3B30) : Color(hex: 0x6FD3FF), size: 44)
            .position(x: size.width / 2 + CGFloat(aim.v.x) * size.width / 2, y: size.height / 2 - CGFloat(aim.v.y) * size.height / 2)
            .allowsHitTesting(false)
    }
}

/// The cockpit canopy drawn over the preview / snapshot frame (the real game uses the 3D cockpit model).
struct CockpitFrame43: View {
    var body: some View {
        Canvas { ctx, s in
            let w = s.width, h = s.height
            let strut = GraphicsContext.Shading.color(Color(hex: 0x1A1F26))
            var arch = Path()
            arch.move(to: CGPoint(x: -20, y: h * 0.72))
            arch.addQuadCurve(to: CGPoint(x: w + 20, y: h * 0.72), control: CGPoint(x: w / 2, y: -h * 0.55))
            ctx.stroke(arch, with: strut, lineWidth: 16)
            var sp = Path(); sp.move(to: CGPoint(x: w / 2, y: -10)); sp.addLine(to: CGPoint(x: w / 2, y: h * 0.1))
            ctx.stroke(sp, with: strut, lineWidth: 10)
            var dash = Path()
            dash.move(to: CGPoint(x: 0, y: h))
            dash.addLine(to: CGPoint(x: 0, y: h * 0.86))
            dash.addQuadCurve(to: CGPoint(x: w, y: h * 0.86), control: CGPoint(x: w / 2, y: h * 0.74))
            dash.addLine(to: CGPoint(x: w, y: h)); dash.closeSubpath()
            ctx.fill(dash, with: .linearGradient(Gradient(colors: [Color(hex: 0x2A3038), Color(hex: 0x0C0F13)]), startPoint: CGPoint(x: 0, y: h * 0.76), endPoint: CGPoint(x: 0, y: h)))
            for i in 0..<3 {
                let cx = w * (0.38 + 0.12 * CGFloat(i))
                ctx.fill(Path(roundedRect: CGRect(x: cx - w * 0.045, y: h * 0.86, width: w * 0.09, height: h * 0.06), cornerRadius: 3), with: .color(Color(hex: 0x0A1620)))
                ctx.fill(Path(CGRect(x: cx - w * 0.035, y: h * 0.885, width: w * 0.07, height: 2)), with: .color(Color(hex: 0x6FD3FF).opacity(0.8)))
            }
        }
        .ignoresSafeArea()
    }
}


/// Build 44: Easy / Normal / Hard (Normal default) for Galaxy Play and Camera Play. Easy runs do not go to the Game
/// Center boards.
struct DifficultyPicker44: View {
    @AppStorage(GameDifficulty.key) private var raw = GameDifficulty.normal.rawValue
    var body: some View {
        Picker(T("Difficulty", "الصعوبة"), selection: $raw) {
            ForEach(GameDifficulty.allCases) { d in Text(d.title).tag(d.rawValue) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("galaxy.difficulty")
    }
}


// MARK: - b47: one way into a Galaxy run (replay price of a cleared mission / beaten boss)

extension AppModel {
    /// Starts a Galaxy run; returns a message instead when a replay costs more credits than the player has.
    @discardableResult
    func startGalaxy(_ c: GalaxyConfig43, store: ProfileStore) -> String? {
        let cost = store.profile.x43.replayCost(c)
        if cost > 0 {
            var err: Extras43.BuyError?
            store.update { err = $0.x43.payReplay(c) }
            if case .credits(let n)? = err {
                return T("Replaying a cleared mission costs \(cost) credits. You need \(n) more: Survival and Endless pay credits.",
                         "إعادة مهمة مخلّصة تكلف \(cost) رصيد. ينقصك \(n): الصمود واللانهائي يعطون رصيد.")
            }
        }
        galaxyConfig = c
        galaxyRun += 1
        go(.match(c.mode.gameMode))
        return nil
    }
}

// MARK: - ===== from GalaxyShared43.swift =====

// MARK: - Build 43: the Galaxy Play pieces kept from build 41/42 after Galaxy41.swift (the old rail shooter, its
// GalaxyView screen and GalaxyScene41) was removed; Galaxy43 is the only Galaxy Play now.

/// The curving flight lane through space (shared by the Galaxy43 scene).
enum GalaxyLane43 {
    static func center(_ s: Float) -> SIMD3<Float> {
        SIMD3<Float>(3.0 * sin(s * 0.021) + 1.5 * sin(s * 0.047 + 1), 1.6 * sin(s * 0.033 + 0.5), -s)
    }
    static func frame(_ s: Float) -> (t: SIMD3<Float>, r: SIMD3<Float>, u: SIMD3<Float>) {
        let t = simd_normalize(center(s + 1) - center(s))
        let r = simd_normalize(simd_cross(t, [0, 1, 0]))
        let u = simd_normalize(simd_cross(r, t))
        return (t, r, u)
    }
    static func point(_ s: Float, _ side: SIMD2<Float>) -> SIMD3<Float> {
        let f = frame(s)
        return center(s) + f.r * side.x + f.u * side.y
    }
}

/// The space behind the 3D view: deep gradient, two nebula clouds in the mode colours and stars, shifting a little
/// with the aim (parallax). Also the whole picture in snapshots and the simulator preview.
struct GalaxySky: View {
    let mode: GameMode
    /// b44: the galaxy being flown: its clean planets view (no stars, no nebula noise) fills the frame.
    var world: World43? = nil
    var aim: SIMD2<Float> = .zero
    var preview = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let tint = Color(hex: Foes41.mood(mode))
            ZStack {
                if let wd = world, let view = Art.ui(wd.view) {
                    Color.black
                    Image(uiImage: view).resizable().interpolation(.high).scaledToFill()
                        .frame(width: w, height: h).clipped()
                } else if let sky = Art.ui(Realism42.skyName(mode)) {
                    // build 42: the same nebula panorama the 3D view flies through
                    Image(uiImage: sky).resizable().interpolation(.high).scaledToFill()
                        .frame(width: w * 2.2, height: h * 1.3)
                        .offset(x: -CGFloat(aim.x) * 30, y: CGFloat(aim.y) * 18)
                        .frame(width: w, height: h).clipped()
                } else {
                LinearGradient(colors: [Color(hex: 0x05030F), Color(hex: 0x0B0828), Color(hex: 0x030208)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [tint.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: w * 0.38)
                    .offset(x: w * 0.22 - CGFloat(aim.x) * 30, y: -h * 0.18 + CGFloat(aim.y) * 18)
                RadialGradient(colors: [Color(hex: 0x3F6BFF).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: w * 0.32)
                    .offset(x: -w * 0.28 - CGFloat(aim.x) * 20, y: h * 0.2 + CGFloat(aim.y) * 12)
                }
                if world == nil {
                Canvas { ctx, size in
                    var g = StoreRotation.Seeded(s: 77)
                    for i in 0..<160 {
                        let x = CGFloat(g.next()) * size.width, y = CGFloat(g.next()) * size.height
                        let r = CGFloat(0.6 + g.next() * (i % 9 == 0 ? 2.2 : 1.1))
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.35 + g.next() * 0.6)))
                    }
                    if preview && Art.ui(Realism42.skyName(mode)) == nil { GalaxySky.drawPreview(ctx, size, mode: mode) }
                }
                .offset(x: -CGFloat(aim.x) * 10, y: CGFloat(aim.y) * 6)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// A drawn gameplay frame (snapshots / simulator): the rail, rocks or enemies, the ship.
    static func drawPreview(_ ctx: GraphicsContext, _ size: CGSize, mode: GameMode) {
        let w = size.width, h = size.height
        let vp = CGPoint(x: w * 0.55, y: h * 0.42)
        // rail: two glowing lines curving to the vanishing point
        for side: CGFloat in [-1, 1] {
            var p = Path()
            p.move(to: CGPoint(x: w * 0.5 + side * w * 0.32, y: h))
            p.addQuadCurve(to: CGPoint(x: vp.x + side * 6, y: vp.y), control: CGPoint(x: w * 0.42 + side * w * 0.12, y: h * 0.62))
            ctx.stroke(p, with: .color(Color(hex: 0x45E6D6).opacity(0.7)), lineWidth: 2)
        }
        for i in 0..<9 {
            let t = CGFloat(i) / 9
            let y = vp.y + (h - vp.y) * t * t
            let half = 6 + w * 0.32 * t * t
            var p = Path(); p.move(to: CGPoint(x: vp.x - half, y: y)); p.addLine(to: CGPoint(x: vp.x + half, y: y))
            ctx.stroke(p, with: .color(Color(hex: 0x45E6D6).opacity(0.25)), lineWidth: 1)
        }
        // rocks / enemies
        var g = StoreRotation.Seeded(s: UInt64(mode.rawValue.count) &* 31 &+ 7)
        for i in 0..<7 {
            let x = w * (0.2 + CGFloat(g.next()) * 0.7), y = h * (0.2 + CGFloat(g.next()) * 0.45)
            let r = 10 + CGFloat(g.next()) * 26
            if mode == .astro || mode == .tunnel || i % 3 == 0 {
                ctx.fill(Path(roundedRect: CGRect(x: x - r, y: y - r * 0.8, width: r * 2, height: r * 1.6), cornerRadius: r * 0.6), with: .color(Color(hex: 0x5A5048)))
                ctx.fill(Path(roundedRect: CGRect(x: x - r * 0.6, y: y - r * 0.7, width: r * 0.8, height: r * 0.5), cornerRadius: r * 0.2), with: .color(Color(hex: 0x7A6A5A)))
            } else {
                let c = Color(hex: [Foe41.dart, .turret, .kamikaze, .shield][i % 4].tint)
                ctx.fill(Path(roundedRect: CGRect(x: x - r * 0.7, y: y - r * 0.3, width: r * 1.4, height: r * 0.6), cornerRadius: r * 0.2), with: .color(Color(hex: 0x5A646C)))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(c))
            }
        }
        if mode == .trial {
            ctx.stroke(Path(ellipseIn: CGRect(x: vp.x - 60, y: vp.y - 50, width: 120, height: 100)), with: .color(Color(hex: 0xFFC94A)), lineWidth: 5)
        }
        if mode == .station || mode == .nebula {
            let c = CGPoint(x: vp.x + 40, y: vp.y - 20)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 90, y: c.y - 90, width: 180, height: 180)), with: .color(Color(hex: 0x3A3F44)), lineWidth: 22)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 26, y: c.y - 26, width: 52, height: 52)), with: .color(Color(hex: 0xFF3B2E)))
        }
        // beam + ship
        let ship = CGPoint(x: w * 0.5, y: h * 0.8)
        var beam = Path(); beam.move(to: CGPoint(x: ship.x, y: ship.y - 14)); beam.addLine(to: CGPoint(x: vp.x + 30, y: vp.y + 10))
        ctx.stroke(beam, with: .color(Color(hex: 0x6FD3FF)), lineWidth: 3)
        var hull = Path()
        hull.move(to: CGPoint(x: ship.x, y: ship.y - 26))
        hull.addLine(to: CGPoint(x: ship.x + 60, y: ship.y + 14))
        hull.addLine(to: CGPoint(x: ship.x, y: ship.y + 4))
        hull.addLine(to: CGPoint(x: ship.x - 60, y: ship.y + 14))
        hull.closeSubpath()
        ctx.fill(hull, with: .color(Color(hex: 0xC9D2DA)))
        ctx.fill(Path(ellipseIn: CGRect(x: ship.x - 8, y: ship.y - 8, width: 16, height: 12)), with: .color(Color(hex: 0x9FE8FF)))
        for s: CGFloat in [-1, 1] { ctx.fill(Path(ellipseIn: CGRect(x: ship.x + s * 18 - 5, y: ship.y + 6, width: 10, height: 10)), with: .color(Color(hex: 0x45E6D6))) }
    }
}

/// A small chip for one enemy type (intro cards).
struct FoeChip: View {
    let foe: Foe41
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: foe.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(foe.color)
            Text(foe.title).font(Theme.label(10, .bold)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().stroke(foe.color.opacity(0.6), lineWidth: 1))
    }
}
