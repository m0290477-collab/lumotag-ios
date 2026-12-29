import CoreGraphics
import Foundation
import StoreKit
import SwiftUI

// MARK: - Build 24: match HUD layout (fill-screen camera view)

/// Where every match control sits when the camera fills the screen. Pure maths so a unit test can prove that no
/// control covers the middle of the screen or another control on a small (SE / 16e) and a large (Pro Max) iPhone.
/// Coordinates are full-screen points; `insets` are the safe-area insets (Dynamic Island side, home indicator).
struct HUDLayout: Equatable {
    var fireRight: CGRect = .zero
    var fireLeft: CGRect? = nil
    var aim: CGRect = .zero
    var zoom: CGRect = .zero
    var reload: CGRect = .zero
    var ammo: CGRect = .zero
    var switchRow: CGRect = .zero
    var scan: CGRect? = nil
    var pickup: CGRect = .zero

    static let pad: CGFloat = 14
    static let ammoSize = CGSize(width: 112, height: 56)
    static let rowHeight: CGFloat = 30
    static let reloadSize: CGFloat = 46
    static let aimSize: CGFloat = 60
    static let zoomSize = CGSize(width: 48, height: 44)
    static let leftFireSize: CGFloat = 70
    static let minFireHit: CGFloat = 88

    /// The part of the screen kept clear of controls: the middle half (25%...75% both ways).
    static func centre(_ screen: CGSize) -> CGRect {
        CGRect(x: screen.width * 0.25, y: screen.height * 0.25, width: screen.width * 0.5, height: screen.height * 0.5)
    }

    /// Fire button side (points) for the Settings scale (0.8...1.3) and the HUD scale.
    static func fireSide(scale: Double, hud: Double = 1) -> CGFloat {
        CGFloat(86 * max(0.8, min(1.3, scale)) * max(0.85, min(1.15, hud)))
    }

    /// - Parameters: lefty mirrors left/right; offsets are the Settings › Controls editor values (-1...1).
    static func make(screen: CGSize, insets: UIEdgeInsetsLike, lefty: Bool, leftFire: Bool, treasure: Bool,
                     fireScale: Double, offsetX: Double, offsetY: Double, hudScale: Double = 1) -> HUDLayout {
        let k = CGFloat(max(0.85, min(1.15, hudScale)))
        let minX = insets.left + pad, maxX = screen.width - insets.right - pad
        let maxY = screen.height - max(insets.bottom, 6) - pad * 0.6
        var l = HUDLayout()
        // right cluster (bottom-right thumb zone): weapon row at the very bottom, ammo above it, reload beside them
        let aw = ammoSize.width * k, ah = ammoSize.height * k, rh = rowHeight * k
        l.switchRow = CGRect(x: maxX - aw, y: maxY - rh, width: aw, height: rh)
        l.ammo = CGRect(x: maxX - aw, y: l.switchRow.minY - 8 - ah, width: aw, height: ah)
        let rs = reloadSize * k
        l.reload = CGRect(x: l.switchRow.minX - 10 - rs, y: maxY - rs, width: rs, height: rs)
        // main FIRE: above the ammo cluster, a little in from the edge (where the right thumb rests)
        let f = max(minFireHit, fireSide(scale: fireScale, hud: hudScale))
        var fire = CGRect(x: maxX - aw / 2 - f / 2 - 8 * k, y: l.ammo.minY - 14 - f, width: f, height: f)
        fire.origin.x += CGFloat(max(-1, min(1, offsetX))) * 44
        fire.origin.y += CGFloat(max(-1, min(1, offsetY))) * 50
        l.fireRight = fire
        // left side: AIM at the bottom corner, zoom chip right above it, optional left FIRE beside AIM, raised a bit
        let a = aimSize * k
        l.aim = CGRect(x: minX + 4, y: maxY - a, width: a, height: a)
        l.zoom = CGRect(x: l.aim.midX - zoomSize.width / 2, y: l.aim.minY - 6 - zoomSize.height, width: zoomSize.width, height: zoomSize.height)
        if treasure {
            let s: CGFloat = 54 * k
            l.scan = CGRect(x: l.aim.maxX + 10, y: maxY - s, width: s, height: s)
        }
        if leftFire {
            // beside AIM (raised a little) when that stays clear of the middle; on small phones above the zoom chip
            let lf = max(minFireHit, leftFireSize * k)
            let besideX = (l.scan?.maxX ?? l.aim.maxX) + 12
            let beside = CGRect(x: besideX, y: maxY - lf - 22, width: lf, height: lf)
            if beside.intersects(centre(screen)) {
                l.fireLeft = CGRect(x: minX, y: l.zoom.minY - 8 - lf, width: lf, height: lf)
            } else {
                l.fireLeft = beside
            }
        }
        // pick-up prompt (floor weapons): bottom centre, under the middle of the screen
        l.pickup = CGRect(x: screen.width / 2 - 60, y: maxY - 40, width: 120, height: 40)
        l = l.keepClear(screen: screen, minX: minX, maxX: maxX, maxY: maxY)
        return lefty ? l.mirrored(width: screen.width) : l
    }

    /// The Controls editor can push FIRE around; it never lands in the middle of the screen or on the ammo cluster.
    private func keepClear(screen: CGSize, minX: CGFloat, maxX: CGFloat, maxY: CGFloat) -> HUDLayout {
        var l = self
        let c = HUDLayout.centre(screen)
        var f = l.fireRight
        f.origin.x = min(f.origin.x, maxX - f.width)
        f.origin.y = max(8, min(f.origin.y, l.ammo.minY - 6 - f.height))
        if f.intersects(c) { f.origin.x = max(f.origin.x, c.maxX + 2) }
        if f.maxX > maxX { f.origin.x = maxX - f.width }
        if f.intersects(c) { f.origin.y = min(f.origin.y, c.minY - 2 - f.height) }
        l.fireRight = f
        return l
    }

    func mirrored(width w: CGFloat) -> HUDLayout {
        func m(_ r: CGRect) -> CGRect { CGRect(x: w - r.maxX, y: r.minY, width: r.width, height: r.height) }
        var o = self
        o.fireRight = m(fireRight); o.fireLeft = fireLeft.map(m); o.aim = m(aim); o.zoom = m(zoom)
        o.reload = m(reload); o.ammo = m(ammo); o.switchRow = m(switchRow); o.scan = scan.map(m); o.pickup = m(pickup)
        return o
    }

    /// Every control with a name (for the test and for debugging).
    var controls: [(String, CGRect)] {
        var a: [(String, CGRect)] = [("fire", fireRight), ("aim", aim), ("zoom", zoom), ("reload", reload), ("ammo", ammo), ("switch", switchRow)]
        if let f = fireLeft { a.append(("fireLeft", f)) }
        if let s = scan { a.append(("scan", s)) }
        return a
    }

    /// Problems for this layout on `screen`: controls in the middle half, overlapping each other, or off screen.
    func problems(screen: CGSize) -> [String] {
        var out: [String] = []
        let c = HUDLayout.centre(screen)
        let all = controls
        for (n, r) in all {
            if r.intersects(c) { out.append("\(n) covers the centre") }
            if r.minX < 0 || r.minY < 0 || r.maxX > screen.width || r.maxY > screen.height { out.append("\(n) off screen") }
        }
        for i in 0..<all.count {
            for j in (i + 1)..<all.count where all[i].1.insetBy(dx: 1, dy: 1).intersects(all[j].1.insetBy(dx: 1, dy: 1)) {
                out.append("\(all[i].0) overlaps \(all[j].0)")
            }
        }
        if fireRight.width < HUDLayout.minFireHit { out.append("fire hit area under 88 pt") }
        return out
    }
}

/// Safe-area insets without UIKit (unit-testable).
struct UIEdgeInsetsLike: Equatable {
    var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0
    /// Landscape safe areas of the phones the owner tests on (points).
    static let se = UIEdgeInsetsLike()
    static let sixteenE = UIEdgeInsetsLike(top: 0, left: 47, bottom: 21, right: 47)
    static let proMax = UIEdgeInsetsLike(top: 0, left: 62, bottom: 21, right: 62)
}

// MARK: - Build 24: career stats (kills, headshots, longest shot, play time, recent matches)

struct RecentMatch: Codable, Equatable, Identifiable {
    var id: Double { date }
    var mode: String
    var won: Bool
    var score: Int
    var date: Double
}

struct Career: Codable, Equatable {
    var kills = 0
    var weakSpots = 0
    var longestShot: Double = 0
    var longShots75 = 0
    var playSeconds: Double = 0
    var sparksEarned = 0
    var botWins = 0
    var winStreak = 0
    var bestWinStreak = 0
    var recent: [RecentMatch] = []
    /// Per weapon id: kills with it (weapon mastery).
    var weaponKills: [String: Int] = [:]
    /// Name colour / title the player picked (nil = highest unlocked).
    var nameTier: Int? = nil
    /// Personal bests for the training drills / modes (ArenaMode raw value -> score).
    var arenaBest: [String: Int] = [:]
    var lastPlayDay: String? = nil
    /// Free season track: season key ("2027-Q1"), XP at the season start, tiers already claimed.
    var seasonKey: String? = nil
    var seasonBaseXP = 0
    var seasonClaimed = 0

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? d }
        kills = max(0, v(.kills, 0)); weakSpots = max(0, v(.weakSpots, 0))
        longestShot = max(0, min(1000, v(.longestShot, 0.0))); longShots75 = max(0, v(.longShots75, 0))
        playSeconds = max(0, v(.playSeconds, 0.0)); sparksEarned = max(0, v(.sparksEarned, 0))
        botWins = max(0, v(.botWins, 0)); winStreak = max(0, v(.winStreak, 0)); bestWinStreak = max(0, v(.bestWinStreak, 0))
        recent = Array(v(.recent, [RecentMatch]()).suffix(Career.recentCap))
        weaponKills = v(.weaponKills, [String: Int]())
        nameTier = v(.nameTier, Int?.none)
        arenaBest = v(.arenaBest, [String: Int]())
        lastPlayDay = v(.lastPlayDay, String?.none)
        seasonKey = v(.seasonKey, String?.none)
        seasonBaseXP = max(0, v(.seasonBaseXP, 0))
        seasonClaimed = max(0, min(SeasonTrack.tiers, v(.seasonClaimed, 0)))
    }
    static let recentCap = 10

    /// One finished match (any mode): play time, recent list, win streak.
    mutating func finish(mode: String, won: Bool, score: Int, seconds: Double, date: Date = Date()) {
        playSeconds += max(0, min(seconds, 3600))
        recent.append(RecentMatch(mode: mode, won: won, score: max(0, score), date: date.timeIntervalSince1970))
        if recent.count > Career.recentCap { recent.removeFirst(recent.count - Career.recentCap) }
        if won { winStreak += 1; bestWinStreak = max(bestWinStreak, winStreak) } else { winStreak = 0 }
    }

    mutating func kill(weapon: String, weakSpot: Bool, distance: Double) {
        kills += 1
        if weakSpot { weakSpots += 1 }
        weaponKills[weapon, default: 0] += 1
        shot(distance: distance)
    }

    mutating func shot(distance: Double) {
        let d = max(0, min(distance, 1000))
        longestShot = max(longestShot, d)
        if d >= 75 { longShots75 += 1 }
    }
}

// MARK: - Build 24: long progression (levels to 100, name tiers gated by achievements)

extension Progression {
    /// Highest level (was 60). Levels past 60 cost far more, so the top takes years.
    static let maxLevel = 100
    /// Build 24: extra XP per level from 60 up (on top of the build-19 curve).
    static func lateExtra(_ level: Int) -> Int { level >= 60 ? 20 * (level - 59) * (level - 59) + 500 * (level - 59) : 0 }
}

/// Coloured name + title + nameplate tier. Unlocked by level AND (for the top tiers) by hard career goals.
enum NameTier: Int, CaseIterable, Identifiable, Codable {
    case clay = 0, reed, river, ishtar, ziggurat, lapis, gilgamesh, eternal
    var id: Int { rawValue }

    var level: Int {
        switch self {
        case .clay: return 1
        case .reed: return 5
        case .river: return 10
        case .ishtar: return 20
        case .ziggurat: return 35
        case .lapis: return 50
        case .gilgamesh: return 65
        case .eternal: return 80
        }
    }
    /// Career goals on top of the level (kills, long shots ≥ 75 m, best win streak).
    var goals: (kills: Int, longShots: Int, streak: Int) {
        switch self {
        case .clay, .reed, .river: return (0, 0, 0)
        case .ishtar: return (250, 0, 0)
        case .ziggurat: return (1500, 25, 5)
        case .lapis: return (4000, 150, 15)
        case .gilgamesh: return (10_000, 1000, 50)
        case .eternal: return (25_000, 2500, 100)
        }
    }
    var hex: UInt32 {
        switch self {
        case .clay: return 0xFFFFFF
        case .reed: return 0x5BE36B
        case .river: return 0x3DA9FF
        case .ishtar: return 0xB36BFF
        case .ziggurat: return 0xFFC13D
        case .lapis: return 0x4F7BFF
        case .gilgamesh: return 0xFFD45A
        case .eternal: return 0xFFE9A8
        }
    }
    /// Animated shimmer (gold + lapis) for the top three.
    var animated: Bool { rawValue >= NameTier.lapis.rawValue }
    var title: String {
        let ar = L.lang == .ar
        switch self {
        case .clay: return ar ? "طين الرافدين" : L.tr("Clay of the Rivers")
        case .reed: return ar ? "قصب الأهوار" : L.tr("Marsh Reed")
        case .river: return ar ? "ابن الفرات" : L.tr("Son of the Euphrates")
        case .ishtar: return ar ? "نجمة عشتار" : L.tr("Star of Ishtar")
        case .ziggurat: return ar ? "سيد الزقورة" : L.tr("Lord of the Ziggurat")
        case .lapis: return ar ? "لازورد لاماسو" : L.tr("Lapis Lamassu")
        case .gilgamesh: return ar ? "رفيق كلكامش" : L.tr("Companion of Gilgamesh")
        case .eternal: return ar ? "بابل الخالدة" : L.tr("Eternal Babylon")
        }
    }

    static func meets(_ t: NameTier, level: Int, career c: Career) -> Bool {
        let g = t.goals
        return level >= t.level && c.kills >= g.kills && c.longShots75 >= g.longShots && c.bestWinStreak >= g.streak
    }
    static func unlocked(level: Int, career: Career, tester: Bool = TesterMode.active) -> [NameTier] {
        tester ? allCases : allCases.filter { meets($0, level: level, career: career) }
    }
    static func best(level: Int, career: Career, tester: Bool = TesterMode.active) -> NameTier {
        unlocked(level: level, career: career, tester: tester).last ?? .clay
    }
    /// The tier shown: the player's pick if it is unlocked, otherwise the best one.
    static func shown(level: Int, career: Career, tester: Bool = TesterMode.active) -> NameTier {
        let list = unlocked(level: level, career: career, tester: tester)
        if let p = career.nameTier, let t = NameTier(rawValue: p), list.contains(t) { return t }
        return list.last ?? .clay
    }
    /// What an incoming packet claims, clamped to a valid tier.
    static func clamp(_ raw: Int?) -> NameTier { NameTier(rawValue: max(0, min(NameTier.eternal.rawValue, raw ?? 0))) ?? .clay }
}

/// Typical-play simulation (used by the tests and the report): days of regular play to reach each tier.
enum ProgressSim {
    /// XP from ~30 minutes a day: three or four solo runs + the daily claim (build 24 estimate).
    static let xpPerDay = 800
    /// Kills, long shots and best streak growth per day of that play (estimate).
    static let killsPerDay = 25.0
    static let longShotsPerDay = 1.0
    static func days(to tier: NameTier) -> Int {
        let xp = Progression.totalXP(toLevel: tier.level)
        let g = tier.goals
        let byXP = Double(xp) / Double(xpPerDay)
        let byKills = Double(g.kills) / killsPerDay
        let byLong = Double(g.longShots) / longShotsPerDay
        // a 100-win streak against Hard bots: ~1 streak win a day once you are good enough
        let byStreak = Double(g.streak) * 1.0
        return Int(max(byXP, byKills, byLong, byStreak).rounded(.up))
    }
}

/// Weapon mastery from kills with that weapon: bronze → silver → gold → lapis.
enum Mastery: Int, CaseIterable {
    case unranked = 0, bronze, silver, gold, lapis
    static func of(kills: Int) -> Mastery {
        switch kills {
        case 3000...: return .lapis
        case 1000...: return .gold
        case 250...: return .silver
        case 50...: return .bronze
        default: return .unranked
        }
    }
    var next: Int? { [Mastery.unranked: 50, .bronze: 250, .silver: 1000, .gold: 3000][self] }
    var hex: UInt32 {
        switch self {
        case .unranked: return 0x6B7790
        case .bronze: return 0xC98B5A
        case .silver: return 0xC9D3E0
        case .gold: return 0xFFC13D
        case .lapis: return 0x4F7BFF
        }
    }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .unranked: return ar ? "بدون" : L.tr("None")
        case .bronze: return ar ? "برونزي" : L.tr("Bronze")
        case .silver: return ar ? "فضي" : L.tr("Silver")
        case .gold: return ar ? "ذهبي" : L.tr("Gold")
        case .lapis: return ar ? "لازوردي" : L.tr("Lapis")
        }
    }
}

/// Wealth League: lifetime Sparks EARNED by playing (never money spent; bought Sparks do not count).
enum WealthLeague: Int, CaseIterable {
    case bronze = 0, silver, gold, diamond, millionaire
    var need: Int { [0, 10_000, 75_000, 300_000, 1_000_000][rawValue] }
    static func of(earned: Int) -> WealthLeague { allCases.last { earned >= $0.need } ?? .bronze }
    var hex: UInt32 { [0xC98B5A, 0xC9D3E0, 0xFFC13D, 0x7FE3FF, 0xFFE9A8][rawValue] }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .bronze: return ar ? "برونزي" : L.tr("Bronze")
        case .silver: return ar ? "فضي" : L.tr("Silver")
        case .gold: return ar ? "ذهبي" : L.tr("Gold")
        case .diamond: return ar ? "ماسي" : L.tr("Diamond")
        case .millionaire: return ar ? "مليونير" : L.tr("Millionaire")
        }
    }
}

/// Collector: share of the catalogue owned (free unlocks + owned Pro items). Shown as a percentage only.
enum Collector {
    static func percent(owned: Int, total: Int) -> Int { total <= 0 ? 0 : min(100, owned * 100 / total) }
}

// MARK: - Build 24: tester mode (TestFlight / sandbox / debug only, never App Store)

/// Where the app came from. Production = downloaded from the App Store.
enum AppEnvironmentKind: String { case production, sandbox, xcode, unknown }

enum TesterMode {
    private static let enabledKey = "lumo.tester.enabled.v24"
    private static let backupKey = "lumo.tester.backup.v24"
    private static let envKey = "lumo.env.v24"

    /// Pure rule (tested): only TestFlight / sandbox / Xcode / debug builds can ever turn it on.
    static func allowed(env: AppEnvironmentKind, debug: Bool) -> Bool {
        if env == .production { return false }
        return debug || env == .sandbox || env == .xcode
    }

    /// Unit / UI tests and snapshots always see the real game.
    static var underTest: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || AppEnv.uiTest || SnapshotEnv.active
    }

    static var isDebug: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// Last environment seen (receipt name at launch, refined by AppTransaction).
    static var environment: AppEnvironmentKind {
        get { AppEnvironmentKind(rawValue: UserDefaults.standard.string(forKey: envKey) ?? "") ?? receiptGuess() }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: envKey) }
    }

    /// TestFlight installs carry a receipt named "sandboxReceipt"; App Store installs "receipt".
    static func receiptGuess() -> AppEnvironmentKind {
        guard let name = Bundle.main.appStoreReceiptURL?.lastPathComponent else { return .unknown }
        return name == "sandboxReceipt" ? .sandbox : .production
    }

    /// Build 25 (audit C1): tester tools exist only in binaries built with the TESTFLIGHT_TOOLS flag. CI sets it only
    /// when asked for an internal-tools build; normal TestFlight builds (the ones that can go to App Review, which
    /// also runs in sandbox) are built without it, so the reviewer and the App Store copy can never see it.
    static var compiledIn: Bool {
        #if TESTFLIGHT_TOOLS
        return true
        #else
        return false
        #endif
    }

    static var available: Bool { compiledIn && !underTest && allowed(env: environment, debug: isDebug) }

    /// Settings › Tester: unlock all. Build 25: OFF by default (new key, so the build-24 "on" does not carry over).
    private static let enabledKey25 = "lumo.tester.enabled.v25"
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey25) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey25) }
    }

    /// Build 25 (audit C2): at every launch, if tester mode is not allowed (store / review build) or switched off,
    /// the real progress saved before tester mode first ran comes back automatically.
    static func autoRestore(_ store: ProfileStore) {
        guard hasBackup, !underTest, !active else { return }
        restoreNormal(to: store)
    }

    static var active: Bool { available && enabled }

    /// Asks StoreKit where this copy came from (verified AppTransaction).
    static func refreshEnvironment(_ done: @escaping () -> Void = {}) {
        Task {
            var env = TesterMode.receiptGuess()
            if let r = try? await AppTransaction.shared, case .verified(let t) = r {
                switch t.environment {
                case .production: env = .production
                case .sandbox: env = .sandbox
                case .xcode: env = .xcode
                default: break
                }
            }
            await MainActor.run { TesterMode.environment = env; done() }
        }
    }

    /// Everything unlocked + max currency and level on top of a saved copy of the real progress.
    static func apply(to store: ProfileStore) {
        guard active else { return }
        let d = UserDefaults.standard
        if d.data(forKey: backupKey) == nil, let data = try? JSONEncoder().encode(store.profile) { d.set(data, forKey: backupKey) }
        var p = store.profile
        p.xp = Progression.totalXP(toLevel: Progression.maxLevel)
        p.sparks = 999_999
        p.caches = max(p.caches, 99)
        p.ownedColors = Array(Set(p.ownedColors + BeamColor.all.map(\.id))).sorted()
        p.ownedSkins = Array(Set(p.ownedSkins + WeaponSkin.all.map(\.id))).sorted()
        p.ownedEffects = Array(Set(p.ownedEffects + TagEffect.allCases.map(\.rawValue))).sorted()
        p.ownedCharms = Array(Set(p.ownedCharms + Charm.free.map(\.id))).sorted()
        p.ownedLooks = Array(Set(p.ownedLooks + LookCatalog.all.filter { !$0.isPro }.map { $0.id })).sorted()
        var att = Set(p.ownedAttachments)
        for b in Blaster.all { for a in Attachment.allCases { att.insert("\(b.id):\(a.rawValue)") } }
        p.ownedAttachments = att.sorted()
        if p != store.profile { store.profile = p }
    }

    /// Settings › Tester › Back to normal progress: the copy saved before tester mode first ran comes back.
    static func restoreNormal(to store: ProfileStore) {
        let d = UserDefaults.standard
        guard let data = d.data(forKey: backupKey), var p = try? JSONDecoder().decode(Profile.self, from: data) else { return }
        p.settings = store.profile.settings
        d.removeObject(forKey: backupKey)
        enabled = false
        store.profile = p
    }

    static var hasBackup: Bool { UserDefaults.standard.data(forKey: backupKey) != nil }

    static func wipe() {
        let d = UserDefaults.standard
        d.removeObject(forKey: backupKey)
        d.removeObject(forKey: enabledKey)
        d.removeObject(forKey: enabledKey25)
    }
}

// MARK: - Build 24: delete account & data

enum AccountWipe {
    /// UserDefaults keys the game writes (everything local: profile, seal, tester, resume, tips, intro, tab).
    static func gameKeys(in d: UserDefaults) -> [String] {
        d.dictionaryRepresentation().keys.filter { $0.hasPrefix("lumo") || $0.hasPrefix("lumotag") || $0.hasPrefix("babylon") }
    }

    /// Wipes every local trace. StoreKit purchases stay with the Apple ID (Restore Purchases brings them back).
    static func wipe(defaults d: UserDefaults = .standard, deep: Bool = true) {
        for k in gameKeys(in: d) { d.removeObject(forKey: k) }
        guard deep else { return }
        MatchResume.clear()
        TesterMode.wipe()
        let fm = FileManager.default
        for dirKind in [FileManager.SearchPathDirectory.applicationSupportDirectory, .cachesDirectory] {
            if let dir = fm.urls(for: dirKind, in: .userDomainMask).first {
                for f in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: f) }
            }
        }
        Keychain.wipeGame()
        let kv = NSUbiquitousKeyValueStore.default
        for k in kv.dictionaryRepresentation.keys { kv.removeObject(forKey: k) }
    }
}

// MARK: - Build 24: new modes (training + solo vs robot bots)

enum ArenaGroup: String, CaseIterable, Identifiable {
    case training, solo, bots, room, online
    var id: String { rawValue }
    /// Build 28: what the play menus show (Online is no longer a way to play).
    static var playable: [ArenaGroup] { allCases.filter { $0 != .online } }
    var title: String {
        let ar = L.lang == .ar
        switch self {
        case .training: return ar ? "تدريب" : L.tr("Training")
        case .solo: return ar ? "فردي" : L.tr("Solo")
        case .bots: return ar ? "ضد روبوتات" : L.tr("Vs bots")
        case .room: return ar ? "نفس الغرفة" : L.tr("Same room")
        case .online: return ar ? "أونلاين" : L.tr("Online")
        }
    }
    var symbol: String {
        switch self {
        case .training: return "target"
        case .solo: return "scope"
        case .bots: return "cpu"
        case .room: return "person.3.fill"
        case .online: return "globe.asia.australia.fill"
        }
    }
}

enum BotDifficulty: Int, CaseIterable, Identifiable, Codable {
    case easy = 0, normal, hard, elite, legend
    var id: Int { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .easy: return ar ? "سهل" : L.tr("Easy")
        case .normal: return ar ? "عادي" : L.tr("Normal")
        case .hard: return ar ? "صعب" : L.tr("Hard")
        case .elite: return ar ? "نخبة" : L.tr("Elite")
        case .legend: return ar ? "أسطورة" : L.tr("Legend")
        }
    }
    /// Robot health, seconds between shots, damage per shot, and the reward multiplier.
    var hp: Int { [60, 90, 130, 170, 220][rawValue] }
    var fireEvery: Double { [3.2, 2.5, 1.9, 1.5, 1.2][rawValue] }
    var damage: Int { [5, 7, 9, 11, 13][rawValue] }
    var reward: Double { [0.5, 0.75, 1.0, 1.25, 1.5][rawValue] }
    /// Elite and Legend open with wins on the tier below (3 wins each).
    func unlocked(botWins: Int, tester: Bool = TesterMode.active) -> Bool {
        if tester { return true }
        switch self {
        case .easy, .normal, .hard: return true
        case .elite: return botWins >= 3
        case .legend: return botWins >= 10
        }
    }
}

enum ArenaMode: String, CaseIterable, Identifiable, Codable {
    case trainingRange, aimDrills, botsTDM, weaponLadder, zoneControl, captureCore, survival, sniperDuel, oneShot
    var id: String { rawValue }

    var group: ArenaGroup {
        switch self {
        case .trainingRange, .aimDrills: return .training
        default: return .bots
        }
    }
    var usesRobots: Bool { group == .bots }
    /// Training gives no XP (no farming); robot modes give reduced XP (see ArenaRewards).
    var givesXP: Bool { usesRobots }

    var symbol: String {
        switch self {
        case .trainingRange: return "target"
        case .aimDrills: return "scope"
        case .botsTDM: return "person.2.wave.2.fill"
        case .weaponLadder: return "list.number"
        case .zoneControl: return "circle.dashed.inset.filled"
        case .captureCore: return "flag.fill"
        case .survival: return "infinity"
        case .sniperDuel: return "binoculars.fill"
        case .oneShot: return "bolt.fill"
        }
    }
    var hex: UInt32 {
        switch self {
        case .trainingRange: return 0x2EE6C8
        case .aimDrills: return 0x3DA9FF
        case .botsTDM: return 0xFF8A3D
        case .weaponLadder: return 0xFFC13D
        case .zoneControl: return 0x7B5CFF
        case .captureCore: return 0xFF4F7B
        case .survival: return 0xD7263D
        case .sniperDuel: return 0x5BE36B
        case .oneShot: return 0xFFE066
        }
    }
    var title: String {
        let ar = L.lang == .ar
        switch self {
        case .trainingRange: return ar ? "ميدان التدريب" : L.tr("Training range")
        case .aimDrills: return ar ? "تمارين التصويب" : L.tr("Aim drills")
        case .botsTDM: return ar ? "فرق ضد الروبوتات" : L.tr("Team vs bots")
        case .weaponLadder: return ar ? "سلّم الأسلحة" : L.tr("Weapon ladder")
        case .zoneControl: return ar ? "السيطرة على المنطقة" : L.tr("Zone control")
        case .captureCore: return ar ? "خطف النواة" : L.tr("Capture the core")
        case .survival: return ar ? "صمود ضد الروبوتات" : L.tr("Robot survival")
        case .sniperDuel: return ar ? "مبارزة الرماح" : L.tr("Lance duel")
        case .oneShot: return ar ? "طلقة وحدة" : L.tr("One shot")
        }
    }
    var subtitle: String {
        let ar = L.lang == .ar
        switch self {
        case .trainingRange: return ar ? "أهداف ثابتة ومتحركة 5–100 م، دقة وسرعة رد، بدون خسارة" : L.tr("Static + moving targets 5–100 m, accuracy and reaction, no fail")
        case .aimDrills: return ar ? "سريع، تتبّع، رد فعل — 60 ثانية وأحسن نتيجة" : L.tr("Flick, tracking, reflex — 60 s runs with a personal best")
        case .botsTDM: return ar ? "فريقك من روبوتات ضد فريق روبوتات، أول واحد يوصل 20" : L.tr("Your robot squad vs theirs, first to 20")
        case .weaponLadder: return ar ? "كل إسقاط يبدّل سلاحك للي بعده، خلّص السلّم" : L.tr("Every takedown moves you to the next weapon")
        case .zoneControl: return ar ? "اوقف بالمنطقة المضيئة على أرضك والروبوتات تحاول تاخذها" : L.tr("Hold the glowing zone on your floor")
        case .captureCore: return ar ? "روح خذ نواة العدو وارجعها لقاعدتك، 3 مرات" : L.tr("Grab the enemy core and bring it home, 3 times")
        case .survival: return ar ? "موجات روبوتات بلا نهاية، أسلحة على الأرض" : L.tr("Endless robot waves, floor weapons")
        case .sniperDuel: return ar ? "روبوتات رماح على 50–100 م، استعمل العدسة" : L.tr("Lance robots at 50–100 m, use the lens")
        case .oneShot: return ar ? "كل إصابة تُسقط — بالطرفين" : L.tr("Every hit is a takedown — both ways")
        }
    }
    /// Short rules for the intro card.
    var rules: [String] {
        let ar = L.lang == .ar
        switch self {
        case .trainingRange: return ar ? ["الأهداف تطلع قريبة وبعيدة، بعضها يتحرك", "الدقة وسرعة الرد هي نتيجتك", "ما تخسر، وما تنحسب خبرة"] : ["Targets near and far, some move", "Your accuracy and reaction are the score", "No fail, no XP"].map(L.tr)
        case .aimDrills: return ar ? ["سريع: هدف واحد بكل مرة بمكان جديد", "تتبّع: لاحق هدف متحرك", "رد فعل: الهدف يطلع لثانية وحدة"] : ["Flick: one target at a time, new spot", "Tracking: follow a moving target", "Reflex: the target shows for one second"].map(L.tr)
        case .botsTDM: return ar ? ["روبوتات بس (مو ناس)", "فريقك روبوتين يساعدونك", "إذا الدرع خلص ترجع بعد 3 ثواني"] : ["Robots only (never people)", "Two robot allies fight with you", "Shield gone = back in 3 s"].map(L.tr)
        case .weaponLadder: return ar ? ["تبدي بالباعث اليدوي", "كل إسقاط = السلاح الجاي", "خلّص كل الأسلحة حتى تفوز"] : ["You start with a hand emitter", "Every kill = the next weapon", "Finish every weapon to win"].map(L.tr)
        case .zoneControl: return ar ? ["اوقف داخل الدائرة حتى تزيد سيطرتك", "روبوت داخلها وإنت برّا = يزيدون هم", "أول واحد 100٪ يفوز"] : ["Stand inside the ring to gain control", "A robot inside while you're out = they gain", "First to 100% wins"].map(L.tr)
        case .captureCore: return ar ? ["النواة الحمرة بالطرف الثاني من الغرفة", "امشي لها (أقل من متر) حتى تاخذها", "ارجع لقاعدتك، 3 مرات = فوز"] : ["The red core is across the room", "Walk to it (under 1 m) to grab it", "Bring it home, 3 captures wins"].map(L.tr)
        case .survival: return ar ? ["الموجات تصعب كل مرة", "أسلحة طاقة على الأرض: امشي لها أو اضغط «شيل»", "إذا الدرع خلص تنتهي"] : ["Waves get harder", "Energy weapons on the floor: walk to one or tap Pick up", "Shield gone = run over"].map(L.tr)
        case .sniperDuel: return ar ? ["روبوت يشحن طلقة (يضوي أحمر)", "اقتله قبل ما يرمي", "استعمل 4x و8x"] : ["A robot charges a shot (glows red)", "Take it out before it fires", "Use 4x and 8x"].map(L.tr)
        case .oneShot: return ar ? ["إصابة وحدة تُسقط الروبوت", "وإصابة وحدة عليك تخسر الجولة", "5 جولات"] : ["One hit drops a robot", "One hit on you loses the round", "5 rounds"].map(L.tr)
        }
    }
    var defaultSeconds: Double {
        switch self {
        case .trainingRange: return 90
        case .aimDrills: return 60
        case .botsTDM: return 240
        case .weaponLadder: return 300
        case .zoneControl: return 240
        case .captureCore: return 300
        case .survival: return 3600
        case .sniperDuel: return 180
        case .oneShot: return 300
        }
    }
    /// Robot modes the player can pick a difficulty for.
    var hasDifficulty: Bool { usesRobots }
}

enum DrillKind: Int, CaseIterable, Codable {
    case flick = 0, tracking, reflex
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .flick: return ar ? "سريع" : L.tr("Flick")
        case .tracking: return ar ? "تتبّع" : L.tr("Tracking")
        case .reflex: return ar ? "رد فعل" : L.tr("Reflex")
        }
    }
}

/// Pure rules for the new modes (tested).
enum ArenaRules {
    static let tdmTarget = 20
    static let respawnSeconds = 3.0
    static let zoneRadius: Float = 1.0
    static let zoneRate: Double = 6          // % per second while held alone
    static let captureRadius: Float = 0.85
    static let captureTarget = 3
    static let oneShotRounds = 5
    static let pickupRadius: Float = 1.0
    static let pickupRespawn: Double = 20
    static let sniperCharge: Double = 2.4

    /// Training range targets: 5 m up to 100 m, getting further as you hit; every third moves.
    static func rangeDistance(hit n: Int) -> Float {
        let steps: [Float] = [5, 8, 12, 18, 25, 35, 50, 65, 80, 100]
        return steps[min(n / 2, steps.count - 1)]
    }
    static func rangeMoves(hit n: Int) -> Bool { n % 3 == 2 }

    /// Training score: hits ×100, + accuracy %, + reaction bonus (faster = more, 0 after 2 s).
    static func trainingScore(hits: Int, shots: Int, avgReaction: Double) -> Int {
        let acc = shots > 0 ? Double(hits) / Double(shots) : 0
        let reaction = hits > 0 ? max(0, 2 - avgReaction) * 50 * Double(hits) : 0
        return hits * 100 + Int((acc * 100).rounded()) * 5 + Int(reaction.rounded())
    }

    /// Weapon ladder order (ids from the catalogue; Pro / paid weapons are never forced on anyone, this is the base gear).
    static let ladder = ["p9", "magnum", "smg", "shotgun", "ar", "ak", "tempest", "lmg", "sniper", "launcher"]
    static func ladderWeapons() -> [Blaster] {
        let all = ladder.compactMap { id in Blaster.all.first { $0.id == id } }
        return all.isEmpty ? Array(Blaster.all.prefix(6)) : all
    }

    /// Zone control: +rate when only you are in, −rate when only robots are in, nothing when contested or empty.
    static func zoneStep(you: Bool, robots: Int, dt: Double) -> (mine: Double, theirs: Double) {
        if you && robots == 0 { return (zoneRate * dt, 0) }
        if !you && robots > 0 { return (0, zoneRate * dt * min(2, Double(robots))) }
        return (0, 0)
    }

    /// Survival wave size and robot count cap (thermal).
    static func survivalCount(wave: Int, cap: Int = 6) -> Int { min(cap, 2 + wave / 2) }

    /// XP / Sparks for a robot or training match (training never gives XP).
    static func reward(mode: ArenaMode, difficulty: BotDifficulty, won: Bool, kills: Int, score: Int) -> ProfileStore.Award {
        guard mode.givesXP else { return ProfileStore.Award(xp: 0, sparks: min(10, max(0, score / 500)), caches: 0) }
        let base = 15 + min(kills, 40) * 3 + (won ? 40 : 0)
        let xp = Int((Double(base) * difficulty.reward * 0.6).rounded())     // bot matches: reduced XP
        let sparks = Int((Double(8 + min(kills, 40) + (won ? 20 : 0)) * difficulty.reward).rounded())
        return ProfileStore.Award(xp: xp, sparks: sparks, caches: 0)
    }
}

/// Robots are always labelled as robots (never presented as real players).
enum BotNames {
    static func name(_ i: Int, ally: Bool) -> String {
        let ar = L.lang == .ar
        let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
        return (ar ? "روبوت " : L.tr("BOT ")) + (ally ? "+" : "") + letters[abs(i) % letters.count] + "\(abs(i) % 9 + 1)"
    }
}


// MARK: - Build 24: free season track (long; free rewards only, no purchase)

enum SeasonTrack {
    static let tiers = 50
    static let xpPerTier = 2_000
    /// A season is a calendar quarter on this iPhone's clock ("2027-Q1").
    static func key(_ date: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return "\(c.year ?? 2026)-Q\(((c.month ?? 1) - 1) / 3 + 1)"
    }
    static func tier(seasonXP: Int) -> Int { min(tiers, max(0, seasonXP) / xpPerTier) }
    /// Reward for reaching tier n (1-based): Sparks every tier, a cache every 10th.
    static func reward(_ n: Int) -> (sparks: Int, caches: Int) { (40 + n * 4, n % 10 == 0 ? 1 : 0) }
}

extension ProfileStore {
    /// Starts a new season when the quarter changed (progress counts from the XP you had then).
    func rollSeason(_ date: Date = Date()) {
        let k = SeasonTrack.key(date)
        guard profile.career.seasonKey != k else { return }
        var p = profile
        p.career.seasonKey = k
        p.career.seasonBaseXP = p.xp
        p.career.seasonClaimed = 0
        profile = p
    }
    var seasonXP: Int { max(0, profile.xp - profile.career.seasonBaseXP) }
    var seasonTier: Int { TesterMode.active ? SeasonTrack.tiers : SeasonTrack.tier(seasonXP: seasonXP) }
    /// Claims every reached tier not yet claimed. Returns the Sparks paid.
    @discardableResult
    func claimSeason() -> Int {
        let reached = SeasonTrack.tier(seasonXP: seasonXP)
        guard reached > profile.career.seasonClaimed else { return 0 }
        var p = profile
        var total = 0
        for n in (p.career.seasonClaimed + 1)...reached {
            let r = SeasonTrack.reward(n)
            total += r.sparks
            p.caches += r.caches
        }
        p.career.seasonClaimed = reached
        p.sparks += total
        profile = p
        return total
    }
    /// Owns at least one Pro pack (StoreKit entitlement); drives the PRO badge.
    var ownsAnyPro: Bool { ProCatalog.products.contains { ownsPro($0) } }
    var nameTier: NameTier { NameTier.shown(level: level, career: profile.career) }
    var collectorPercent: Int {
        let colors: Int = BeamColor.all.filter { ownsColor($0.id) }.count
        let skins: Int = WeaponSkin.all.filter { ownsSkin($0) }.count
        let charms: Int = ProCatalog.allCharms.filter { ownsCharm($0) }.count
        let looks: Int = LookCatalog.all.filter { ownsLook($0) }.count
        let owned: Int = colors + skins + charms + looks
        var total: Int = BeamColor.all.count
        total += WeaponSkin.all.count
        total += ProCatalog.allCharms.count
        total += LookCatalog.all.count
        return Collector.percent(owned: owned, total: total)
    }
}
