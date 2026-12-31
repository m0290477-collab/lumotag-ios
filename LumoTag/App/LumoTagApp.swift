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
        // build 21: soft check only (stops leaderboard scores on a modified device, never blocks play)
        if defaults === UserDefaults.standard { SaveGuard.shared.deviceSuspicious = TamperCheck.run() }
        if let i = args.firstIndex(of: "-lang"), i + 1 < args.count, let l = Lang(rawValue: args[i + 1]) { s.setLang(l) }
        if args.contains("-skipSafety") {
            s.profile.settings.safetyAccepted = true
            s.profile.termsVersion = TermsInfo.version
            AgeGate().save(.adult)
            s.profile.settings.birthYear = 1990; s.profile.settings.birthMonth = 1
        }
        if args.contains("-adultAge") { AgeGate().save(.adult) }
        if args.contains("-richProfile") {
            s.profile.xp = 2600; s.profile.sparks = 640; s.profile.caches = 2
        }
        _store = StateObject(wrappedValue: s)
        Obsidian33.applyUIKitLook()   // build 33: system segmented controls / switches in obsidian & gold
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
    case solo, practice, party(GameMode), defend, timeAttack, bossRush, treasure, longRange, resume(SoloSnapshot)
    /// Build 24: training / robot modes.
    case arena(ArenaMode, BotDifficulty, DrillKind)
    var id: String {
        switch self {
        case .solo: return "solo"
        case .practice: return "practice"
        case .defend: return "defend"
        case .timeAttack: return "timeAttack"
        case .bossRush: return "bossRush"
        case .treasure: return "treasure"
        case .longRange: return "longRange"
        case .resume: return "resume"
        case .arena(let m, let d, let k): return "arena-\(m.rawValue)-\(d.rawValue)-\(k.rawValue)"
        case .party(let m): return "party-" + m.rawValue
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var screen: Screen?
    @State private var showIntro = true
    @AppStorage("lumo.introSeen") private var introSeen = false
    @AppStorage("lumo.introDay") private var introDay = ""
    /// Build 23: a Waves run iOS ended in the background, offered once on the way back in.
    @State private var resumeOffer: SoloSnapshot?
    @State private var gatePassed = false

    /// Age answered (12+), safety ticked and the current terms accepted: the gate is skipped and Game Center signs in quietly.
    private func gateSatisfied() -> Bool {
        guard let b = AgeGate().stored, b.canPlay else { return false }
        // build 27: the first-launch language picker must have been answered (shown once for older installs too)
        guard !FirstLanguagePicker.needed(store.profile.settings) else { return false }
        // build 26: month + year must have been picked on the new age wheels (asked once more for older installs)
        guard store.profile.settings.birthYear > 0 || ProcessInfo.processInfo.arguments.contains("-uitest") else { return false }
        return store.profile.settings.safetyAccepted && store.profile.termsVersion >= TermsInfo.version
    }

    var body: some View {
        ZStack {
            ArenaBackdrop()
            if gatePassed {
                HomeView(open: { s in
                    // build 34: straight to the match screen (no portal iris over the camera)
                    Haptics.shared.heavy()
                    // build 36: no slide-up; the match fades in over the menu once the camera is live
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { screen = s }
                }, initialTab: TabMemory.last())
            } else {
                EntryGate { withAnimation(.easeOut(duration: 0.3)) { gatePassed = true } }
            }
            // build 23: the long film only the first time, the short one once a day, otherwise straight in
            if showIntro && IntroRule.shouldShow(seenEver: introSeen, introSetting: store.profile.settings.intro, lastDay: introDay, today: IntroRule.dayKey()) {
                IntroView(long: !introSeen) {
                    introSeen = true
                    introDay = IntroRule.dayKey()
                    withAnimation(.easeOut(duration: 0.45)) { showIntro = false }
                }
                .transition(.opacity)
                .zIndex(10)
            }
            if let r = resumeOffer, gatePassed, screen == nil {
                ResumeMatchCard(snap: r, resume: {
                    resumeOffer = nil
                    screen = .resume(r)
                }, lobby: {
                    resumeOffer = nil
                    MatchResume.clear()
                })
                .zIndex(15)
            }
        }
        .onAppear {
            if gateSatisfied() { gatePassed = true; GameCenter.shared.authenticate() }
            // build 23: a run that iOS ended in the background (Waves carries on; other modes just clear)
            if let snap = MatchResume.load() {
                if snap.resumable { resumeOffer = snap } else { MatchResume.clear() }
            }
            SFX.shared.enabled = store.profile.settings.sfxVolume + store.profile.settings.voiceVolume > 0 && store.profile.settings.masterVolume > 0
            Haptics.shared.enabled = store.profile.settings.hapticStrength > 0
            Music.shared.enabled = store.profile.settings.musicVolume > 0 && store.profile.settings.masterVolume > 0
            if store.profile.settings.hangWatchdog && AppBuild.isDebug { HangWatchdog.shared.start() }
            PowerSaver25.start()
            PostFX.enabled = store.profile.settings.cinematic && !store.profile.settings.batterySaver
            ArenaCore.occlusionWanted = store.profile.settings.occlusion
            GameConfig.settings = store.profile.settings
            PurchaseStore.shared.start(store: store)
            // build 24: tester mode exists only in TestFlight / sandbox / debug copies (never the App Store one)
            TesterMode.autoRestore(store)
            TesterMode.refreshEnvironment { [store] in if TesterMode.active { TesterMode.apply(to: store) } else { TesterMode.autoRestore(store) } }
            store.rollSeason()
            Music.shared.play(.menu)
        }
        .onChange(of: store.profile.settings) { _, s in
            SFX.shared.enabled = s.sfxVolume + s.voiceVolume > 0 && s.masterVolume > 0
            Haptics.shared.enabled = s.hapticStrength > 0
            Music.shared.enabled = s.musicVolume > 0 && s.masterVolume > 0
            if s.hangWatchdog && AppBuild.isDebug { HangWatchdog.shared.start() } else { HangWatchdog.shared.stop() }
            PostFX.enabled = s.cinematic && !s.batterySaver
            ArenaCore.occlusionWanted = s.occlusion
            GameConfig.settings = s
        }
        .onChange(of: screen) { _, s in AppActivity.shared.inMatch = s != nil }
        // build 24: Delete account & data gives a new player: back to the first-run gate
        .onChange(of: store.profile.playerID) { _, _ in if !gateSatisfied() { gatePassed = false } }
        .fullScreenCover(item: $screen) { s in
            Group {
                switch s {
                case .solo: SoloView(kind: .solo)
                case .practice: SoloView(kind: .practice)
                case .defend: SoloView(kind: .defend)
                case .timeAttack: SoloView(kind: .timeAttack)
                case .bossRush: SoloView(kind: .bossRush)
                case .treasure: SoloView(kind: .treasure)
                case .longRange: SoloView(kind: .practice, longRange: true)
                case .resume(let snap): SoloView(kind: .solo, restore: snap)
                case .arena(let m, let d, let k): SoloView(kind: m.usesRobots ? .solo : .practice, arena: m, difficulty: d, drill: k)
                case .party(let m): PartyView(store: store, mode: m)
                }
            }
            .environmentObject(store)
            .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
            .preferredColorScheme(.dark)
            .statusBarHidden(true)
            .presentationBackground(Self.clearBehind(s) ? Color.clear : Color.black)
        }
    }

    /// Build 36: solo matches start over the menu (transparent until the camera is live); party keeps black.
    static func clearBehind(_ s: Screen) -> Bool {
        if case .party = s { return false }
        return true
    }
}
