import SwiftUI

@main
struct LumoTagApp: App {
    @StateObject private var store: ProfileStore

    init() {
        let args = ProcessInfo.processInfo.arguments
        let defaults: UserDefaults
        if args.contains("-uitest") {
            let suite = "lumotag.uitest"
            UserDefaults().removePersistentDomain(forName: suite)
            defaults = UserDefaults(suiteName: suite) ?? .standard
        } else {
            defaults = .standard
        }
        let s = ProfileStore(defaults: defaults)
        if let i = args.firstIndex(of: "-lang"), i + 1 < args.count, let l = Lang(rawValue: args[i + 1]) { s.setLang(l) }
        if args.contains("-skipSafety") { s.profile.settings.safetyAccepted = true }
        if args.contains("-richProfile") {
            s.profile.xp = 2600; s.profile.sparks = 640; s.profile.caches = 2
        }
        _store = StateObject(wrappedValue: s)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: store.profile.settings.lang.rawValue))
                .preferredColorScheme(.dark)
                .tint(Theme.cyan)
                .statusBarHidden(true)
        }
    }
}

enum Screen: Identifiable, Equatable {
    case solo, practice, party(GameMode), defend, timeAttack, bossRush
    var id: String {
        switch self {
        case .solo: return "solo"
        case .practice: return "practice"
        case .defend: return "defend"
        case .timeAttack: return "timeAttack"
        case .bossRush: return "bossRush"
        case .party(let m): return "party-" + m.rawValue
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var screen: Screen?
    @State private var showIntro = true
    @State private var iris = false
    @AppStorage("lumo.introSeen") private var introSeen = false

    var body: some View {
        ZStack {
            ArenaBackdrop()
            if store.profile.settings.safetyAccepted {
                HomeView(open: { s in
                    // through the gate: a short portal iris, then the match screen
                    SFX.shared.play(.portal, volume: 0.6); Haptics.shared.heavy()
                    iris = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + (AppEnv.uiTest ? 0.05 : 0.55)) { screen = s }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { iris = false }
                })
            } else {
                SafetyView(isGate: true) { store.profile.settings.safetyAccepted = true }
            }
            if showIntro && (store.profile.settings.intro || !introSeen) {
                IntroView(long: !introSeen) {
                    introSeen = true
                    withAnimation(.easeOut(duration: 0.45)) { showIntro = false }
                }
                .transition(.opacity)
                .zIndex(10)
            }
            if iris { PortalIris().zIndex(20) }
        }
        .onAppear {
            SFX.shared.enabled = store.profile.settings.sound
            Haptics.shared.enabled = store.profile.settings.haptics
            Music.shared.enabled = store.profile.settings.music
            PostFX.enabled = store.profile.settings.cinematic
            ArenaCore.occlusionWanted = store.profile.settings.occlusion
            GameConfig.settings = store.profile.settings
            PurchaseStore.shared.start(store: store)
            Music.shared.play(.menu)
        }
        .onChange(of: store.profile.settings) { _, s in
            SFX.shared.enabled = s.sound
            Haptics.shared.enabled = s.haptics
            Music.shared.enabled = s.music
            PostFX.enabled = s.cinematic
            ArenaCore.occlusionWanted = s.occlusion
            GameConfig.settings = s
        }
        .onChange(of: screen) { _, s in AppActivity.shared.inMatch = s != nil }
        .fullScreenCover(item: $screen) { s in
            Group {
                switch s {
                case .solo: SoloView(kind: .solo)
                case .practice: SoloView(kind: .practice)
                case .defend: SoloView(kind: .defend)
                case .timeAttack: SoloView(kind: .timeAttack)
                case .bossRush: SoloView(kind: .bossRush)
                case .party(let m): PartyView(store: store, mode: m)
                }
            }
            .environmentObject(store)
            .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
            .preferredColorScheme(.dark)
            .statusBarHidden(true)
        }
    }
}
