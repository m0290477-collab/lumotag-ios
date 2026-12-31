import XCTest
import SwiftUI
import UIKit
@testable import LumoTag

/// Build 19: renders every menu screen (Arabic + English) at the landscape sizes and safe areas of iPhone 16e and
/// iPhone 17 Pro Max, and writes a JPEG of each to $SNAPSHOT_DIR (CI sets TEST_RUNNER_SNAPSHOT_DIR). This replaces the
/// UI-test screenshot walk that stalled the free Intel simulator: no app launch, no taps, one host app.
/// Skipped when SNAPSHOT_DIR is not set. Never fails the build on a rendering problem; it only records pictures.
@MainActor
final class SnapshotTests: XCTestCase {
    struct Device {
        let name: String
        let size: CGSize
        let insets: EdgeInsets
    }
    static let devices = [
        Device(name: "16e", size: CGSize(width: 844, height: 390), insets: EdgeInsets(top: 0, leading: 47, bottom: 21, trailing: 47)),
        Device(name: "17PM", size: CGSize(width: 956, height: 440), insets: EdgeInsets(top: 0, leading: 62, bottom: 20, trailing: 62)),
    ]

    private var outDir: URL? {
        guard let d = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !d.isEmpty else { return nil }
        let u = URL(fileURLWithPath: d)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private func richStore(_ lang: Lang, spun: Bool = false) -> ProfileStore {
        let s = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap.\(UUID().uuidString)")!)
        var p = s.profile
        p.name = "Molierdawood"
        p.xp = 2_600
        p.sparks = 1_240
        p.caches = 1
        p.stats.wins = 7; p.stats.matches = 12; p.stats.tags = 31; p.stats.drones = 140; p.stats.bosses = 3
        p.stats.bestWave = 11; p.stats.bestScore = 8_400; p.stats.beamsFired = 900; p.stats.beamsLanded = 560
        p.ownedSkins = ["factory", "desert", "arctic"]
        p.skins = ["smg": "arctic"]
        p.blasterID = "smg"; p.secondaryID = "ar"
        p.settings.lang = lang
        p.settings.safetyAccepted = true
        p.settings.crosshair = .chevron
        p.settings.crosshairColor = 0xFF7A6B
        if spun { p.lastSpinDay = Progression.dayKey(Date()) }
        s.profile = p
        s.refreshDaily()
        return s
    }

    /// Build 24: small iPhone and the iPads too (the app is universal from build 24).
    static let devices24 = [
        Device(name: "SE", size: CGSize(width: 667, height: 375), insets: EdgeInsets()),
        Device(name: "16e", size: CGSize(width: 844, height: 390), insets: EdgeInsets(top: 0, leading: 47, bottom: 21, trailing: 47)),
        Device(name: "17PM", size: CGSize(width: 956, height: 440), insets: EdgeInsets(top: 0, leading: 62, bottom: 20, trailing: 62)),
        Device(name: "iPadMini", size: CGSize(width: 1133, height: 744), insets: EdgeInsets(top: 0, leading: 0, bottom: 20, trailing: 0)),
        Device(name: "iPad13", size: CGSize(width: 1376, height: 1032), insets: EdgeInsets(top: 0, leading: 0, bottom: 20, trailing: 0)),
    ]

    private func shoot<V: View>(_ name: String, lang: Lang, store: ProfileStore, wait: Double = 0.5, devices: [Device] = SnapshotTests.devices, _ view: () -> V) {
        guard let dir = outDir else { return }
        for d in devices {
            L.lang = lang
            let root = view()
                .environmentObject(store)
                .environment(\.layoutDirection, lang.isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: lang.rawValue))
                .preferredColorScheme(.dark)
                .tint(Theme.cyan)
                .safeAreaPadding(d.insets)
                .frame(width: d.size.width, height: d.size.height)
                .background(Theme.navy)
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
            if let data = img.jpegData(compressionQuality: 0.82) {
                try? data.write(to: dir.appendingPathComponent("\(name)_\(lang.rawValue)_\(d.name).jpg"))
            }
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    func testSnapshotMenus() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        for lang in [Lang.ar, Lang.en] {
            let st = richStore(lang)
            shoot("01_home", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .home) }
            shoot("02_armory", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .armory) }
            for (i, sec) in StoreView.Section.allCases.enumerated() {
                shoot(String(format: "03_store_%d_%@", i, sec.rawValue), lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: sec) }
            }
            shoot("04_standings", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .standings) }
            for (i, t) in SettingsTab.allCases.enumerated() {
                shoot(String(format: "05_settings_%d_%@", i, t.rawValue), lang: lang, store: st) { SettingsView(initialTab: t) }
            }
            shoot("06_challenges", lang: lang, store: st) { ProgressSheet() }
            shoot("07_wheel_ready", lang: lang, store: st) { DailySpinView() }
            shoot("07_wheel_done", lang: lang, store: richStore(lang, spun: true)) { DailySpinView() }
            shoot("08_choose_mode", lang: lang, store: st) { ChooseModeView(close: {}, open: { _ in }) }
            shoot("09_intro", lang: lang, store: st, wait: 2.6) { IntroView(long: false) {} }
        }
    }

    // MARK: - Build 24

    func testSnapshotBuild24() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        for lang in [Lang.ar, Lang.en] {
            let st = richStore(lang)
            st.profile.career.kills = 312; st.profile.career.weakSpots = 41; st.profile.career.longestShot = 87
            st.profile.career.playSeconds = 5 * 3600 + 20 * 60
            st.profile.career.finish(mode: "botsTDM", won: true, score: 2100, seconds: 200)
            st.profile.career.finish(mode: "waves", won: false, score: 4200, seconds: 300)
            st.profile.career.finish(mode: "trainingRange", won: true, score: 1900, seconds: 90)
            let dv = SnapshotTests.devices24
            shoot("40_hud_layout", lang: lang, store: st, devices: dv) { HUDLayoutPreview() }
            shoot("40_hud_layout_lefty", lang: lang, store: st, devices: dv) { HUDLayoutPreview(lefty: true) }
            shoot("41_home", lang: lang, store: st, devices: dv) { HomeView(open: { _ in }, initialTab: .home) }
            for g in ArenaGroup.allCases {
                shoot("42_choose_\(g.rawValue)", lang: lang, store: st, devices: dv) { ChooseModeView(close: {}, open: { _ in }, initial: g) }
            }
            shoot("43_intro_tdm", lang: lang, store: st, devices: dv) { ArenaIntroCard(mode: .botsTDM, start: { _, _ in }, close: {}) }
            shoot("43_intro_drills", lang: lang, store: st, devices: dv) { ArenaIntroCard(mode: .aimDrills, start: { _, _ in }, close: {}) }
            shoot("44_settings_account", lang: lang, store: st, devices: dv) { SettingsView(initialTab: .account) }
            shoot("45_store", lang: lang, store: st, devices: dv) { HomeView(open: { _ in }, initialTab: .store) }
            let hud = sampleArenaHUD()
            shoot("46_arena_panel", lang: lang, store: st, devices: dv) {
                ZStack { Color(hex: 0x2B3350); VStack { ArenaTopPanel(hud: hud).padding(8).background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.62))); Spacer() } }
            }
        }
    }

    /// Build 25: Armory every tab with the top bar (Field Kit pushed it off screen on build 24), the new mode
    /// picker + Home hero tile, the minimal HUD pieces, Settings › Account (reset to zero), credits.
    func testSnapshotBuild25() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        let dv = [SnapshotTests.devices24[0], SnapshotTests.devices24[2], SnapshotTests.devices24[3]]   // SE, Pro Max, iPad mini
        for lang in [Lang.ar, Lang.en] {
            let st = richStore(lang)
            for slot in ArmoryView.Slot.allCases {
                shoot("50_armory_\(slot.rawValue)", lang: lang, store: st, devices: dv) { HomeView(open: { _ in }, initialTab: .armory, armorySlot: slot) }
            }
            shoot("51_home_hero", lang: lang, store: st, devices: dv) { HomeView(open: { _ in }, initialTab: .home) }
            for g in ArenaGroup.allCases {
                shoot("52_modes_\(g.rawValue)", lang: lang, store: st, devices: dv) { ChooseModeView(close: {}, open: { _ in }, initial: g) }
            }
            shoot("53_settings_account", lang: lang, store: st, devices: dv) { SettingsView(initialTab: .account) }
            var h = SoloGame.HUD()
            h.shield = 74; h.maxShield = 100; h.rounds = 6; h.mag = 30
            h.tags25 = [EnemyTag25(id: "a", kind: .enemy, name: "BOT-07", hp: 0.6, x: 420, y: 160, onScreen: true),
                        EnemyTag25(id: "b", kind: .enemy, name: "BOT-11", hp: 1, x: 30, y: 200, onScreen: false, angle: .pi)]
            shoot("54_minimal_pieces", lang: lang, store: st, devices: dv) {
                ZStack {
                    Color(hex: 0x3A3F4A)
                    EnemyTagLayer(tags: h.tags25)
                    HStack {
                        ThinBar(value: 0.74, number: 74, tint: .white, height: 140)
                        Spacer()
                        RingFace(size: 64, label: "AIM", tint: Theme.cyan, pressed: false)
                        RingFace(size: 64, label: "FIRE", tint: .white, pressed: true)
                        ReloadRing(size: 34, progress: 0.4, empty: false)
                        Spacer()
                        SegmentAmmoBar(rounds: 6, mag: 30, height: 140)
                    }
                    .padding(.horizontal, 20)
                    CalloutLine(text: "TRIPLE TAG")
                }
            }
        }
    }

    private func sampleArenaHUD() -> SoloGame.HUD {
        var h = SoloGame.HUD()
        h.arenaTitle = ArenaMode.botsTDM.title
        h.arenaLine = "YOU 12 – 9 BOTS"
        h.arenaFrac = 0.6; h.arenaFracB = 0.45
        h.timeLeft = 131
        return h
    }

    // MARK: - Build 20

    private func doneStore(_ lang: Lang) -> ProfileStore {
        let st = richStore(lang)
        // finish two daily challenges (one claimed) and the weekly elite so every card state shows
        st.recordSolo(wave: 16, score: 15_000, drones: 1600, bosses: 25, fired: 900, landed: 700)
        let d = st.dailyChallenges
        if let c = d.first(where: { st.dailyProgress($0) >= $0.goal }) { _ = st.claimChallenge(c) }
        st.profile.chStreak = 2
        st.profile.chStreakDay = Progression.dayKey(Date())
        st.profile.ownedLooks = ["fr_lapis", "bg_zig", "av_lion"]
        st.profile.frameID = "fr_lapis"; st.profile.bgID = "bg_zig"; st.profile.avatarID = "av_lion"
        return st
    }

    private func resultModel(win: Bool) -> ResultModel {
        let ar = L.lang == .ar
        return ResultModel(title: win ? (ar ? "رقم قياسي!" : "NEW RECORD!") : (ar ? "انتهت الجولة" : "RUN OVER"), win: win,
                           subtitle: ar ? "أفضل موجة 2" : "Best wave 2", mvpName: nil, mvpLine: nil,
                           stats: [(ar ? "الموجة" : "Wave", "2"), (ar ? "النقاط" : "Score", "550"), (ar ? "درونات" : "Drones", "4"),
                                   (ar ? "أعلى كومبو" : "Best combo", "6"), (ar ? "المهمات" : "Missions", "2/3"), (ar ? "الدقة" : "Accuracy", "62%")],
                           award: ProfileStore.Award(xp: 56, sparks: 23, caches: 0), xpBefore: 36, xpAfter: 92)
    }

    func testSnapshotBuild20() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        for lang in [Lang.ar, Lang.en] {
            L.lang = lang
            let st = doneStore(lang)
            shoot("10_results_record", lang: lang, store: st) {
                ZStack { DemoRoom(); ResultCinematic(model: resultModel(win: true), primary: (L.t("solo.again"), {}), secondary: (L.t("solo.home"), {})) }
            }
            shoot("10_results_over", lang: lang, store: st) {
                ZStack { DemoRoom(); ResultCinematic(model: resultModel(win: false), primary: (L.t("solo.again"), {}), secondary: (L.t("solo.home"), {})) }
            }
            shoot("06b_challenges_states", lang: lang, store: st) { ProgressSheet() }
            shoot("06c_rank_reward", lang: lang, store: st) { ZStack { ProgressSheet(); RankRewardCard(step: RankStep.ladder[5], reached: false) {} } }
            shoot("06d_chest", lang: lang, store: st) { ZStack { ProgressSheet(); ChestContentsCard {} } }
            shoot("06e_rank_up", lang: lang, store: st) { RankUpCelebration(step: RankStep.ladder[3]) {} }
            shoot("03b_store_featured_live", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: .featured) }
            shoot("01b_home_card_looks", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .home) }
            shoot("11_try_it", lang: lang, store: st) { TryItView(item: StoreCatalog.proEffects[0]) {} }
            shoot("12_hurt_low", lang: lang, store: st) { HurtDemo(hp: 0.2, knocked: false, arrow: 0.8) }
            shoot("12_hurt_ko", lang: lang, store: st) { HurtDemo(hp: 0, knocked: true, arrow: nil) }
            shoot("13_shooter_hit", lang: lang, store: st) { ShooterDemo(t: 0.35, head: false, ko: false) }
            shoot("13_shooter_ko", lang: lang, store: st) { ShooterDemo(t: 0.6, head: true, ko: true) }
        }
    }

    // MARK: - Build 21

    private func item(_ id: String, in list: [StoreItem]) -> StoreItem { list.first { $0.id == id } ?? list[0] }

    func testSnapshotBuild21() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false; MenuBackground.shared.sync(nil) }
        let tracers = StoreCatalog.tracers, effects = StoreCatalog.effects, finishes = StoreCatalog.finishes
        let cats: [(String, StoreItem)] = [
            ("tracer_gold", item("tracer_gold", in: tracers)),
            ("tracer_lapis", item("tracer_lapis", in: tracers)),
            ("effect_star", item("effect_star", in: effects)),
            ("effect_spark", item("effect_spark", in: effects)),
            ("finish_gold", item("finish_gold", in: finishes)),
            ("charm_ziggurat", StoreCatalog.charms[0]),
            ("procharm_emberring", item("charm_pro_emberring", in: StoreCatalog.proCharms)),
            ("proset_needle", item("proset_needle", in: StoreCatalog.proSets)),
            ("proeffect_glacier", item("proeffect_glacier", in: StoreCatalog.proEffects)),
            ("frame", StoreCatalog.looks(.frame)[1]),
            ("background_pro", StoreCatalog.looks(.background).first { $0.isPro } ?? StoreCatalog.looks(.background)[0]),
            ("avatar", StoreCatalog.looks(.avatar)[1]),
        ]
        for lang in [Lang.en, Lang.ar] {
            L.lang = lang
            let st = doneStore(lang)
            st.profile.sparks = 168
            // store preview panels, one per category (panel size as in the Store)
            shoot("21_previews_a", lang: lang, store: st) {
                HStack(spacing: 10) { ForEach(0..<4, id: \.self) { i in VStack(spacing: 4) { LivePreview(item: cats[i].1).frame(width: 200, height: 190); Text(cats[i].0).font(.caption2).foregroundStyle(.white) } } }
            }
            shoot("21_previews_b", lang: lang, store: st) {
                HStack(spacing: 10) { ForEach(4..<8, id: \.self) { i in VStack(spacing: 4) { LivePreview(item: cats[i].1).frame(width: 200, height: 190); Text(cats[i].0).font(.caption2).foregroundStyle(.white) } } }
            }
            shoot("21_previews_c", lang: lang, store: st) {
                HStack(spacing: 10) { ForEach(8..<12, id: \.self) { i in VStack(spacing: 4) { LivePreview(item: cats[i].1).frame(width: 200, height: 190); Text(cats[i].0).font(.caption2).foregroundStyle(.white) } } }
            }
            // the full Store per category (detail panel fills, need-more label with 168 Sparks)
            for sec in [StoreView.Section.featured, .tracers, .effects, .finishes, .charms, .backgrounds] {
                shoot("21_store_\(sec.rawValue)", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: sec) }
            }
            // Try it per kind
            for (name, it) in cats where ["tracer_gold", "effect_star", "finish_gold", "procharm_emberring", "proset_needle", "background_pro", "frame"].contains(name) {
                shoot("22_try_\(name)", lang: lang, store: st, wait: 0.6) { TryItView(item: it) {} }
            }
            MenuBackground.shared.preview = nil
            // equipped background behind the menus (Armory / Home)
            shoot("23_armory_equipped_bg", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .armory) }
            shoot("23_home_equipped_bg", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .home) }
            // red hit feedback
            shoot("24_hurt_hit", lang: lang, store: st) { HurtDemo(hp: 0.65, knocked: false, arrow: -0.9, flash: 0.9) }
            shoot("24_hurt_low", lang: lang, store: st) { HurtDemo(hp: 0.18, knocked: false, arrow: 1.2, flash: 0.2) }
            shoot("25_hit_marker", lang: lang, store: st) { ShooterDemo(t: 0.35, head: false, ko: false) }
            shoot("25_kill_marker", lang: lang, store: st) { ShooterDemo(t: 0.35, head: true, ko: true) }
            shoot("26_challenges", lang: lang, store: st) { ProgressSheet() }
            // splash: first frame (same as the launch screen) and with the title
            shoot("27_splash_start", lang: lang, store: richStore(lang), wait: 0.05) { IntroView(long: true) {} }
            shoot("27_splash_title", lang: lang, store: richStore(lang), wait: 3.2) { IntroView(long: true) {} }
        }
        shootLaunchScreen()
    }

    // MARK: - Build 22

    func testSnapshotBuild22() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false; MenuBackground.shared.sync(nil); MenuBackground.shared.preview = nil }
        let charms = ProCatalog.allCharms
        for lang in [Lang.en, Lang.ar] {
            L.lang = lang
            let st = doneStore(lang)
            st.profile.sparks = 168
            // every charm / medal with its own art, then hit effects, Pro effects and avatars
            shoot("30_charms_gallery", lang: lang, store: st) {
                ZStack {
                    StudioBackdrop()
                    VStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { row in
                            HStack(spacing: 6) {
                                ForEach(Array(charms.enumerated()).filter { $0.offset / 9 == row }, id: \.offset) { _, c in
                                    VStack(spacing: 2) {
                                        CharmChip(charm: c, size: 62)
                                        Text(c.name).font(.system(size: 8, weight: .heavy)).foregroundStyle(.white).lineLimit(1).frame(width: 74)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            shoot("30b_effects_avatars_gallery", lang: lang, store: st) {
                ZStack {
                    StudioBackdrop()
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            ForEach(TagEffect.allCases) { e in EmblemCanvas(art: EmblemArt.id(for: e), hex: 0x3DF5FF, medallion: false).frame(width: 52, height: 52) }
                            ForEach(ProCatalog.fx, id: \.key) { p in EmblemCanvas(art: EmblemArt.id(fx: p), hex: p.b, medallion: false).frame(width: 52, height: 52) }
                        }
                        HStack(spacing: 8) { ForEach(LookCatalog.avatars.prefix(9), id: \.id) { l in AvatarArt(look: l, size: 64) } }
                        HStack(spacing: 8) { ForEach(LookCatalog.avatars.dropFirst(9), id: \.id) { l in AvatarArt(look: l, size: 64) } }
                    }
                }
            }
            for sec in [StoreView.Section.charms, .effects, .avatars, .pro] {
                shoot("31_store_\(sec.rawValue)", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: sec) }
            }
            let bull = StoreItem(kind: .charm(ProCatalog.charm(id: "wingedbull")!))
            let tracer = StoreCatalog.tracers.first { $0.id == "tracer_gold" } ?? StoreCatalog.tracers[1]
            let nova = StoreItem(kind: .proSet(ProCatalog.sets.first { $0.key == "nova" }!))
            let cryo = StoreItem(kind: .proSet(ProCatalog.sets.first { $0.key == "cryo" }!))
            let crown = StoreItem(kind: .charm(ProCatalog.charm(ProCatalog.charms.first { $0.key == "crown" }!)))
            shoot("32_try_charm_wingedbull", lang: lang, store: st, wait: 0.6) { TryItView(item: bull) {} }
            shoot("32_try_charm_crown", lang: lang, store: st, wait: 0.6) { TryItView(item: crown) {} }
            shoot("32b_preview_charm_wingedbull", lang: lang, store: st) {
                HStack(spacing: 10) { LivePreview(item: bull).frame(width: 260, height: 200); LivePreview(item: crown).frame(width: 260, height: 200) }
            }
            shoot("33_try_tracer_running", lang: lang, store: st, wait: 0.6) { TryItView(item: tracer, startOffset: 5) {} }
            shoot("33_try_tracer_finished", lang: lang, store: st, wait: 0.6) { TryItView(item: tracer, startOffset: 15.5) {} }
            shoot("34_try_proset_nova_running", lang: lang, store: st, wait: 0.6) { TryItView(item: nova, startOffset: 4) {} }
            shoot("34_try_proset_nova_finished", lang: lang, store: st, wait: 0.6) { TryItView(item: nova, startOffset: 15.5) {} }
            shoot("34_try_proset_cryo_finished", lang: lang, store: st, wait: 0.6) { TryItView(item: cryo, startOffset: 15.5) {} }
            let bg = StoreCatalog.looks(.background).first { $0.isPro } ?? StoreCatalog.looks(.background)[0]
            shoot("35_try_background", lang: lang, store: st, wait: 0.6) { TryItView(item: bg) {} }
            MenuBackground.shared.preview = nil
            shoot("36_hurt_low", lang: lang, store: st) { HurtDemo(hp: 0.18, knocked: false, arrow: 1.2, flash: 0.2) }
            shoot("36_hurt_hit", lang: lang, store: st) { HurtDemo(hp: 0.65, knocked: false, arrow: -0.9, flash: 0.9) }
            shoot("37_kill_marker_headshot", lang: lang, store: st) { ShooterDemo(t: 0.35, head: true, ko: true) }
            shoot("38_splash_title", lang: lang, store: richStore(lang), wait: 3.2) { IntroView(long: true) {} }
        }
    }

    /// The real LaunchScreen.storyboard rendered at both device sizes.
    private func shootLaunchScreen() {
        guard let dir = outDir else { return }
        for d in Self.devices {
            guard let vc = UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController() else { continue }
            let window = UIWindow(frame: CGRect(origin: .zero, size: d.size))
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = scene }
            window.rootViewController = vc
            window.isHidden = false
            vc.view.frame = window.bounds
            vc.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1.5
            let img = UIGraphicsImageRenderer(bounds: vc.view.bounds, format: fmt).image { _ in _ = vc.view.drawHierarchy(in: vc.view.bounds, afterScreenUpdates: true) }
            try? img.jpegData(compressionQuality: 0.85)?.write(to: dir.appendingPathComponent("27_launch_screen_\(d.name).jpg"))
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    /// Frame sequences for the demo videos (assembled with ffmpeg outside the test): shooter view, victim view.
    func testDemoVideoFrames() throws {
        guard let dir = outDir else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        L.lang = .en
        let st = richStore(.en)
        let size = CGSize(width: 956, height: 440)
        func frames(_ name: String, count: Int, _ view: (Int) -> AnyView) {
            let sub = dir.appendingPathComponent("video_" + name)
            try? FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            for i in 0..<count {
                let root = view(i).environmentObject(st).environment(\.layoutDirection, .leftToRight).preferredColorScheme(.dark)
                    .frame(width: size.width, height: size.height)
                let hc = UIHostingController(rootView: AnyView(root))
                hc.safeAreaRegions = []
                hc.view.frame = CGRect(origin: .zero, size: size)
                let w = UIWindow(frame: hc.view.frame)
                w.rootViewController = hc; w.isHidden = false
                hc.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
                let img = UIGraphicsImageRenderer(bounds: hc.view.bounds, format: fmt).image { _ in _ = hc.view.drawHierarchy(in: hc.view.bounds, afterScreenUpdates: true) }
                try? img.jpegData(compressionQuality: 0.8)?.write(to: sub.appendingPathComponent(String(format: "f%04d.jpg", i)))
                w.isHidden = true; w.rootViewController = nil
            }
        }
        // 12 s at 10 fps: four hits, the last one a headshot KO
        frames("shooter", count: 120) { i in
            let t = Double(i % 30) / 30
            let shot = i / 30
            return AnyView(ShooterDemo(t: t, head: shot == 3, ko: shot == 3 && t > 0.3, hp: max(0, 1 - Double(shot) * 0.3 - (t > 0.3 ? 0.3 : 0))))
        }
        // 12 s at 10 fps: hits from different sides, shield cracks grow, low-shield pulse, then knocked out
        frames("victim", count: 120) { i in
            let shot = min(4, i / 24)
            let t = Double(i % 24) / 24
            let hp = max(0, 1 - Double(shot) * 0.25 - (t > 0.1 ? 0.25 : 0))
            let ko = i >= 104
            return AnyView(HurtDemo(hp: ko ? 0 : hp, knocked: ko, arrow: ko ? nil : [-1.2, 0.9, 2.6, -0.3, 0.2][shot], flash: ko ? 0 : max(0, 1 - t * 3), beat: Double(i % 10) / 10))
        }
    }

    // MARK: - Build 26

    /// The first-person weapon picture for a match HUD shot. The game draws the weapon in 3D (RealityKit, not in the
    /// Simulator), so the shot uses the offline render made with the same placement maths (gear/fp26.py +
    /// Resources/viewmodel26.json): it lives next to this file in SnapAssets/.
    private func snapAsset(_ name: String, file: String = #filePath) -> UIImage? {
        if let u = Bundle(for: SnapshotTests.self).url(forResource: name, withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path) { return i }
        let u = URL(fileURLWithPath: file).deletingLastPathComponent().appendingPathComponent("SnapAssets/\(name).jpg")
        return UIImage(contentsOfFile: u.path)
    }

    /// Build 26 (owner: imaginative, beautiful, tidy; the mode screen is the style reference): every screen the owner
    /// will judge before upload, English + Arabic, landscape iPhone 16e + 17 Pro Max.
    func testSnapshotBuild26() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        for lang in [Lang.en, Lang.ar] {
            let st = richStore(lang)
            shoot("60_home", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .home) }
            shoot("61_modes", lang: lang, store: st) { ChooseModeView(close: {}, open: { _ in }) }
            shoot("62_store", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: .featured) }
            shoot("62_store_pro", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: .pro) }
            shoot("63_get_sparks", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .store, storeSection: .shop) }
            for (i, t) in SettingsTab.allCases.enumerated() {
                shoot(String(format: "64_settings_%d_%@", i, t.rawValue), lang: lang, store: st) { SettingsView(initialTab: t) }
            }
            let fresh = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap.\(UUID().uuidString)")!)
            fresh.profile.settings.lang = lang
            fresh.profile.settings.langChosen = true   // build 27: the language picker comes first; the gate shows after it
            shoot("65_age_gate", lang: lang, store: fresh) { EntryGate(onDone: {}) }
            shoot("66_armory", lang: lang, store: st) { HomeView(open: { _ in }, initialTab: .armory) }
            for (i, w) in ["w_p9", "w_ar", "w_launcher"].enumerated() {
                let b = Blaster.all.first { $0.model == w } ?? Blaster.all[0]
                var h = SoloGame.HUD()
                h.shield = [100, 74, 38][i]; h.maxShield = 100
                h.mag = b.mag; h.rounds = max(1, b.mag * [10, 6, 3][i] / 10)
                h.wave = 3 + i; h.score = [1_250, 4_830, 9_120][i]
                h.weaponName = lang == .ar ? b.ar : b.en; h.weaponModel = b.model
                h.tags25 = [EnemyTag25(id: "a", kind: .enemy, name: "BOT-07", hp: 0.6, x: 300, y: 150, onScreen: true),
                            EnemyTag25(id: "b", kind: .enemy, name: "BOT-11", hp: 1, x: 30, y: 200, onScreen: false, angle: .pi)]
                let game = HUDStandIn26()
                let pic = snapAsset("snap26_\(w)")
                shoot("67_match_\(i)_\(w)", lang: lang, store: st) {
                    ZStack {
                        if let pic { Image(uiImage: pic).resizable().scaledToFill().ignoresSafeArea() } else { Color(hex: 0x6B6660) }
                        Crosshair(locked: i == 1, spread: 4, hitPulse: 0, hidden: false, killPulse: 0)
                        MinimalHUD25(game: game, hud: h, lefty: false, bars: 0)
                    }
                }
            }
            shoot("68_victory", lang: lang, store: st, wait: 1.0) {
                ZStack { DemoRoom(); ResultCinematic(model: resultModel(win: true), primary: (L.t("solo.again"), {}), secondary: (L.t("solo.home"), {})) }
            }
            shoot("69_lens", lang: lang, store: st) {
                ZStack {
                    // the game hides the held gear while the lens is up (WeaponRig.hidden = hud.scope), so the room only
                    if let pic = snapAsset("snap26_room") ?? snapAsset("snap26_w_ar") { Image(uiImage: pic).resizable().scaledToFill().ignoresSafeArea() }
                    ScopeOverlay(lens: true)
                }
            }
        }
    }

    /// Build 27: first-launch language picker, five added languages on the 16e, and the new arsenal in a match.
    func testSnapshotBuild27() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let e16 = SnapshotTests.devices24.filter { $0.name == "16e" }
        for lang in [Lang.en, Lang.ja, Lang.ur] {
            let fresh = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap27.\(UUID().uuidString)")!)
            fresh.profile.settings.lang = lang
            shoot("70_lang_picker", lang: lang, store: fresh, devices: e16) { FirstLanguagePicker(onDone: {}) }
        }
        for lang in [Lang.ja, Lang.de, Lang.ru, Lang.ur, Lang.ko] {
            let st = richStore(lang)
            shoot("71_home", lang: lang, store: st, devices: e16) { HomeView(open: { _ in }, initialTab: .home) }
            shoot("72_store", lang: lang, store: st, devices: e16) { HomeView(open: { _ in }, initialTab: .store, storeSection: .featured) }
            shoot("73_modes", lang: lang, store: st, devices: e16) { ChooseModeView(close: {}, open: { _ in }) }
            if let t = SettingsTab.allCases.first {
                shoot("74_settings", lang: lang, store: st, devices: e16) { SettingsView(initialTab: t) }
            }
        }
        for lang in [Lang.en, Lang.ar] {
            let st = richStore(lang)
            shoot("75_armory", lang: lang, store: st, devices: e16) { HomeView(open: { _ in }, initialTab: .armory) }
            for (i, id) in ["shotgun", "tempest", "maul", "blade", "gravity", "sniper"].enumerated() {
                let b = Blaster.by(id)
                var h = SoloGame.HUD()
                h.shield = 100 - i * 10; h.maxShield = 100
                h.mag = b.mag; h.rounds = max(1, b.mag * 7 / 10)
                h.wave = 2 + i; h.score = 900 + i * 1_100
                h.weaponName = lang == .ar ? b.ar : b.en; h.weaponModel = b.model
                h.tags25 = [EnemyTag25(id: "a", kind: .enemy, name: "BOT-07", hp: 0.6, x: 300, y: 150, onScreen: true)]
                let game = HUDStandIn26()
                let pic = snapAsset("snap27_\(b.gearKey)")
                shoot("76_match_\(i)_\(id)", lang: lang, store: st, devices: e16) {
                    ZStack {
                        if let pic { Image(uiImage: pic).resizable().scaledToFill().ignoresSafeArea() } else { Color(hex: 0x6B6660) }
                        Crosshair(locked: false, spread: 4, hitPulse: 0, hidden: false, killPulse: 0)
                        MinimalHUD25(game: game, hud: h, lefty: false, bars: 0)
                    }
                }
            }
        }
    }
}

extension SnapshotTests {
    /// Build 28: language screen, spin win / near miss, Armory (weapons + emotes), all Spark packs, the 12 new
    /// weapons, reloads, scope, Leave / Stay, callouts, training, HUD editor, emote wheel, super ability.
    func testSnapshotBuild28() throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map({ !$0.isEmpty }) == true else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let e16 = SnapshotTests.devices24.filter { $0.name == "16e" }
        let pm = SnapshotTests.devices24.filter { $0.name == "17PM" }
        for lang in [Lang.en, Lang.ar] {
            let fresh = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap28.\(UUID().uuidString)")!)
            fresh.profile.settings.lang = lang
            shoot28("80_lang_picker", lang: lang, store: fresh, devices: e16) { FirstLanguagePicker(onDone: {}) }
            let st = snapStore28(lang)
            shoot28("81_spin_bigwin", lang: lang, store: st, devices: e16) { DailySpinView(demoResult: 8) }
            shoot28("82_spin_nearmiss", lang: lang, store: st, devices: e16) { DailySpinView(demoResult: 0) }
            shoot28("83_armory", lang: lang, store: st, devices: pm) { HomeView(open: { _ in }, initialTab: .armory) }
            shoot28("83b_armory_emotes", lang: lang, store: st, devices: pm) { ArmoryView(isSheet: true, initialSlot: .emotes) }
            shoot28("84_store_sparks", lang: lang, store: st, devices: pm) { HomeView(open: { _ in }, initialTab: .store, storeSection: .shop) }
            shoot28("85_new_weapons", lang: lang, store: st, devices: pm) { NewWeaponsSheet28() }
            shoot28("86_reloads", lang: lang, store: st, devices: pm) { ReloadStrip28() }
            shoot28("87_scope_ring", lang: lang, store: st, devices: e16) {
                ZStack { DemoRoom(); SciFiScope28(lens: false, accent: Theme.cyan, style: .ring, zoom: 2, range: "18 m") }
            }
            shoot28("87b_scope_cross", lang: lang, store: st, devices: e16) {
                ZStack { DemoRoom(); SciFiScope28(lens: false, accent: Color(hex: 0xFF7A3D), style: .cross, zoom: 4, range: "64 m") }
            }
            shoot28("88_leave_stay", lang: lang, store: st, devices: e16) { ZStack { DemoRoom(); LeaveConfirm28(leave: {}, stay: {}) } }
            shoot28("89_callouts", lang: lang, store: st, devices: e16) {
                ZStack {
                    DemoRoom()
                    Crosshair(locked: false, spread: 4, hitPulse: 0, hidden: false)
                    CalloutLayer28(callout: .behind, calloutID: 1, threats: [ThreatArrow28(id: 1, angle: 3.0, near: true), ThreatArrow28(id: 2, angle: 1.3, near: false)])
                }
            }
            shoot28("90_training", lang: lang, store: st, devices: e16) { ZStack { DemoRoom(); Training28Card(done: {}) } }
            shoot28("91_hud_editor", lang: lang, store: st, devices: pm) { HUDLayoutEditor28() }
            shoot28("92_emote_wheel", lang: lang, store: st, devices: e16) {
                ZStack { DemoRoom(); EmoteWheel28(emotes: [.twirl, .tossCatch, .flourish, .powerGlow], pick: { _ in }, close: {}) }
            }
            var b = HUD28(); b.ability = .plasmaNova; b.abilityFrac = 0.7; b.abilityLeft = 6; b.activation = 1; b.activated = .plasmaNova
            var h = SoloGame.HUD(); h.shield = 80; h.maxShield = 100; h.mag = 24; h.rounds = 15; h.wave = 4; h.score = 4_200; h.b28 = b
            shoot28("93_ability", lang: lang, store: st, devices: pm) {
                ZStack {
                    DemoRoom()
                    Crosshair(locked: false, spread: 4, hitPulse: 0, hidden: false)
                    MinimalHUD25(game: HUDStandIn26(), hud: h, lefty: false, bars: 0)
                    AbilityMeter28(b: b, size: 46).position(x: 180, y: 60)
                    AbilityActivation28(ability: .plasmaNova, key: 1)
                }
            }
        }
    }

    private func snapStore28(_ lang: Lang) -> ProfileStore {
        let s = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap28s.\(UUID().uuidString)")!)
        var p = s.profile
        p.name = "Molierdawood"; p.xp = 9_000; p.sparks = 4_860
        p.settings.lang = lang; p.settings.safetyAccepted = true
        p.tunes = [p.blasterID: 3]
        p.ownedEmotes28 = ["twirl", "tossCatch", "flourish"]; p.emoteSlots28 = ["twirl", "tossCatch", "flourish"]
        s.profile = p
        return s
    }

    private func shoot28<V: View>(_ name: String, lang: Lang, store: ProfileStore, devices: [Device], _ view: () -> V) {
        guard let d0 = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !d0.isEmpty else { return }
        let dir = URL(fileURLWithPath: d0)
        for d in devices {
            L.lang = lang
            let root = view()
                .environmentObject(store)
                .environment(\.layoutDirection, lang.isRTL ? .rightToLeft : .leftToRight)
                .preferredColorScheme(.dark)
                .safeAreaPadding(d.insets)
                .frame(width: d.size.width, height: d.size.height)
                .background(Theme.navy)
            let hc = UIHostingController(rootView: AnyView(root))
            hc.safeAreaRegions = []
            let window = UIWindow(frame: CGRect(origin: .zero, size: d.size))
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = scene }
            window.rootViewController = hc
            window.isHidden = false
            hc.view.frame = window.bounds
            hc.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
            let img = UIGraphicsImageRenderer(bounds: hc.view.bounds).image { _ in hc.view.drawHierarchy(in: hc.view.bounds, afterScreenUpdates: true) }
            if let data = img.jpegData(compressionQuality: 0.85) {
                try? data.write(to: dir.appendingPathComponent("\(name)_\(lang.rawValue)_\(d.name).jpg"))
            }
            window.isHidden = true
        }
    }
}

/// Build 28 (snapshots): the 12 new weapons side by side with their family and how they fire.
struct NewWeaponsSheet28: View {
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(Arsenal28.extra, id: \.id) { b in
                VStack(spacing: 3) {
                    WeaponThumb(model: b.gearKey, height: 44)
                    Text(b.name.uppercased()).font(Theme.display(11)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text(b.archLabel).font(Theme.body(8.5, .heavy)).foregroundStyle(b.rarity.color).lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(6).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        }
        .padding(16)
        .background(ArenaBackdrop())
    }
}

/// Build 28 (snapshots): four weapons frozen mid-reload, each in its own choreography.
struct ReloadStrip28: View {
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(Blaster.all.prefix(8).enumerated()), id: \.offset) { i, b in
                let st = Reload28.style(for: b.id)
                let p = Reload28.pose(st, 0.45)
                VStack(spacing: 4) {
                    WeaponThumb(model: b.gearKey, height: 40)
                        .rotationEffect(.radians(Double(p.roll)))
                        .rotation3DEffect(.radians(Double(p.yaw)), axis: (x: 0, y: 1, z: 0))
                        .offset(x: CGFloat(p.dx) * 600, y: CGFloat(-p.dy) * 600)
                        .shadow(color: Theme.cyan.opacity(Double(p.glow)), radius: 10)
                        .frame(height: 70)
                    Text(b.name).font(Theme.body(9, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text(st.rawValue).font(Theme.body(8, .bold)).foregroundStyle(Theme.amber)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .background(ArenaBackdrop())
    }
}

/// Build 26: the in-match HUD without a running SoloGame (its RealityKit stage cannot start in the Intel Simulator).
@MainActor
final class HUDStandIn26: MinimalHUDDriver25 {
    var kind: SoloGame.Kind = .solo
    var hudArenaActive = false
    var hudTreasureTotal = 6
    var hudIsAR = true
    func setPaused(_ p: Bool) {}
    func inspect() {}
    func reload() {}
    func cycleZoom() {}
    func setTrigger(_ down: Bool) {}
    func scanPulse() {}
    func useGadget() {}
    func pickUpWeapon() {}
    func setAim(_ on: Bool) {}
    func toggleAim() {}
    func look(dx: Float, dy: Float) {}
}

// MARK: - Demo scenes (tests only): a drawn room as the camera stand-in, and a person-shaped stand-in rival

struct DemoRoom: View {
    var body: some View {
        Canvas { g, size in
            let w = size.width, h = size.height
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Color(hex: 0x6B6258), Color(hex: 0x4A433C)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            var floor = Path(); floor.move(to: CGPoint(x: 0, y: h)); floor.addLine(to: CGPoint(x: w * 0.2, y: h * 0.62)); floor.addLine(to: CGPoint(x: w * 0.8, y: h * 0.62)); floor.addLine(to: CGPoint(x: w, y: h)); floor.closeSubpath()
            g.fill(floor, with: .color(Color(hex: 0x8A7A66)))
            g.fill(Path(CGRect(x: w * 0.62, y: h * 0.18, width: w * 0.14, height: h * 0.44)), with: .color(Color(hex: 0x3A2E24)))   // door
            g.fill(Path(CGRect(x: w * 0.08, y: h * 0.2, width: w * 0.16, height: h * 0.22)), with: .color(Color(hex: 0xA9C4D8).opacity(0.7)))   // window
        }
        .ignoresSafeArea()
    }
}

struct PersonStandIn: View {
    var body: some View {
        VStack(spacing: 2) {
            Circle().fill(Color(hex: 0x2C2C34)).frame(width: 40, height: 40)
            RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0x2C2C34)).frame(width: 74, height: 120)
            HStack(spacing: 10) { Capsule().fill(Color(hex: 0x2C2C34)).frame(width: 22, height: 90); Capsule().fill(Color(hex: 0x2C2C34)).frame(width: 22, height: 90) }
        }
    }
}

/// Victim side, built from the real overlay parts (energy edge light, ShieldCracks, arrow arc, HealthBar, KO wash).
struct HurtDemo: View {
    var hp: Double
    var knocked: Bool
    var arrow: Double?
    var flash: Double = 1
    var beat: Double = 0.5
    var body: some View {
        // build 21: PUBG-style red edge light + red direction arc; low health keeps a faint red edge. No blood.
        let c = RedFlash.energy
        ZStack {
            DemoRoom()
            PersonStandIn().offset(x: 120, y: 30)
            EdgeLight(color: c, opacity: 0.85 * flash)
            let low = HurtLook.lowEdge(hpFrac: knocked ? 0 : hp)
            if low > 0 {
                LowHealthEdge(color: c, strength: low, pulse: false)
            }
            if let a = arrow { DamageIndicatorLayer(marks: [DamageMark(id: 1, angle: a)]) }
            Crosshair(locked: false, spread: 4, hitPulse: 0, hidden: knocked)
            VStack {
                HealthBar(value: Int(hp * 100), max: 100, compact: true).padding(.top, 14)
                Spacer()
            }
            if knocked {
                Color(white: 0.12).opacity(0.55).ignoresSafeArea()
                VStack(spacing: 6) {
                    Text("KNOCKED OUT").font(Theme.display(26)).foregroundStyle(.white)
                    Text("by Rival_Lamassu · 3 hits").font(Theme.body(13, .heavy)).foregroundStyle(Theme.amber)
                    Text("Back in 5 s").font(Theme.body(11, .semibold)).foregroundStyle(Theme.dim)
                }
                .padding(18).background(RoundedRectangle(cornerRadius: 16).fill(Theme.navy.opacity(0.9)))
            }
        }
    }
}

/// Shooter side: energy burst + shield-shatter ring at the hit point (never on the face), hit marker, damage number,
/// headshot marker, KO banner and a kill-feed line.
struct ShooterDemo: View {
    var t: Double
    var head: Bool
    var ko: Bool
    var hp: Double = 0.7
    var body: some View {
        let team = Theme.cyan
        let hit = t > 0.25
        let k = max(0, (t - 0.25) / 0.75)
        ZStack {
            DemoRoom()
            PersonStandIn().offset(y: 20)
            // the shot: thin hot core
            if t > 0.18 && t < 0.3 {
                Path { p in p.move(to: CGPoint(x: 700, y: 400)); p.addLine(to: CGPoint(x: 478, y: head ? 200 : 236)) }
                    .stroke(team.opacity(0.35), lineWidth: 6)
                Path { p in p.move(to: CGPoint(x: 700, y: 400)); p.addLine(to: CGPoint(x: 478, y: head ? 200 : 236)) }
                    .stroke(Color.white, lineWidth: 1.6)
            }
            if hit {
                // burst at the shoulder line even for a headshot (never covers the face)
                ZStack {
                    Circle().stroke(team.opacity(1 - k), lineWidth: 3).frame(width: CGFloat(30 + 90 * k), height: CGFloat(30 + 90 * k))
                    StarShape(points: 8, inner: 0.4).fill(Color.white.opacity(1 - k)).frame(width: 34, height: 34)
                    ForEach(0..<10, id: \.self) { i in
                        let a: CGFloat = CGFloat(i) / 10 * 2 * .pi
                        let kk: CGFloat = CGFloat(k)
                        let ox: CGFloat = cos(a) * 60 * kk
                        let oy: CGFloat = sin(a) * 40 * kk + 40 * kk * kk
                        Circle().fill((i % 2 == 0 ? Color.white : team).opacity(1 - k)).frame(width: 4, height: 4)
                            .offset(x: ox, y: oy)
                    }
                }
                .position(x: 478, y: 250)
                Text(head ? "37" : "25").font(Theme.num(20)).foregroundStyle(Color(hex: HitMarkLook.numberColor(crit: head)))
                    .position(x: 540, y: CGFloat(200 - 30 * k)).opacity(1 - k)
                if head { Text("HEADSHOT ×1.5").font(Theme.body(14, .black)).foregroundStyle(Color(hex: 0xFFE066)).position(x: 478, y: 440 * 0.7) }
            }
            Crosshair(locked: true, spread: 4, hitPulse: hit ? 1 : 0, hidden: false)
            if hit && k < 0.5 {
                // hit marker
                // build 21: white X on a hit, red X on the knock-out
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Color(hex: HitMarkLook.color(kill: ko))).frame(width: ko ? 4 : 3, height: ko ? 15 : 12).offset(y: ko ? -19 : -16).rotationEffect(.degrees(45 + Double(i) * 90))
                }
            }
            VStack {
                HStack {
                    Spacer()
                    RivalTagLabel(name: "Rival_Lamassu", hp: Int(hp * 100), max: 100, color: team)
                }
                .padding(14)
                Spacer()
            }
            if ko {
                Text("KO").font(.system(size: 64, weight: .black, design: .rounded)).foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE066)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color(hex: 0xFFE066), radius: 18).offset(y: -110)
                Text("You  ▸  Rival_Lamassu").font(Theme.body(12, .heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Color.black.opacity(0.5)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(14)
            }
        }
    }
}

extension SnapshotTests {
    /// Build 29: every weapon on the Armory stage (the stage must show the selected weapon), the new-weapon reveal for
    /// long names, the theme-7 menus (home / armory / store / standings / settings / spin / modes / pause-style panel).
    func testSnapshotBuild29() throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map({ !$0.isEmpty }) == true else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        let e16 = SnapshotTests.devices24.filter { $0.name == "16e" }
        let pm = SnapshotTests.devices24.filter { $0.name == "17PM" }
        let se = SnapshotTests.devices24.filter { $0.name == "SE" }
        let st = snapStore28(.en)
        st.profile.xp = Progression.totalXP(toLevel: 30)
        for b in Blaster.all {
            shoot28("29w_" + b.id, lang: .en, store: st, devices: pm) {
                ZStack { SunsetBackdrop29(scene: "armory", animated: false); ArmoryView(isSheet: false, initialWeapon: b.id) }
            }
        }
        for lang in [Lang.en, Lang.ar] {
            let s = snapStore28(lang)
            shoot28("29a_armory_bow", lang: lang, store: s, devices: e16 + pm + se) {
                ZStack { SunsetBackdrop29(scene: "armory", animated: false); ArmoryView(isSheet: false, initialWeapon: "tempest") }
            }
            shoot28("29a_armory_secondary", lang: lang, store: s, devices: pm) {
                ZStack { SunsetBackdrop29(scene: "armory", animated: false); ArmoryView(isSheet: false, initialSlot: .secondary, initialWeapon: "comet") }
            }
            for id in ["arc", "discl", "swarm", "pulse", "gravity"] {
                shoot28("29r_reveal_" + id, lang: lang, store: s, devices: e16 + pm) { UnlockReveal(blaster: Blaster.by(id)) {} }
            }
            shoot28("29m_home", lang: lang, store: s, devices: e16 + pm) { HomeView(open: { _ in }, initialTab: .home) }
            shoot28("29m_store", lang: lang, store: s, devices: pm) { HomeView(open: { _ in }, initialTab: .store) }
            shoot28("29m_standings", lang: lang, store: s, devices: pm) { HomeView(open: { _ in }, initialTab: .standings) }
            shoot28("29m_settings", lang: lang, store: s, devices: pm) { SettingsView() }
            shoot28("29m_spin", lang: lang, store: s, devices: pm) { DailySpinView() }
            shoot28("29m_modes", lang: lang, store: s, devices: pm) { ChooseModeView(close: {}, open: { _ in }) }
        }
    }
}

extension SnapshotTests {
    /// Build 33 (Obsidian & Gold everywhere): every screen and every screen inside the sections, EN + AR, iPhone SE /
    /// 16e / 17 Pro Max, so the review sheets show no leftover amber / sunset / blue styling and no clipped text.
    func testSnapshotBuild33() throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map({ !$0.isEmpty }) == true else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        ResultCinematic.instant = true
        defer { SnapshotEnv.active = false; ResultCinematic.instant = false }
        let se = SnapshotTests.devices24.filter { $0.name == "SE" }
        let e16 = SnapshotTests.devices24.filter { $0.name == "16e" }
        let pm = SnapshotTests.devices24.filter { $0.name == "17PM" }
        for lang in [Lang.en, Lang.ar] {
            let st = snapStore28(lang)
            st.profile.xp = Progression.totalXP(toLevel: 14)
            st.refreshDaily()
            // sections
            shoot28("b33_01_home", lang: lang, store: st, devices: se + e16 + pm) { HomeView(open: { _ in }, initialTab: .home) }
            for g in ArenaGroup.playable {
                shoot28("b33_02_modes_\(g.rawValue)", lang: lang, store: st, devices: e16) { ChooseModeView(close: {}, open: { _ in }, initial: g) }
            }
            shoot28("b33_02_modes_pm", lang: lang, store: st, devices: pm + se) { ChooseModeView(close: {}, open: { _ in }) }
            for s in ArmoryView.Slot.allCases {
                shoot28("b33_03_armory_\(s.rawValue)", lang: lang, store: st, devices: pm) { HomeView(open: { _ in }, initialTab: .armory, armorySlot: s) }
            }
            shoot28("b33_03_armory_se", lang: lang, store: st, devices: se + e16) { HomeView(open: { _ in }, initialTab: .armory) }
            let sections: [StoreView.Section] = lang == .en ? StoreView.Section.allCases : [.featured, .pro, .shop]
            for sec in sections {
                shoot28("b33_04_store_\(sec.rawValue)", lang: lang, store: st, devices: pm) { HomeView(open: { _ in }, initialTab: .store, storeSection: sec) }
            }
            shoot28("b33_04_store_se", lang: lang, store: st, devices: se) { HomeView(open: { _ in }, initialTab: .store, storeSection: .shop) }
            shoot28("b33_05_standings", lang: lang, store: st, devices: e16 + pm) { HomeView(open: { _ in }, initialTab: .standings) }
            for t in SettingsTab.allCases {
                shoot28("b33_06_settings_\(t.rawValue)", lang: lang, store: st, devices: e16) { SettingsView(initialTab: t) }
            }
            shoot28("b33_06_settings_se", lang: lang, store: st, devices: se + pm) { SettingsView(initialTab: .graphics) }
            // sheets and cards
            shoot28("b33_07_spin_ready", lang: lang, store: st, devices: e16) { DailySpinView() }
            shoot28("b33_07_spin_bigwin", lang: lang, store: st, devices: e16) { DailySpinView(demoResult: 8) }
            shoot28("b33_07_spin_nearmiss", lang: lang, store: st, devices: se) { DailySpinView(demoResult: 0) }
            shoot28("b33_08_challenges", lang: lang, store: st, devices: e16 + se) { ProgressSheet() }
            shoot28("b33_08_rank_reward", lang: lang, store: st, devices: e16) { ZStack { ProgressSheet(); RankRewardCard(step: RankStep.ladder[5], reached: false) {} } }
            shoot28("b33_08_chest", lang: lang, store: st, devices: e16) { ZStack { ProgressSheet(); ChestContentsCard {} } }
            let fresh = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap33.\(UUID().uuidString)")!)
            fresh.profile.settings.lang = lang
            shoot28("b33_09_language", lang: lang, store: fresh, devices: e16 + se) { FirstLanguagePicker(onDone: {}) }
            let gate = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.snap33g.\(UUID().uuidString)")!)
            gate.profile.settings.lang = lang
            gate.profile.settings.langChosen = true
            shoot28("b33_09_age_gate", lang: lang, store: gate, devices: e16 + se) { EntryGate(onDone: {}) }
            shoot28("b33_09_how_to_play", lang: lang, store: st, devices: e16) { ZStack { DemoRoom(); HowToPlayCard {} } }
            shoot28("b33_09_training", lang: lang, store: st, devices: e16) { ZStack { DemoRoom(); Training28Card(done: {}) } }
            shoot28("b33_10_unlock_reveal", lang: lang, store: st, devices: e16 + se) { UnlockReveal(blaster: Blaster.by("discl")) {} }
            shoot28("b33_11_surroundings", lang: lang, store: st, devices: e16) { SurroundingsCheck(onAgree: {}, onBack: {}) }
            shoot28("b33_11_arena_intro", lang: lang, store: st, devices: e16) { ArenaIntroCard(mode: .botsTDM, start: { _, _ in }, close: {}) }
            shoot28("b33_11_small_room", lang: lang, store: st, devices: e16) { ZStack { DemoRoom(); SmallRoomCard(recheck: {}, anyway: {}, leave: {}) } }
            // in the match
            let room = snapAsset("snap26_room")
            shoot28("b33_12_pause", lang: lang, store: st, devices: e16 + se) {
                ZStack { if let room { Color.clear.overlay(Image(uiImage: room).resizable().scaledToFill()).clipped().ignoresSafeArea() } else { DemoRoom() }
                    Color.black.opacity(0.35).ignoresSafeArea()
                    PauseCard33(resume: {}, restart: {}, settings: {}, editHUD: {}, leave: {}) }
            }
            shoot28("b33_12_leave_stay", lang: lang, store: st, devices: e16) {
                ZStack { if let room { Color.clear.overlay(Image(uiImage: room).resizable().scaledToFill()).clipped().ignoresSafeArea() } else { DemoRoom() }
                    LeaveConfirm28(leave: {}, stay: {}) }
            }
            shoot28("b33_13_results_win", lang: lang, store: st, devices: e16 + se) {
                ZStack { DemoRoom(); ResultCinematic(model: resultModel(win: true), primary: (L.t("solo.again"), {}), secondary: (L.t("solo.home"), {})) }
            }
            shoot28("b33_13_results_over", lang: lang, store: st, devices: pm) {
                ZStack { DemoRoom(); ResultCinematic(model: resultModel(win: false), primary: (L.t("solo.again"), {}), secondary: (L.t("solo.home"), {})) }
            }
            for (i, w) in ["w_ar", "w_p9"].enumerated() {
                let b = Blaster.all.first { $0.gearKey == w } ?? Blaster.all[0]
                var h = SoloGame.HUD()
                h.shield = [86, 22][i]; h.maxShield = 100
                h.mag = b.mag; h.rounds = [max(1, b.mag * 7 / 10), 0][i]
                h.wave = 3 + i; h.score = [4_830, 9_120][i]
                h.weaponName = b.name; h.weaponModel = b.gearKey
                h.tags25 = [EnemyTag25(id: "a", kind: .enemy, name: "BOT-07", hp: 0.6, x: 300, y: 150, onScreen: true),
                            EnemyTag25(id: "b", kind: .enemy, name: "BOT-11", hp: 1, x: 30, y: 200, onScreen: false, angle: .pi)]
                let pic = snapAsset("snap27_\(w)") ?? room
                let hud = h
                shoot28("b33_14_hud_\(i)", lang: lang, store: st, devices: e16 + pm + se) {
                    ZStack {
                        if let pic { Color.clear.overlay(Image(uiImage: pic).resizable().scaledToFill()).clipped().ignoresSafeArea() } else { DemoRoom() }
                        Crosshair(locked: i == 0, spread: 4, hitPulse: 0, hidden: false, killPulse: 0)
                        MinimalHUD25(game: HUDStandIn26(), hud: hud, lefty: false, bars: 0)
                    }
                }
            }
            shoot28("b33_15_hud_editor", lang: lang, store: st, devices: pm) { HUDLayoutEditor28() }
            shoot28("b33_15_emote_wheel", lang: lang, store: st, devices: e16) {
                ZStack { DemoRoom(); EmoteWheel28(emotes: [.twirl, .tossCatch, .flourish, .powerGlow], pick: { _ in }, close: {}) }
            }
            shoot28("b33_16_try_it", lang: lang, store: st, devices: e16) { TryItView(item: StoreCatalog.proEffects[0]) {} }
        }
        // splash (first frame and title)
        shoot28("b33_17_splash", lang: .en, store: snapStore28(.en), devices: e16) { IntroView(long: true) {} }
    }

    /// Build 35: the d1-mockup Home (EN + AR), the Armory with the obsidian + gold weapons, and the new Progress tab.
    func testSnapshotBuild35() throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map({ !$0.isEmpty }) == true else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let se = SnapshotTests.devices24.filter { $0.name == "SE" }
        let e16 = SnapshotTests.devices24.filter { $0.name == "16e" }
        let pm = SnapshotTests.devices24.filter { $0.name == "17PM" }
        for lang in [Lang.en, Lang.ar] {
            let st = snapStore28(lang)
            st.profile.xp = Progression.totalXP(toLevel: 14)
            st.refreshDaily()
            shoot28("b35_01_home", lang: lang, store: st, devices: lang == .en ? pm + e16 + se : pm) { HomeView(open: { _ in }, initialTab: .home) }
            if lang == .en {
                shoot28("b35_02_armory", lang: lang, store: st, devices: pm) { HomeView(open: { _ in }, initialTab: .armory) }
                shoot28("b35_03_progress", lang: lang, store: st, devices: e16) { HomeView(open: { _ in }, initialTab: .progress) }
            }
        }
    }

    // MARK: build 36

    func testSnapshotBuild36() throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].map({ !$0.isEmpty }) == true else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        let se = SnapshotTests.devices24.filter { $0.name == "SE" }
        let e16 = SnapshotTests.devices24.filter { $0.name == "16e" }
        let pm = SnapshotTests.devices24.filter { $0.name == "17PM" }
        for lang in [Lang.en, Lang.ar] {
            let st = snapStore28(lang)
            st.profile.xp = Progression.totalXP(toLevel: 1) + 120
            st.profile.runs = [RunRecord(wave: 4, score: 550, date: Date())]
            st.refreshDaily()
            shoot28("b36_01_progress", lang: lang, store: st, devices: pm + e16 + se) { HomeView(open: { _ in }, initialTab: .progress) }
            shoot28("b36_02_home", lang: lang, store: st, devices: lang == .en ? pm + e16 + se : pm + se) { HomeView(open: { _ in }, initialTab: .home) }
            shoot28("b36_03_standings", lang: lang, store: st, devices: lang == .en ? pm + e16 + se : e16) { HomeView(open: { _ in }, initialTab: .standings) }
            shoot28("b36_04_store_sparks", lang: lang, store: st, devices: lang == .en ? e16 + se : e16) { HomeView(open: { _ in }, initialTab: .store, storeSection: .shop) }
            shoot28("b36_05_spin_reveal", lang: lang, store: st, devices: e16) { DailySpinView(demoResult: 2, reveal: true) }
            if lang == .en {
                shoot28("b36_06_armory", lang: lang, store: st, devices: e16 + se) { HomeView(open: { _ in }, initialTab: .armory) }
                shoot28("b36_07_store_featured", lang: lang, store: st, devices: e16 + se) { HomeView(open: { _ in }, initialTab: .store) }
            }
        }
    }
}
