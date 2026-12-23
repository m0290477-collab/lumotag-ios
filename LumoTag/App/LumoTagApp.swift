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
    case solo, practice, party(GameMode)
    var id: String {
        switch self {
        case .solo: return "solo"
        case .practice: return "practice"
        case .party(let m): return "party-" + m.rawValue
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var screen: Screen?

    var body: some View {
        ZStack {
            ArenaBackdrop()
            if store.profile.settings.safetyAccepted {
                HomeView(open: { screen = $0 })
            } else {
                SafetyView(isGate: true) { store.profile.settings.safetyAccepted = true }
            }
        }
        .onAppear {
            SFX.shared.enabled = store.profile.settings.sound
            Haptics.shared.enabled = store.profile.settings.haptics
            Music.shared.enabled = store.profile.settings.music
            Music.shared.play(.menu)
        }
        .onChange(of: store.profile.settings) { _, s in
            SFX.shared.enabled = s.sound
            Haptics.shared.enabled = s.haptics
            Music.shared.enabled = s.music
        }
        .fullScreenCover(item: $screen) { s in
            Group {
                switch s {
                case .solo: SoloView(kind: .solo)
                case .practice: SoloView(kind: .practice)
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
