import Foundation
import SwiftUI
import ARKit

// MARK: - Build 41 (owner 2026-12-31 20:19-20:41 PST)

/// Everything build 41 adds to the save (one tolerant container; older saves decode with defaults).
struct Extras41: Codable, Equatable {
    /// Season pass: season XP earned from matches today (daily soft cap) and this week's missions.
    var seasonDay = ""
    var seasonDayXP = 0
    var weekKey = ""
    var weekly: [String: Int] = [:]
    var weeklyDone: [String] = []
    /// Galaxy Play controls: tilt aim (gyro), inverted tilt, tilt sensitivity.
    var tiltAim = true
    var tiltInvert = false
    var tiltSens: Double = 1

    init() {}
    enum CodingKeys: String, CodingKey { case seasonDay, seasonDayXP, weekKey, weekly, weeklyDone, tiltAim, tiltInvert, tiltSens }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        seasonDay = c.v(.seasonDay, ""); seasonDayXP = c.v(.seasonDayXP, 0)
        weekKey = c.v(.weekKey, ""); weekly = c.v(.weekly, [String: Int]()); weeklyDone = c.v(.weeklyDone, [String]())
        tiltAim = c.v(.tiltAim, true); tiltInvert = c.v(.tiltInvert, false); tiltSens = c.v(.tiltSens, 1.0)
        if !tiltSens.isFinite || tiltSens < 0.3 || tiltSens > 3 { tiltSens = 1 }
    }
}

// MARK: - Devices (universal app)

enum Device41 {
    /// Camera Play needs ARKit world tracking (A12 and later). The simulator counts as capable so the menus can be
    /// checked in snapshots; the match itself still shows its own no-AR screen there.
    static var worldTracking: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return ARWorldTrackingConfiguration.isSupported
        #endif
    }
    static var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
}

// MARK: - Season pass (item 12 + 13)

/// Build 41 (owner 20:37 PST: "harder and fair like other games"): a season is 8 weeks (Season 1 = 28 Dec 2026 ...
/// 22 Feb 2027, Monday 00:00 UTC). 50 levels x 1,000 XP. Matches give a modest amount with a daily soft cap; daily
/// and weekly missions are the main source. A regular player (45-60 min a day) finishes in about 6-8 weeks and even
/// non-stop play cannot finish it in under a week.
enum Season41 {
    /// StoreRotation week index of the first Season 1 week (Mon 2026-12-28).
    static let epochWeek = 2_973
    static let weeks = 8
    static let levels = 50
    static let xpPerLevel = 1_000
    static var totalXP: Int { levels * xpPerLevel }

    static func number(_ d: Date = Date()) -> Int {
        let w = StoreRotation.weekIndex(d) - epochWeek
        return (w >= 0 ? w / weeks : (w - weeks + 1) / weeks) + 1
    }
    static func key(_ d: Date = Date()) -> String { "P\(number(d))" }
    static func starts(_ d: Date = Date()) -> Date {
        Date(timeIntervalSince1970: Double((number(d) - 1) * weeks + epochWeek) * 604_800 + 345_600)
    }
    static func ends(_ d: Date = Date()) -> Date { starts(d).addingTimeInterval(Double(weeks) * 604_800) }

    // match XP: modest, with a daily soft cap (full, then half, then a tenth) and a hard cap
    static let perMatchMax = 80
    static let dayFull = 600
    static let dayHalf = 1_200
    static let dayHard = 1_500
    static func matchXP(_ got: Int) -> Int { got <= 0 ? 0 : min(perMatchMax, max(15, got / 3)) }
    /// XP actually added for `raw` when `today` was already earned from matches today.
    static func capped(_ raw: Int, today: Int) -> Int {
        var left = max(0, raw), have = max(0, today), out = 0
        while left > 0 && have < dayHard {
            let rate: Double = have < dayFull ? 1 : (have < dayHalf ? 0.5 : 0.1)
            let step = min(left, 10)
            let add = max(1, Int((Double(step) * rate).rounded()))
            out += add; have += add; left -= step
        }
        return min(out, max(0, dayHard - today))
    }

    static let dailyMissionXP = 100
    struct Weekly: Identifiable { let id: String; let en: String; let ar: String; let goal: Int
        var title: String { T(en, ar) } }
    static let weeklyXP = 300
    static let weeklies: [Weekly] = [
        Weekly(id: "w.matches", en: "Play 20 matches", ar: "العب ٢٠ جولة", goal: 20),
        Weekly(id: "w.kills", en: "Destroy 250 enemies", ar: "دمّر ٢٥٠ عدو", goal: 250),
        Weekly(id: "w.galaxy", en: "Finish 5 Galaxy Play runs", ar: "كمّل ٥ جولات بلعب المجرة", goal: 5),
        Weekly(id: "w.modes", en: "Play 4 different modes", ar: "العب ٤ أطوار مختلفة", goal: 4),
        Weekly(id: "w.wins", en: "Win 8 matches", ar: "افوز بـ٨ جولات", goal: 8),
    ]
    /// Most season XP one UTC day can ever give (matches hard cap + 3 daily missions), without weekly / one-time ones.
    static var maxDaily: Int { dayHard + 3 * dailyMissionXP }
    /// Weekly missions + the one-time season missions (Season39.missions) over a whole season.
    static var weeklyTotal: Int { weeklies.count * weeklyXP }

    static func weekKey(_ d: Date) -> String { "W\(StoreRotation.weekIndex(d))" }

    /// Adds season XP from a finished match (after the daily curve of match XP).
    static func addMatch(_ p: inout Profile, got: Int, now: Date = Date()) {
        Season39.roll(&p, now: now)
        let day = SpinWheel.dayKey(now)
        if p.x41.seasonDay != day { p.x41.seasonDay = day; p.x41.seasonDayXP = 0 }
        let add = capped(matchXP(got), today: p.x41.seasonDayXP)
        p.x41.seasonDayXP += add
        p.x.seasonXP += add
        p.x.seasonBest = max(p.x.seasonBest, p.x.seasonXP)
    }

    static func addMissionXP(_ p: inout Profile, _ n: Int) {
        guard n > 0 else { return }
        p.x.seasonXP += n
        p.x.seasonBest = max(p.x.seasonBest, p.x.seasonXP)
    }

    /// Counts a match toward this week's missions (each pays `weeklyXP` once a week).
    static func applyWeekly(_ r: MatchResult, to p: inout Profile, now: Date = Date()) {
        let k = weekKey(now)
        if p.x41.weekKey != k { p.x41.weekKey = k; p.x41.weekly = [:]; p.x41.weeklyDone = [] }
        guard r.sparks > 0 || r.ranked else { return }
        func bump(_ id: String, _ n: Int) {
            guard n > 0, let w = weeklies.first(where: { $0.id == id }), !p.x41.weeklyDone.contains(id) else { return }
            let v = min(w.goal, (p.x41.weekly[id] ?? 0) + n)
            p.x41.weekly[id] = v
            if v >= w.goal { p.x41.weeklyDone.append(id); addMissionXP(&p, weeklyXP) }
        }
        bump("w.matches", 1)
        bump("w.kills", r.kills)
        if r.mode.galaxy { bump("w.galaxy", 1) }
        if r.isWin { bump("w.wins", 1) }
        let modeTag = "m." + r.mode.rawValue
        if p.x41.weekly[modeTag] == nil {
            p.x41.weekly[modeTag] = 1
            bump("w.modes", 1)
        }
    }

    // MARK: premium pass (real money, one non-consumable per season; owner OK 20:37 PST for Season 1 only)

    static let productSeason1 = "com.irqus.lumotag.season1.premium"
    /// The pass product of a season (only Season 1 exists in App Store Connect).
    static func product(_ season: Int) -> String? { season == 1 ? productSeason1 : nil }
    static func season(ofProduct id: String) -> Int? { id == productSeason1 ? 1 : nil }
}

extension ProfileStore {
    /// A verified pass purchase (or restore): the premium track of that season unlocks while it runs.
    func unlockPass(season n: Int, now: Date = Date()) {
        update { p in
            Season39.roll(&p, now: now)
            guard Season41.number(now) == n, !p.x.seasonPremium else { return }
            p.x.seasonPremium = true
            p.logPurchase("pass:" + p.x.season, 0)
        }
    }
}

// MARK: - Enemy types (item 10)

/// Build 41 (owner 20:31 PST: "all modes look the same, same bots"): enemy kinds beyond the scout drone. Each is a
/// small procedural low-poly model (FoeModels41) and behaves differently; every mode has its own mix.
enum Foe41: String, CaseIterable, Codable {
    case drone, dart, walker, turret, kamikaze, shield, missile
    var title: String {
        switch self {
        case .drone: return T("Scout drone", "درون استطلاع")
        case .dart: return T("Dart", "السهم")
        case .walker: return T("Walker", "الماشي")
        case .turret: return T("Turret", "البرج")
        case .kamikaze: return T("Kamikaze", "الانتحاري")
        case .shield: return T("Shield drone", "درون الدرع")
        case .missile: return T("Homing missile", "صاروخ موجّه")
        }
    }
    var line: String {
        switch self {
        case .drone: return T("Orbits and fires orbs.", "يدور ويرمي كرات.")
        case .dart: return T("Small and very fast.", "صغير وسريع كلش.")
        case .walker: return T("Armoured robot, fires missiles.", "روبوت مدرّع يرمي صواريخ.")
        case .turret: return T("Hovers in place, rapid shots.", "واقف بمكانه ويرمي بسرعة.")
        case .kamikaze: return T("Dives at you. Shoot it first!", "ينقض عليك. اضربه قبل!")
        case .shield: return T("Hit the glowing core to break the shield.", "اضرب النواة المضوية حتى تكسر الدرع.")
        case .missile: return T("Slow, homing. Shoot it down.", "بطيء وموجّه. طيّحه.")
        }
    }
    var symbol: String {
        switch self {
        case .drone: return "circle.hexagongrid.fill"
        case .dart: return "location.north.fill"
        case .walker: return "figure.walk"
        case .turret: return "scope"
        case .kamikaze: return "flame.fill"
        case .shield: return "shield.lefthalf.filled"
        case .missile: return "arrow.up.forward"
        }
    }
    var tint: UInt32 {
        switch self {
        case .drone: return 0x45E6D6
        case .dart: return 0xFFE14A
        case .walker: return 0xFF8F4A
        case .turret: return 0xB77CFF
        case .kamikaze: return 0xFF3B3B
        case .shield: return 0x6FB8FF
        case .missile: return 0xFF5A3C
        }
    }
    var color: Color { Color(hex: tint) }
    /// Health x the scout's.
    var hpFactor: Double {
        switch self {
        case .drone: return 1
        case .dart: return 0.6
        case .walker: return 2.6
        case .turret: return 1.6
        case .kamikaze: return 0.7
        case .shield: return 1.2
        case .missile: return 0.3
        }
    }
    /// Drawn size x the scout's.
    var scale: Float {
        switch self {
        case .dart: return 0.7
        case .walker: return 1.35
        case .turret: return 1.05
        case .kamikaze: return 0.8
        case .missile: return 0.6
        default: return 1
        }
    }
    /// Movement speed x the scout's.
    var speed: Float {
        switch self {
        case .dart: return 2.1
        case .walker: return 0.45
        case .turret: return 0
        case .kamikaze: return 1.0
        default: return 1
        }
    }
    /// Shield hits a shield drone soaks (only a hit on its core goes through).
    static let shieldHits = 3
}

enum Foes41 {
    /// The enemy mix of a mode (weights). The Weapon Ladder and Galaxy Play use their own rules on top.
    static func mix(_ m: GameMode, wave: Int = 1) -> [(Foe41, Double)] {
        switch m {
        case .waves:
            var list: [(Foe41, Double)] = [(Foe41.drone, 5), (Foe41.dart, 2)]
            if wave >= 3 { list.append((Foe41.shield, 1.5)) }
            if wave >= 5 { list.append((Foe41.walker, 1.2)); list.append((Foe41.kamikaze, 1)) }
            return list
        case .timeAttack: return [(.dart, 6), (.drone, 2), (.kamikaze, 1)]
        case .bossRush: return [(.turret, 2), (.shield, 2), (.drone, 1)]
        case .survival:
            let kam: Double = wave >= 2 ? 2 : 0.5
            let walk: Double = wave >= 3 ? 1.2 : 0
            return [(Foe41.drone, 3), (Foe41.dart, 2), (Foe41.kamikaze, kam), (Foe41.walker, walk), (Foe41.shield, 1)]
        case .ladder: return ladderFoes.map { ($0, 1.0) }
        case .vsBots: return [(.dart, 3), (.drone, 2), (.shield, 1)]
        case .zone: return [(.walker, 2), (.turret, 2), (.drone, 2)]
        case .core: return [(.dart, 3), (.drone, 2), (.kamikaze, 1)]
        case .sniperDuel: return [(.turret, 3), (.walker, 2), (.shield, 1)]
        case .oneShot: return [(.kamikaze, 3), (.dart, 3), (.drone, 1)]
        case .training: return [(.drone, 3), (.turret, 2), (.walker, 1), (.shield, 1)]
        case .ffa, .teams: return [(.drone, 3), (.dart, 2), (.shield, 1)]
        case .astro: return [(.drone, 2), (.dart, 2), (.kamikaze, 1)]
        case .nebula: return [(.dart, 3), (.drone, 2), (.shield, 1)]
        case .station: return [(.turret, 3), (.shield, 2), (.kamikaze, 1)]
        case .tunnel: return [(.kamikaze, 2), (.dart, 2), (.drone, 2), (.turret, 1)]
        case .trial: return [(.drone, 1), (.dart, 1)]
        case .route: return [(.drone, 2), (.dart, 2), (.turret, 1), (.shield, 1), (.kamikaze, 1)]
        }
    }
    /// Weapon Ladder: each rung brings its own enemy type.
    static let ladderFoes: [Foe41] = [.drone, .dart, .shield, .walker, .turret, .kamikaze, .dart, .walker]

    static func pick(_ m: GameMode, wave: Int, rung: Int = 0, u: Double) -> Foe41 {
        if m == .ladder { return ladderFoes[max(0, min(ladderFoes.count - 1, rung))] }
        let list = mix(m, wave: wave).filter { $0.1 > 0 }
        let total = list.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return .drone }
        var x = max(0, min(0.999_999, u)) * total
        for (f, w) in list {
            if x < w { return f }
            x -= w
        }
        return list.last?.0 ?? .drone
    }
    /// The distinct enemies a player meets in a mode (intro card).
    static func roster(_ m: GameMode) -> [Foe41] {
        var seen: [Foe41] = []
        if m == .ladder {
            for f in ladderFoes where !seen.contains(f) { seen.append(f) }
            return seen
        }
        for (f, w) in mix(m, wave: 9) where w > 0 && !seen.contains(f) { seen.append(f) }
        if missileEvery(m) != nil && !seen.contains(.missile) { seen.append(.missile) }
        return seen
    }
    /// Seconds between homing missiles the mode launches at the player (nil = none; walkers and bosses fire their own).
    static func missileEvery(_ m: GameMode) -> Double? {
        switch m {
        case .survival: return 11
        case .bossRush, .station: return 9
        case .tunnel: return 14
        default: return nil
        }
    }
    /// The mode's twist, shown on its intro card.
    static func twist(_ m: GameMode) -> String {
        switch m {
        case .waves: return T("Each wave adds a new enemy type. Walkers and kamikazes from wave 5.", "كل موجة تضيف نوع عدو جديد. الماشين والانتحاريين من الموجة ٥.")
        case .timeAttack: return T("Swarms of fast darts. Chain kills before the clock runs out.", "أسراب سهام سريعة. تابع التدمير قبل لا يخلص الوقت.")
        case .bossRush: return T("Multi-phase machines: at half health each boss raises a shield and fires missiles.", "آلات بمراحل: بنص الصحة كل زعيم يرفع درع ويرمي صواريخ.")
        case .survival: return T("Mixed waves that escalate, plus homing missiles to shoot down.", "موجات مختلطة تتصاعد، وصواريخ موجّهة لازم تطيّحها.")
        case .vsBots: return T("Darts dodge when your crosshair is on them. Lead your shots.", "السهام تتفادى لما تصوّب عليها. اسبقها بالرمي.")
        case .ladder: return T("Every rung: a new weapon AND a new enemy type.", "كل درجة: سلاح جديد ونوع عدو جديد.")
        case .zone: return T("Walkers and turrets drain the zone fastest.", "الماشين والأبراج يسحبون المنطقة أسرع.")
        case .core: return T("Fast targets drop the cores. Kamikazes guard them.", "الأهداف السريعة تطيّح النوى. الانتحاريين يحرسوها.")
        case .sniperDuel: return T("Far turrets and armoured walkers. Make every shot count.", "أبراج بعيدة وماشين مدرّعين. خلي كل طلقة تحسب.")
        case .oneShot: return T("Kamikazes dive at you. One hit kills them, three hits end you.", "الانتحاريين ينقضون عليك. إصابة وحدة تطيّحهم، وثلاث تنهيك.")
        case .training: return T("Every enemy type, none shoot back. Learn their weak points.", "كل أنواع الأعداء وما يرمون. تعلّم نقاط ضعفهم.")
        case .ffa, .teams: return T("Same drones for everyone. Most points wins.", "نفس الدرونات للكل. أكثر نقاط يفوز.")
        case .astro: return T("Survive the waves. Dodge rocks, shoot drones.", "اصمد بالموجات. تفادى الصخور واضرب الدرونات.")
        case .nebula: return T("Stay on the raider's tail. Escorts try to cut you off.", "خليك ورا المغير. الحراس يحاولون يقطعون طريقك.")
        case .station: return T("Three phases: turrets, shields, then the core.", "ثلاث مراحل: أبراج، دروع، وبعدين النواة.")
        case .tunnel: return T("Faster every 20 seconds. Crystals and rocks block the way.", "أسرع كل ٢٠ ثانية. كريستال وصخور بالطريق.")
        case .trial: return T("Steer through the gold gates. Drones only slow you down.", "وجّه خلال البوابات الذهبية. الدرونات بس تأخرك.")
        case .route: return T("A fixed route for today. Learn it and beat your score.", "مسار ثابت لليوم. احفظه وكسّر نتيجتك.")
        }
    }
    /// Mood colour of a mode (intro card and match tint).
    static func mood(_ m: GameMode) -> UInt32 {
        switch m {
        case .bossRush, .station: return 0xFF4D3D
        case .timeAttack, .trial: return 0xFFB43C
        case .survival, .tunnel: return 0xFF6A2B
        case .vsBots: return 0xFF6F8A
        case .ladder: return 0xFFC94A
        case .zone: return 0xA98CFF
        case .core: return 0xFF5AA8
        case .sniperDuel: return 0x7FFFA0
        case .oneShot: return 0xFFE07A
        case .nebula: return 0xFF6FCF
        case .route: return 0x5BFF9A
        default: return 0x45E6D6
        }
    }
    /// Match music per mode (when "music in match" is on; build 39 rule kept: calm, quiet tracks in a match).
    static func music(_ m: GameMode) -> String {
        switch m {
        case .bossRush, .station, .survival, .tunnel: return "music_calm3"
        case .timeAttack, .vsBots, .core, .trial, .oneShot: return "music_calm2"
        case .astro, .nebula, .route: return "music_calm1"
        default: return "music_menu"
        }
    }
}

// MARK: - Player bodies (item 8 / 9)

/// Build 41 (owner 20:25 / 20:27 PST): a choosable 3D operator in a sci-fi laser suit, shown on Home holding the
/// equipped weapon, on the results podium, the mini profile, the share card and to friends. All procedural low-poly
/// (FoeModels41 / SuitFigure), our own designs.
struct SuitSpec: Equatable {
    enum Build: String { case neutral, male, female, robot, heavy, scout }
    enum Helmet: String { case visor, dome, crest, mono, horned, hood }
    let build: Build
    let helmet: Helmet
    /// Armour, glow accent, under-suit.
    let armor: UInt32
    let glow: UInt32
    let under: UInt32
}

enum Suits41 {
    struct Row { let en: String; let ar: String; let rarity: Rarity; let source: Cosmetic.Source; let spec: SuitSpec }
    static let rows: [Row] = [
        Row(en: "Recruit", ar: "مجنّد", rarity: .common, source: .level, spec: SuitSpec(build: .neutral, helmet: .visor, armor: 0x4A545C, glow: 0x45E6D6, under: 0x14181C)),
        Row(en: "Scout Vela", ar: "الكشّافة فيلا", rarity: .common, source: .level, spec: SuitSpec(build: .female, helmet: .visor, armor: 0x2F4A66, glow: 0x6FD3FF, under: 0x101820)),
        Row(en: "Unit-7", ar: "الوحدة ٧", rarity: .common, source: .level, spec: SuitSpec(build: .robot, helmet: .mono, armor: 0x8A949C, glow: 0xFFB43C, under: 0x2A2E33)),
        Row(en: "Ranger Kai", ar: "الحارس كاي", rarity: .rare, source: .store, spec: SuitSpec(build: .male, helmet: .crest, armor: 0x3A4A2A, glow: 0x8CFF9A, under: 0x141A10)),
        Row(en: "Nova", ar: "نوفا", rarity: .rare, source: .store, spec: SuitSpec(build: .female, helmet: .crest, armor: 0x5A2A6A, glow: 0xFF6FCF, under: 0x1A0E20)),
        Row(en: "Ember Warden", ar: "حارس الجمر", rarity: .epic, source: .store, spec: SuitSpec(build: .heavy, helmet: .visor, armor: 0x5A1512, glow: 0xFF6A1A, under: 0x141210)),
        Row(en: "Ghost Lynx", ar: "الوشق الشبح", rarity: .epic, source: .store, spec: SuitSpec(build: .female, helmet: .hood, armor: 0x1C1E24, glow: 0xA86BFF, under: 0x0C0C10)),
        Row(en: "Tigris Warden", ar: "حارس دجلة", rarity: .legendary, source: .store, spec: SuitSpec(build: .male, helmet: .horned, armor: 0x0A3A4A, glow: 0x45E6D6, under: 0x061A20)),
        Row(en: "Ishtar Sentinel", ar: "حارسة عشتار", rarity: .legendary, source: .store, spec: SuitSpec(build: .female, helmet: .crest, armor: 0x1B3A9A, glow: 0xFFD45A, under: 0x0A1430)),
        Row(en: "Nova Vanguard", ar: "طليعة نوفا", rarity: .rare, source: .level, spec: SuitSpec(build: .male, helmet: .visor, armor: 0x1A1D22, glow: 0x27E8FF, under: 0x0E1014)),
        Row(en: "Strider", ar: "العدّاء", rarity: .epic, source: .level, spec: SuitSpec(build: .scout, helmet: .visor, armor: 0xC8B894, glow: 0x3F9EFF, under: 0x1A2030)),
        Row(en: "Colossus", ar: "العملاق", rarity: .legendary, source: .level, spec: SuitSpec(build: .heavy, helmet: .mono, armor: 0x2A2E33, glow: 0xFF2E3B, under: 0x0E0F12)),
        Row(en: "Babylon Gold", ar: "ذهب بابل", rarity: .legendary, source: .league, spec: SuitSpec(build: .male, helmet: .horned, armor: 0xC9A040, glow: 0x4FB8FF, under: 0x101830)),
        Row(en: "Storm Seer", ar: "عرّافة العاصفة", rarity: .epic, source: .league, spec: SuitSpec(build: .female, helmet: .horned, armor: 0x0A3A4A, glow: 0x45E6D6, under: 0x041A20)),
        Row(en: "Rift Walker", ar: "ماشي الشق", rarity: .legendary, source: .league, spec: SuitSpec(build: .scout, helmet: .hood, armor: 0x2A0A3A, glow: 0xC04BFF, under: 0x10041A)),
        Row(en: "Ishtar Ascendant", ar: "عشتار الصاعدة", rarity: .mythic, source: .league, spec: SuitSpec(build: .female, helmet: .crest, armor: 0xE8D8B0, glow: 0xFF4F7A, under: 0x2A1020)),
        Row(en: "Zenith Core", ar: "نواة الذروة", rarity: .mythic, source: .crate, spec: SuitSpec(build: .robot, helmet: .mono, armor: 0x101418, glow: 0x5BFF6A, under: 0x060808)),
    ]
    static func symbol(_ s: SuitSpec) -> String {
        switch s.build {
        case .robot: return "gearshape.fill"
        case .heavy: return "shield.fill"
        case .female: return "figure.stand.dress"
        default: return "figure.stand"
        }
    }
    static let items: [Cosmetic] = rows.enumerated().map { i, r in
        Cosmetic(id: i == 0 ? "suit.default" : "suit.\(i)", cat: .suit, nameEN: r.en, nameAR: r.ar, rarity: i == 0 ? .common : r.rarity,
                 c1: r.spec.armor, c2: r.spec.glow, symbol: symbol(r.spec), source: r.source)
    }
    /// Free for everyone (the three starter bodies).
    static let free: Set<String> = ["suit.default", "suit.1", "suit.2"]
    /// Earned by reaching a player level.
    static let levelGate: [String: Int] = ["suit.9": 10, "suit.10": 25, "suit.11": 50]
    static func owned(_ id: String, level: Int) -> Bool {
        if free.contains(id) { return true }
        if let l = levelGate[id] { return level >= l }
        return false
    }
    /// Build 42: the suit id whose look this is (specs are unique per suit).
    static func id(for spec: SuitSpec) -> String? {
        guard let i = rows.firstIndex(where: { $0.spec == spec }) else { return nil }
        return i == 0 ? "suit.default" : "suit.\(i)"
    }
    static func spec(_ id: String?) -> SuitSpec {
        guard let id, id.hasPrefix("suit.") else { return rows[0].spec }
        if id == "suit.default" { return rows[0].spec }
        if let n = Int(id.dropFirst(5)), rows.indices.contains(n) { return rows[n].spec }
        return rows[0].spec
    }
    /// How a body is obtained (store / level / season / crates), one line.
    static func how(_ c: Cosmetic) -> String {
        if free.contains(c.id) { return T("Free", "مجاني") }
        if let l = levelGate[c.id] { return T("Reach level \(l)", "وصل المستوى \(l)") }
        switch c.source {
        case .league: return T("Season pass", "تذكرة الموسم")
        case .crate: return T("Crates", "صناديق")
        default: return c.price > 0 ? c.price.compact : T("Crates", "صناديق")
        }
    }
}

// MARK: - Galaxy Play rules (item 7)

/// Pure rules of one Galaxy Play run (no rendering; unit-tested). The scene tells it what happened.
final class GalaxyLogic41 {
    let mode: GameMode
    private(set) var score = 0
    private(set) var shots = 0
    private(set) var hits = 0
    private(set) var kills = 0
    private(set) var health = 100
    private(set) var elapsed: Double = 0
    private(set) var distance: Double = 0
    private(set) var over = false
    private(set) var victory = false
    private(set) var quit = false
    /// Time Trial gates.
    private(set) var gates = 0
    private(set) var missed = 0
    static let gateCount = 20
    /// Boss Station phases / Nebula Chase target.
    private(set) var bossHP = 0
    private(set) var bossMax = 0
    private(set) var phase = 1
    static let stationPhases = [1_800, 2_400, 3_000]
    static let raiderHP = 2_600
    let level: Int

    init(mode: GameMode, level: Int = 1) {
        self.mode = mode
        self.level = level
        switch mode {
        case .station: bossMax = Self.stationPhases[0]; bossHP = bossMax
        case .nebula: bossMax = Self.raiderHP; bossHP = bossMax
        default: break
        }
    }

    /// Run length (nil = until the goal / death).
    static func length(_ m: GameMode) -> Double? {
        switch m {
        case .astro: return 120
        case .nebula: return 100
        case .route: return 90
        case .station: return 240
        default: return nil
        }
    }
    var timeLeft: Double? { Self.length(mode).map { max(0, $0 - elapsed) } }
    /// Forward speed (m/s): the Endless Tunnel gets faster every 20 seconds.
    var speed: Double {
        switch mode {
        case .tunnel: return min(40, 14 + Double(Int(elapsed / 20)) * 3)
        case .trial: return 18
        default: return 14
        }
    }
    var hasBoss: Bool { mode == .station || mode == .nebula }

    func tick(_ dt: Double) {
        guard !over, dt > 0, dt.isFinite else { return }
        elapsed += dt
        distance += speed * dt
        if mode == .tunnel { score += Int((speed * dt * 2).rounded()) }
        if let len = Self.length(mode), elapsed >= len {
            finish(victory: mode == .station || mode == .nebula ? bossHP <= 0 : true)
        }
    }

    func fired() { guard !over else { return }; shots += 1 }

    /// A shot hit something; returns the points (0 when it survived).
    @discardableResult
    func hit(_ f: Foe41?, killed: Bool) -> Int {
        guard !over else { return 0 }
        hits += 1
        guard killed else { return 0 }
        kills += 1
        let p: Int
        switch f {
        case .none: p = 40                              // an asteroid
        case .some(.missile): p = 50
        case .some(.walker), .some(.turret): p = 180
        case .some(.shield): p = 150
        default: p = 100
        }
        score += p
        return p
    }

    /// Damage to the station / raider. Returns true when a phase ended (or the boss fell).
    @discardableResult
    func hitBoss(_ dmg: Int) -> Bool {
        guard !over, hasBoss, bossHP > 0, dmg > 0 else { return false }
        hits += 1
        bossHP = max(0, bossHP - dmg)
        score += dmg / 4
        guard bossHP == 0 else { return false }
        if mode == .station && phase < Self.stationPhases.count {
            score += 1_000
            phase += 1
            bossMax = Self.stationPhases[phase - 1]
            bossHP = bossMax
            return true
        }
        score += mode == .station ? 2_500 : 1_500
        finish(victory: true)
        return true
    }

    func damage(_ n: Int) {
        guard !over, n > 0 else { return }
        health = max(0, health - n)
        if health == 0 { finish(victory: false) }
    }

    /// Time Trial: a gate went by (through it or missed).
    func gate(passed: Bool) {
        guard !over, mode == .trial else { return }
        gates += 1
        if passed { score += 200 } else { missed += 1 }
        if gates >= Self.gateCount { finish(victory: missed <= 5) }
    }

    func leave() {
        guard !over else { return }
        quit = true
        finish(victory: false)
    }

    private func finish(victory v: Bool) {
        over = true
        victory = v
    }

    /// Time Trial score: faster and cleaner is higher (so every mode ranks higher-is-better).
    var trialScore: Int { max(0, 14_000 - Int(((elapsed + Double(missed) * 3) * 60).rounded())) + score }

    func result() -> MatchResult {
        let final = mode == .trial ? (gates >= Self.gateCount ? trialScore : score) : score
        var sparks = quit ? 0 : min(final / 25, 400) + (victory ? 50 : 0)
        if mode == .route && !quit { sparks += 30 }
        let acc = shots == 0 ? 0 : hits * 100 / shots
        let wave = mode == .station ? phase : (mode == .trial ? gates / 4 : 1 + Int(elapsed / 30))
        let xp = Progression.matchXP(kills: kills, wave: wave, seconds: elapsed, win: victory, quit: quit, accuracy: acc)
        return MatchResult(mode: mode, score: final, shots: shots, hits: hits, kills: kills, wave: wave, seconds: elapsed,
                           victory: victory, sparks: sparks, xp: xp, ranked: !quit)
    }

    /// Daily Route: the same spawn seed for every player on a UTC day.
    static func routeSeed(_ d: Date = Date()) -> UInt64 { UInt64(max(0, StoreRotation.dayIndex(d))) &* 7_919 &+ 41 }
}

// MARK: - Save vault (Sparks-loss finding)

/// Build 41: the b39 -> b40 owner report (Sparks 70,728 / LV 3 -> 264 / LV 1) was a different save (new player ID)
/// that replaced the old one on build 39, before the build-40 backup existed. So nothing can be lost that way again,
/// the richest save of every player ID ever seen on this phone is kept here (up to 4) and can be brought back from
/// Settings > Account.
enum SaveVault41 {
    static let key = "babylon.v41.vault"
    struct Entry: Codable, Equatable {
        var playerID: String
        var weight: Int
        var level: Int
        var sparks: Int
        var matches: Int
        var saved: Double
        var data: Data
    }
    static func load(_ d: UserDefaults) -> [Entry] {
        guard let raw = d.data(forKey: key), let list = try? JSONDecoder().decode([Entry].self, from: raw) else { return [] }
        return list
    }
    /// Keeps `data` when it is the richest copy of its player ID. Returns the vault as saved.
    @discardableResult
    static func keep(_ p: Profile, data: Data, in d: UserDefaults, now: Date = Date()) -> [Entry] {
        let id = p.x.playerID
        guard !id.isEmpty, !p.looksFresh else { return load(d) }
        var list = load(d)
        let e = Entry(playerID: id, weight: p.progressWeight, level: p.level, sparks: p.sparks, matches: p.matches, saved: now.timeIntervalSince1970, data: data)
        if let i = list.firstIndex(where: { $0.playerID == id }) {
            guard e.weight >= list[i].weight else { return list }
            list[i] = e
        } else {
            list.append(e)
        }
        list.sort { $0.weight > $1.weight }
        if list.count > 4 { list = Array(list.prefix(4)) }
        if let raw = try? JSONEncoder().encode(list) { d.set(raw, forKey: key) }
        return list
    }
    /// Saves of other player IDs that hold more progress than the one in use (offered in Settings > Account).
    static func richerOthers(than p: Profile, in d: UserDefaults) -> [Entry] {
        load(d).filter { $0.playerID != p.x.playerID && $0.weight > p.progressWeight }
    }
}

extension ProfileStore {
    /// Earlier saves kept on this phone (any player ID), richest first.
    var vault: [SaveVault41.Entry] { SaveVault41.load(defaults) }

    /// Brings back an earlier save from the vault (the one in use is kept in the vault too).
    @discardableResult
    func restoreVault(_ playerID: String) -> Bool {
        guard let e = vault.first(where: { $0.playerID == playerID }), let p = try? JSONDecoder().decode(Profile.self, from: e.data) else { return false }
        if let cur = try? JSONEncoder().encode(profile) { SaveVault41.keep(profile, data: cur, in: defaults) }
        allowDowngradeOnce = true
        profile = p
        CloudSave.shared.flush()
        return true
    }

    /// Build 41 launch check: any copy on this phone richer than the save in use (the unreadable copy, the build-40
    /// backup) goes into the vault so it can be restored.
    func collectOldCopies() {
        for k in [Self.key + ".unreadable", Self.backupKey] {
            if let d = defaults.data(forKey: k), let p = try? JSONDecoder().decode(Profile.self, from: d) { SaveVault41.keep(p, data: d, in: defaults) }
        }
        if let d = try? JSONEncoder().encode(profile) { SaveVault41.keep(profile, data: d, in: defaults) }
    }
}

// MARK: - Not enough Sparks (item 14)

/// What the player is short of when a buy fails.
struct Shortfall41: Identifiable, Equatable {
    enum Currency { case sparks, shards }
    let currency: Currency
    let need: Int
    var id: String { (currency == .sparks ? "s" : "h") + "\(need)" }
    static func sparks(price: Int, have: Int) -> Shortfall41? { price > have ? Shortfall41(currency: .sparks, need: price - have) : nil }
    static func shards(price: Int, have: Int) -> Shortfall41? { price > have ? Shortfall41(currency: .shards, need: price - have) : nil }
}
