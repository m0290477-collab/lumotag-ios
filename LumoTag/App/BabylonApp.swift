import SwiftUI

enum Screen: Equatable {
    case splash, signIn, home, modes, armory, store, spin, ranks, results
    case onboarding, profile, leagues
    case match(GameMode)
}

/// Apple sign-in needs the "Sign in with Apple" capability on the App ID, which this build does not have yet.
/// Flip to true once the capability and entitlement are added.
enum Flags {
    static let appleSignIn = false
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
        apply(store.profile.settings)
        store.rollLeague()
        Task { @MainActor in Shop.shared.start(store: store) }
        Task { @MainActor in await LootRules.shared.check() }
        if store.profile.signIn == .gameCenter {
            GameCenter.shared.onSignedIn = {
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
        .fullScreenCover(isPresented: $app.showSettings) { SettingsView().environmentObject(store).environmentObject(app) }
        .onChange(of: app.screen) { _, s in
            switch s {
            case .match: SFX.shared.playMusic(nil)
            default: SFX.shared.playMusic("music_menu")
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
