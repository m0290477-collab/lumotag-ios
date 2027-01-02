import Foundation
import SwiftUI

// MARK: - Galaxy Play, full version (build 43, owner spec 2027-01-01 00:49 PST, design approved 01:04 "Very good")
//
// Four modes (Survival, Mission, Boss Battle, Endless Galaxy), five unlockable galaxies, seven enemy classes, five
// bosses with three phases each, six ships, three ship weapons with upgrades, the Gravity Pulse special, an energy
// shield, 30 missions, achievements, daily missions and credits. First-person cockpit is the default view; a
// third-person chase view is one tap away. Everything here is pure rules and data (unit-tested); the scene and the
// screens live in UI/Galaxy43Scene.swift and UI/Galaxy43Views.swift. Our own original Mesopotamian sci-fi designs.

enum GalaxyMode43: String, CaseIterable, Codable, Identifiable {
    case survival, mission, boss, endless
    var id: String { rawValue }
    /// The saved-record / leaderboard mode this run counts as (the same four Galaxy modes as build 42).
    var gameMode: GameMode {
        switch self {
        case .survival: return .astro
        case .mission: return .trial
        case .boss: return .station
        case .endless: return .tunnel
        }
    }
    static func from(_ m: GameMode) -> GalaxyMode43 {
        switch m {
        case .trial: return .mission
        case .station, .nebula: return .boss
        case .tunnel: return .endless
        default: return .survival
        }
    }
    var title: String {
        switch self {
        case .survival: return T("SURVIVAL", "الصمود")
        case .mission: return T("MISSION", "المهمة")
        case .boss: return T("BOSS BATTLE", "معركة الزعيم")
        case .endless: return T("ENDLESS GALAXY", "المجرة اللانهائية")
        }
    }
    var line: String {
        switch self {
        case .survival: return T("Wave after wave. Every 5th wave brings an elite.", "موجة ورا موجة. كل موجة خامسة بيها نخبة.")
        case .mission: return T("30 missions across 5 galaxies: formations, escorts, asteroid fields.", "٣٠ مهمة بخمس مجرات: تشكيلات، حماية، حقول كويكبات.")
        case .boss: return T("5 giant bosses, 3 phases each. Break the weak points.", "٥ زعماء عملاقين، ٣ مراحل لكل واحد. كسّر نقاط الضعف.")
        case .endless: return T("No end. Faster and harder. Global Game Center board.", "ما إلها نهاية. أسرع وأصعب. لوحة Game Center عالمية.")
        }
    }
    var symbol: String {
        switch self {
        case .survival: return "shield.lefthalf.filled"
        case .mission: return "scope"
        case .boss: return "crown.fill"
        case .endless: return "infinity"
        }
    }
    var tint: Color {
        switch self {
        case .survival: return Color(hex: 0x6FD3FF)
        case .mission: return Color(hex: 0xFFC94A)
        case .boss: return Color(hex: 0xFF5A4E)
        case .endless: return Color(hex: 0x8F7CFF)
        }
    }
    var poster: String { GameMode.poster(galaxy: self) }
}

extension GameMode {
    static func poster(galaxy m: GalaxyMode43) -> String { "mode41_" + m.gameMode.rawValue }
}

// MARK: galaxies

enum World43: Int, CaseIterable, Codable, Identifiable {
    case tigris, ishtar, etemen, marduk, enlil
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .tigris: return T("Tigris Reach", "امتداد دجلة")
        case .ishtar: return T("Ishtar Veil", "حجاب عشتار")
        case .etemen: return T("Etemen Drift", "انجراف إيتيمين")
        case .marduk: return T("Marduk Storm", "عاصفة مردوخ")
        case .enlil: return T("Enlil Abyss", "هاوية إنليل")
        }
    }
    var line: String {
        switch self {
        case .tigris: return T("A ringed amber giant and its small blue moon.", "كوكب عنبري عملاق بحلقات وقمره الأزرق الصغير.")
        case .ishtar: return T("A rose gas planet full of fast drones.", "كوكب غازي وردي مليان درونات سريعة.")
        case .etemen: return T("Red dwarf light on a giant crimson world.", "ضوء قزم أحمر على عالم قرمزي عملاق.")
        case .marduk: return T("A teal ocean giant with a thin ring.", "عملاق محيطي فيروزي بحلقة رفيعة.")
        case .enlil: return T("A pale ice giant at the edge of the map.", "عملاق جليدي شاحب بحافة الخريطة.")
        }
    }
    /// Build 45 (owner 17:10 "Galaxy why is it like this?": b44's sky rendered flat black with two cartoon planets):
    /// a cinematic deep-space panorama per world: smooth nebula with colour depth and dust lanes, a soft volumetric
    /// glow, a distant galaxy band, dim stars, a far sun, and properly lit planets (terminator, night side, atmosphere
    /// rim, ring shadow). Still low-noise: nothing small or bright that could read as an enemy.
    var sky: String { "sky45_" + key }
    /// The same sky as a forward view (menus, galaxy cards, preview frames).
    var view: String { "sky45_" + key + "_view" }
    /// Sparse near-star layer (RGBA) drawn on a slowly turning inner shell: subtle parallax while flying.
    var stars: String { "stars45_" + key }
    /// The build-42 nebula panorama, kept only as image-based LIGHT on the craft (never drawn), so enemies stay lit.
    var light: String {
        switch self {
        case .tigris: return "sky42_astro"
        case .ishtar: return "sky42_nebula"
        case .etemen: return "sky42_station"
        case .marduk: return "sky42_tunnel"
        case .enlil: return "sky42_trial"
        }
    }
    var key: String {
        switch self {
        case .tigris: return "tigris"
        case .ishtar: return "ishtar"
        case .etemen: return "etemen"
        case .marduk: return "marduk"
        case .enlil: return "enlil"
        }
    }
    var tint: UInt32 {
        switch self {
        case .tigris: return 0xFFB04A
        case .ishtar: return 0xFF6FCF
        case .etemen: return 0xFF5A3C
        case .marduk: return 0x5AF0FF
        case .enlil: return 0x9AC8FF
        }
    }
    var color: Color { Color(hex: tint) }
    /// Build 44: no rocks / crystals in the lane any more (owner: only planets); everything that flies at you is an enemy.
    var rockShare: Double { 0 }
    var crystals: Bool { false }
    /// Enemy toughness and fire rate multiplier.
    var difficulty: Double { [1.0, 1.15, 1.3, 1.5, 1.75][rawValue] }
    /// The galaxy's boss (its 6th mission and a Boss Battle).
    var boss: Boss43 { Boss43(rawValue: rawValue) ?? .etemen }
    /// Missions cleared (any stars) needed to open this galaxy: the previous galaxy's boss must be beaten.
    var unlockRule: String {
        guard let prev = World43(rawValue: rawValue - 1) else { return T("Open", "مفتوحة") }
        return T("Beat \(prev.boss.title)", "اغلب \(prev.boss.title)")
    }
}

// MARK: enemies (7 classes)

enum Foe43: String, CaseIterable, Codable, Identifiable {
    case swift, raider, swarm, bulwark, aegis, lancer, diver
    var id: String { rawValue }
    var title: String {
        switch self {
        case .swift: return T("Swift drone", "درون خاطف")
        case .raider: return T("Raider", "المغير")
        case .swarm: return T("Swarm", "السرب")
        case .bulwark: return T("Bulwark", "الحصن")
        case .aegis: return T("Aegis", "الدرع")
        case .lancer: return T("Lancer", "الرامح")
        case .diver: return T("Diver", "الغطّاس")
        }
    }
    var line: String {
        switch self {
        case .swift: return T("Fast alien drone. Zig-zags, hard to hit.", "درون فضائي سريع. يتعرج وصعب تصيبه.")
        case .raider: return T("Robotic attack ship. Fires bursts.", "سفينة هجوم آلية. ترمي رشقات.")
        case .swarm: return T("Comes in groups of five. Weak alone.", "تجي مجاميع من خمسة. ضعيفة لوحدها.")
        case .bulwark: return T("Heavy armour. Takes many hits.", "درع ثقيل. يتحمل إصابات هواية.")
        case .aegis: return T("Shielded. Break the shield or use Gravity Pulse.", "محمي بدرع. اكسر الدرع أو استعمل نبضة الجاذبية.")
        case .lancer: return T("Long-range beam. Watch for the red line.", "شعاع بعيد المدى. انتبه للخط الأحمر.")
        case .diver: return T("Kamikaze. Dives at you. Shoot it first.", "انتحاري. ينقض عليك. اضربه قبل.")
        }
    }
    /// Model resource (Realism43 builds the PBR entity; the same craft are the AR drones).
    var model: String { "foe43_" + rawValue }
    var hp: Int {
        switch self {
        case .swift: return 60
        case .raider: return 110
        case .swarm: return 35
        case .bulwark: return 420
        case .aegis: return 140
        case .lancer: return 150
        case .diver: return 70
        }
    }
    var points: Int {
        switch self {
        case .swift: return 120
        case .raider: return 100
        case .swarm: return 40
        case .bulwark: return 300
        case .aegis: return 220
        case .lancer: return 200
        case .diver: return 90
        }
    }
    /// Shield hits an aegis soaks before its body takes damage (a Gravity Pulse breaks it at once).
    static let aegisShield = 4
    var scale: Float {
        switch self {
        case .swarm: return 2.2
        case .bulwark: return 3.4
        case .aegis: return 3.0
        case .lancer: return 3.0
        case .diver: return 3.0
        case .swift: return 3.0
        case .raider: return 2.6
        }
    }
    var tint: UInt32 {
        switch self {
        case .swift: return 0xFFE14A
        case .raider: return 0x45E6D6
        case .swarm: return 0x9FE8FF
        case .bulwark: return 0xFF8F4A
        case .aegis: return 0x6FB8FF
        case .lancer: return 0xB77CFF
        case .diver: return 0xFF3B3B
        }
    }
    var color: Color { Color(hex: tint) }
    /// Build 44: the glow every enemy craft carries in play (reds / oranges only: hostile at a glance, never the
    /// player's cyan / green).
    var hostileTint: UInt32 {
        switch self {
        case .swift: return 0xFFA23A
        case .raider: return 0xFF4A2E
        case .swarm: return 0xFF6A3C
        case .bulwark: return 0xFF3030
        case .aegis: return 0xFF5A5A
        case .lancer: return 0xFF3C7A
        case .diver: return 0xFF2020
        }
    }
    var symbol: String {
        switch self {
        case .swift: return "location.north.fill"
        case .raider: return "circle.hexagongrid.fill"
        case .swarm: return "aqi.medium"
        case .bulwark: return "shield.fill"
        case .aegis: return "shield.lefthalf.filled"
        case .lancer: return "scope"
        case .diver: return "flame.fill"
        }
    }
    /// Seconds between shots (nil = never shoots).
    var fireEvery: Double? {
        switch self {
        case .raider: return 2.4
        case .lancer: return 4.2
        case .bulwark: return 3.2
        case .aegis: return 3.6
        case .swift: return 3.0
        case .swarm, .diver: return nil
        }
    }
}

// MARK: bosses (5, 3 phases each)

enum Boss43: Int, CaseIterable, Codable, Identifiable {
    case etemen, anzu, tiamat, humbaba, pazuzu
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .etemen: return T("Etemen Ziggurat", "زقورة إيتيمين")
        case .anzu: return T("Anzu Stormhawk", "أنزو صقر العاصفة")
        case .tiamat: return T("Tiamat Leviathan", "تيامات العملاقة")
        case .humbaba: return T("Humbaba Bastion", "حصن خمبابا")
        case .pazuzu: return T("Pazuzu Rift Engine", "محرك شق بازوزو")
        }
    }
    var line: String {
        switch self {
        case .etemen: return T("A stepped fortress with turning armour rings.", "قلعة مدرجة بحلقات درع تدور.")
        case .anzu: return T("A winged warship. Its wing cores power the storm cannons.", "سفينة حربية مجنحة. نوى الجناحين تشغّل مدافع العاصفة.")
        case .tiamat: return T("A serpent of armoured segments that coils and strikes.", "أفعى من قطع مدرعة تلتف وتضرب.")
        case .humbaba: return T("A fortress sphere. Its turrets never stop.", "كرة حصينة. أبراجها ما توقف.")
        case .pazuzu: return T("Four blade-wings around a rift. The final fight.", "أربع أجنحة شفرات حول شق. المعركة الأخيرة.")
        }
    }
    var model: String { self == .etemen ? "station42" : "boss43_" + ["", "anzu", "tiamat", "humbaba", "pazuzu"][rawValue] }
    var world: World43 { World43(rawValue: rawValue) ?? .tigris }
    /// Health of each weak point per phase (phase 1: two side points, phase 2: the same points rebuilt and harder,
    /// phase 3: the exposed core).
    func phaseHP(_ phase: Int) -> Int {
        // b47 (Grok equations 2027-01-02): weak-point HP x1.35
        let base = [1_620, 2_025, 2_430, 2_835, 3_375][rawValue]
        switch phase {
        case 1: return base
        case 2: return base * 14 / 10
        default: return base * 3
        }
    }
    /// Weak points open in a phase ("wp0", "wp1" on phases 1-2, the core "wp2" on phase 3).
    static func weakPoints(_ phase: Int) -> [String] { phase >= 3 ? ["wp2"] : ["wp0", "wp1"] }
    /// Seconds between the boss's volleys per phase.
    /// b47: phases 2 and 3 fire a little faster (0.42 s per phase, was 0.35).
    func volleyEvery(_ phase: Int) -> Double { max(0.5, [2.0, 1.8, 1.6, 1.4, 1.2][rawValue] - Double(phase - 1) * 0.42) }
    /// b47 (Grok equations): was 1,500 / 2,200 / 3,000 / 4,000 / 6,000.
    var reward: Int { [700, 1_000, 1_350, 1_800, 2_500][rawValue] }
    var scale: Float { self == .etemen ? 1.7 : 1.0 }
    var distance: Float { self == .etemen ? 46 : 40 }
}

// MARK: ships (6)

enum Ship43: String, CaseIterable, Codable, Identifiable {
    case shedu, lamassu, anzu, ninurta, enki, marduk
    var id: String { rawValue }
    var title: String {
        switch self {
        case .shedu: return T("Shedu", "شيدو")
        case .lamassu: return T("Lamassu", "لاماسو")
        case .anzu: return T("Anzu", "أنزو")
        case .ninurta: return T("Ninurta", "نينورتا")
        case .enki: return T("Enki", "إنكي")
        case .marduk: return T("Marduk", "مردوخ")
        }
    }
    var line: String {
        switch self {
        case .shedu: return T("Balanced interceptor. The first ship.", "مقاتلة متوازنة. أول سفينة.")
        case .lamassu: return T("Heavy gunship. Strong hull, side cannons.", "سفينة مدفعية ثقيلة. هيكل قوي ومدافع جانبية.")
        case .anzu: return T("Bird of prey. The fastest aim.", "طير جارح. أسرع تصويب.")
        case .ninurta: return T("Twin-boom hunter. Faster weapons.", "صياد بذراعين. أسلحة أسرع.")
        case .enki: return T("Flying wing. Bigger shield, quicker pulse.", "جناح طائر. درع أكبر ونبضة أسرع.")
        case .marduk: return T("Dreadnought interceptor. The strongest.", "مقاتلة مدرعة. الأقوى.")
        }
    }
    var model: String { self == .shedu ? "ship42" : "ship43_" + rawValue }
    private var idx: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    var hull: Int { [100, 150, 90, 110, 100, 160][idx] }
    var shield: Int { [50, 60, 40, 50, 90, 80][idx] }
    /// Fire-rate multiplier (lower = faster).
    var rate: Double { [1.0, 1.1, 0.95, 0.8, 1.0, 0.85][idx] }
    /// Damage multiplier.
    var power: Double { [1.0, 1.25, 0.95, 1.05, 1.0, 1.35][idx] }
    /// Aim speed multiplier.
    var agility: Double { [1.0, 0.85, 1.35, 1.1, 1.0, 0.95][idx] }
    /// Gravity Pulse charge speed.
    var pulseGain: Double { [1.0, 0.9, 1.0, 1.0, 1.4, 1.1][idx] }
    /// Credits price (0 = owned from the start; Marduk also needs player level 20).
    var price: Int { [0, 6_000, 9_000, 14_000, 20_000, 32_000][idx] }
    var level: Int { self == .marduk ? 20 : 1 }
    var hullHex: UInt32 { [0x8C949E, 0x5A6470, 0xB8BEC6, 0xB8923A, 0x2A5A66, 0x2A2E36][idx] }
    var trimHex: UInt32 { [0xC9A040, 0xC9A040, 0xC9A040, 0x1E3C8C, 0xC9A040, 0x8A1A16][idx] }
    var glowHex: UInt32 { [0x6FD3FF, 0xFFB43C, 0x45E6D6, 0x4FB8FF, 0x5BFF9A, 0xC9A0FF][idx] }
    var portrait: String { "ship43p_" + rawValue }
    /// Skins: hull colour variations (index 0 = factory).
    static let skins: [(en: String, ar: String, hull: UInt32?, glow: UInt32?, price: Int)] = [
        ("Factory", "المصنع", nil, nil, 0),
        ("Lapis", "اللازورد", 0x1E3C8C, 0xFFD45A, 2_500),
        ("Obsidian", "السبج", 0x15171B, 0xC04BFF, 2_500),
        ("Gold of Ur", "ذهب أور", 0xC9A040, 0x4FB8FF, 7_500),   // b47: rare look +50 %
    ]
}

// MARK: ship weapons (3) + upgrades

enum ShipWeapon43: String, CaseIterable, Codable, Identifiable {
    case plasma, beam, missiles
    var id: String { rawValue }
    var title: String {
        switch self {
        case .plasma: return T("Plasma cannons", "مدافع البلازما")
        case .beam: return T("Energy beam", "شعاع الطاقة")
        case .missiles: return T("Star missiles", "صواريخ النجمة")
        }
    }
    var line: String {
        switch self {
        case .plasma: return T("Continuous plasma. Hold FIRE.", "بلازما متواصلة. اضغط مطوّل.")
        case .beam: return T("A steady beam that melts armour. Heats up.", "شعاع ثابت يذوّب الدروع. يسخن.")
        case .missiles: return T("Explosive missiles with splash damage. Slow.", "صواريخ متفجرة تضرب اللي حواليها. بطيئة.")
        }
    }
    var symbol: String {
        switch self {
        case .plasma: return "circle.grid.cross.fill"
        case .beam: return "bolt.horizontal.fill"
        case .missiles: return "paperplane.fill"
        }
    }
    /// Seconds between shots at level 1 (beam = damage ticks).
    var interval: Double {
        switch self {
        case .plasma: return 0.11
        case .beam: return 0.08
        case .missiles: return 0.6
        }
    }
    var damage: Int {
        switch self {
        case .plasma: return 22
        case .beam: return 13
        case .missiles: return 120
        }
    }
    /// Heat per shot (1 = overheated).
    var heat: Double {
        switch self {
        case .plasma: return 0.025
        case .beam: return 0.02
        case .missiles: return 0.12
        }
    }
    var splash: Float { self == .missiles ? 3.2 : 0 }
    var sound: String {
        switch self {
        case .plasma: return "shot_pulse"
        case .beam: return "shot_stream"
        case .missiles: return "shot_homing"
        }
    }
    var beamHex: UInt32 {
        switch self {
        case .plasma: return 0x6FD3FF
        case .beam: return 0x5CFF9A   // b44: player shots are cyan / green / white-cyan; red is only ever the enemy
        case .missiles: return 0x9FF0FF
        }
    }
    /// Damage at an upgrade level (1...5): +15 % per level.
    func damage(level: Int) -> Int { Int((Double(damage) * (1 + 0.15 * Double(max(1, min(5, level)) - 1))).rounded()) }
    /// Price of the next level (credits).
    /// b47 sinks (Grok: levels 3-5 +40-70 %): was 1,500 / 3,500 / 7,000 / 12,000.
    static func upgradePrice(_ next: Int) -> Int { [0, 0, 1_500, 4_900, 10_500, 20_400][max(0, min(5, next))] }
    /// Level 1 of the beam and the missiles must be bought first.
    var unlockPrice: Int { self == .plasma ? 0 : (self == .beam ? 3_000 : 5_000) }
}

enum Upgrade43: String, CaseIterable, Codable, Identifiable {
    case hull, shield, pulse, engine
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hull: return T("Hull plating", "تصفيح الهيكل")
        case .shield: return T("Shield generator", "مولّد الدرع")
        case .pulse: return T("Gravity Pulse", "نبضة الجاذبية")
        case .engine: return T("Aim thrusters", "دافعات التصويب")
        }
    }
    var line: String {
        switch self {
        case .hull: return T("+10 % hull per level", "+١٠٪ هيكل لكل مستوى")
        case .shield: return T("Longer shield, faster recharge", "درع أطول وشحن أسرع")
        case .pulse: return T("Wider pull, more damage", "سحب أوسع وضرر أكثر")
        case .engine: return T("Faster, smoother aim", "تصويب أسرع وأنعم")
        }
    }
    var symbol: String {
        switch self {
        case .hull: return "shield.fill"
        case .shield: return "circle.dashed.inset.filled"
        case .pulse: return "hurricane"
        case .engine: return "flame"
        }
    }
    /// b47 sinks: was 1,200 / 2,800 / 5,500 / 9,500.
    static func price(_ next: Int) -> Int { [0, 0, 1_200, 3_900, 8_300, 16_200][max(0, min(5, next))] }
}

// MARK: missions (30)

struct Mission43: Identifiable, Equatable {
    enum Goal: Equatable {
        case destroy(Int)               // destroy N enemies
        case destroyKind(Foe43, Int)    // destroy N of one class
        case formations(Int)            // wipe out N formations of five
        case protect(Double)            // keep the relay station alive for T seconds
        case asteroids(Int)             // clear N rocks from the lane
        case survive(Double)            // stay alive T seconds
        case boss                       // defeat the galaxy's boss
    }
    let id: Int
    let world: World43
    let goal: Goal
    var index: Int { id % 6 }
    var title: String {
        switch goal {
        case .destroy(let n): return T("Clear the lane: \(n) enemies", "نظّف الممر: \(n) عدو")
        case .destroyKind(let f, let n): return T("Hunt \(n) \(f.title)", "اصطاد \(n) \(f.title)")
        case .formations(let n): return T("Break \(n) formations", "فكّك \(n) تشكيلات")
        case .protect(let t): return T("Guard the relay \(Int(t)) s", "احمِ المحطة \(Int(t)) ث")
        case .asteroids(let n): return T("Clear \(n) asteroids", "نظّف \(n) كويكب")
        case .survive(let t): return T("Survive \(Int(t)) s", "اصمد \(Int(t)) ث")
        case .boss: return world.boss.title
        }
    }
    var isBoss: Bool { goal == .boss }
    /// Target count for progress bars.
    var target: Double {
        switch goal {
        case .destroy(let n), .destroyKind(_, let n), .formations(let n), .asteroids(let n): return Double(n)
        case .protect(let t), .survive(let t): return t
        case .boss: return 3
        }
    }
    /// b47 (Grok equations): 160 + world x 90 + index x 35 (was 400 + world x 250 + index x 60).
    var reward: Int { isBoss ? world.boss.reward : 160 + world.rawValue * 90 + index * 35 }
    /// Stars: 1 = cleared, 2 = health >= 50 % left, 3 = health >= 80 % left.
    static func stars(cleared: Bool, healthLeft: Double) -> Int {
        guard cleared else { return 0 }
        return healthLeft >= 0.8 ? 3 : (healthLeft >= 0.5 ? 2 : 1)
    }

    static let all: [Mission43] = {
        var list: [Mission43] = []
        for w in World43.allCases {
            let d = 1 + w.rawValue
            let goals: [Goal] = [
                .destroy(14 + d * 4),
                .destroyKind(.diver, 6 + d),   // b44: was "clear N asteroids" (no rocks in the lane now)
                .formations(2 + d / 2),
                .protect(50 + Double(d) * 10),
                [Goal.destroyKind(.swift, 8 + d), .destroyKind(.lancer, 4 + d), .destroyKind(.aegis, 4 + d), .destroyKind(.bulwark, 3 + d), .survive(120 + Double(d) * 20)][w.rawValue],
                .boss,
            ]
            for (i, g) in goals.enumerated() { list.append(Mission43(id: w.rawValue * 6 + i, world: w, goal: g)) }
        }
        return list
    }()
    static func of(_ w: World43) -> [Mission43] { all.filter { $0.world == w } }
}

// MARK: achievements (20)

struct Achievement43: Identifiable, Equatable {
    let id: String
    let en: String
    let ar: String
    let symbol: String
    let reward: Int
    var title: String { T(en, ar) }
    /// b47 (Grok equations): every reward is ~45 % of build 46.
    static let all: [Achievement43] = [
        .init(id: "g.first", en: "First flight", ar: "أول طيران", symbol: "airplane", reward: 100),
        .init(id: "g.k100", en: "100 kills", ar: "١٠٠ تدمير", symbol: "scope", reward: 180),
        .init(id: "g.k1000", en: "1,000 kills", ar: "١٬٠٠٠ تدمير", symbol: "target", reward: 700),
        .init(id: "g.pulse5", en: "Pulse five at once", ar: "نبضة تطيّح خمسة سوا", symbol: "hurricane", reward: 270),
        .init(id: "g.wave10", en: "Survival wave 10", ar: "موجة ١٠ بالصمود", symbol: "shield.lefthalf.filled", reward: 360),
        .init(id: "g.wave20", en: "Survival wave 20", ar: "موجة ٢٠ بالصمود", symbol: "shield.fill", reward: 900),
        .init(id: "g.m6", en: "Tigris cleared", ar: "خلّصت دجلة", symbol: "1.circle.fill", reward: 360),
        .init(id: "g.m12", en: "Ishtar cleared", ar: "خلّصت عشتار", symbol: "2.circle.fill", reward: 450),
        .init(id: "g.m18", en: "Etemen cleared", ar: "خلّصت إيتيمين", symbol: "3.circle.fill", reward: 540),
        .init(id: "g.m24", en: "Marduk cleared", ar: "خلّصت مردوخ", symbol: "4.circle.fill", reward: 680),
        .init(id: "g.m30", en: "All 30 missions", ar: "كل الـ٣٠ مهمة", symbol: "star.circle.fill", reward: 1_400),
        .init(id: "g.stars90", en: "90 stars", ar: "٩٠ نجمة", symbol: "sparkles", reward: 2_200),
        .init(id: "g.boss1", en: "First boss down", ar: "أول زعيم طاح", symbol: "crown", reward: 270),
        .init(id: "g.boss5", en: "All 5 bosses", ar: "الزعماء الخمسة", symbol: "crown.fill", reward: 1_800),
        .init(id: "g.nodmg", en: "Boss without a scratch", ar: "زعيم بدون خدش", symbol: "heart.fill", reward: 1_100),
        .init(id: "g.e10k", en: "Endless 10,000", ar: "لانهائي ١٠٬٠٠٠", symbol: "infinity", reward: 360),
        .init(id: "g.e50k", en: "Endless 50,000", ar: "لانهائي ٥٠٬٠٠٠", symbol: "infinity.circle.fill", reward: 1_100),
        .init(id: "g.ships3", en: "Three ships", ar: "ثلاث سفن", symbol: "airplane.circle", reward: 360),
        .init(id: "g.ships6", en: "The full hangar", ar: "الحظيرة كاملة", symbol: "airplane.circle.fill", reward: 1_400),
        .init(id: "g.max", en: "A weapon at level 5", ar: "سلاح بمستوى ٥", symbol: "bolt.fill", reward: 540),
    ]
}

// MARK: daily missions (3 per UTC day)

enum Daily43 {
    struct Task: Equatable { let key: String; let en: String; let ar: String; let target: Int; let reward: Int; var title: String { T(en, ar) } }
    static let pool: [Task] = [
        Task(key: "kills", en: "Destroy 60 enemies", ar: "دمّر ٦٠ عدو", target: 60, reward: 400),
        Task(key: "pulse", en: "Use Gravity Pulse 4 times", ar: "استعمل نبضة الجاذبية ٤ مرات", target: 4, reward: 350),
        Task(key: "missions", en: "Clear 2 missions", ar: "خلّص مهمتين", target: 2, reward: 500),
        Task(key: "waves", en: "Reach Survival wave 6", ar: "وصل موجة ٦ بالصمود", target: 6, reward: 450),
        Task(key: "endless", en: "Score 8,000 in Endless", ar: "اجمع ٨٬٠٠٠ باللانهائي", target: 8_000, reward: 500),
        Task(key: "weak", en: "Break 4 boss weak points", ar: "كسّر ٤ نقاط ضعف زعماء", target: 4, reward: 600),
        Task(key: "shield", en: "Block 10 hits with the shield", ar: "صد ١٠ ضربات بالدرع", target: 10, reward: 300),
    ]
    static func today(_ d: Date = TrustedClock.now()) -> [Task] {
        let day = StoreRotation.dayIndex(d)
        var g = StoreRotation.Seeded(s: UInt64(max(0, day)) &* 2_654_435_761 &+ 43)
        var picks: [Task] = []
        var left = pool
        for _ in 0..<3 where !left.isEmpty {
            let i = Int(g.next() * Double(left.count)) % left.count
            picks.append(left.remove(at: i))
        }
        return picks
    }
}

// MARK: saved progress (Profile.x43)

struct Extras43: Codable, Equatable {
    var credits = 0
    var ships: [String] = ["shedu"]
    var ship = "shedu"
    /// ship id -> skin index
    var skins: [String: Int] = [:]
    var ownedSkins: [String] = []
    var weapons: [String: Int] = ["plasma": 1]
    var weapon = "plasma"
    var upgrades: [String: Int] = [:]
    /// mission id -> stars (0...3)
    var stars: [Int: Int] = [:]
    var bosses: [Int] = []
    var achievements: [String] = []
    var bestWave = 0
    var endlessBest = 0
    var kills = 0
    var pulses = 0
    var dailyDay = ""
    var daily: [String: Int] = [:]
    var dailyClaimed: [String] = []
    // settings
    var cockpit = true
    var aimAssist = true
    var motionAim = false
    var sensitivity = 1.0
    var invertY = false
    var tutorial = false
    /// b43: UTC day key of the last first-win Sparks bonus (any mode).
    var firstWinDay = ""

    init() {}
    enum CodingKeys: String, CodingKey {
        case credits, ships, ship, skins, ownedSkins, weapons, weapon, upgrades, stars, bosses, achievements, bestWave, endlessBest, kills, pulses
        case dailyDay, daily, dailyClaimed, cockpit, aimAssist, motionAim, sensitivity, invertY, tutorial, firstWinDay
    }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        credits = max(0, c.v(.credits, 0))
        ships = c.v(.ships, ["shedu"]); if !ships.contains("shedu") { ships.insert("shedu", at: 0) }
        ship = c.v(.ship, "shedu"); if !ships.contains(ship) { ship = "shedu" }
        skins = c.v(.skins, [String: Int]())
        ownedSkins = c.v(.ownedSkins, [String]())
        weapons = c.v(.weapons, ["plasma": 1]); if (weapons["plasma"] ?? 0) < 1 { weapons["plasma"] = 1 }
        weapon = c.v(.weapon, "plasma"); if (weapons[weapon] ?? 0) < 1 { weapon = "plasma" }
        upgrades = c.v(.upgrades, [String: Int]())
        stars = c.v(.stars, [Int: Int]())
        bosses = c.v(.bosses, [Int]())
        achievements = c.v(.achievements, [String]())
        bestWave = c.v(.bestWave, 0); endlessBest = c.v(.endlessBest, 0); kills = c.v(.kills, 0); pulses = c.v(.pulses, 0)
        dailyDay = c.v(.dailyDay, ""); daily = c.v(.daily, [String: Int]()); dailyClaimed = c.v(.dailyClaimed, [String]())
        cockpit = c.v(.cockpit, true); aimAssist = c.v(.aimAssist, true); motionAim = c.v(.motionAim, false)
        sensitivity = c.v(.sensitivity, 1.0); if !sensitivity.isFinite || sensitivity < 0.3 || sensitivity > 3 { sensitivity = 1 }
        invertY = c.v(.invertY, false); tutorial = c.v(.tutorial, false)
        firstWinDay = c.v(.firstWinDay, "")
    }

    var selectedShip: Ship43 { Ship43(rawValue: ship) ?? .shedu }
    var selectedWeapon: ShipWeapon43 { ShipWeapon43(rawValue: weapon) ?? .plasma }
    func level(_ w: ShipWeapon43) -> Int { weapons[w.rawValue] ?? 0 }
    func level(_ u: Upgrade43) -> Int { max(1, upgrades[u.rawValue] ?? 1) }
    func owns(_ s: Ship43) -> Bool { ships.contains(s.rawValue) }
    var totalStars: Int { stars.values.reduce(0, +) }
    func cleared(_ m: Mission43) -> Bool { (stars[m.id] ?? 0) > 0 }
    func unlocked(_ w: World43) -> Bool { w.rawValue == 0 || bosses.contains(w.rawValue - 1) }
    /// A mission is open when it is the first of an open galaxy or the one before it is cleared.
    func unlocked(_ m: Mission43) -> Bool {
        guard unlocked(m.world) else { return false }
        if m.index == 0 { return true }
        return (stars[m.id - 1] ?? 0) > 0
    }
    func unlocked(_ b: Boss43) -> Bool { b == .etemen || bosses.contains(b.rawValue) || unlocked(Mission43.all[b.rawValue * 6 + 5]) }
    func skin(_ s: Ship43) -> Int { skins[s.rawValue] ?? 0 }
    func ownsSkin(_ s: Ship43, _ i: Int) -> Bool { i == 0 || ownedSkins.contains("\(s.rawValue).\(i)") }

    /// Rolls the daily missions over to a new UTC day.
    mutating func rollDaily(_ d: Date = TrustedClock.now()) {
        let k = "D\(StoreRotation.dayIndex(d))"
        guard dailyDay != k else { return }
        dailyDay = k; daily = [:]; dailyClaimed = []
    }
}

// MARK: the rules of one run

/// Everything the scene needs to start a run.
struct GalaxyConfig43: Equatable {
    var mode: GalaxyMode43
    var world: World43
    var mission: Mission43?
    var boss: Boss43?
    var ship: Ship43
    var weapons: [ShipWeapon43: Int]
    var upgrades: [Upgrade43: Int]
    var level: Int
    var hullColor: UInt32?
    var glowColor: UInt32?

    static func make(_ mode: GalaxyMode43, world: World43, mission: Mission43? = nil, boss: Boss43? = nil, x: Extras43, level: Int) -> GalaxyConfig43 {
        var w: [ShipWeapon43: Int] = [:]
        for k in ShipWeapon43.allCases where x.level(k) > 0 { w[k] = x.level(k) }
        if w.isEmpty { w[.plasma] = 1 }
        var u: [Upgrade43: Int] = [:]
        for k in Upgrade43.allCases { u[k] = x.level(k) }
        let s = x.selectedShip
        let sk = Ship43.skins[max(0, min(Ship43.skins.count - 1, x.skin(s)))]
        return GalaxyConfig43(mode: mode, world: world, mission: mission, boss: boss ?? (mode == .boss ? world.boss : (mission?.isBoss == true ? world.boss : nil)),
                              ship: s, weapons: w, upgrades: u, level: level, hullColor: sk.hull, glowColor: sk.glow)
    }
    /// Quick start from a plain Galaxy GameMode (weekly card, play again).
    static func quick(_ m: GameMode, x: Extras43, level: Int) -> GalaxyConfig43 {
        let mode = GalaxyMode43.from(m)
        var world = World43.tigris
        var mission: Mission43?
        if mode == .mission {
            mission = Mission43.all.first { x.unlocked($0) && !x.cleared($0) } ?? Mission43.all[0]
            world = mission?.world ?? .tigris
        }
        if mode == .boss {
            let b = Boss43.allCases.last { x.unlocked($0) } ?? .etemen
            world = b.world
            return make(.boss, world: world, boss: b, x: x, level: level)
        }
        return make(mode, world: world, mission: mission, x: x, level: level)
    }
    var hasBoss: Bool { boss != nil }
}

/// Build 44 (owner: "almost impossible to beat"): Easy / Normal / Hard for Galaxy Play and Camera Play. Normal is the
/// default. Kept in UserDefaults (not in the save file) so older saves never need a new field.
enum GameDifficulty: String, CaseIterable, Identifiable {
    case easy, normal, hard
    var id: String { rawValue }
    static let key = "babylon.difficulty.v44"
    static var current: GameDifficulty {
        get { GameDifficulty(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .normal }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
    var title: String {
        switch self {
        case .easy: return T("Easy", "سهل")
        case .normal: return T("Normal", "عادي")
        case .hard: return T("Hard", "صعب")
        }
    }
    /// Build 46: Galaxy mission / boss reward multiplier.
    var creditK: Double { [0.6, 1.0, 1.4][index] }
    /// Damage the player takes (x). Before b44 everything was 1.0 and felt like Hard+.
    var incoming: Double { [0.5, 0.72, 1.05][index] }
    /// Time between enemy shots (x, bigger = fewer shots).
    var fireGap: Double { [1.7, 1.35, 1.0][index] }
    /// How far enemy shots miss by on purpose (x).
    var spread: Double { [1.45, 1.0, 0.65][index] }
    /// Player damage (x).
    var power: Double { [1.35, 1.15, 1.0][index] }
    /// Enemy toughness (x).
    var foeHP: Double { [0.75, 0.88, 1.1][index] }
    /// Boss weak-point HP (x): Normal is 35 % below build 43.
    var bossHP: Double { [0.5, 0.65, 0.85][index] }
    /// Boss volley gap (x, bigger = slower).
    var bossGap: Double { [1.9, 1.5, 1.1][index] }
    /// Chance a destroyed enemy drops a repair / energy pickup.
    var dropChance: Double { [0.24, 0.16, 0.08][index] }
    /// Gravity Pulse charge at the start (of 100).
    var pulseStart: Double { [80, 50, 20][index] }
    /// Seconds of invulnerability after a hit.
    var invuln: Double { [1.4, 1.0, 0.7][index] }
    /// Starting hull (x).
    var startHP: Double { [1.6, 1.3, 1.0][index] }
    /// Camera Play: damage the player takes (x).
    var arIncoming: Double { [0.55, 0.75, 1.0][index] }
    private var index: Int { GameDifficulty.allCases.firstIndex(of: self) ?? 1 }
}

final class GalaxyLogic43 {
    let cfg: GalaxyConfig43
    /// b44: chosen at launch; fixed for the whole run.
    let difficulty = GameDifficulty.current
    private(set) var checkpointUsed = false
    /// Counts checkpoint revives (the scene shows "CHECKPOINT" when it changes).
    private(set) var checkpoints = 0
    private(set) var pickups = 0
    private(set) var score = 0
    private(set) var shots = 0
    private(set) var hits = 0
    private(set) var kills = 0
    private(set) var killsBy: [Foe43: Int] = [:]
    private(set) var rocks = 0
    private(set) var formations = 0
    private(set) var hull: Int
    let hullMax: Int
    private(set) var shield: Double
    let shieldMax: Double
    private(set) var shieldOn: Double = 0
    private(set) var shieldCooldown: Double = 0
    private(set) var blocked = 0
    private(set) var pulse: Double = 0
    private(set) var pulsesUsed = 0
    private(set) var bestPulse = 0
    private(set) var elapsed: Double = 0
    private(set) var wave = 1
    private(set) var waveLeft = 0
    private(set) var over = false
    private(set) var victory = false
    private(set) var quit = false
    private(set) var relayHP = 100
    // boss
    private(set) var phase = 1
    private(set) var weak: [String: Int] = [:]
    private(set) var weakMax = 1
    private(set) var weakBroken = 0
    private(set) var bossHitTaken = false

    static let shieldTime: Double = 3.0
    static let shieldCooldownTime: Double = 12.0
    static let pulseCost: Double = 100

    init(_ cfg: GalaxyConfig43) {
        self.cfg = cfg
        let hullLv = cfg.upgrades[.hull] ?? 1
        hullMax = Int((Double(cfg.ship.hull) * (1 + 0.1 * Double(hullLv - 1)) * GameDifficulty.current.startHP).rounded())
        hull = hullMax
        shieldMax = Double(cfg.ship.shield) * (1 + 0.15 * Double((cfg.upgrades[.shield] ?? 1) - 1))
        shield = shieldMax
        if let b = cfg.boss { startPhase(1, b) }
        waveLeft = waveSize(1)
        pulse = difficulty.pulseStart
    }

    // MARK: b44 balance

    /// 0.5 ... 1: how hard enemies hit / shoot right now. Starts gentle and ramps up by wave / time / galaxy.
    var ramp: Double {
        switch cfg.mode {
        case .survival: return min(1, 0.5 + 0.08 * Double(wave - 1))
        case .endless: return min(1, 0.5 + elapsed / 300)
        case .boss: return min(1, 0.7 + 0.06 * Double(cfg.world.rawValue))
        case .mission:
            let i = cfg.mission?.index ?? 0
            return min(1, 0.5 + 0.1 * Double(cfg.world.rawValue) + 0.03 * Double(i))
        }
    }
    /// Damage after difficulty and ramp (what a hit really costs).
    func incoming(_ n: Int) -> Int { max(1, Int((Double(n) * difficulty.incoming * Self.foeDamageK * (0.55 + 0.45 * ramp)).rounded())) }
    /// Multiplier on an enemy's time between shots.
    var fireGapScale: Double { difficulty.fireGap * (1.5 - 0.5 * ramp) }
    /// Metres an enemy shot misses by at most (aimed at a random point this far around you).
    var aimError: Float { Float((1.5 - 0.9 * ramp) * difficulty.spread) }
    /// Player damage multiplier.
    var playerPower: Double { difficulty.power }
    /// A pickup: repair (hull) or energy (shield charge + shorter cooldown).
    func repair(_ fraction: Double) {
        guard !over else { return }
        hull = min(hullMax, hull + max(1, Int((Double(hullMax) * fraction).rounded())))
        pickups += 1
    }
    func energy() {
        guard !over else { return }
        shield = shieldMax
        shieldCooldown = max(0, shieldCooldown - 5)
        pickups += 1
    }
    /// Pulse clears nearby shots too (the scene removes them); this only notes it.
    private var canCheckpoint: Bool {
        guard !checkpointUsed, cfg.mode != .endless else { return false }
        if difficulty == .easy { return true }
        if difficulty == .hard { return false }
        if let m = cfg.mission, !m.isBoss { return progress >= m.target * 0.5 }
        if cfg.boss != nil { return phase >= 2 }
        if cfg.mode == .survival { return wave >= 3 }
        return false
    }

    var mode: GalaxyMode43 { cfg.mode }
    var healthFraction: Double { Double(hull) / Double(max(1, hullMax)) }
    var pulseReady: Bool { pulse >= Self.pulseCost && !over }
    var shieldReady: Bool { shieldCooldown <= 0 && shieldOn <= 0 && !over }
    var shieldActive: Bool { shieldOn > 0 }
    /// Forward speed (m/s): Endless gets faster every 20 s.
    var speed: Double {
        switch cfg.mode {
        case .endless: return min(42, 15 + Double(Int(elapsed / 20)) * 2.5)
        case .boss: return 10
        default: return 14
        }
    }
    /// Enemy toughness: the galaxy, Endless / Survival time, the player's level.
    var toughness: Double {
        var t = cfg.world.difficulty * (1 + Double(min(60, cfg.level)) * 0.004)
        if cfg.mode == .endless { t *= 1 + elapsed / 240 }
        if cfg.mode == .survival { t *= 1 + Double(wave - 1) * 0.06 }
        return t
    }
    /// b47 (Grok equations): enemies live 30 % longer and hit 20 % harder than build 46.
    static let foeHPk = 1.30
    static let foeDamageK = 1.20
    func hp(_ f: Foe43) -> Int { max(1, Int((Double(f.hp) * toughness * difficulty.foeHP * Self.foeHPk).rounded())) }
    func waveSize(_ w: Int) -> Int { 6 + w * 2 }
    /// Survival: every 5th wave brings an elite Bulwark escort.
    var eliteWave: Bool { cfg.mode == .survival && wave % 5 == 0 }
    /// Seconds a run lasts (nil = until the goal / death).
    var timeLimit: Double? {
        guard let m = cfg.mission else { return nil }
        switch m.goal {
        case .protect(let t), .survive(let t): return t
        default: return nil
        }
    }
    var timeLeft: Double? { timeLimit.map { max(0, $0 - elapsed) } }

    /// Mission progress 0...target.
    var progress: Double {
        guard let m = cfg.mission else { return 0 }
        switch m.goal {
        case .destroy: return Double(kills)
        case .destroyKind(let f, _): return Double(killsBy[f] ?? 0)
        case .formations: return Double(formations)
        case .protect, .survive: return min(elapsed, m.target)
        case .asteroids: return Double(rocks)
        case .boss: return Double(phase - 1) + (weakMax > 0 ? 1 - Double(weak.values.reduce(0, +)) / Double(weakMax * max(1, weak.count)) : 0)
        }
    }

    // MARK: events

    func tick(_ dt: Double) {
        guard !over, dt > 0, dt.isFinite else { return }
        elapsed += dt
        if shieldOn > 0 { shieldOn = max(0, shieldOn - dt) }
        if shieldCooldown > 0 { shieldCooldown = max(0, shieldCooldown - dt) }
        if shieldOn <= 0 && shield < shieldMax { shield = min(shieldMax, shield + dt * 4) }
        if cfg.mode == .endless { score += Int((speed * dt * 2).rounded()) }
        if let lim = timeLimit, elapsed >= lim {
            finish(victory: relayHP > 0)
        }
    }

    func fired() { if !over { shots += 1 } }

    /// An enemy or rock was hit; returns points when it died.
    @discardableResult
    func hit(_ f: Foe43?, killed: Bool, rock: Bool = false) -> Int {
        guard !over else { return 0 }
        hits += 1
        guard killed else { return 0 }
        var p = 0
        if rock {
            rocks += 1; p = 40
        } else if let f {
            kills += 1
            killsBy[f, default: 0] += 1
            p = f.points
            pulse = min(Self.pulseCost, pulse + 9 * cfg.ship.pulseGain)
            if cfg.mode == .survival {
                waveLeft -= 1
                if waveLeft <= 0 { score += 250 * wave; wave += 1; waveLeft = waveSize(wave) }
            }
        }
        score += p
        checkGoal()
        return p
    }

    func formationCleared() {
        guard !over else { return }
        formations += 1
        score += 500
        checkGoal()
    }

    /// Damage to the player; the energy shield takes it first (and fully while raised).
    func damage(_ n: Int) {
        guard !over, n > 0 else { return }
        if shieldOn > 0 { blocked += 1; return }
        var left = Double(n)
        if shield > 0 { let s = min(shield, left * 0.6); shield -= s; left -= s }
        hull = max(0, hull - Int(left.rounded()))
        if cfg.boss != nil { bossHitTaken = true }
        if hull == 0 {
            // b44 checkpoint: once per run, past the middle of a mission / boss phase 2 / survival wave 3, you are
            // put back in the fight with half the hull instead of losing everything
            if canCheckpoint {
                checkpointUsed = true
                checkpoints += 1
                hull = max(1, hullMax / 2)
                shield = shieldMax
            } else {
                finish(victory: false)
            }
        }
    }

    /// Protect missions: the relay station takes damage.
    func relayDamage(_ n: Int) {
        guard !over, n > 0 else { return }
        relayHP = max(0, relayHP - n)
        if relayHP == 0 { finish(victory: false) }
    }

    @discardableResult
    func raiseShield() -> Bool {
        guard shieldReady else { return false }
        shieldOn = Self.shieldTime + 0.5 * Double((cfg.upgrades[.shield] ?? 1) - 1)
        shieldCooldown = Self.shieldCooldownTime - Double((cfg.upgrades[.shield] ?? 1) - 1) - (difficulty == .hard ? 0 : 2)
        return true
    }

    /// Gravity Pulse: spends the charge; returns its damage (the scene reports how many it destroyed).
    func usePulse() -> Int? {
        guard pulseReady else { return nil }
        pulse = 0
        pulsesUsed += 1
        return 380 + 80 * ((cfg.upgrades[.pulse] ?? 1) - 1)
    }
    var pulseRadius: Float { 16 + 3 * Float((cfg.upgrades[.pulse] ?? 1) - 1) }
    func pulseKills(_ n: Int) { bestPulse = max(bestPulse, n) }

    // MARK: boss

    private func startPhase(_ p: Int, _ b: Boss43) {
        phase = p
        weakMax = max(1, Int((Double(b.phaseHP(p)) * difficulty.bossHP).rounded()))
        weak = [:]
        for w in Boss43.weakPoints(p) { weak[w] = Int((Double(weakMax) * (cfg.mode == .boss ? 1 : 0.85)).rounded()) }
    }
    func weakOpen(_ name: String) -> Bool { (weak[name] ?? 0) > 0 }

    /// Damage to a weak point. Returns .broken / .phase / .defeated / nil.
    enum BossEvent: Equatable { case hit, broken, phase(Int), defeated }
    @discardableResult
    func hitWeak(_ name: String, _ dmg: Int) -> BossEvent? {
        guard !over, let b = cfg.boss, let left = weak[name], left > 0, dmg > 0 else { return nil }
        hits += 1
        let now = max(0, left - dmg)
        weak[name] = now
        score += dmg / 4
        guard now == 0 else { return .hit }
        weakBroken += 1
        score += 400
        guard weak.values.allSatisfy({ $0 == 0 }) else { return .broken }
        if phase < 3 {
            score += 1_000
            startPhase(phase + 1, b)
            return .phase(phase)
        }
        score += b.reward
        finish(victory: true)
        return .defeated
    }
    /// b44 boss-bar fix: a shot on the boss BODY (not a weak point) now deals half damage to the open weak point with
    /// the most health left, so the bar always moves when you hit the boss. Before b44 only the small weak points took
    /// damage and body shots did nothing, while escort kills kept raising score and kills.
    @discardableResult
    func hitBody(_ dmg: Int) -> BossEvent? {
        guard !over, cfg.boss != nil, dmg > 0 else { return nil }
        guard let target = weak.filter({ $0.value > 0 }).max(by: { $0.value < $1.value })?.key else { return nil }
        return hitWeak(target, max(1, dmg / 2))
    }
    /// An enemy shot was shot down.
    private(set) var interceptions = 0
    func addPulse(_ x: Double) { pulse = min(Self.pulseCost, pulse + x) }
    func intercepted() { guard !over else { return }; interceptions += 1; score += 10 }

    var bossFraction: Double {
        guard cfg.boss != nil else { return 0 }
        let total = Double(weakMax * max(1, weak.count))
        return total > 0 ? Double(weak.values.reduce(0, +)) / total : 0
    }

    private func checkGoal() {
        guard let m = cfg.mission, !m.isBoss else { return }
        switch m.goal {
        case .destroy, .destroyKind, .formations, .asteroids:
            if progress >= m.target { finish(victory: true) }
        default: break
        }
    }

    func leave() { guard !over else { return }; quit = true; finish(victory: false) }
    private func finish(victory v: Bool) { over = true; victory = v }

    // MARK: result

    var stars: Int { Mission43.stars(cleared: victory, healthLeft: healthFraction) }
    /// Build 46 (audit M2): set before the reward is read when this mission / boss was already cleared with as many
    /// stars (full reward only on the first clear or a star upgrade, then a fifth).
    var repeatClear = false
    /// Build 47 (Grok anti-farm): set before the reward is read from how many Galaxy runs already paid credits today
    /// (1-5 x1.0, 6-10 x0.6, then x0.3). Applies to the whole run's credits; achievements and daily tasks are not cut.
    var dailyMult = 1.0
    /// Credits earned: score share + mission / boss reward on a win (scaled by difficulty: Easy 0.6, Normal 1, Hard 1.4).
    var credits: Int {
        guard !quit else { return 0 }
        var c = Double(min(score / 20, 1_500))
        if victory {
            let k = difficulty.creditK * (repeatClear ? 0.2 : 1)
            if let m = cfg.mission { c += (Double(m.reward) * k).rounded() }
            else if let b = cfg.boss { c += (Double(b.reward) * k).rounded() }
        }
        return Int((c * max(0, min(1, dailyMult))).rounded())
    }
    func result() -> MatchResult {
        let acc = shots == 0 ? 0 : hits * 100 / shots
        let w = cfg.mode == .survival ? wave : (cfg.boss != nil ? phase : 1 + Int(elapsed / 30))
        let xp = Progression.matchXP(kills: kills, wave: w, seconds: elapsed, win: victory, quit: quit, accuracy: acc)
        let sparks = Progression.runSparks(score: score, victory: victory, quit: quit)   // b43: tiny per run
        return MatchResult(mode: cfg.mode.gameMode, score: score, shots: shots, hits: hits, kills: kills, wave: w, seconds: elapsed,
                           victory: victory, sparks: sparks, xp: xp, ranked: !quit)
    }
}

// MARK: - applying a finished run to the save

extension Extras43 {
    /// Build 46: this run is a repeat of a mission / boss already cleared with at least as many stars.
    func isRepeat(_ l: GalaxyLogic43) -> Bool {
        guard l.victory else { return false }
        if let m = l.cfg.mission { return (stars[m.id] ?? 0) >= l.stars && stars[m.id] != nil }
        if let b = l.cfg.boss { return bosses.contains(b.rawValue) }
        return false
    }

    /// Adds a run's credits, stars, bests, daily progress and returns the achievements it unlocked.
    @discardableResult
    mutating func apply(_ l: GalaxyLogic43, now: Date = TrustedClock.now()) -> [Achievement43] {
        rollDaily(now)
        credits += l.credits
        if !l.quit { daily[Self.paidKey, default: 0] += 1 }
        kills += l.kills
        pulses += l.pulsesUsed
        if l.cfg.mode == .survival { bestWave = max(bestWave, l.wave) }
        if l.cfg.mode == .endless { endlessBest = max(endlessBest, l.score) }
        if let m = l.cfg.mission, l.victory { stars[m.id] = max(stars[m.id] ?? 0, l.stars) }
        if let b = l.cfg.boss, l.victory, !bosses.contains(b.rawValue) { bosses.append(b.rawValue) }
        // daily
        daily["kills", default: 0] += l.kills
        daily["pulse", default: 0] += l.pulsesUsed
        if l.cfg.mission != nil && l.victory { daily["missions", default: 0] += 1 }
        if l.cfg.mode == .survival { daily["waves"] = max(daily["waves"] ?? 0, l.wave) }
        if l.cfg.mode == .endless { daily["endless"] = max(daily["endless"] ?? 0, l.score) }
        daily["weak", default: 0] += l.weakBroken
        daily["shield", default: 0] += l.blocked
        // achievements
        var got: [Achievement43] = []
        func give(_ id: String, _ ok: Bool) {
            guard ok, !achievements.contains(id), let a = Achievement43.all.first(where: { $0.id == id }) else { return }
            achievements.append(id); credits += a.reward; got.append(a)
        }
        give("g.first", true)
        give("g.k100", kills >= 100); give("g.k1000", kills >= 1_000)
        give("g.pulse5", l.bestPulse >= 5)
        give("g.wave10", bestWave >= 10); give("g.wave20", bestWave >= 20)
        for (i, w) in World43.allCases.prefix(4).enumerated() { give("g.m\((i + 1) * 6)", Mission43.of(w).allSatisfy { (stars[$0.id] ?? 0) > 0 }) }
        give("g.m30", Mission43.all.allSatisfy { (stars[$0.id] ?? 0) > 0 })
        give("g.stars90", totalStars >= 90)
        give("g.boss1", !bosses.isEmpty); give("g.boss5", bosses.count >= 5)
        give("g.nodmg", l.cfg.boss != nil && l.victory && !l.bossHitTaken)
        give("g.e10k", endlessBest >= 10_000); give("g.e50k", endlessBest >= 50_000)
        give("g.ships3", ships.count >= 3); give("g.ships6", ships.count >= 6)
        give("g.max", weapons.values.contains { $0 >= 5 })
        return got
    }

    /// b47: Galaxy runs that paid credits today (UTC day of `daily`).
    static let paidKey = "paidRuns"
    /// Grok equation 6: x1.0 for the first 5 runs of the day, x0.6 for runs 6-10, x0.3 after.
    static func galaxyRewardMultiplier(runsToday: Int) -> Double {
        if runsToday <= 5 { return 1.0 }
        if runsToday <= 10 { return 0.6 }
        return 0.3
    }
    /// The multiplier the NEXT finished run gets (it counts as run n+1 of today).
    func nextRunMultiplier(_ now: Date = TrustedClock.now()) -> Double {
        var t = self; t.rollDaily(now)
        return Self.galaxyRewardMultiplier(runsToday: (t.daily[Self.paidKey] ?? 0) + 1)
    }
    /// b47 sink (Grok 7): replaying a mission already cleared costs 40-80 credits (by galaxy), a boss already beaten
    /// 100-200. First tries and retries of an uncleared mission / boss stay free, as do Survival and Endless.
    static func replayPrice(mission m: Mission43) -> Int { m.isBoss ? replayPrice(boss: m.world.boss) : 40 + m.world.rawValue * 10 }
    static func replayPrice(boss b: Boss43) -> Int { 100 + b.rawValue * 25 }
    func replayCost(_ c: GalaxyConfig43) -> Int {
        if let m = c.mission {
            if m.isBoss { return bosses.contains(m.world.boss.rawValue) ? Self.replayPrice(boss: m.world.boss) : 0 }
            return cleared(m) ? Self.replayPrice(mission: m) : 0
        }
        if let b = c.boss, c.mode == .boss { return bosses.contains(b.rawValue) ? Self.replayPrice(boss: b) : 0 }
        return 0
    }
    /// Takes the replay price (nil = paid or free).
    mutating func payReplay(_ c: GalaxyConfig43) -> BuyError? {
        let cost = replayCost(c)
        guard cost > 0 else { return nil }
        if credits < cost { return .credits(cost - credits) }
        credits -= cost
        return nil
    }

    enum BuyError: Error, Equatable { case credits(Int), level(Int), owned }
    mutating func buy(_ s: Ship43, playerLevel: Int) -> BuyError? {
        if owns(s) { return .owned }
        if playerLevel < s.level { return .level(s.level) }
        if credits < s.price { return .credits(s.price - credits) }
        credits -= s.price; ships.append(s.rawValue); ship = s.rawValue
        return nil
    }
    mutating func upgrade(_ w: ShipWeapon43) -> BuyError? {
        let lv = level(w)
        if lv >= 5 { return .owned }
        let price = lv == 0 ? w.unlockPrice : ShipWeapon43.upgradePrice(lv + 1)
        if credits < price { return .credits(price - credits) }
        credits -= price; weapons[w.rawValue] = lv + 1
        return nil
    }
    mutating func upgrade(_ u: Upgrade43) -> BuyError? {
        let lv = level(u)
        if lv >= 5 { return .owned }
        let price = Upgrade43.price(lv + 1)
        if credits < price { return .credits(price - credits) }
        credits -= price; upgrades[u.rawValue] = lv + 1
        return nil
    }
    mutating func buySkin(_ s: Ship43, _ i: Int) -> BuyError? {
        guard Ship43.skins.indices.contains(i) else { return .owned }
        if ownsSkin(s, i) { skins[s.rawValue] = i; return nil }
        let price = Ship43.skins[i].price
        if credits < price { return .credits(price - credits) }
        credits -= price; ownedSkins.append("\(s.rawValue).\(i)"); skins[s.rawValue] = i
        return nil
    }
    mutating func claimDaily(_ t: Daily43.Task) -> Bool {
        guard !dailyClaimed.contains(t.key), (daily[t.key] ?? 0) >= t.target else { return false }
        dailyClaimed.append(t.key); credits += t.reward
        return true
    }
}
