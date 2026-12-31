import Foundation
import SwiftUI

enum Rarity: String, Codable, CaseIterable, Comparable {
    case common, rare, epic, legendary, mythic
    var title: String {
        switch self {
        case .common: return T("COMMON", "عادي")
        case .rare: return T("RARE", "نادر")
        case .epic: return T("EPIC", "ملحمي")
        case .legendary: return T("LEGENDARY", "أسطوري")
        case .mythic: return T("MYTHIC", "خرافي")
        }
    }
    var color: Color {
        switch self {
        case .common: return Color(hex: 0x9FB3BF)
        case .rare: return Color(hex: 0x3FD8E0)
        case .epic: return Color(hex: 0xB77CFF)
        case .legendary: return Color(hex: 0xFFB43C)
        case .mythic: return Color(hex: 0xFF4F7A)
        }
    }
    var rank: Int { Rarity.allCases.firstIndex(of: self) ?? 0 }
    static func < (a: Rarity, b: Rarity) -> Bool { a.rank < b.rank }
    /// Sparks price in the store for a cosmetic of this rarity. Build 38 economy (owner 12:12 PST: 300k Sparks bought the
    /// whole store): the full store now costs many times the biggest pack; Mythic is crate / event only (never sold).
    var price: Int { [900, 3_500, 14_000, 45_000, 120_000][rank] }
    /// Shards paid for a duplicate from a crate.
    var shards: Int { [10, 30, 90, 260, 700][rank] }
}

/// How a laser weapon fires (each has its own beam look and rule).
enum BeamStyle: String, Codable {
    case bolt, rapid, dual, rail, cannon, arc, heavy, pulse
}

/// The 8 laser weapons. Build 38: every weapon has its own 3D model (Resources/Models/w_<id>.lmsh, converted from the
/// v3gear8 USDZ files), its own sound, beam, recoil, hand pose and fire feel.
struct Weapon: Identifiable, Equatable {
    let id: String
    let nameEN: String
    let nameAR: String
    let rarity: Rarity
    let damage: Int          // per hit (scout drone health = 100)
    let interval: Double     // seconds between shots while FIRE is held
    let magazine: Int        // shots per cell (or shots until overheat)
    let reload: Double       // seconds to swap the cell / cool down after overheating
    let overheats: Bool      // true: no cells, the gun heats up and cools by itself when you stop firing
    let range: Int           // 0...100 (display) -> metres via maxDistance
    let price: Int           // Sparks (0 = owned from the start)
    let defaultSkin: String
    let sound: String
    let style: BeamStyle
    let beam: SIMD3<Float>   // beam colour (linear 0...1)
    /// Recoil kick (1 = rifle), zoom when aiming (sniper = scope), what the weapon is for.
    let kick: Float
    let zoom: Float
    let descEN: String
    let descAR: String
    /// The 3D model / picture set (every weapon has its own since build 38).
    var model: String { id }
    var name: String { T(nameEN, nameAR) }
    var desc: String { T(descEN, descAR) }
    /// Display stats 0...100 (Armory bars).
    var power: Int { min(100, Int((Double(damage) / 1.5).rounded())) }
    var speed: Int { max(5, min(100, Int((100 - (interval - 0.07) / 1.03 * 95).rounded()))) }
    /// Shots per second while FIRE is held.
    var fireRate: Double { 1 / interval }
    /// Light aim help cone in degrees (only used when Settings > Controls > Aim help is on; off by default in build 38).
    var assist: Float { style == .rail ? 0.8 : 1.6 }
    var maxDistance: Float { 6 + Float(range) * 0.08 }
    /// Splash radius (m) for the cannon, chain jumps for the arc gun.
    var splash: Float { style == .cannon ? 0.9 : 0 }
    var chains: Int { style == .arc ? 2 : 0 }
    var scoped: Bool { zoom >= 3 }
    var beamColor: Color { Color(.sRGB, red: Double(beam.x), green: Double(beam.y), blue: Double(beam.z), opacity: 1) }
    var styleName: String {
        switch style {
        case .bolt: return T("Plasma bolts", "طلقات بلازما")
        case .rapid: return T("Rapid fire · overheats", "سريع · يسخن")
        case .dual: return T("Two pistols, alternating", "مسدسين بالتناوب")
        case .rail: return T("Charged rail · one-shot scouts", "سكة مشحونة · طلقة وحدة")
        case .cannon: return T("Splash blast", "انفجار يصيب اللي حوله")
        case .arc: return T("Lightning chains to 2 more", "برق ينط لاثنين بعد")
        case .heavy: return T("Heavy plasma · overheats", "بلازما ثقيلة · يسخن")
        case .pulse: return T("Long-range energy pulses", "نبضات طاقة بعيدة المدى")
        }
    }
}

struct Skin: Identifiable, Equatable {
    let id: String
    let nameEN: String
    let nameAR: String
    let price: Int
    var name: String { T(nameEN, nameAR) }
    /// Colours used by the 3D model at runtime (same values as the offline renders).
    let body: SIMD3<Float>
    let bodyMetal: Float
    let bodyRough: Float
    let frame: SIMD3<Float>
    let core: SIMD3<Float>
    let accent: SIMD3<Float>
}

enum Catalog {
    static let weapons: [Weapon] = [
        Weapon(id: "vex", nameEN: "BLUE PLASMA BLASTER", nameAR: "بلاستر البلازما الزرقاء", rarity: .common, damage: 34, interval: 0.24, magazine: 18, reload: 1.0, overheats: false,
               range: 50, price: 0, defaultSkin: "factory", sound: "shot_pistol", style: .bolt, beam: [0.25, 0.62, 1.0], kick: 0.8, zoom: 1.6,
               descEN: "Reliable blue plasma bolts. Light, quick to swap cells, good at every range.", descAR: "طلقات بلازما زرقاء موثوقة. خفيف وسريع بتبديل الخلية وزين بكل المسافات."),
        Weapon(id: "smg", nameEN: "RAPID LASER SMG", nameAR: "رشاش الليزر السريع", rarity: .rare, damage: 18, interval: 0.075, magazine: 40, reload: 1.1, overheats: true,
               range: 45, price: 18_000, defaultSkin: "factory", sound: "shot_pulse", style: .rapid, beam: [1.0, 0.85, 0.2], kick: 0.45, zoom: 1.5,
               descEN: "A stream of golden needles. Highest fire rate; it heats up fast, so fire in bursts.", descAR: "سيل إبر ذهبية. أسرع رمي؛ يسخن بسرعة فارمي على دفعات."),
        Weapon(id: "duals", nameEN: "DUAL LASER PISTOLS", nameAR: "مسدسات الليزر المزدوجة", rarity: .rare, damage: 26, interval: 0.12, magazine: 32, reload: 1.0, overheats: false,
               range: 48, price: 24_000, defaultSkin: "violet", sound: "shot_duals", style: .dual, beam: [1.0, 0.3, 0.8], kick: 0.6, zoom: 1.5,
               descEN: "One pistol in each hand, firing in turn. Fast and agile, best up close.", descAR: "مسدس بكل إيد يرمون بالتناوب. سريع وخفيف، أحسن شي من قريب."),
        Weapon(id: "storm", nameEN: "RED ENERGY RIFLE", nameAR: "بندقية الطاقة الحمراء", rarity: .rare, damage: 40, interval: 0.15, magazine: 30, reload: 1.1, overheats: false,
               range: 70, price: 15_000, defaultSkin: "factory", sound: "shot_rifle", style: .pulse, beam: [1.0, 0.2, 0.15], kick: 1.0, zoom: 1.8,
               descEN: "Crimson assault rifle with a holo sight. Steady pulses that reach far.", descAR: "بندقية قرمزية بمنظار هولوغرامي. نبضات ثابتة توصل بعيد."),
        Weapon(id: "arc", nameEN: "ELECTRIC ENERGY GUN", nameAR: "سلاح الطاقة الكهربائي", rarity: .epic, damage: 30, interval: 0.3, magazine: 20, reload: 1.1, overheats: true,
               range: 60, price: 60_000, defaultSkin: "violet", sound: "shot_arc", style: .arc, beam: [0.55, 0.5, 1.0], kick: 0.9, zoom: 1.6,
               descEN: "Tesla emitter: every hit arcs on to two more drones nearby.", descAR: "باعث تسلا: كل إصابة ينط برقها لدرونين قريبين."),
        Weapon(id: "lance", nameEN: "ADVANCED SNIPER LASER", nameAR: "قناص الليزر المتطور", rarity: .epic, damage: 110, interval: 0.9, magazine: 6, reload: 1.1, overheats: false,
               range: 98, price: 45_000, defaultSkin: "ivory", sound: "shot_lance", style: .rail, beam: [0.7, 1.0, 1.0], kick: 1.6, zoom: 4.0,
               descEN: "Charged rail with a 4x scope. One shot takes down a scout drone.", descAR: "سكة مشحونة بمنظار ٤x. طلقة وحدة تطيّح درون الاستطلاع."),
        Weapon(id: "cannon", nameEN: "GREEN LASER CANNON", nameAR: "مدفع الليزر الأخضر", rarity: .legendary, damage: 150, interval: 1.1, magazine: 4, reload: 1.1, overheats: false,
               range: 75, price: 110_000, defaultSkin: "factory", sound: "shot_cannon", style: .cannon, beam: [0.3, 1.0, 0.35], kick: 1.8, zoom: 1.6,
               descEN: "Shoulder cannon. A heavy green blast that also hurts every drone near the target.", descAR: "مدفع كتف. انفجار أخضر ثقيل يضر كل درون قريب من الهدف."),
        Weapon(id: "warden", nameEN: "HEAVY PLASMA RIFLE", nameAR: "بندقية البلازما الثقيلة", rarity: .legendary, damage: 60, interval: 0.2, magazine: 24, reload: 1.1, overheats: true,
               range: 82, price: 160_000, defaultSkin: "obsidian", sound: "shot_beamc", style: .heavy, beam: [1.0, 0.5, 0.1], kick: 1.3, zoom: 2.0,
               descEN: "Drum-fed heavy plasma. Big damage at speed until it overheats.", descAR: "بلازما ثقيلة بمخزن أسطواني. ضرر كبير وسريع لحد ما يسخن."),
    ]
    static let skins: [Skin] = [
        Skin(id: "factory", nameEN: "Factory", nameAR: "المصنع", price: 900, body: [0.78, 0.78, 0.77], bodyMetal: 0.8, bodyRough: 0.2, frame: [0.07, 0.075, 0.08], core: [1.0, 0.42, 0.04], accent: [0.05, 0.9, 0.8]),
        Skin(id: "obsidian", nameEN: "Obsidian", nameAR: "سبج", price: 14_000, body: [0.035, 0.035, 0.04], bodyMetal: 0.3, bodyRough: 0.18, frame: [0.75, 0.55, 0.22], core: [1.0, 0.62, 0.18], accent: [1.0, 0.75, 0.3]),
        Skin(id: "crimson", nameEN: "Crimson", nameAR: "قرمزي", price: 3_500, body: [0.42, 0.04, 0.05], bodyMetal: 0.5, bodyRough: 0.3, frame: [0.06, 0.06, 0.065], core: [1.0, 0.18, 0.1], accent: [1.0, 0.35, 0.25]),
        Skin(id: "ivory", nameEN: "Ivory", nameAR: "عاجي", price: 3_500, body: [0.86, 0.83, 0.76], bodyMetal: 0.25, bodyRough: 0.3, frame: [0.78, 0.56, 0.22], core: [1.0, 0.5, 0.08], accent: [1.0, 0.62, 0.15]),
        Skin(id: "violet", nameEN: "Violet", nameAR: "بنفسجي", price: 14_000, body: [0.20, 0.08, 0.34], bodyMetal: 0.6, bodyRough: 0.25, frame: [0.05, 0.05, 0.06], core: [0.85, 0.35, 1.0], accent: [0.6, 0.4, 1.0]),
        Skin(id: "solar", nameEN: "Solar", nameAR: "شمسي", price: 45_000, body: [0.85, 0.62, 0.22], bodyMetal: 1.0, bodyRough: 0.22, frame: [0.03, 0.03, 0.035], core: [1.0, 0.7, 0.2], accent: [1.0, 0.8, 0.35]),
    ]
    static func weapon(_ id: String) -> Weapon { weapons.first { $0.id == id } ?? weapons[0] }
    /// Every weapon has its own model and pictures (build 38).
    static let models = ["vex", "smg", "duals", "storm", "arc", "lance", "cannon", "warden"]
    /// Sparks price of a weapon skin (build 38: by the skin's rarity).
    static func skinPrice(_ id: String) -> Int { skin(id).price }
    static func skin(_ id: String) -> Skin { skins.first { $0.id == id } ?? skins[0] }
    /// "storm.crimson"
    static func skinKey(_ weapon: String, _ skin: String) -> String { weapon + "." + skin }
}

enum GameMode: String, Codable, CaseIterable, Identifiable {
    case waves, timeAttack, bossRush, ffa, teams
    var id: String { rawValue }
    var title: String {
        switch self {
        case .waves: return T("SOLO WAVES", "موجات فردية")
        case .timeAttack: return T("TIME ATTACK", "سباق الوقت")
        case .bossRush: return T("BOSS RUSH", "هجوم الزعماء")
        case .ffa: return T("FREE FOR ALL", "الكل ضد الكل")
        case .teams: return T("TEAMS", "فرق")
        }
    }
    var rule: String {
        switch self {
        case .waves: return T("Survive wave after wave of drones.", "صمد موجة ورا موجة من الدرونات.")
        case .timeAttack: return T("90 seconds. Score as much as you can.", "٩٠ ثانية. اجمع أعلى نقاط.")
        case .bossRush: return T("Take down 3 bosses as fast as you can.", "طيّح ٣ زعماء بأسرع وقت.")
        case .ffa: return T("Play with friends in the same room.", "العب ويا أصدقائك بنفس الغرفة.")
        case .teams: return T("Team up with friends in the same room.", "سوّوا فرق ويا أصدقائك بنفس الغرفة.")
        }
    }
    var poster: String {
        switch self {
        case .waves: return "poster_waves"
        case .timeAttack: return "poster_timeattack"
        case .bossRush: return "poster_bossrush"
        case .ffa: return "poster_ffa"
        case .teams: return "poster_teams"
        }
    }
    var tint: Color {
        switch self {
        case .waves: return Color(hex: 0xFFD45A)
        case .timeAttack: return Color(hex: 0xFFB04A)
        case .bossRush: return Color(hex: 0xFF5A4E)
        case .ffa: return Color(hex: 0xFFC65A)
        case .teams: return Color(hex: 0x6CB8FF)
        }
    }
    /// Party modes need the multiplayer code, which v3 does not ship yet: their cards are hidden (build 37).
    var available: Bool { self == .waves || self == .timeAttack || self == .bossRush }
    /// Game Center leaderboard (existing ids, unchanged).
    var board: String? {
        switch self {
        case .waves: return "babylon.lb.waves"
        case .timeAttack: return "babylon.lb.timeattack"
        case .bossRush: return "babylon.lb.bossrush"
        default: return nil
        }
    }
    /// Boss Rush ranks by clear time (centiseconds, lower is better).
    var lowerIsBetter: Bool { self == .bossRush }
    static var playable: [GameMode] { allCases.filter(\.available) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}
