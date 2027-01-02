import SwiftUI
import UIKit
import XCTest
@testable import LumoTag

/// Renders every v3 screen to JPEG ($SNAPSHOT_DIR, set by CI) for the side-by-side check against the D mockups.
/// Skipped when SNAPSHOT_DIR is not set; never fails on a rendering problem.
@MainActor
final class V3SnapshotTests: XCTestCase {
    struct Device { let name: String; let size: CGSize; let insets: EdgeInsets }
    static let devices = [
        Device(name: "16e", size: CGSize(width: 844, height: 390), insets: EdgeInsets(top: 0, leading: 47, bottom: 21, trailing: 47)),
        Device(name: "17PM", size: CGSize(width: 956, height: 440), insets: EdgeInsets(top: 0, leading: 62, bottom: 20, trailing: 62)),
    ]
    /// Build 41 (owner item 16, universal app): the smallest iPhone, the 16e and the biggest iPad, landscape.
    static let devices41 = [
        Device(name: "16e", size: CGSize(width: 844, height: 390), insets: EdgeInsets(top: 0, leading: 47, bottom: 21, trailing: 47)),
        Device(name: "SE3", size: CGSize(width: 667, height: 375), insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)),
        Device(name: "iPad13", size: CGSize(width: 1376, height: 1032), insets: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)),
    ]

    private var outDir: URL? {
        guard let d = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !d.isEmpty else { return nil }
        let u = URL(fileURLWithPath: d)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private func store(_ lang: Lang, spun: Bool = false) -> ProfileStore {
        let s = ProfileStore(defaults: UserDefaults(suiteName: "babylon.snap.\(UUID().uuidString)")!)
        s.update { p in
            p.name = "Molierdawood"
            p.signIn = .guest
            p.sparks = 1_250
            p.xp = 2_600
            p.ownedWeapons = ["vex", "storm", "warden"]
            p.ownedSkins = ["storm.crimson", "storm.obsidian"]
            p.equipped = "storm"
            p.skins = ["storm": "factory"]
            p.bests = ["waves": 2_450, "timeAttack": 3_900, "bossRush": 9_215]
            p.top3 = ["waves": [2_450, 1_800, 900], "timeAttack": [3_900], "bossRush": [9_215]]
            p.settings.lang = lang
            if spun { p.lastSpinDay = SpinWheel.dayKey(Date()) }
        }
        return s
    }

    private func shoot<V: View>(_ name: String, _ lang: Lang, _ st: ProfileStore, app: AppModel = AppModel(), wait: Double = 1.0,
                                devices: [Device]? = nil, _ view: () -> V) {
        guard let dir = outDir else { return }
        for d in devices ?? Self.devices41 {   // build 42: every screen on 16e, SE3 and iPad 13
            L.current = lang
            let root = view()
                .environmentObject(st)
                .environmentObject(app)
                .environment(\.layoutDirection, L.layout)
                .preferredColorScheme(.dark)
                // build 41: the iPad sheet shows the menus as RootView does on iPad (scaled up)
                .padMenuScale(d.size.height >= 600)   // b44: Galaxy screens too (RootView scales the hub; the play view scales its own sheets)
                .safeAreaPadding(d.insets)
                .frame(width: d.size.width, height: d.size.height)
                .background(Color.black)
            let hc = UIHostingController(rootView: AnyView(root))
            hc.safeAreaRegions = []
            let window = UIWindow(frame: CGRect(origin: .zero, size: d.size))
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = scene }
            window.rootViewController = hc
            window.isHidden = false
            hc.view.frame = window.bounds
            hc.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(wait))
            hc.view.layoutIfNeeded()
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1.5
            let img = UIGraphicsImageRenderer(bounds: hc.view.bounds, format: fmt).image { _ in
                _ = hc.view.drawHierarchy(in: hc.view.bounds, afterScreenUpdates: true)
            }
            if let data = img.jpegData(compressionQuality: 0.85) {
                try? data.write(to: dir.appendingPathComponent("\(name)_\(lang.rawValue)_\(d.name).jpg"))
            }
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    /// Build 40: a played profile for the new screens (banner, name colour, pins, mastery, per-mode stats, photo off).
    private func rich40(_ lang: Lang) -> ProfileStore {
        let s = store(lang)
        s.update { p in
            p.birthYear = 1990
            p.matches = 42
            p.kills = 760
            p.shots = 1_900
            p.hits = 1_330
            p.bestWave = 9
            p.xp = Progression.xpToReach(57) + 4_000
            p.sparks = 70_728
            p.shards = 640
            p.ownedWeapons = ["vex", "storm", "lance", "duals", "storm@2"]
            p.cos = ["avatar.4", "avatar.30", "frame.3", "frame.15", "card.11", "card.18", "banner.11", "banner.6", "namecolor.9",
                     "title.4", "title.33", "victory.7", "trail.6", "crosshair.8", "hud.6", "music.1", "background.8", "beam.5"]
            p.worn = ["avatar": "avatar.30", "frame": "frame.15", "card": "card.18", "banner": "banner.11", "namecolor": "namecolor.9",
                      "title": "title.33", "victory": "victory.7", "background": "background.8", "beam": "beam.5", "trail": "trail.6"]
            p.league.lp = 640
            p.x.seasonXP = 7_300
            p.x.seasonFree = [1, 2, 3]
            p.x.winsTotal = 17
            p.x.seconds = 3 * 3_600 + 1_200
            p.x40.pins = ["first", "k500", "w5"]
            p.x40.weaponKills = ["storm": 380, "vex": 120, "lance": 45, "duals": 8]
            p.x40.weaponMatches = ["storm": 21, "vex": 14, "lance": 6, "duals": 1]
            p.x40.modePlays = ["waves": 18, "timeAttack": 9, "bossRush": 4, "sniperDuel": 6, "zone": 5]
            p.x40.modeScores = ["waves": [900, 1_200, 1_650, 1_400, 2_100, 2_450, 1_980, 2_300], "timeAttack": [2_100, 3_400, 3_900]]
            p.x40.roomCode = "K7QM4T"
            p.history = [MatchRecord(mode: "waves", score: 2_450, kills: 22, accuracy: 86, wave: 7, victory: false, date: Date().timeIntervalSince1970 - 600, seconds: 312, won: true),
                         MatchRecord(mode: "sniperDuel", score: 1_500, kills: 15, accuracy: 74, wave: 3, victory: true, date: Date().timeIntervalSince1970 - 7_200, seconds: 141, won: true)]
        }
        return s
    }

    private func resultsApp() -> AppModel {
        let app = AppModel()
        app.lastResult = MatchResult(mode: .waves, score: 2_450, shots: 44, hits: 38, kills: 22, wave: 7, seconds: 140, victory: true, sparks: 150, xp: 600, ranked: true)
        app.lastPlace = 0
        app.lastNewBest = true
        app.lastLP = 46
        return app
    }

    func testSnapshotV3() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        // build 38: the 14 added languages get a Home + Armory shot each (RTL for Urdu)
        for lang in [Lang.ur, Lang.ja, Lang.de, Lang.ru, Lang.zhHans, Lang.ko] {
            let st = store(lang)
            shoot("04_home", lang, st) { HomeView() }
            shoot("06_armory", lang, st) { ArmoryView() }
        }
        for lang in [Lang.en, Lang.ar] {
            let st = store(lang)
            shoot("04_home", lang, st) { HomeView() }
            shoot("05_modes", lang, st) { ModesView() }
            if lang == .ar {
                // build 37: Arabic coverage for the new screens
                shoot("10_results", lang, st, app: resultsApp(), wait: 1.2) { ResultsView() }
                shoot("14_store_featured", lang, st) { StoreView(tab: .featured) }
                shoot("12_settings_controls", lang, st) { SettingsView(tab: .controls) }
                shoot("13a_onb_language", lang, st) { OnboardingView() }
                shoot("17_leagues", lang, st) { LeaguesView() }
                // build 40: Arabic coverage of the new screens
                let r40 = rich40(lang)
                shoot("40_home", lang, r40) { HomeView() }
                shoot("41_modes_groups", lang, r40) { ModesView() }
                shoot("42_profile_overview", lang, r40) { ProfileView() }
                shoot("43_profile_mastery", lang, r40) { ProfileView(tab: .mastery) }
                shoot("44_profile_badges", lang, r40) { ProfileView(tab: .achievements) }
                shoot("47_season", lang, r40) { SeasonView() }
                shoot("48_store_skins", lang, r40) { StoreView(tab: .skins) }
                shoot("49_store_coins", lang, r40) { StoreView(tab: .coins) }
            }
            guard lang == .en else { continue }
            shoot("01_splash", lang, st, wait: 1.4) { SplashView() }
            shoot("02_signin", lang, st) { SignInView() }
            shoot("03_gate", lang, st) { GateView(mode: .waves, progress: 0.55) }
            shoot("06_armory", lang, st) { ArmoryView() }
            shoot("07_store", lang, st) { StoreView() }
            shoot("08_hud", lang, st) {
                MatchView(mode: .timeAttack, preview: true, weapon: Catalog.weapon("storm"), skin: Catalog.skin("factory"), startPhase: .playing)
            }
            shoot("09_spin_ready", lang, store(lang)) { SpinView() }
            shoot("09_spin_won", lang, store(lang, spun: true)) {
                SpinView(previewOutcome: SpinOutcome(segment: 4, sparks: 300, xp: 0, skinKey: nil, chest: false))
            }
            shoot("10_results", lang, st, app: resultsApp(), wait: 1.2) { ResultsView() }
            // build 40 (owner: no made-up players): signed out, the podium shows only the player's own runs
            shoot("11_ranks", lang, st) { RanksView(previewRows: []) }
            shoot("12_settings", lang, st) { SettingsView() }
            // build 37
            for t in SettingsView.Tab.allCases { shoot("12_settings_" + t.rawValue, lang, st) { SettingsView(tab: t) } }
            shoot("13a_onb_language", lang, st) { OnboardingView() }
            shoot("13b_onb_age", lang, st) { OnboardingView(start: .age, digits: "199") }
            shoot("13c_onb_safety", lang, st) { OnboardingView(start: .safety) }
            let rich = store(lang)
            rich.update { p in
                p.birthYear = 1990
                p.shards = 640
                p.cos = ["beam.5", "frame.3", "avatar.4", "card.11", "background.8", "title.4", "glove.6"]
                p.worn = ["frame": "frame.3", "avatar": "avatar.4", "card": "card.11", "background": "background.8", "title": "title.4", "beam": "beam.5"]
                p.league.lp = 640
                p.league.weekLP = 210
                p.history = [MatchRecord(mode: "waves", score: 2_450, kills: 22, accuracy: 86, wave: 7, victory: true, date: Date().timeIntervalSince1970 - 600),
                             MatchRecord(mode: "bossRush", score: 4_100, kills: 9, accuracy: 74, wave: 3, victory: false, date: Date().timeIntervalSince1970 - 7_200)]
            }
            for t in StoreTab.allCases { shoot("14_store_" + t.rawValue, lang, rich) { StoreView(tab: t) } }
            shoot("15_crate_open", lang, rich) {
                CrateOpenOverlay(crate: Crates.crate("premium"), results: [CrateResult(rarity: .legendary, reward: "frame.8", duplicate: false, shards: 0)]) {}
            }
            shoot("15b_crate_ten", lang, rich) {
                CrateOpenOverlay(crate: Crates.crate("premium"), results: (0..<10).map { i in
                    CrateResult(rarity: i == 3 ? .epic : .rare, reward: i % 2 == 0 ? "beam.\(i + 1)" : "skin:storm.crimson", duplicate: i % 3 == 0, shards: i % 3 == 0 ? 50 : 0) }) {}
            }
            shoot("16_profile", lang, rich) { ProfileView() }
            shoot("17_leagues", lang, rich) { LeaguesView() }
            shoot("18_hud_editor", lang, rich) { HUDEditorView(backdrop: true, onClose: {}) }
            shoot("19_no_camera", lang, rich) { CameraDeniedView {} }
            shoot("04b_home_rich", lang, rich) { HomeView() }
            // build 38
            rich.update { p in
                p.ownedWeapons = ["vex", "storm", "lance", "duals"]
                p.ownedSkins = ["storm.crimson", "lance.solar"]
                p.cos += ["charm.6", "flag.IQ"]
                p.worn["charm"] = "charm.6"
                p.worn["flag"] = "flag.IQ"
                p.addSparks(-200, "cosmetic")
                p.addSparks(500, "iap:TEST", test: true)
                p.missions = Missions.today()
                p.missionsDay = SpinWheel.dayKey(Date())
                p.missionProgress = [p.missions[0]: 999]
            }
            shoot("20_armory_rich", lang, rich) { ArmoryView() }
            shoot("21_inventory", lang, rich) { ArmoryView(page: .inventory) }
            shoot("22_loading", lang, rich) { LoadingView38(mode: .waves, weapon: Catalog.weapon("lance"), skin: "solar", progress: 0.6) }
            shoot("23_daily", lang, rich) { DailyRewardSheet {} }
            shoot("24_missions", lang, rich) { MissionsView {} }
            shoot("25_settings_account", lang, rich) { SettingsView(tab: .account) }
            shoot("26_hud_scope", lang, rich) {
                MatchView(mode: .waves, preview: true, weapon: Catalog.weapon("lance"), skin: Catalog.skin("solar"), startPhase: .playing)
            }
            // build 39
            rich.update { p in
                p.xp = Progression.xpToReach(57) + 4_000
                p.ownedWeapons += ["storm@2", "lance@3", "vex@1"]
                p.cos += ["card.18", "card.16"]
                p.worn["card"] = "card.18"
                p.x.seasonXP = 7_300
                p.x.seasonFree = [1, 2, 3]
                p.x.winsTotal = 5
                p.x.seconds = 3 * 3_600 + 1_200
                p.logPurchase("weapon:storm@2", 43_200)
                p.logPurchase("card.16", 14_000)
                p.history = [MatchRecord(mode: "waves", score: 2_450, kills: 22, accuracy: 86, wave: 7, victory: false, date: Date().timeIntervalSince1970 - 600, seconds: 312, won: true),
                             MatchRecord(mode: "sniperDuel", score: 1_500, kills: 15, accuracy: 74, wave: 3, victory: true, date: Date().timeIntervalSince1970 - 7_200, seconds: 141, won: true),
                             MatchRecord(mode: "timeAttack", score: 2_100, kills: 18, accuracy: 61, wave: 4, victory: true, date: Date().timeIntervalSince1970 - 90_000, seconds: 90, won: false)]
            }
            for gr in GameMode.Group.allCases { shoot("30_modes_" + gr.rawValue, lang, rich) { ModesView(group: gr) } }
            shoot("31_items", lang, rich) { MyItemsView() }
            shoot("32_season", lang, rich) { SeasonView() }
            shoot("33_lobby", lang, rich) { LobbyView() }
            shoot("34_mini_profile", lang, rich) {
                ZStack {
                    Color(hex: 0x0B0F13)
                    MiniProfileView(player: NetPlayer(id: "482913377", name: "Molierdawood", level: 57, league: 4, flag: "flag.IQ", card: "card.18",
                                                      avatar: "avatar.4", weapon: "lance@3", lifetimeKills: 1_284, hours: 3.3), onClose: {})
                }
            }
            shoot("35_profile39", lang, rich) { ProfileView() }
            shoot("36_emblems", lang, rich) {
                HStack(spacing: 18) { ForEach([1, 30, 80, 160, 260, 380, 480], id: \.self) { l in VStack { KillEmblemView(look: KillEmblem.look(l)); Text("LV \(l)").foregroundStyle(.white) } } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x0B0F13))
            }
            shoot("37_crates39", lang, rich) { StoreView(tab: .crates) }
            shoot("38_armory39", lang, rich) { ArmoryView() }
            shoot("39_results39", lang, rich) { ResultsView() }
            // build 40
            let r40 = rich40(lang)
            shoot("40_home", lang, r40) { HomeView() }
            shoot("41_modes_groups", lang, r40) { ModesView() }
            for gr in GameMode.Group.allCases { shoot("41_modes_" + gr.rawValue, lang, r40, wait: 1.2) { ModesView(group: gr) } }
            for t in ProfileTab.allCases { shoot("42_profile_" + t.rawValue, lang, r40) { ProfileView(tab: t) } }
            shoot("45_achievements", lang, r40) { AchievementsView() }
            shoot("46_share_card", lang, r40) {
                ShareCard40(profile: r40.profile).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x0B0F13))
            }
            shoot("47_season", lang, r40) { SeasonView() }
            for t in [StoreTab.skins, .frames, .hud, .emotes, .effects, .cards, .bundles, .coins, .crates, .featured] {
                shoot("48_store_" + t.rawValue, lang, r40) { StoreView(tab: t) }
            }
            shoot("50_lobby", lang, r40) { LobbyView() }
            shoot("51_mini_profile_light", lang, r40) {
                ZStack {
                    Color(hex: 0x0B0F13)
                    MiniProfileView(player: NetPlayer(id: "482913377", name: "Molierdawood", level: 57, league: 4, flag: "flag.IQ", card: "card.17",
                                                      avatar: "avatar.30", weapon: "storm@2", lifetimeKills: 1_284, hours: 3.3), align: .trailing, onClose: {})
                }
            }
            shoot("52_spin_won_xp", lang, store(lang, spun: true)) {
                SpinView(previewOutcome: SpinOutcome(segment: 2, sparks: 0, xp: 40, skinKey: nil, chest: false))
            }
            shoot("53_inventory", lang, r40) { ArmoryView(page: .inventory) }
            shoot("54_settings_account", lang, r40) { SettingsView(tab: .account) }
            shoot("55_delete_account", lang, r40) { DeleteAccountView(confirm: {}, cancel: {}) }
            shoot("56_results_win", lang, r40, app: resultsApp(), wait: 1.2) { ResultsView() }
            shoot("57_loading", lang, r40) { LoadingView38(mode: .waves, weapon: Catalog.weapon("storm"), skin: "factory", progress: 0.6) }
        }
    }

    // MARK: build 41

    private func rich41(_ lang: Lang) -> ProfileStore {
        let s = rich40(lang)
        s.update { p in
            p.worn["suit"] = "suit.1"
            // build 41 fix: the current season, so the Season screen shows this progress instead of rolling to 0
            p.x.season = Season41.key()
            p.x.seasonXP = 12_400
            p.x.seasonFree = [1, 2, 3, 4, 5]
            p.ownedWeapons += ["minigun", "scatter", "charge"]
            p.x.lastXP = 900
        }
        return s
    }

    func testSnapshotV41() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let ds = Self.devices41
        for lang in [Lang.en, Lang.ar] {
            let r = rich41(lang)
            shoot("60_home", lang, r, devices: ds) { HomeView() }
            shoot("61_modes_top", lang, r, devices: ds) { ModesView() }
            shoot("62_modes_camera", lang, r, devices: ds) { ModesView(camera: true) }
            shoot("66_results", lang, r, app: resultsApp(), wait: 1.2, devices: ds) { ResultsView() }
            shoot("67_store_spins", lang, r, devices: ds) { StoreView(tab: .spins) }
            shoot("68_profile", lang, r, devices: ds) { ProfileView() }
            shoot("69_profile_look", lang, r, devices: ds) { ProfileView(tab: .look) }
            shoot("70_shortfall", lang, r, devices: ds) {
                ZStack {
                    StoreView(tab: .weapons)
                    ShortfallSheet41(shortfall: Shortfall41(currency: .sparks, need: 2_350), getSparks: {}, openCrates: {}, close: {})
                }
            }
            shoot("71_season", lang, r, devices: ds) { SeasonView() }
            shoot("72_store_cards", lang, r, devices: ds) { StoreView(tab: .cards) }
            shoot("73_store_weapons", lang, r, devices: ds) { StoreView(tab: .weapons) }
            shoot("74_armory_minigun", lang, r, devices: ds) { ArmoryView() }
            shoot("75_loading", lang, r, devices: ds) { LoadingView38(mode: .survival, weapon: Catalog.weapon("scatter"), skin: "crimson", progress: 0.6) }
            shoot("76_share_card", lang, r, devices: ds) {
                ShareCard41(profile: r.profile).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x0B0F13))
            }
            shoot("77_settings_account", lang, r, devices: ds) { SettingsView(tab: .account) }
            shoot("78_mini_profile", lang, r, devices: ds) {
                ZStack {
                    Color(hex: 0x0B0F13)
                    MiniProfileView(player: NetPlayer.me(r.profile), onClose: {})
                }
            }
        }
    }

    /// Build 43: every Galaxy Play screen (13) on 16e / SE3 / iPad 13, EN + AR, plus Home (paw-background fix).
    func testSnapshotV43() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let ds = Self.devices41
        for lang in [Lang.en, Lang.ar] {
            let r = rich41(lang)
            r.update { p in
                p.x43.credits = 18_450
                p.x43.ships = ["shedu", "lamassu", "enki"]
                p.x43.ship = "lamassu"
                p.x43.weapons = ["plasma": 3, "beam": 1]
                p.x43.upgrades = ["hull": 2, "shield": 3]
                p.x43.stars = [0: 3, 1: 3, 2: 2, 3: 1, 4: 2, 5: 3, 6: 2]
                p.x43.bosses = [0]
                p.x43.achievements = ["g.first", "g.k100", "g.m6", "g.boss1"]
                p.x43.bestWave = 9
                p.x43.endlessBest = 12_400
                p.x43.dailyDay = "D\(StoreRotation.dayIndex(Date()))"
                p.x43.daily = ["kills": 64, "pulse": 2]
            }
            let x = r.profile.x43
            shoot("80_home", lang, r, devices: ds) { HomeView() }
            shoot("81_galaxy_menu", lang, r, devices: ds) { Galaxy43Hub() }
            shoot("82_galaxy_select", lang, r, devices: ds) { Galaxy43Hub(page: .galaxies(.survival)) }
            shoot("83_galaxy_boss_select", lang, r, devices: ds) { Galaxy43Hub(page: .galaxies(.boss)) }
            shoot("84_galaxy_missions", lang, r, devices: ds) { Galaxy43Hub(page: .missions(.ishtar)) }
            shoot("85_galaxy_hangar", lang, r, devices: ds) { Galaxy43Hub(page: .ships) }
            shoot("86_galaxy_weapons", lang, r, devices: ds) { Galaxy43Hub(page: .weapons) }
            shoot("87_galaxy_upgrades", lang, r, devices: ds) { Galaxy43Hub(page: .upgrades) }
            shoot("88_galaxy_achievements", lang, r, devices: ds) { Galaxy43Hub(page: .achievements) }
            shoot("89_galaxy_settings", lang, r, devices: ds) { Galaxy43Hub(page: .settings) }
            let boss = GalaxyConfig43.make(.boss, world: .ishtar, boss: .anzu, x: x, level: 30)
            let mission = GalaxyConfig43.make(.mission, world: .ishtar, mission: Mission43.all[9], x: x, level: 30)
            shoot("90_galaxy_briefing", lang, r, devices: ds) { Galaxy43PlayView(config: mission, preview: true) }
            shoot("91_galaxy_play_cockpit", lang, r, devices: ds) { Galaxy43PlayView(config: boss, preview: true, startPhase: .playing) }
            shoot("92_galaxy_pause", lang, r, devices: ds) { Galaxy43PlayView(config: mission, preview: true, startPhase: .paused) }
            shoot("93_galaxy_victory", lang, r, devices: ds) { Galaxy43PlayView(config: mission, preview: true, startPhase: .victory) }
            shoot("94_galaxy_defeat", lang, r, devices: ds) { Galaxy43PlayView(config: boss, preview: true, startPhase: .defeat) }
            shoot("95_galaxy_rewards", lang, r, devices: ds) { Galaxy43PlayView(config: mission, preview: true, startPhase: .rewards) }
            shoot("96_modes_top", lang, r, devices: ds) { ModesView() }
        }
    }

    /// Build 46: Cylinder-Seal card, Cuneiform Codex, rebalanced store / spin screens, results and profile headers.
    func testSnapshotV46() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let ds = Self.devices41
        let card = [Device(name: "card", size: SealCard46.size, insets: EdgeInsets())]
        for lang in [Lang.en, Lang.ar] {
            let r = rich41(lang)
            r.update { p in
                p.birthYear = 1990
                p.kills = 260
                p.x40.weaponKills = ["storm": 120, "vex": 40, "lance": 75]
                p.x46.codexSeen = ["w.vex"]
            }
            let run = MatchResult(mode: .waves, score: 8_450, shots: 90, hits: 70, kills: 48, wave: 9, seconds: 320, victory: true, sparks: 12, xp: 200, ranked: true)
            shoot("97_seal_card", lang, r, devices: card) { SealCard46(result: run, profile: r.profile) }
            shoot("98_codex", lang, r, devices: ds) { CodexSheet46() }
            shoot("99_store_spins", lang, r, devices: ds) { StoreView(tab: .spins) }
            shoot("99b_store_crates", lang, r, devices: ds) { StoreView(tab: .crates) }
            shoot("99c_store_coins", lang, r, devices: ds) { StoreView(tab: .coins) }
            shoot("99d_store_weapons", lang, r, devices: ds) { StoreView(tab: .weapons) }
            shoot("99e_results", lang, r, app: resultsApp(), wait: 1.2, devices: ds) { ResultsView() }
            shoot("99f_profile", lang, r, devices: ds) { ProfileView() }
            shoot("99g_season", lang, r, devices: ds) { SeasonView() }
        }
    }

    /// Build 47: friends-first Home, hardened room lobby (6-character code, let-in banner), Galaxy missions with the
    /// replay price, the 7-pack Sparks tab, settings account, modes with With friends first.
    func testSnapshotV47() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false; Net39.shared.leave() }
        let ds = Self.devices41
        for lang in [Lang.en, Lang.ar] {
            let r = rich41(lang)
            r.update { p in
                p.birthYear = 1990
                p.x43.credits = 1_850
                p.x43.stars = [0: 3, 1: 3, 2: 2, 3: 1, 4: 2, 5: 3, 6: 2, 7: 1]
                p.x43.bosses = [0]
                p.x40.roomCode = "K7QM4T"
            }
            shoot("a0_home", lang, r, devices: ds) { HomeView() }
            Net39.shared.leave()
            shoot("a1_lobby_join", lang, r, devices: ds) { LobbyView() }
            var me = NetPlayer.me(r.profile); me.host = true
            let friends = [me, NetPlayer(id: "88231", name: "Ali", level: 12, league: 2, weapon: "vex"), NetPlayer(id: "44120", name: "Zainab", level: 7, league: 1, weapon: "storm")]
            Net39.shared.previewHost(code: "K7QM4T", players: friends, waiting: "Hussein's iPhone")
            shoot("a2_lobby_host", lang, r, devices: ds) { LobbyView() }
            Net39.shared.leave()
            shoot("a3_modes_camera", lang, r, devices: ds) { ModesView(camera: true) }
            shoot("a4_galaxy_missions", lang, r, devices: ds) { Galaxy43Hub(page: .missions(.tigris)) }
            shoot("a5_galaxy_upgrades", lang, r, devices: ds) { Galaxy43Hub(page: .upgrades) }
            shoot("a6_store_coins", lang, r, devices: ds) { StoreView(tab: .coins) }
            shoot("a7_settings", lang, r, devices: ds) { SettingsView() }
        }
    }
}
