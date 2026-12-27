import SwiftUI

// MARK: - Shared menu pieces (landscape, deep blue / navy with teal-neon accents)

extension Theme {
    static let navy = Color(hex: 0x0B1533)
    static let teal = Color(hex: 0x2EE6C8)
    static let play = Color(hex: 0x39E46B)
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
    /// Build 19: only the top-most backdrop animates, and none while an opaque sheet covers the menu.
    @ObservedObject private var stack = BackdropStack.shared
    @ObservedObject private var menuBG = MenuBackground.shared
    @State private var token = 0
    var body: some View {
        let live = stack.animates(token)
        ZStack {
            // build 21: the equipped background (Store › Backgrounds, free or Pro) replaces the default blue grid
            if let l = menuBG.current {
                MenuLookBackdrop(look: l, animated: live)
            } else {
                BlueBackdrop(animated: live)
            }
            CinematicOverlay(animated: live)
        }
        .onAppear { if token == 0 { token = stack.push() } }
        .onDisappear { stack.pop(token); token = 0 }
    }
}

struct MenuPanel: View {
    var tint: Color = Theme.teal
    var body: some View { HeritagePanel(tint: tint) }
}

struct MenuHeader: View {
    let title: String
    var back: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button { Haptics.shared.tap(); back() } label: {
                Image(systemName: L.lang.isRTL ? "chevron.right" : "chevron.left").font(.system(size: 14, weight: .heavy))
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("menuBack")
            Text(title.uppercased()).font(Theme.display(MenuMetrics.title)).foregroundStyle(.white)
            Spacer()
        }
    }
}

/// Big green slanted PLAY-style button (build 8).
struct PlayButtonStyle: ButtonStyle {
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        IgniteButtonStyle(enabled: enabled, compact: false).makeBody(configuration: configuration)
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
                Text(L.t("check.title")).font(.system(size: 22, weight: .black, design: .rounded)).italic().foregroundStyle(.white)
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
    case home, armory, store, standings
    var id: String { rawValue }
    var title: String { L.t("tab.\(rawValue)") }
}

struct HomeView: View {
    var open: (Screen) -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var tab: ShellTab
    private let storeSection: StoreView.Section
    init(open: @escaping (Screen) -> Void, initialTab: ShellTab = .home, storeSection: StoreView.Section = .featured) {
        self.open = open
        self.storeSection = storeSection
        _tab = State(initialValue: initialTab)
    }
    @State private var sheet: HomeSheet?
    @State private var chooseMode = false
    @State private var chooseGroup: ArenaGroup = .solo

    enum HomeSheet: String, Identifiable { case settings, spin, badge, progress; var id: String { rawValue } }

    var body: some View {
        ZStack {
            ArenaBackdrop()
            VStack(spacing: 0) {
                topBar
                Group {
                    switch tab {
                    case .home: HomeTab(play: { g in SFX.shared.play(.tap); chooseGroup = g; chooseMode = true }, spin: { sheet = .spin },
                                        progress: { sheet = .progress }, armory: { tab = .armory }, menuCovered: sheet != nil || chooseMode)
                    case .armory: ArmoryView(isSheet: false)
                    case .standings: RankingsView(play: { tab = .home; chooseMode = true })
                    case .store: StoreView(spin: { sheet = .spin }, initialSection: storeSection)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if chooseMode {
                ChooseModeView(close: { chooseMode = false }, open: { s in chooseMode = false; open(s) }, initial: chooseGroup)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: chooseMode)
        .onAppear {
            Music.shared.play(.menu)
            store.refreshDaily()
            store.payRanks()
        }
        .onChange(of: tab) { _, t in TabMemory.save(t) }   // build 23: come back to the same tab
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .settings: SettingsView()
                case .spin: DailySpinView()
                case .badge: BadgeView()
                case .progress: ProgressSheet()
                }
            }
            .environmentObject(store)
            .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
            .presentationBackground(Theme.navy)
            .preferredColorScheme(.dark)
            .modifier(CoverIfOpaque(opaque: s == .badge))
        }
    }

    /// Build 17: one compact 40 pt bar. Tabs in the order of the game's flow (Home with PLAY, Armory, Store,
    /// Standings); on the other side the daily gift, Sparks, level and Settings. The background runs edge to edge,
    /// the buttons stay inside the safe area (clear of the Dynamic Island and the rounded corners).
    private var topBar: some View {
        let lv = Progression.level(for: store.profile.xp)
        return HStack(spacing: 8) {
            LumoMark(size: 24)
            HStack(spacing: 2) {
                ForEach(ShellTab.allCases) { t in
                    Button { Haptics.shared.tap(); tab = t } label: {
                        Text(t.title.uppercased()).font(.system(size: MenuMetrics.tab, weight: .black, design: .rounded))
                            .foregroundStyle(tab == t ? .white : .white.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.75)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(tab == t ? Theme.teal.opacity(0.28) : .clear))
                            .overlay(Capsule().strokeBorder(tab == t ? Theme.teal.opacity(0.9) : .clear, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tab_\(t.rawValue)")
                }
            }
            Spacer(minLength: 6)
            Button { sheet = .spin } label: {
                Image(systemName: "gift.fill").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(store.canSpin() ? Theme.amber : .white.opacity(0.7))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.black.opacity(0.28)))
                    .overlay(alignment: .topTrailing) { if store.canSpin() { Circle().fill(Color.red).frame(width: 7, height: 7) } }
            }
            .accessibilityIdentifier("spinButton")
            TopChip(symbol: "sparkles", text: "\(store.profile.sparks)", tint: Theme.amber)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sparksLabel")
            TopChip(symbol: "chevron.up.2", text: "\(lv.level)", tint: .white)
                .accessibilityLabel(L.f("home.level", lv.level))
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 15, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.black.opacity(0.28)))
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("settingsButton")
        }
        .frame(height: MenuMetrics.topBar)
        .padding(.horizontal, 8)
        .background(Theme.navy.opacity(0.6).ignoresSafeArea())
    }
}

/// Build 19 home: one grid with equal 10 pt gutters. Start side: your card (rank, XP, today's challenges, stats).
/// Centre: the weapon name sits right on top of its pedestal, and under it the sidearm + Customise as one group.
/// End side: one action panel (the three ways to play + the big PLAY).
private struct HomeTab: View {
    var play: (ArenaGroup) -> Void
    var spin: () -> Void
    var progress: () -> Void
    var armory: () -> Void
    var menuCovered: Bool
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var thermal = ThermalWatch.shared

    var body: some View {
        let b = store.blaster
        let ar = L.lang == .ar
        HStack(alignment: .top, spacing: MenuMetrics.gap) {
            HomeProfileCard24(spin: spin, progress: progress)   // build 24: full profile panel
                .frame(width: 196)
                .frame(maxHeight: .infinity)

            // centre: name on the pedestal, then sidearm + customise together
            VStack(spacing: 6) {
                ZStack(alignment: .top) {
                    WeaponShowcase(blaster: b, skin: store.skin(for: b), pauseInMatch: true, paused: menuCovered || thermal.warm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, 34)
                        .clipped()
                    VStack(spacing: 1) {
                        HStack(spacing: 6) {
                            Text(b.name.uppercased()).font(Theme.display(20)).foregroundStyle(.white).lineLimit(1)
                            if store.skin(for: b).isPro { ProBadge() }
                        }
                        Text("\(b.cls.name) · \(b.rarity.name) · \(store.skin(for: b).name)").font(Theme.body(MenuMetrics.caption, .heavy))
                            .foregroundStyle(b.rarity.color).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.28)))
                }
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        WeaponThumb(model: store.secondary.model, height: 20)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L.t("home.secondary")).font(Theme.body(9.5, .bold)).foregroundStyle(Theme.dim)
                            Text(store.secondary.name).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(.white).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 10).frame(height: 34)
                    .background(Capsule().fill(Color.black.opacity(0.3)))
                    .accessibilityIdentifier("homeSecondary")
                    Button { Haptics.shared.tap(); armory() } label: {
                        Label(ar ? "تخصيص السلاح" : "Customise weapon", systemImage: "slider.horizontal.3")
                            .font(Theme.body(MenuMetrics.body, .heavy))
                            .padding(.horizontal, 14).frame(height: 34)
                            .background(Capsule().fill(Theme.teal.opacity(0.22)))
                            .overlay(Capsule().strokeBorder(Theme.teal.opacity(0.8)))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("homeCustomise")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HomePlayPanel(open: play)
                .frame(width: 196)
                .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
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
    /// Build 24: which tab opens first (Training · Solo · Vs bots · Same room · Online).
    var initial: ArenaGroup = .solo
    @State private var pending: Screen?
    @State private var soloMenu = false
    @State private var onlinePending = false
    @State private var onlineOpen = false
    @State private var group: ArenaGroup = .solo
    @State private var didInit = false
    @State private var arenaPick: ArenaMode?
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        ZStack {
            ArenaBackdrop()
            VStack(spacing: 10) {
                MenuHeader(title: L.t("mode.choose"), back: close)
                ModeGroupTabs(group: $group)
                Group {
                    switch group {
                    case .training:
                        VStack(alignment: .leading, spacing: 10) {
                            ArenaModeGrid(group: .training) { m in arenaPick = m }
                            HStack {
                                Button { pending = .practice } label: {
                                    Label(L.t("home.practice"), systemImage: "target").font(Theme.body(MenuMetrics.body, .heavy))
                                        .padding(.horizontal, 14).padding(.vertical, 7)
                                        .background(Capsule().fill(Color.white.opacity(0.14)))
                                }
                                .foregroundStyle(.white)
                                .accessibilityIdentifier("modePractice")
                                // build 23: Long Range challenge — rift targets at 50 / 75 / 100 m, use the zoom
                                Button { pending = .longRange } label: {
                                    Label(L.lang == .ar ? "المدى البعيد" : "Long Range", systemImage: "scope").font(Theme.body(MenuMetrics.body, .heavy))
                                        .padding(.horizontal, 14).padding(.vertical, 7)
                                        .background(Capsule().fill(Color.white.opacity(0.14)))
                                }
                                .foregroundStyle(.white)
                                .accessibilityIdentifier("modeLongRange")
                                Spacer()
                            }
                        }
                    case .solo:
                        HStack(spacing: 10) {
                            card(title: L.t("home.solo"), sub: L.t("home.solo.sub"), colors: [Color(hex: 0xFF8A3D), Color(hex: 0xD7263D)], id: "modeSolo",
                                 art: AnyView(WeaponThumb(model: "d_quad", height: 70))) { withAnimation(.spring(response: 0.35)) { soloMenu = true } }
                            Spacer(minLength: 0)
                        }
                    case .bots:
                        ArenaModeGrid(group: .bots) { m in arenaPick = m }
                    case .room:
                        HStack(spacing: 10) {
                            card(title: L.t("lobby.ffa"), sub: L.t("lobby.ffa.sub"), colors: [Color(hex: 0xFF4F7B), Color(hex: 0x8E1E5A)], id: "modeFFA",
                                 art: AnyView(ZStack {
                                     WeaponThumb(model: "w_ar", height: 38).rotationEffect(.degrees(-28))
                                     WeaponThumb(model: "w_ak", height: 38).scaleEffect(x: -1, y: 1).rotationEffect(.degrees(28))
                                 })) { pending = .party(.ffa) }
                            card(title: L.t("lobby.teams"), sub: L.t("lobby.teams.sub"), colors: [Color(hex: 0x7B5CFF), Color(hex: 0x2B2A8C)], id: "modeTeams",
                                 art: AnyView(HStack(spacing: -8) {
                                     Image(systemName: "shield.lefthalf.filled").font(.system(size: 42)).foregroundStyle(Color(hex: 0x3DA9FF))
                                     Image(systemName: "shield.righthalf.filled").font(.system(size: 42)).foregroundStyle(Theme.amber)
                                 })) { pending = .party(.teams) }
                            Spacer(minLength: 0)
                        }
                    case .online:
                        HStack(spacing: 10) {
                            card(title: L.lang == .ar ? "ساحة أونلاين" : "Online Arena", sub: L.lang == .ar ? "2-6 لاعبين حقيقيين بـ Game Center، نفس الموجات" : "2–6 real players via Game Center, same waves",
                                 colors: [Color(hex: 0x1FB2E6), Color(hex: 0x0B4C8C)], id: "modeOnline",
                                 art: AnyView(Image(systemName: "globe.asia.australia.fill").font(.system(size: 42)).foregroundStyle(.white))) { onlinePending = true; pending = .solo }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack {
                    Spacer()
                    Text(L.t("rewards.free")).font(Theme.body(11)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
            if soloMenu && pending == nil {
                SoloModeMenu(store: store, pick: { m in
                    switch m {
                    case .waves: pending = .solo
                    case .defend: pending = .defend
                    case .timeAttack: pending = .timeAttack
                    case .bossRush: pending = .bossRush
                    }
                }, close: { withAnimation { soloMenu = false } },
                   // build 12: treasure hunt is one more card in the solo menu (its room scan only runs inside that mode)
                   pickTreasure: { pending = .treasure })
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if let m = arenaPick, pending == nil {
                ArenaIntroCard(mode: m, start: { d, k in arenaPick = nil; pending = .arena(m, d, k) }, close: { arenaPick = nil })
                    .transition(.opacity)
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
        .onAppear { if !didInit { didInit = true; group = initial } }
    }

    private func card(title: String, sub: String, colors: [Color], id: String, art: AnyView, action: @escaping () -> Void) -> some View {
        Button { Haptics.shared.tap(); SFX.shared.play(.tap); action() } label: {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                Circle().fill(Color.white.opacity(0.16)).frame(width: 96).offset(x: 50, y: -90)
                art.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased()).font(Theme.display(MenuMetrics.heading)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                    Text(sub).font(Theme.body(MenuMetrics.caption, .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
            }
            .frame(maxHeight: 250)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            .shadow(color: colors[0].opacity(0.35), radius: 8)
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
                    Text(L.lang == .ar ? "اختار نمط اللعب الفردي" : "CHOOSE A SOLO MODE").font(Theme.display(MenuMetrics.title))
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
            .padding(14)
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
        let c: UInt32 = 0xFFC13D
        return Button { Haptics.shared.tap(); SFX.shared.play(.tap); go() } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(hex: c).opacity(0.9), Color(hex: c).opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }
                .frame(height: 58)
                Text(ar ? "كنوز بابل" : "BABYLON TREASURE").font(Theme.display(13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(ar ? "6 آثار مخفية ورا وجوّه أثاث غرفتك. السكان يكشفها. 3 دقايق" : "6 artifacts hidden behind and under your real furniture. Scan to find them. 3 min")
                    .font(Theme.body(10, .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label(ar ? "خبرة + شرارات، كلها = صندوق" : "XP + Sparks, all 6 = a cache", systemImage: "gift.fill").font(Theme.body(9, .bold)).foregroundStyle(Theme.amber).lineLimit(2)
                Text(store.profile.modeBest["treasure"].map { (ar ? "أفضل نقاط " : "Best score ") + "\($0)" } ?? (ar ? "جديد" : "New"))
                    .font(Theme.body(10, .heavy)).foregroundStyle(Color(hex: c)).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 196, maxHeight: 214, alignment: .topLeading)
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
                .frame(height: 58)
                Text(m.title.uppercased()).font(Theme.display(13)).foregroundStyle(.white).lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(m.subtitle).font(Theme.body(10, .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label(m.rewardLine, systemImage: "gift.fill").font(Theme.body(9, .bold)).foregroundStyle(Theme.amber).lineLimit(2)
                Text(best(m)).font(Theme.body(10, .heavy)).foregroundStyle(Color(hex: m.hex)).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 196, maxHeight: 214, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color(hex: m.hex).opacity(0.6), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("solo_" + m.rawValue)
    }
}
