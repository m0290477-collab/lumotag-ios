import SwiftUI

// MARK: - Shared menu pieces (landscape, deep blue / navy with teal-neon accents)

extension Theme {
    static let navy = Color(hex: 0x0B0B0D)   // build 33 obsidian (b29 warm dusk 0x1A110D)
    static let teal = Color(hex: 0xD4AF5A)   // build 33 gold (b30 amber 0xE8A93E)
    static let play = Color(hex: 0xD4AF5A)   // build 33 gold (b8 green 0x39E46B)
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
        case .common: return ar ? "عادي" : L.tr("Common")
        case .rare: return ar ? "نادر" : L.tr("Rare")
        case .epic: return ar ? "ملحمي" : L.tr("Epic")
        case .legendary: return ar ? "أسطوري" : L.tr("Legendary")
        }
    }
}

extension Blaster {
    var rarity: Rarity {
        switch id {
        case "smg", "shotgun", "blade", "stun": return .rare
        case "magnum", "ak", "tempest", "maul": return .epic
        case "sniper", "launcher", "lmg", "gravity": return .legendary
        default: return Rarity(rawValue: Arsenal28.tier(self)) ?? .common   // build 28: new weapons by unlock level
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
        .onAppear { if token == 0 { token = stack.push() }; Perf30.markLaunchDone() }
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
                Image(systemName: L.lang.isRTL ? "chevron.right" : "chevron.left").font(.system(size: 14, weight: .bold))
                    .frame(width: 32, height: 32)
                    .background(ChamferRect33(cut: 5).fill(Color.white.opacity(0.04)))
                    .overlay(ChamferRect33(cut: 5).strokeBorder(Obsidian33.line, lineWidth: 1))
            }
            .foregroundStyle(Color(hex: Obsidian33.goldHi))
            .accessibilityIdentifier("menuBack")
            Text(title.uppercased()).font(Theme.display(MenuMetrics.title + 1)).foregroundStyle(Color(hex: Obsidian33.goldHi))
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
                        ForEach(Lang.selectable, id: \.self) { l in Button(l.label) { store.setLang(l) } }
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
                Text(L.t("check.title")).font(Obsidian33.serif(22, .semibold)).foregroundStyle(.white)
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
    case home, armory, store, progress, standings   // build 35: Progress (challenges / ranks / stats moved off Home)
    var id: String { rawValue }
    var title: String { L.t("tab.\(rawValue)") }
}

struct HomeView: View {
    var open: (Screen) -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var tab: ShellTab
    private let storeSection: StoreView.Section
    private let armorySlot: ArmoryView.Slot
    init(open: @escaping (Screen) -> Void, initialTab: ShellTab = .home, storeSection: StoreView.Section = .featured,
         armorySlot: ArmoryView.Slot = .primary) {
        self.open = open
        self.storeSection = storeSection
        self.armorySlot = armorySlot
        _tab = State(initialValue: initialTab)
    }
    @State private var sheet: HomeSheet?
    @State private var chooseMode = false
    @State private var chooseGroup: ArenaGroup = .solo
    /// Build 25: START on the Home hero tile launches that mode straight away (through the picker's launch flow).
    @State private var chooseLaunch: String?

    enum HomeSheet: String, Identifiable { case settings, spin, badge, progress; var id: String { rawValue } }

    var body: some View {
        ZStack {
            ArenaBackdrop()
            VStack(spacing: 0) {
                topBar
                Group {
                    switch tab {
                    // build 35: the d1-mockup Home (wordmark, small profile card, weapon on a gold pedestal, one PLAY)
                    case .home: HomeTab35(play: { g in SFX.shared.play(.tap); chooseGroup = g; chooseLaunch = nil; chooseMode = true },
                                          start: { id in chooseLaunch = id; chooseGroup = ModeCatalog25.mode(id: id)?.group ?? .solo; chooseMode = true },
                                          progress: { tab = .progress }, armory: { tab = .armory })
                    case .progress: ProgressTab35(spin: { sheet = .spin })
                    case .armory: ArmoryView(isSheet: false, initialSlot: armorySlot)
                    case .standings: RankingsView(play: { tab = .home; chooseMode = true })
                    case .store: StoreView(spin: { sheet = .spin }, initialSection: storeSection)
                    }
                }
                // build 25: the tab content takes exactly the space under the top bar and never pushes it off the
                // top of the screen (Armory › Field Kit did on build 24); anything taller scrolls inside its panel
                // build 26b: minWidth/minHeight 0 pin it to the proposed size (a taller Store column still pushed the top bar
                // off the screen on iPhone 16e); any overflow is cut at the bottom, never at the top bar
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipped()
            }
            if chooseMode {
                ChooseModeView(close: { chooseMode = false; chooseLaunch = nil }, open: { s in chooseMode = false; chooseLaunch = nil; open(s) },
                               initial: chooseGroup, autoLaunch: chooseLaunch)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: chooseMode)
        .onAppear {
            Music.shared.play(.menu)
            store.refreshDaily()
            store.payRanks()
        }
        .onChange(of: tab) { _, t in TabMemory.save(t); PortalScene.shared.scene = t.rawValue }   // build 23: come back to the same tab
        .onAppear { PortalScene.shared.scene = tab.rawValue }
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
        HStack(spacing: 8) {
            LumoMark(size: 24)
            HStack(spacing: 4) {
                ForEach(ShellTab.allCases) { t in
                    // build 26: mode-screen tabs (italic caps, glowing underline in the screen's colour)
                    Button { Haptics.shared.tap(); tab = t } label: {
                        TopTab26(title: t.title, selected: tab == t, tint: PortalScene.accent(t.rawValue))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tab_\(t.rawValue)")
                }
            }
            Spacer(minLength: 6)
            Button { sheet = .spin } label: {
                Image(systemName: "gift.fill").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(store.canSpin() ? Theme.amber : Theme.text.opacity(0.7))
                    .frame(width: 30, height: 30)
                    .background(ChamferRect33(cut: 6).fill(Obsidian33.tileFill))
                    .overlay(ChamferRect33(cut: 6).strokeBorder(Obsidian33.line, lineWidth: 1))
                    .overlay(alignment: .topTrailing) { if store.canSpin() { Circle().fill(Color.red).frame(width: 7, height: 7) } }
            }
            .accessibilityIdentifier("spinButton")
            TopChip(symbol: "sparkles", text: "\(store.profile.sparks)", tint: Theme.amber)
                .contentTransition(.numericText())   // build 36: the balance counts up
                .animation(.easeOut(duration: 0.7), value: store.profile.sparks)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sparksLabel")
            // build 36: the level lives on the Home card and in Progress (this chip repeated it on every tab)
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 15, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(ChamferRect33(cut: 6).fill(Obsidian33.tileFill))
                    .overlay(ChamferRect33(cut: 6).strokeBorder(Obsidian33.line, lineWidth: 1))
            }
            .foregroundStyle(Color(hex: Obsidian33.goldHi))
            .accessibilityIdentifier("settingsButton")
        }
        .frame(height: MenuMetrics.topBar)
        .padding(.horizontal, 8)
        // build 33: a black stone strip with an engraved gold line under the tabs (b29: bronze strip)
        .background(
            LinearGradient(colors: [Color(hex: 0x0C0C0E).opacity(0.92), Color(hex: 0x0C0C0E).opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 2) {
                        Rectangle().fill(LinearGradient(colors: [.clear, Color(hex: Obsidian33.gold).opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
                        Rectangle().fill(LinearGradient(colors: [.clear, Color(hex: Obsidian33.gold).opacity(0.18), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 0.5)
                    }
                }
                .ignoresSafeArea()
        )
    }
}

/// Build 19 home: one grid with equal 10 pt gutters. Start side: your card (rank, XP, today's challenges, stats).
/// Centre: the weapon name sits right on top of its pedestal, and under it the sidearm + Customise as one group.
/// End side: one action panel (the three ways to play + the big PLAY).
private struct HomeTab: View {
    var play: (ArenaGroup) -> Void
    var start: (String) -> Void = { _ in }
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

            // build 26: centre = the equipped weapon as a key-art card (portal stage, same look as the mode art);
            // name + chips on the picture, sidearm + Customise under it. Tap the picture = Armory.
            VStack(spacing: 7) {
                Button { Haptics.shared.tap(); armory() } label: {
                    ZStack(alignment: .bottomLeading) {
                        GearArt(blaster: b)
                        LinearGradient(colors: [.clear, Color.black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                        VStack(alignment: .leading, spacing: 4) {
                            ArchetypeTag27(blaster: b)
                            HStack(spacing: 6) {
                                Text(b.name.uppercased()).font(Theme.display(20)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                                    .shadow(color: .black.opacity(0.7), radius: 3)
                                if store.skin(for: b).isPro { ProBadge() }
                            }
                            HStack(spacing: 4) {
                                ModeChip(symbol: "diamond.fill", text: b.rarity.name, tint: b.rarity.color)
                                ModeChip(symbol: "paintpalette.fill", text: store.skin(for: b).name)
                            }
                        }
                        .padding(10)
                    }
                    .clipShape(ChamferRect33())
                    .overlay(ObsidianFrameOnly33())   // build 33: engraved gold frame, no glow
                }
                .buttonStyle(PressScale())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("homeWeaponCard")
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        WeaponThumb(model: store.secondary.gearKey, height: 20)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L.t("home.secondary")).font(Theme.body(9.5, .bold)).foregroundStyle(Theme.dim)
                            Text(store.secondary.name).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(.white).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 10).frame(height: 34)
                    .glass26(radius: 17)
                    .accessibilityIdentifier("homeSecondary")
                    Button { Haptics.shared.tap(); armory() } label: {
                        // build 26: on narrow phones (16e) the long label would end in "…", so fall back to the short one
                        ViewThatFits(in: .horizontal) {
                            Label(ar ? "تخصيص السلاح" : L.tr("Customise weapon"), systemImage: "slider.horizontal.3").fixedSize()
                            Label(ar ? "تخصيص" : L.tr("Customise"), systemImage: "slider.horizontal.3").fixedSize()
                        }
                            .font(Theme.body(MenuMetrics.body, .heavy)).lineLimit(1)
                            .padding(.horizontal, 14).frame(height: 34)
                            .foregroundStyle(Color(hex: Obsidian33.goldHi))
                            .background(ChamferRect33(cut: 6).fill(Color(hex: Obsidian33.gold).opacity(0.08)))
                            .overlay(ChamferRect33(cut: 6).strokeBorder(Obsidian33.line, lineWidth: 1))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("homeCustomise")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // build 25: one large hero tile with the selected mode's key art + START (tap the art = mode picker)
            HomeHeroTile25(choose: { g in play(g) }, start: start)
                .frame(width: 236)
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
    /// Build 25: START from the Home hero tile: launch this mode right away.
    var autoLaunch: String? = nil
    @State private var pending: Screen?
    @State private var onlinePending = false
    @State private var onlineOpen = false
    @State private var didInit = false
    @State private var arenaPick: ArenaMode?
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        ZStack {
            // build 25: full-screen mode picker: category tabs, a carousel of key-art tiles, the selected one large
            // with its rules and rewards; START launches it
            ModePicker25(initial: initial, close: close, launch: launch)
            if let m = arenaPick, pending == nil {
                ArenaIntroCard(mode: m, start: { d, k in arenaPick = nil; go(.arena(m, d, k)) }, close: { arenaPick = nil })
                    .transition(.opacity)
            }
            if pending != nil {
                SurroundingsCheck(onAgree: {
                    SurroundingsOnce36.agreed = true
                    if onlinePending { pending = nil; onlinePending = false; onlineOpen = true; return }
                    if let p = pending { pending = nil; open(p) }
                }, onBack: { pending = nil; onlinePending = false })
            }
            // build 28: the Online Arena lobby is gone (Online removed from play)
        }
        .onAppear {
            MatchPreload36.warm(store)   // build 36: models ready before START
            guard !didInit else { return }
            didInit = true
            if let id = autoLaunch, let m = ModeCatalog25.mode(id: id), !m.locked(level: store.level) { launch(m) }
        }
    }

    private func launch(_ m: PlayMode25) {
        switch m.launch {
        case .screen(let s): go(s)
        // build 36: the intro card repeated the rules already on the mode screen; it stays only where you pick
        // something (robot difficulty, drill type)
        case .arena(let a):
            if a.hasDifficulty || a == .aimDrills { arenaPick = a } else { go(.arena(a, .normal, .flick)) }
        case .online: break   // build 28: Online removed from play
        }
    }

    /// Build 36: the surroundings card once per launch (it came before every single match).
    private func go(_ s: Screen) {
        if SurroundingsOnce36.agreed { open(s) } else { pending = s }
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
                    Text(L.lang == .ar ? "اختار نمط اللعب الفردي" : L.tr("CHOOSE A SOLO MODE")).font(Theme.display(MenuMetrics.title))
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
            .background(ChamferRect33(cut: 4.8).fill(Theme.bg.opacity(0.96)))
            .overlay(ChamferRect33(cut: 4.8).strokeBorder(Color.white.opacity(0.15)))
            .padding(.horizontal, 20)
        }
    }

    private func best(_ m: SoloModeKind) -> String {
        let ar = L.lang == .ar
        switch m {
        case .waves:
            let w = store.profile.stats.bestWave
            return w > 0 ? (ar ? "أفضل موجة \(w)" : L.trf("Best wave {0}", "\(w)")) : (ar ? "ما لعبتها بعد" : L.tr("Not played yet"))
        case .bossRush:
            guard let r = store.profile.runs.filter({ $0.modeKind == .bossRush }).max(by: { ProfileStore.rushRank($0) < ProfileStore.rushRank($1) }) else {
                return ar ? "ما لعبتها بعد" : L.tr("Not played yet")
            }
            if r.won == true, let s = r.seconds { return (ar ? "أسرع تصفية " : L.tr("Best clear ")) + SoloModeMenu.clock(s) }
            return ar ? "أبعد زعيم \(r.wave)/5" : L.trf("Reached boss {0}/5", "\(r.wave)")
        default:
            guard let b = store.profile.modeBest[m.rawValue] else { return ar ? "ما لعبتها بعد" : L.tr("Not played yet") }
            return (ar ? "أفضل نقاط " : L.tr("Best score ")) + "\(b)"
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
                    ChamferRect33(cut: 3.6).fill(LinearGradient(colors: [Color(hex: c).opacity(0.9), Color(hex: c).opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }
                .frame(height: 58)
                Text(ar ? "كنوز بابل" : L.tr("BABYLON TREASURE")).font(Theme.display(13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(ar ? "6 آثار مخفية ورا وجوّه أثاث غرفتك. السكان يكشفها. 3 دقايق" : L.tr("6 artifacts hidden behind and under your real furniture. Scan to find them. 3 min"))
                    .font(Theme.body(10, .semibold)).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label(ar ? "خبرة + شرارات، كلها = صندوق" : L.tr("XP + Sparks, all 6 = a cache"), systemImage: "gift.fill").font(Theme.body(9, .bold)).foregroundStyle(Theme.amber).lineLimit(2)
                Text(store.profile.modeBest["treasure"].map { (ar ? "أفضل نقاط " : L.tr("Best score ")) + "\($0)" } ?? (ar ? "جديد" : L.tr("New")))
                    .font(Theme.body(10, .heavy)).foregroundStyle(Color(hex: c)).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 196, maxHeight: 214, alignment: .topLeading)
            .background(ChamferRect33(cut: 4.8).fill(Color.white.opacity(0.06)))
            .overlay(ChamferRect33(cut: 4.8).strokeBorder(Color(hex: c).opacity(0.6), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("solo_treasure")
    }

    private func modeCard(_ m: SoloModeKind) -> some View {
        Button { Haptics.shared.tap(); SFX.shared.play(.tap); pick(m) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    ChamferRect33(cut: 3.6).fill(LinearGradient(colors: [Obsidian33.modeTint.opacity(0.9), Obsidian33.modeTint.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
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
                Text(best(m)).font(Theme.body(10, .heavy)).foregroundStyle(Obsidian33.modeTint).lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 196, maxHeight: 214, alignment: .topLeading)
            .background(ChamferRect33(cut: 4.8).fill(Color.white.opacity(0.06)))
            .overlay(ChamferRect33(cut: 4.8).strokeBorder(Obsidian33.modeTint.opacity(0.6), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("solo_" + m.rawValue)
    }
}
