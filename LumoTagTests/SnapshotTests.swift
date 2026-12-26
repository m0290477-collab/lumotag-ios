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

    private func shoot<V: View>(_ name: String, lang: Lang, store: ProfileStore, wait: Double = 0.5, _ view: () -> V) {
        guard let dir = outDir else { return }
        for d in Self.devices {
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
        let c = RedFlash.energy
        ZStack {
            DemoRoom()
            PersonStandIn().offset(x: 120, y: 30)
            RadialGradient(colors: [.clear, c.opacity(0.75 * flash)], center: .center, startRadius: 150, endRadius: 520).ignoresSafeArea()
            if flash > 0.6 {
                RadialGradient(colors: [.clear, Theme.cyan.opacity(0.3)], center: .center, startRadius: 160, endRadius: 520).offset(x: -6)
                RadialGradient(colors: [.clear, Theme.magenta.opacity(0.3)], center: .center, startRadius: 160, endRadius: 520).offset(x: 6)
            }
            ShieldCracks(count: HurtRule.cracks(hpFrac: hp), color: c).opacity(knocked ? 0.4 : 0.85)
            if HurtRule.lowPulse(hpFrac: hp) && !knocked {
                RadialGradient(colors: [.clear, c.opacity(0.15 + 0.3 * abs(sin(beat * .pi)))], center: .center, startRadius: 190, endRadius: 520)
            }
            if let a = arrow { DamageIndicatorLayer(marks: [DamageMark(id: 1, angle: a)]) }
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
                Text(head ? "−37" : "−25").font(Theme.num(20)).foregroundStyle(head ? Color(hex: 0xFFE066) : .white)
                    .position(x: 540, y: CGFloat(200 - 30 * k)).opacity(1 - k)
                if head { Text("HEADSHOT ×1.5").font(Theme.body(14, .black)).foregroundStyle(Color(hex: 0xFFE066)).position(x: 478, y: 120) }
            }
            Crosshair(locked: true, spread: 4, hitPulse: hit ? 1 : 0, hidden: false)
            if hit && k < 0.5 {
                // hit marker
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Color.white).frame(width: 3, height: 12).offset(y: -16).rotationEffect(.degrees(45 + Double(i) * 90))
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
