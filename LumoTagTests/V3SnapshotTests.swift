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

    private func shoot<V: View>(_ name: String, _ lang: Lang, _ st: ProfileStore, app: AppModel = AppModel(), wait: Double = 1.0, _ view: () -> V) {
        guard let dir = outDir else { return }
        for d in Self.devices {
            L.current = lang == .ar ? .ar : .en
            let root = view()
                .environmentObject(st)
                .environmentObject(app)
                .environment(\.layoutDirection, L.layout)
                .preferredColorScheme(.dark)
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

    func testSnapshotV3() throws {
        guard outDir != nil else { throw XCTSkip("SNAPSHOT_DIR not set") }
        SnapshotEnv.active = true
        defer { SnapshotEnv.active = false }
        for lang in [Lang.en, Lang.ar] {
            let st = store(lang)
            shoot("04_home", lang, st) { HomeView() }
            shoot("05_modes", lang, st) { ModesView() }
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
            let app = AppModel()
            app.lastResult = MatchResult(mode: .waves, score: 2_450, shots: 44, hits: 38, kills: 22, wave: 7, seconds: 140, victory: true, sparks: 150, xp: 600, ranked: true)
            app.lastPlace = 0
            app.lastNewBest = true
            shoot("10_results", lang, st, app: app, wait: 1.2) { ResultsView() }
            shoot("11_ranks", lang, st) {
                RanksView(previewRows: [
                    GameCenter.Row(id: "a", rank: 1, name: "NovaStrike", value: 8_420, me: false),
                    GameCenter.Row(id: "b", rank: 2, name: "Molierdawood", value: 6_100, me: true),
                    GameCenter.Row(id: "c", rank: 3, name: "Zaid_IQ", value: 5_870, me: false),
                    GameCenter.Row(id: "d", rank: 4, name: "Rasha", value: 4_400, me: false),
                    GameCenter.Row(id: "e", rank: 5, name: "Kian", value: 3_950, me: false),
                ])
            }
            shoot("12_settings", lang, st) { SettingsView() }
        }
    }
}
