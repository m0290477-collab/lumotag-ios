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
}
