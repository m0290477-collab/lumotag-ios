import SwiftUI

enum Screen: Equatable {
    case splash, signIn, home, modes, armory, store, spin, ranks, results
    case onboarding, profile, leagues
    case match(GameMode)
    // build 39
    case items, season, lobby
    // build 40
    case achievements
}

/// Build 39: Sign in with Apple is on (capability APPLE_ID_AUTH + iCloud on the App ID, entitlements in the app).
enum Flags {
    static let appleSignIn = true
    /// League tables on Game Center recurring leaderboards: off until the owner OKs creating them in App Store Connect
    /// (babylon.league.weekly / .season / .weekend). The leagues run on the phone until then.
    static let leaguesGC = false
}

final class AppModel: ObservableObject {
    @Published private(set) var screen: Screen = .splash
    @Published var toast: String?
    @Published var showSettings = false
    var lastResult: MatchResult?
    var lastPlace: Int?
    var lastNewBest = false
    var lastSparksBefore = 0
    /// League Points the last match gave.
    var lastLP = 0
    /// The next Time Attack run counts for the weekend tournament.
    var weekendRun = false
    /// Store tab to open (Home tiles jump straight to Crates / Spins).
    var storeTab: String?
    /// Build 39: party mode picked in Modes (the lobby opens on it).
    var partyMode: GameMode = .ffa

    init(start: Screen = .splash) { screen = start }

    func go(_ s: Screen) {
        withAnimation(.easeInOut(duration: 0.28)) { screen = s }
    }

    func say(_ text: String) {
        withAnimation(.spring(duration: 0.3)) { toast = text }
        let t = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.toast == t { withAnimation(.easeOut(duration: 0.25)) { self?.toast = nil } }
        }
    }
}

@main
struct BabylonApp: App {
    @StateObject private var store = ProfileStore()
    @StateObject private var app = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(app)
                .onAppear { Boot.run(store) }
                .onChange(of: phase) { _, p in if p == .active { Quality.shared.refresh() } }
        }
    }
}

enum Boot {
    static func run(_ store: ProfileStore) {
        // build 39: a newer iCloud copy of the save (reinstall / new phone on the same Apple ID) comes back by itself
        if CloudSave.shared.restoreIfNewer(into: store) { apply(store.profile.settings) }
        CloudSave.shared.onRemoteChange = { d in
            if let p = try? JSONDecoder().decode(Profile.self, from: d), p.matches > store.profile.matches, p.progressWeight >= store.profile.progressWeight { store.profile = p }
        }
        if let u = store.profile.x.appleUser {
            AppleSignIn.check(u) { ok in if !ok { store.update { $0.x.appleUser = nil; if $0.signIn == .apple { $0.signIn = .guest } } } }
        }
        store.update { Season39.roll(&$0); Deals39.markSeen(&$0) }
        apply(store.profile.settings)
        store.rollLeague()
        Task { @MainActor in Shop.shared.start(store: store) }
        Task { @MainActor in await LootRules.shared.check() }
        InviteListener.shared.profile = { store.profile }
        if store.profile.signIn == .gameCenter {
            GameCenter.shared.onSignedIn = {
                InviteListener.shared.register()
                store.update { $0.name = GameCenter.shared.alias }
                Task { await GameCenter.shared.syncBests(store) }
            }
            GameCenter.shared.signIn(interactive: false)
        }
    }
    static func apply(_ s: GameSettings) {
        SFX.shared.soundOn = s.sound
        SFX.shared.musicOn = s.music
        SFX.shared.master = Float(s.master)
        SFX.shared.sfxVolume = Float(s.sfxVolume)
        SFX.shared.musicVolume = Float(s.musicVolume)
        SFX.shared.voiceVolume = Float(s.voiceVolume)
        Haptics.shared.on = s.haptics
        Haptics.shared.strength = Float(s.hapticStrength)
        Quality.shared.allow60 = s.fps60
        Quality.shared.density = s.effectsDensity
        Quality.shared.preset = s.qualityPreset
        Quality.shared.batterySaver = s.batterySaver
        L.current = L.resolve(s.lang)
    }
}

struct RootView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Group {
                switch app.screen {
                case .splash: SplashView()
                case .signIn: SignInView()
                case .home: HomeView()
                case .modes: ModesView()
                case .armory: ArmoryView()
                case .store: StoreView()
                case .spin: SpinView()
                case .ranks: RanksView()
                case .results: ResultsView()
                case .onboarding: OnboardingView()
                case .profile: ProfileView()
                case .leagues: LeaguesView()
                case .match(let m): MatchView(mode: m, store: store)
                case .items: MyItemsView()
                case .season: SeasonView()
                case .lobby: LobbyView()
                case .achievements: AchievementsView()
                }
            }
            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.03)), removal: .opacity))
            .id(screenKey)
            if let t = app.toast {
                VStack { Toast(text: t).padding(.top, 14); Spacer() }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .environment(\.layoutDirection, L.layout)
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            InviteListener.shared.onInvite = { app.go(.lobby) }
            CurrencyChip.onTap = {
                app.storeTab = StoreTab.coins.rawValue
                NotificationCenter.default.post(name: .openSparks, object: nil)
                if app.screen != .store { app.go(.store) }
            }
        }
        .onReceive(Net39.shared.$startMode) { m in
            if let m, Net39.shared.active { app.go(.match(m)) }
        }
        .fullScreenCover(isPresented: $app.showSettings) { SettingsView().environmentObject(store).environmentObject(app) }
        .onChange(of: app.screen) { _, s in
            switch s {
            case .match: SFX.shared.playMusic(nil)
            default: SFX.shared.playMusic(Music40.track(store.profile.wearing(.music)))
            }
        }
    }

    private var screenKey: String {
        switch app.screen {
        case .match(let m): return "match-" + m.rawValue
        default: return String(describing: app.screen)
        }
    }
}
