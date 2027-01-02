import Foundation
import SwiftUI
import UIKit

// MARK: - Build 40 (owner 2026-12-31 17:23 PST "اي" + "بكيفك")

extension Int {
    /// Build 40 (owner IMG_0348-0357: "$14....", "27,00 0"): a short form that never wraps or truncates.
    /// 950 -> "950", 8,100 -> "8,100", 27,000 -> "27K", 27,500 -> "27.5K", 180,000 -> "180K", 1,250,000 -> "1.2M".
    var compact: String {
        let n = abs(self)
        let sign = self < 0 ? "-" : ""
        if n < 10_000 { return sign + n.grouped }
        if n < 100_000 {
            let tenths = n / 100
            return sign + (tenths % 10 == 0 ? "\(tenths / 10)K" : "\(tenths / 10).\(tenths % 10)K")
        }
        if n < 1_000_000 { return sign + "\(n / 1_000)K" }
        let tenths = n / 100_000
        return sign + (tenths % 10 == 0 || tenths >= 100 ? "\(tenths / 10)M" : "\(tenths / 10).\(tenths % 10)M")
    }
}

/// Everything build 40 adds to the save (one tolerant container; older saves decode with defaults).
struct Extras40: Codable, Equatable {
    /// Up to 3 achievement ids pinned on the profile card.
    var pins: [String] = []
    /// Own photo as avatar (the picture itself is a file in Application Support, never in the save or iCloud).
    var hasPhoto = false
    var usePhoto = false
    /// Players whose photo this player hid / reported (Apple 1.2).
    var hiddenPhotos: [String] = []
    var reported: [String] = []
    /// Per-weapon mastery (base weapon id -> drones destroyed / matches) and the last mastery level already rewarded.
    var weaponKills: [String: Int] = [:]
    var weaponMatches: [String: Int] = [:]
    var masteryPaid: [String: Int] = [:]
    /// Per-mode stats: last 12 scores (newest last) and plays.
    var modeScores: [String: [Int]] = [:]
    var modePlays: [String: Int] = [:]
    /// Victory pose shown on the results podium (cosmetic id of the .victory category).
    var achievementsSeen: [String] = []
    /// The stable same-room code (owner IMG_0359: code changed every time).
    var roomCode = ""
    /// Set once the build-40 play-time repair ran.
    var timeFixed = false

    init() {}
    enum CodingKeys: String, CodingKey {
        case pins, hasPhoto, usePhoto, hiddenPhotos, reported, weaponKills, weaponMatches, masteryPaid, modeScores, modePlays
        case achievementsSeen, roomCode, timeFixed
    }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        pins = c.v(.pins, [String]()); hasPhoto = c.v(.hasPhoto, false); usePhoto = c.v(.usePhoto, false)
        hiddenPhotos = c.v(.hiddenPhotos, [String]()); reported = c.v(.reported, [String]())
        weaponKills = c.v(.weaponKills, [String: Int]()); weaponMatches = c.v(.weaponMatches, [String: Int]())
        masteryPaid = c.v(.masteryPaid, [String: Int]())
        modeScores = c.v(.modeScores, [String: [Int]]()); modePlays = c.v(.modePlays, [String: Int]())
        achievementsSeen = c.v(.achievementsSeen, [String]()); roomCode = c.v(.roomCode, ""); timeFixed = c.v(.timeFixed, false)
    }
}

extension Profile {
    /// How much progress a save holds (only ever grows while playing). Used so an empty or older copy never
    /// replaces a richer one (build 40 bug A1: Home showed LV 1 / 0 Sparks after a richer save had been on screen).
    var progressWeight: Int {
        matches * 20 + x.lifetimeXP / 50 + sparkLog.count + cos.count * 3 + ownedWeapons.count * 5 + ownedSkins.count * 3 + x.purchases.count * 2
    }
    /// A save that has never been played (fresh install / reset).
    var looksFresh: Bool { matches == 0 && x.lifetimeXP == 0 && cos.isEmpty && ownedWeapons.count <= 1 && sparkLog.count <= 1 }

    /// Played time as "12m" / "1h 20m" / "26h" (build 40 bug A9: it read 0.0 hours).
    var playTimeText: String { Self.timeText(x.seconds) }
    static func timeText(_ s: Double) -> String {
        let t = Int(max(0, s.isFinite ? s : 0))
        let h = t / 3_600, m = (t % 3_600) / 60
        if h == 0 { return m == 0 && t > 0 ? "<1m" : "\(m)m" }
        if h >= 24 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    func mastery(_ weapon: String) -> Int { Mastery40.level(x40.weaponKills[Tiers.base(weapon)] ?? 0) }
    /// The weapon with the most drones destroyed (or the equipped one).
    var favouriteWeapon: String {
        x40.weaponKills.max { $0.value < $1.value }.map { $0.key } ?? equippedWeapon.id
    }
    /// Own photo is shown instead of the drawn avatar.
    var showsPhoto: Bool { x40.hasPhoto && x40.usePhoto }
}

// MARK: - Weapon mastery

enum Mastery40 {
    /// Drones destroyed with a weapon to reach mastery levels 1...10.
    static let kills = [10, 30, 60, 100, 160, 240, 350, 500, 700, 1_000]
    static func level(_ k: Int) -> Int { kills.filter { k >= $0 }.count }
    static func next(_ k: Int) -> Int? { kills.first { k < $0 } }
    /// Build 46 (audit H6): mastery pays XP (was 40 x level Shards = 2,200 Sparks a weapon, the biggest hidden faucet).
    static func reward(_ level: Int) -> Int { 60 * level }
    /// Mastery level 10 with a weapon whose Legendary version is owned earns its Mythic version (earned only, never sold).
    static let mythicLevel = 10
    /// Grants the Mythic version when mastery 10 is reached with the Legendary version owned.
    static func checkMythic(_ p: inout Profile, _ base: String) {
        let myth = Tiers.variantID(base, 4)
        guard level(p.x40.weaponKills[base] ?? 0) >= mythicLevel, p.ownedWeapons.contains(Tiers.variantID(base, 3)),
              !p.ownedWeapons.contains(myth) else { return }
        p.ownedWeapons.append(myth)
        if !p.x46.mythicEarned.contains(base) { p.x46.mythicEarned.append(base) }
    }
    static func title(_ level: Int) -> String {
        switch level {
        case 0: return T("Untrained", "بدون تدريب")
        case 1...3: return T("Trained", "متدرّب")
        case 4...6: return T("Veteran", "محترف")
        case 7...9: return T("Elite", "نخبة")
        default: return T("Master", "أستاذ")
        }
    }
    static func color(_ level: Int) -> Color {
        switch level {
        case 0: return Theme.dim
        case 1...3: return Rarity.rare.color
        case 4...6: return Rarity.epic.color
        case 7...9: return Rarity.legendary.color
        default: return Rarity.mythic.color
        }
    }
}

// MARK: - Achievements (the badges that can be pinned)

struct Achievement40: Identifiable {
    let id: String
    let en: String
    let ar: String
    let detailEN: String
    let detailAR: String
    let symbol: String
    let tint: UInt32
    let goal: Int
    let value: (Profile) -> Int
    var title: String { T(en, ar) }
    var detail: String { T(detailEN, detailAR) }
    var color: Color { Color(hex: tint) }
    func done(_ p: Profile) -> Bool { value(p) >= goal }
    func progress(_ p: Profile) -> Double { goal <= 0 ? 1 : min(1, Double(value(p)) / Double(goal)) }
}

enum Achievements40 {
    static let all: [Achievement40] = [
        Achievement40(id: "first", en: "First Light", ar: "أول ضوء", detailEN: "Finish your first match", detailAR: "كمّل أول مباراة", symbol: "sparkle", tint: 0x45E6D6, goal: 1) { $0.matches },
        Achievement40(id: "m10", en: "Regular", ar: "لاعب دائم", detailEN: "Play 10 matches", detailAR: "العب ١٠ مباريات", symbol: "repeat", tint: 0x3F9EFF, goal: 10) { $0.matches },
        Achievement40(id: "m100", en: "Centurion", ar: "المئوي", detailEN: "Play 100 matches", detailAR: "العب ١٠٠ مباراة", symbol: "100.circle.fill", tint: 0xFFB43C, goal: 100) { $0.matches },
        Achievement40(id: "k50", en: "Drone Hunter", ar: "صياد الدرونات", detailEN: "Destroy 50 drones", detailAR: "دمّر ٥٠ درون", symbol: "scope", tint: 0x4FD36A, goal: 50) { $0.kills },
        Achievement40(id: "k500", en: "Swarm Breaker", ar: "كاسر السرب", detailEN: "Destroy 500 drones", detailAR: "دمّر ٥٠٠ درون", symbol: "burst.fill", tint: 0xFF8F4A, goal: 500) { $0.kills },
        Achievement40(id: "k2000", en: "Sky Cleaner", ar: "منظّف السماء", detailEN: "Destroy 2,000 drones", detailAR: "دمّر ٢٠٠٠ درون", symbol: "tornado", tint: 0xFF4F7A, goal: 2_000) { $0.kills },
        Achievement40(id: "w5", en: "Wave Rider", ar: "راكب الموج", detailEN: "Reach wave 5", detailAR: "وصل الموجة ٥", symbol: "water.waves", tint: 0x2FE0C8, goal: 5) { $0.bestWave },
        Achievement40(id: "w10", en: "Storm Wall", ar: "جدار العاصفة", detailEN: "Reach wave 10", detailAR: "وصل الموجة ١٠", symbol: "hurricane", tint: 0xA86BFF, goal: 10) { $0.bestWave },
        Achievement40(id: "ta3k", en: "Quick Draw", ar: "السحب السريع", detailEN: "3,000 in Time Attack", detailAR: "٣٠٠٠ بسباق الوقت", symbol: "timer", tint: 0xFFE14A, goal: 3_000) { $0.bests[GameMode.timeAttack.rawValue] ?? 0 },
        Achievement40(id: "boss", en: "Boss Breaker", ar: "محطم الزعماء", detailEN: "Clear Boss Rush", detailAR: "خلّص هجوم الزعماء", symbol: "bolt.shield.fill", tint: 0xFF4D3D, goal: 1) { ($0.bests[GameMode.bossRush.rawValue] ?? 0) > 0 ? 1 : 0 },
        Achievement40(id: "acc", en: "Sharpshooter", ar: "قنّاص ماهر", detailEN: "70% accuracy over 100+ shots", detailAR: "دقة ٧٠٪ على ١٠٠ طلقة وأكثر", symbol: "target", tint: 0x3F9EFF, goal: 70) { $0.shots >= 100 ? $0.hits * 100 / max(1, $0.shots) : 0 },
        Achievement40(id: "win10", en: "Winner", ar: "فائز", detailEN: "Win 10 matches", detailAR: "افوز ١٠ مباريات", symbol: "trophy.fill", tint: 0xFFC94A, goal: 10) { $0.x.winsTotal },
        Achievement40(id: "lv10", en: "Rising", ar: "صاعد", detailEN: "Reach level 10", detailAR: "وصل المستوى ١٠", symbol: "arrow.up.circle.fill", tint: 0x4FD36A, goal: 10) { $0.level },
        Achievement40(id: "lv50", en: "Veteran", ar: "مخضرم", detailEN: "Reach level 50", detailAR: "وصل المستوى ٥٠", symbol: "star.circle.fill", tint: 0x3F9EFF, goal: 50) { $0.level },
        Achievement40(id: "lv150", en: "Elite", ar: "نخبة", detailEN: "Reach level 150", detailAR: "وصل المستوى ١٥٠", symbol: "crown.fill", tint: 0xFFB43C, goal: 150) { $0.level },
        Achievement40(id: "col40", en: "Collector", ar: "جامع", detailEN: "Own 40 items", detailAR: "امتلك ٤٠ غرض", symbol: "square.stack.3d.up.fill", tint: 0x45E6D6, goal: 40) { $0.cos.count + $0.ownedSkins.count },
        Achievement40(id: "col120", en: "Curator", ar: "أمين المتحف", detailEN: "Own 120 items", detailAR: "امتلك ١٢٠ غرض", symbol: "building.columns.fill", tint: 0xB77CFF, goal: 120) { $0.cos.count + $0.ownedSkins.count },
        Achievement40(id: "arsenal", en: "Arsenal", ar: "الترسانة", detailEN: "Own 6 weapons", detailAR: "امتلك ٦ أسلحة", symbol: "shippingbox.fill", tint: 0xFF8F4A, goal: 6) { $0.ownedWeapons.count },
        Achievement40(id: "master", en: "Weapon Master", ar: "أستاذ السلاح", detailEN: "Mastery 5 with any weapon", detailAR: "إتقان ٥ بأي سلاح", symbol: "medal.fill", tint: 0xFFC94A, goal: 5) { p in p.x40.weaponKills.values.map { Mastery40.level($0) }.max() ?? 0 },
        Achievement40(id: "variety", en: "All-Rounder", ar: "متعدد المواهب", detailEN: "Play 6 different modes", detailAR: "العب ٦ أطوار مختلفة", symbol: "square.grid.3x3.fill", tint: 0x2FE0C8, goal: 6) { $0.x40.modePlays.count },
        Achievement40(id: "crates", en: "Crate Cracker", ar: "فاتح الصناديق", detailEN: "Open 25 crates", detailAR: "افتح ٢٥ صندوق", symbol: "shippingbox.and.arrow.backward.fill", tint: 0xB77CFF, goal: 25) { $0.crates },
        Achievement40(id: "streak", en: "Every Day", ar: "كل يوم", detailEN: "7-day login streak", detailAR: "سلسلة ٧ أيام", symbol: "calendar", tint: 0x4FD36A, goal: 7) { $0.loginStreak },
        Achievement40(id: "season", en: "Pass Climber", ar: "متسلق التذكرة", detailEN: "Season pass level 20", detailAR: "مستوى ٢٠ بالتذكرة", symbol: "flag.checkered", tint: 0x5BFF6A, goal: 20) { Season39.level($0.x.seasonXP) },
        Achievement40(id: "hours", en: "Dedicated", ar: "مخلص", detailEN: "Play for 5 hours", detailAR: "العب ٥ ساعات", symbol: "hourglass", tint: 0xFFE14A, goal: 5 * 3_600) { Int($0.x.seconds) },
        Achievement40(id: "friends", en: "Squad Up", ar: "جمّع الفريق", detailEN: "Play 5 matches with friends", detailAR: "العب ٥ مباريات ويا الأصدقاء", symbol: "person.3.fill", tint: 0x45E6D6, goal: 5) { ($0.x40.modePlays[GameMode.ffa.rawValue] ?? 0) + ($0.x40.modePlays[GameMode.teams.rawValue] ?? 0) },
        Achievement40(id: "league", en: "Gold Standard", ar: "المعيار الذهبي", detailEN: "Reach Gold league", detailAR: "وصل دوري الذهب", symbol: "shield.fill", tint: 0xFFC94A, goal: 6) { $0.leagueTier },
        Achievement40(id: "flag", en: "Patriot", ar: "وطني", detailEN: "Show your country flag", detailAR: "اعرض علم بلدك", symbol: "flag.fill", tint: 0x4FD36A, goal: 1) { p in (p.wearing(.flag).map { !Cosmetics.isDefault($0) } ?? false) ? 1 : 0 },
        Achievement40(id: "style", en: "Stylist", ar: "أنيق", detailEN: "Wear a banner, frame and name card", detailAR: "البس بانر وإطار وبطاقة", symbol: "paintbrush.pointed.fill", tint: 0xFF5FA8, goal: 3) { p in
            [Cosmetic.Cat.banner, .frame, .card].filter { c in p.wearing(c).map { !Cosmetics.isDefault($0) } ?? false }.count },
        Achievement40(id: "prestige", en: "Reborn", ar: "ولادة جديدة", detailEN: "Prestige once", detailAR: "سوّي برستيج مرة", symbol: "infinity", tint: 0xFF4F7A, goal: 1) { $0.x.prestige },
        Achievement40(id: "rich", en: "Treasurer", ar: "أمين الخزنة", detailEN: "Hold 50,000 Sparks", detailAR: "خلي عندك ٥٠٬٠٠٠ شرارة", symbol: "bitcoinsign.circle.fill", tint: 0xFFB43C, goal: 50_000) { $0.sparks },
    ]
    static func item(_ id: String) -> Achievement40? { all.first { $0.id == id } }
    static func unlocked(_ p: Profile) -> [Achievement40] { all.filter { $0.done(p) } }
}

/// Weekly rotating mode (featured on the Modes screen; the same for everyone, changes Monday 00:00 UTC).
enum WeeklyMode40 {
    static let pool: [GameMode] = [.oneShot, .sniperDuel, .zone, .core, .ladder, .survival, .vsBots]
    static func current(_ d: Date = TrustedClock.now()) -> GameMode { pool[((StoreRotation.weekIndex(d) % pool.count) + pool.count) % pool.count] }
}

// MARK: - Own photo (PhotosPicker): square, downscaled, kept as a file on this phone

enum PhotoStore40 {
    static var url: URL {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent("babylon_avatar.jpg")
    }
    private static var cached: UIImage?
    /// Centre-cropped to a square and scaled to 256 px (about 20 KB).
    static func save(_ data: Data) -> Bool {
        guard let img = UIImage(data: data) else { return false }
        let side = min(img.size.width, img.size.height)
        guard side > 8 else { return false }
        let out = CGSize(width: 256, height: 256)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let r = UIGraphicsImageRenderer(size: out, format: fmt).image { _ in
            let k = 256 / side
            let w = img.size.width * k, h = img.size.height * k
            img.draw(in: CGRect(x: (256 - w) / 2, y: (256 - h) / 2, width: w, height: h))
        }
        guard let jpg = r.jpegData(compressionQuality: 0.8) else { return false }
        do { try jpg.write(to: url, options: .atomic) } catch { return false }
        cached = r
        return true
    }
    static func image() -> UIImage? {
        if let c = cached { return c }
        guard let d = try? Data(contentsOf: url), let i = UIImage(data: d) else { return nil }
        cached = i
        return i
    }
    /// Small copy (96 px) for friends in the same room / Game Center match.
    static func thumb() -> Data? {
        guard let i = image() else { return nil }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let r = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: fmt).image { _ in i.draw(in: CGRect(x: 0, y: 0, width: 96, height: 96)) }
        return r.jpegData(compressionQuality: 0.6)
    }
    static func delete() {
        cached = nil
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Store side

extension ProfileStore {
    /// Build 40: after every match: per-weapon mastery (shards at each level), per-mode stats, play time incl.
    /// countdown and pauses (wall clock), new achievements.
    func after40(_ r: MatchResult, weapon: String, wallSeconds: Double) {
        update { p in
            // b46 (audit H6): Galaxy Play runs ("galaxy") no longer count for the Camera Play weapon's mastery
            let w = Tiers.base(weapon)
            if weapon != "galaxy" && Catalog.weapons.contains(where: { $0.id == w }) {
                let before = Mastery40.level(p.x40.weaponKills[w] ?? 0)
                p.x40.weaponKills[w, default: 0] += max(0, r.kills)
                p.x40.weaponMatches[w, default: 0] += 1
                let after = Mastery40.level(p.x40.weaponKills[w] ?? 0)
                let paid = p.x40.masteryPaid[w] ?? before
                if after > paid {
                    for l in (paid + 1)...after { p.addBonusXP(Mastery40.reward(l)) }
                    p.x40.masteryPaid[w] = after
                }
                Mastery40.checkMythic(&p, w)
            }
            let m = r.mode.rawValue
            p.x40.modePlays[m, default: 0] += 1
            var list = p.x40.modeScores[m] ?? []
            list.append(max(0, r.score))
            if list.count > 12 { list = Array(list.suffix(12)) }
            p.x40.modeScores[m] = list
            // record() already counted the match clock; the rest of the time on the match screen counts too
            let extra = wallSeconds - r.seconds
            if extra.isFinite && extra > 0 && extra < 3_600 { p.x.seconds += extra }
            if !p.x.seconds.isFinite { p.x.seconds = 0 }
        }
    }

    func setPhoto(_ data: Data) -> Bool {
        guard PhotoStore40.save(data) else { return false }
        update { $0.x40.hasPhoto = true; $0.x40.usePhoto = true }
        return true
    }
    func removePhoto() {
        PhotoStore40.delete()
        update { $0.x40.hasPhoto = false; $0.x40.usePhoto = false }
    }
    func togglePin(_ id: String) {
        update { p in
            if let i = p.x40.pins.firstIndex(of: id) { p.x40.pins.remove(at: i) }
            else if p.x40.pins.count < 3 { p.x40.pins.append(id) }
            else { p.x40.pins = Array(p.x40.pins.dropFirst()) + [id] }
        }
    }
    func hidePhoto(of playerID: String, report: Bool) {
        update { p in
            if !p.x40.hiddenPhotos.contains(playerID) { p.x40.hiddenPhotos.append(playerID) }
            if report && !p.x40.reported.contains(playerID) { p.x40.reported.append(playerID) }
        }
    }

    /// Permanent account deletion (Settings > Account > Delete account; Apple 5.1.1(v)): the save on this phone, its
    /// backups, the iCloud copy, the photo, the purchase ledger and Game Center / Apple links are wiped. Sign in with
    /// Apple token revocation needs a server and is not done here (the player can remove the app in Settings > Apple ID).
    func deleteAccount() {
        let keep = profile.settings.lang
        PhotoStore40.delete()
        CloudSave.shared.wipe()
        for k in [Self.key, Self.backupKey, Self.backupKey + ".w", Self.key + ".unreadable"] { defaults.removeObject(forKey: k) }
        defaults.removeObject(forKey: CloudSave.stampKey)
        var fresh = Profile()
        fresh.settings.lang = keep
        allowDowngradeOnce = true
        profile = fresh
    }
}

extension CloudSave {
    /// Build 40 delete account: removes the iCloud copy too.
    func wipe() {
        #if !targetEnvironment(simulator)
        if FileManager.default.ubiquityIdentityToken != nil {
            let kv = NSUbiquitousKeyValueStore.default
            kv.removeObject(forKey: Self.key)
            kv.removeObject(forKey: Self.stampKey)
            kv.synchronize()
        }
        #endif
        UserDefaults.standard.removeObject(forKey: Self.stampKey)
    }
}

/// Build 40 report (Apple 1.2, no server of ours): the photo is hidden on this phone at once and a prepared e-mail to
/// the developer opens with the player's public ID, so the report can be acted on.
enum Report40 {
    static let email = "hello@irqus.com"
    static func open(_ p: NetPlayer) {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = email
        c.queryItems = [URLQueryItem(name: "subject", value: "Babylon AR report: player \(p.id)"),
                        URLQueryItem(name: "body", value: "Player ID: \(p.id)\nName: \(p.name)\nReason: inappropriate photo or name\n")]
        if let u = c.url { UIApplication.shared.open(u) }
    }
}

/// Build 40: the crosshair theme and HUD theme worn for the current match (set when the match is configured).
enum CrossTheme40 {
    static var crosshair: Cosmetic?
    static var hud: Cosmetic?
}
