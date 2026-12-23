import SwiftUI

// MARK: - Shared menu pieces (landscape, deep blue / navy with teal-neon accents)

extension Theme {
    static let navy = Color(hex: 0x0B0F22)
    static let teal = Color(hex: 0x2CE0C8)
    static let play = Color(hex: 0xE2B04A)
}

enum Rarity: Int {
    case common, rare, epic, legendary
    var color: Color {
        switch self {
        case .common: return Color(hex: 0x9AA6B8)
        case .rare: return Color(hex: 0x3DA9FF)
        case .epic: return Color(hex: 0xB36BFF)
        case .legendary: return Color(hex: 0xFFC13D)
        }
    }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .common: return ar ? "عادي" : "Common"
        case .rare: return ar ? "نادر" : "Rare"
        case .epic: return ar ? "ملحمي" : "Epic"
        case .legendary: return ar ? "أسطوري" : "Legendary"
        }
    }
}

extension Blaster {
    var rarity: Rarity {
        switch id {
        case "smg", "shotgun": return .rare
        case "magnum", "ak": return .epic
        case "sniper", "launcher": return .legendary
        default: return .common
        }
    }
    /// 0...1 values for the armory stat bars.
    var statDamage: Double { min(1, Double(damage * pellets) / 75) }
    var statRate: Double { min(1, 0.075 / interval) }
    var statRange: Double {
        switch cls { case .pistol: return 0.45; case .smg: return 0.5; case .rifle: return 0.75; case .shotgun: return 0.3; case .sniper: return 1; case .launcher: return 0.6 }
    }
    var statReload: Double { max(0.05, 1 - reload / 3) }
    var statMag: Double { min(1, Double(mag) / 32) }
    var statHandling: Double { min(1, 1 / (0.6 + Double(recoil))) }
}

struct ArenaBackdrop: View {
    var body: some View {
        HeritageBackdrop()
    }
}

struct MenuPanel: View {
    var tint: Color = Theme.teal
    var body: some View { HeritagePanel(tint: tint == Theme.teal ? Theme.gold : tint) }
}

struct MenuHeader: View {
    let title: String
    var back: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button { Haptics.shared.tap(); back() } label: {
                Image(systemName: L.lang.isRTL ? "chevron.right" : "chevron.left").font(.system(size: 16, weight: .heavy))
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("menuBack")
            Text(title).font(Theme.display(22)).foregroundStyle(Theme.goldHi)
            Spacer()
        }
    }
}

/// Build 9: the hexagonal gold "ignite" button (see Heritage.swift).
struct PlayButtonStyle: ButtonStyle {
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        IgniteButtonStyle(enabled: enabled, compact: true).makeBody(configuration: configuration)
    }
}

struct Parallelogram: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.height * 0.28
        var p = Path()
        p.move(to: CGPoint(x: r.minX + k, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

// MARK: - First-run safety gate (also reachable from Settings › Safety)

struct SafetyView: View {
    var isGate: Bool
    var onAccept: () -> Void
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            if isGate {
                VStack(spacing: 10) {
                    LumoMark(size: 84)
                    Text(L.t("app.name")).font(Theme.title(32)).foregroundStyle(.white)
                    Text(L.t("app.tagline")).font(Theme.body(13)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                    Menu {
                        ForEach(Lang.allCases, id: \.self) { l in Button(l.label) { store.setLang(l) } }
                    } label: {
                        Label(store.profile.settings.lang.label, systemImage: "globe")
                            .font(Theme.body(14, .bold))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                    .accessibilityIdentifier("langMenu")
                }
                .frame(width: 220)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Label(L.t("safety.title"), systemImage: "figure.stand").font(Theme.title(20)).foregroundStyle(Theme.amber)
                    ForEach(1...5, id: \.self) { i in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: ["square.dashed", "figure.stand", "person.2.fill", "light.beacon.max.fill", "clock"][i - 1])
                                .frame(width: 22).foregroundStyle(Theme.amber)
                            Text(L.t("safety.\(i)")).font(Theme.body(14, .medium)).foregroundStyle(.white)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.shield.fill").foregroundStyle(Theme.teal).frame(width: 22)
                        Text(L.t("safety.privacy")).font(Theme.body(14, .medium)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    }
                    if isGate {
                        Button(L.t("safety.agree")) { Haptics.shared.success(); SFX.shared.play(.go); onAccept() }
                            .buttonStyle(PlayButtonStyle())
                            .accessibilityIdentifier("safetyAgree")
                            .padding(.top, 4)
                    }
                }
                .padding(16)
                .background(MenuPanel(tint: Theme.amber))
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
    }
}

/// "Check your surroundings" agreement shown before every AR session.
struct SurroundingsCheck: View {
    var onAgree: () -> Void
    var onBack: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Text(L.t("check.title")).font(Theme.display(22)).foregroundStyle(.white)
                // build 7: a short, prominent driving reminder
                HStack(spacing: 8) {
                    Image(systemName: "car.fill").font(.system(size: 13, weight: .bold))
                    Text(L.t("check.drive")).font(Theme.body(13, .heavy)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.black)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(Theme.amber))
                .accessibilityIdentifier("checkDrive")
                ForEach(1...5, id: \.self) { i in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•").foregroundStyle(Theme.teal)
                        Text(L.t("check.\(i)")).font(Theme.body(13, .medium)).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 12) {
                    Button(L.t("common.back")) { onBack() }
                        .font(Theme.body(15, .heavy)).foregroundStyle(.white)
                        .frame(width: 120).padding(.vertical, 12)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .accessibilityIdentifier("checkBack")
                    Button(L.t("check.agree")) { Haptics.shared.success(); onAgree() }
                        .buttonStyle(PlayButtonStyle())
                        .accessibilityIdentifier("checkAgree")
                }
                .padding(.top, 4)
            }
            .padding(20)
            .frame(maxWidth: 560)
            .background(MenuPanel())
        }
    }
}

// MARK: - Main shell: top tab bar (Home · Armory · Standings · Store) + settings / spin

enum ShellTab: String, CaseIterable, Identifiable {
    case home, armory, standings, store
    var id: String { rawValue }
    var title: String { L.t("tab.\(rawValue)") }
}

struct HomeView: View {
    var open: (Screen) -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var tab: String = ShellTab.home.rawValue
    @State private var sheet: HomeSheet?
    @State private var chooseMode = false

    enum HomeSheet: String, Identifiable { case settings, spin, badge; var id: String { rawValue } }

    private var items: [RailItem] {
        [RailItem(id: ShellTab.home.rawValue, symbol: "house.fill", title: ShellTab.home.title),
         RailItem(id: ShellTab.armory.rawValue, symbol: "scope", title: ShellTab.armory.title),
         RailItem(id: ShellTab.standings.rawValue, symbol: "trophy.fill", title: ShellTab.standings.title),
         RailItem(id: ShellTab.store.rawValue, symbol: "bag.fill", title: ShellTab.store.title)]
    }

    var body: some View {
        ZStack {
            ArenaBackdrop()
            VStack(spacing: 0) {
                topBar
                Group {
                    switch ShellTab(rawValue: tab) ?? .home {
                    case .home: HomeTab(play: { SFX.shared.play(.tap); chooseMode = true }, spin: { sheet = .spin }, menuCovered: sheet != nil || chooseMode)
                    case .armory: ArmoryView(isSheet: false)
                    case .standings: RankingsView()
                    case .store: StoreView(spin: { sheet = .spin })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                NavDock(items: items, selection: $tab)
                    .padding(.bottom, 6)
            }
            if chooseMode {
                ChooseModeView(close: { chooseMode = false }, open: { s in chooseMode = false; open(s) })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: chooseMode)
        .onAppear {
            Music.shared.play(.menu)
            store.refreshDaily()
            store.payRanks()
        }
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .settings: SettingsView()
                case .spin: DailySpinView()
                case .badge: BadgeView()
                }
            }
            .environmentObject(store)
            .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
            .presentationBackground(Theme.night)
            .preferredColorScheme(.dark)
        }
    }

    private var topBar: some View {
        let lv = Progression.level(for: store.profile.xp)
        return HStack(spacing: 14) {
            LumoMark(size: 30)
            Text(Brand.short).font(Theme.display(20)).foregroundStyle(Theme.goldHi)
            Spacer()
            Button { sheet = .spin } label: {
                Rosette().fill(store.canSpin() ? Theme.gold : Color.white.opacity(0.5)).frame(width: 20, height: 20)
                    .overlay(alignment: .topTrailing) { if store.canSpin() { Circle().fill(Theme.teal).frame(width: 8, height: 8).offset(x: 4, y: -3) } }
            }
            .accessibilityIdentifier("spinButton")
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                Text("\(store.profile.sparks)").font(Theme.num(16))
            }
            .foregroundStyle(Theme.gold)
            .accessibilityIdentifier("sparksLabel")
            HStack(spacing: 4) {
                Text(L.lang == .ar ? "مستوى" : "LV").font(Theme.body(11, .heavy))
                Text("\(lv.level)").font(Theme.num(16))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(Capsule().fill(Theme.lapis.opacity(0.6)))
            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.6)))
            Button { sheet = .settings } label: { Image(systemName: "gearshape.fill").font(.system(size: 17, weight: .bold)) }
                .foregroundStyle(.white)
                .accessibilityIdentifier("settingsButton")
        }
        .padding(.horizontal, 22).padding(.vertical, 6)
    }
}

private struct HomeTab: View {
    var play: () -> Void
    var spin: () -> Void
    var menuCovered: Bool
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var thermal = ThermalWatch.shared

    var body: some View {
        let b = store.blaster
        HStack(alignment: .center, spacing: 10) {
            ProfileCard()

            // weapon showcase on the ziggurat podium (3D pauses while a sheet covers it or the phone is warm)
            VStack(spacing: 2) {
                VStack(spacing: 0) {
                    Text(b.name).font(Theme.display(26)).foregroundStyle(.white)
                    Text("\(b.cls.name) · \(b.rarity.name)").font(Theme.body(12, .heavy)).foregroundStyle(b.rarity.color)
                }
                ZStack {
                    HexPodium()
                    WeaponShowcase(blaster: b, skin: store.skin(for: b), pauseInMatch: true, paused: menuCovered || thermal.warm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(alignment: .trailing, spacing: 10) {
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L.t("home.secondary")).font(Theme.body(10, .bold)).foregroundStyle(Theme.dim)
                    WeaponThumb(model: store.secondary.model, height: 34)
                    Text(store.secondary.name).font(Theme.body(11, .heavy)).foregroundStyle(.white)
                }
                Button(L.t("home.play")) { play() }
                    .buttonStyle(IgniteButtonStyle())
                    .frame(width: 210)
                    .accessibilityIdentifier("playButton")
            }
            .frame(width: 220)
        }
        .padding(.horizontal, 22).padding(.vertical, 6)
    }
}

/// Thermal state for menus: when the iPhone is warm the menu 3D turntable shows a still picture instead.
final class ThermalWatch: ObservableObject {
    static let shared = ThermalWatch()
    @Published private(set) var warm = false
    private var token: NSObjectProtocol?
    init() {
        update()
        token = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.update() }
    }
    private func update() {
        let t = ProcessInfo.processInfo.thermalState
        let w = t == .serious || t == .critical
        if w != warm { warm = w }
    }
}

// MARK: - Choose mode (three big cards) → surroundings check → game

struct ChooseModeView: View {
    var close: () -> Void
    var open: (Screen) -> Void
    @State private var pending: Screen?
    @State private var soloMenu = false
    @State private var onlinePending = false
    @State private var onlineOpen = false
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        ZStack {
            ArenaBackdrop()
            VStack(spacing: 12) {
                MenuHeader(title: L.t("mode.choose"), back: close)
                HStack(spacing: 14) {
                    card(title: L.t("home.solo"), sub: L.t("home.solo.sub"), colors: [Color(hex: 0x1D3A9E), Color(hex: 0x0A1238)], id: "modeSolo",
                         art: AnyView(WeaponThumb(model: "d_quad", height: 96))) { withAnimation(.spring(response: 0.35)) { soloMenu = true } }
                    card(title: L.t("lobby.ffa"), sub: L.t("lobby.ffa.sub"), colors: [Color(hex: 0x8C5E1A), Color(hex: 0x2A1A06)], id: "modeFFA",
                         art: AnyView(ZStack {
                             WeaponThumb(model: "w_ar", height: 50).rotationEffect(.degrees(-28))
                             WeaponThumb(model: "w_ak", height: 50).scaleEffect(x: -1, y: 1).rotationEffect(.degrees(28))
                         })) { pending = .party(.ffa) }
                    card(title: L.t("lobby.teams"), sub: L.t("lobby.teams.sub"), colors: [Color(hex: 0x0E5A63), Color(hex: 0x06222A)], id: "modeTeams",
                         art: AnyView(HStack(spacing: -8) {
                             Image(systemName: "shield.lefthalf.filled").font(.system(size: 56)).foregroundStyle(Color(hex: 0x3DA9FF))
                             Image(systemName: "shield.righthalf.filled").font(.system(size: 56)).foregroundStyle(Theme.amber)
                         })) { pending = .party(.teams) }
                    card(title: L.lang == .ar ? "ساحة أونلاين" : "Online Arena", sub: L.lang == .ar ? "٢-٦ لاعبين حقيقيين بـ Game Center، نفس الموجات" : "2–6 real players via Game Center, same waves",
                         colors: [Color(hex: 0x5A2A6E), Color(hex: 0x1A0A24)], id: "modeOnline",
                         art: AnyView(Image(systemName: "globe.asia.australia.fill").font(.system(size: 56)).foregroundStyle(Theme.goldHi))) { onlinePending = true; pending = .solo }
                }
                HStack {
                    Button { pending = .practice } label: {
                        Label(L.t("home.practice"), systemImage: "target").font(Theme.body(14, .heavy))
                            .padding(.horizontal, 16).padding(.vertical, 9)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("modePractice")
                    Spacer()
                    Text(L.t("rewards.free")).font(Theme.body(11)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
            if soloMenu && pending == nil {
                SoloModeMenu(store: store, pick: { m in
                    switch m {
                    case .waves: pending = .solo
                    case .defend: pending = .defend
                    case .timeAttack: pending = .timeAttack
                    case .bossRush: pending = .bossRush
                    }
                }, close: { withAnimation { soloMenu = false } },
                   // build 11: treasure hunt is an optional extra (Settings › Gameplay), hidden by default
                   pickTreasure: store.profile.settings.treasureHunt ? ({ pending = .treasure } as (() -> Void)?) : nil)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if pending != nil {
                SurroundingsCheck(onAgree: {
                    if onlinePending { pending = nil; onlinePending = false; onlineOpen = true; return }
                    if let p = pending { pending = nil; soloMenu = false; open(p) }
                }, onBack: { pending = nil; onlinePending = false })
            }
            if onlineOpen {
                OnlineArenaView(close: { onlineOpen = false }, play: { onlineOpen = false; open(.solo) })
                    .transition(.opacity)
            }
        }
    }

    private func card(title: String, sub: String, colors: [Color], id: String, art: AnyView, action: @escaping () -> Void) -> some View {
        Button { Haptics.shared.tap(); SFX.shared.play(.tap); action() } label: {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                Circle().fill(Color.white.opacity(0.18)).frame(width: 120).offset(x: 60, y: -110)
                art.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.display(18)).foregroundStyle(Theme.goldHi)
                    Text(sub).font(Theme.body(11, .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                }
                .padding(12)
            }
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.2))
            .shadow(color: colors[0].opacity(0.4), radius: 10)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}


// MARK: - Solo modes menu (Waves · Defend the Core · Time Attack · Boss Rush)

struct SoloModeMenu: View {
    @ObservedObject var store: ProfileStore
    var pick: (SoloModeKind) -> Void
    var close: () -> Void
    /// Build 10: Babylon treasure hunt (not a ranked mode, so it is its own card).
    var pickTreasure: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea().onTapGesture { close() }
            VStack(spacing: 12) {
                HStack {
                    Text(L.lang == .ar ? "اختار نمط اللعب الفردي" : "CHOOSE A SOLO MODE").font(Theme.display(20))
                        .foregroundStyle(.white)
                    Spacer()
                    CircleIconButton(symbol: "xmark") { close() }
                        .accessibilityIdentifier("soloModesClose")
                }
                HStack(spacing: 12) {
                    ForEach(SoloModeKind.allCases) { m in modeCard(m) }
                    if let pt = pickTreasure { treasureCard(pt) }
                }
                Text(L.t("rewards.free")).font(Theme.body(11)).foregroundStyle(.white.opacity(0.65))
            }
            .padding(18)
            .frame(maxWidth: 900)
            .background(RoundedRectangle(cornerRadius: 24).fill(Theme.bg.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.white.opacity(0.15)))
            .padding(.horizontal, 20)
        }
    }

    private func best(_ m: SoloModeKind) -> String {
        let ar = L.lang == .ar
        switch m {
        case .waves:
            let w = store.profile.stats.bestWave
            return w > 0 ? (ar ? "أفضل موجة \(w)" : "Best wave \(w)") : (ar ? "ما لعبتها بعد" : "Not played yet")
        case .bossRush:
            guard let r = store.profile.runs.filter({ $0.modeKind == .bossRush }).max(by: { ProfileStore.rushRank($0) < ProfileStore.rushRank($1) }) else {
                return ar ? "ما لعبتها بعد" : "Not played yet"
            }
            if r.won == true, let s = r.seconds { return (ar ? "أسرع تصفية " : "Best clear ") + SoloModeMenu.clock(s) }
            return ar ? "أبعد زعيم \(r.wave)/5" : "Reached boss \(r.wave)/5"
        default:
            guard let b = store.profile.modeBest[m.rawValue] else { return ar ? "ما لعبتها بعد" : "Not played yet" }
            return (ar ? "أفضل نقاط " : "Best score ") + "\(b)"
        }
    }

    static func clock(_ s: Double) -> String {
        let t = max(0, Int(s.rounded()))
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    private func treasureCard(_ go: @escaping () -> Void) -> some View {
        let ar = L.lang == .ar
        let c: UInt32 = 0xFFD98A
        return Button { Haptics.shared.tap(); SFX.shared.play(.tap); go() } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(hex: c).opacity(0.9), Theme.lapis.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }
                .frame(height: 72)
                Text(ar ? "كنوز بابل" : "BABYLON TREASURE").font(Theme.display(14)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(ar ? "٦ آثار مخفية ورا وجوّه أثاث غرفتك. السكان يكشفها. ٣ دقايق" : "6 artifacts hidden behind and under your real furniture. Scan to find them. 3 min")
                    .font(Theme.body(10, .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label(ar ? "خبرة + شرارات، كلها = صندوق" : "XP + Sparks, all 6 = a cache", systemImage: "gift.fill").font(Theme.body(9, .bold)).foregroundStyle(Theme.amber).lineLimit(2)
                Text(store.profile.modeBest["treasure"].map { (ar ? "أفضل نقاط " : "Best score ") + "\($0)" } ?? (ar ? "جديد" : "New"))
                    .font(Theme.body(10, .heavy)).foregroundStyle(Color(hex: c)).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 244, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color(hex: c).opacity(0.6), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("solo_treasure")
    }

    private func modeCard(_ m: SoloModeKind) -> some View {
        Button { Haptics.shared.tap(); SFX.shared.play(.tap); pick(m) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(hex: m.hex).opacity(0.9), Color(hex: m.hex).opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: m.symbol).font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }
                .frame(height: 72)
                Text(m.title.uppercased()).font(Theme.display(14)).foregroundStyle(.white).lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(m.subtitle).font(Theme.body(10, .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label(m.rewardLine, systemImage: "gift.fill").font(Theme.body(9, .bold)).foregroundStyle(Theme.amber).lineLimit(2)
                Text(best(m)).font(Theme.body(10, .heavy)).foregroundStyle(Color(hex: m.hex)).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 244, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color(hex: m.hex).opacity(0.6), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("solo_" + m.rawValue)
    }
}
