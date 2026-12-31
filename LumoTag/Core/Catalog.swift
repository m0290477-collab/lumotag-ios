import Foundation
import SwiftUI

enum Rarity: String, Codable, CaseIterable {
    case common, rare, epic, legendary
    var title: String {
        switch self {
        case .common: return T("COMMON", "عادي")
        case .rare: return T("RARE", "نادر")
        case .epic: return T("EPIC", "ملحمي")
        case .legendary: return T("LEGENDARY", "أسطوري")
        }
    }
    var color: Color {
        switch self {
        case .common: return Color(hex: 0x9FB3BF)
        case .rare: return Color(hex: 0x3FD8E0)
        case .epic: return Color(hex: 0xB77CFF)
        case .legendary: return Color(hex: 0xFFB43C)
        }
    }
}

struct Weapon: Identifiable, Equatable {
    let id: String
    let nameEN: String
    let nameAR: String
    let rarity: Rarity
    let power: Int      // 0...100: damage per shot
    let speed: Int      // 0...100: fire rate
    let range: Int      // 0...100: aim assist + max distance
    let price: Int      // Sparks (0 = owned from the start)
    let defaultSkin: String
    let sound: String
    var name: String { T(nameEN, nameAR) }
    /// Damage per hit (drone health is 100).
    var damage: Int { 20 + power * 3 / 5 }               // 47 ... 71
    /// Seconds between shots while FIRE is held.
    var interval: Double { 0.42 - Double(speed) * 0.0028 } // ~0.19 ... 0.29
    var magazine: Int { speed >= 75 ? 30 : (speed >= 60 ? 24 : 16) }
    /// Aim assist cone in degrees.
    var assist: Float { 3.0 + Float(range) * 0.045 }       // 5.2 ... 7.1
    var maxDistance: Float { 6 + Float(range) * 0.08 }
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
        Weapon(id: "vex", nameEN: "VEX SIDEARM", nameAR: "فيكس", rarity: .common, power: 45, speed: 80, range: 50, price: 0, defaultSkin: "factory", sound: "shot_pistol"),
        Weapon(id: "storm", nameEN: "STORM CARBINE", nameAR: "كاربين العاصفة", rarity: .rare, power: 65, speed: 72, range: 70, price: 1_500, defaultSkin: "factory", sound: "shot_pulse"),
        Weapon(id: "lance", nameEN: "EMBER LANCE", nameAR: "رمح الجمر", rarity: .epic, power: 80, speed: 55, range: 85, price: 3_500, defaultSkin: "ivory", sound: "shot_lance"),
        Weapon(id: "warden", nameEN: "SOLAR WARDEN", nameAR: "حارس الشمس", rarity: .legendary, power: 85, speed: 70, range: 92, price: 8_000, defaultSkin: "obsidian", sound: "shot_beamc"),
    ]
    static let skins: [Skin] = [
        Skin(id: "factory", nameEN: "Factory", nameAR: "المصنع", price: 400, body: [0.78, 0.78, 0.77], bodyMetal: 0.8, bodyRough: 0.2, frame: [0.07, 0.075, 0.08], core: [1.0, 0.42, 0.04], accent: [0.05, 0.9, 0.8]),
        Skin(id: "obsidian", nameEN: "Obsidian", nameAR: "سبج", price: 800, body: [0.035, 0.035, 0.04], bodyMetal: 0.3, bodyRough: 0.18, frame: [0.75, 0.55, 0.22], core: [1.0, 0.62, 0.18], accent: [1.0, 0.75, 0.3]),
        Skin(id: "crimson", nameEN: "Crimson", nameAR: "قرمزي", price: 600, body: [0.42, 0.04, 0.05], bodyMetal: 0.5, bodyRough: 0.3, frame: [0.06, 0.06, 0.065], core: [1.0, 0.18, 0.1], accent: [1.0, 0.35, 0.25]),
        Skin(id: "ivory", nameEN: "Ivory", nameAR: "عاجي", price: 600, body: [0.86, 0.83, 0.76], bodyMetal: 0.25, bodyRough: 0.3, frame: [0.78, 0.56, 0.22], core: [1.0, 0.5, 0.08], accent: [1.0, 0.62, 0.15]),
        Skin(id: "violet", nameEN: "Violet", nameAR: "بنفسجي", price: 800, body: [0.20, 0.08, 0.34], bodyMetal: 0.6, bodyRough: 0.25, frame: [0.05, 0.05, 0.06], core: [0.85, 0.35, 1.0], accent: [0.6, 0.4, 1.0]),
        Skin(id: "solar", nameEN: "Solar", nameAR: "شمسي", price: 1_200, body: [0.85, 0.62, 0.22], bodyMetal: 1.0, bodyRough: 0.22, frame: [0.03, 0.03, 0.035], core: [1.0, 0.7, 0.2], accent: [1.0, 0.8, 0.35]),
    ]
    static func weapon(_ id: String) -> Weapon { weapons.first { $0.id == id } ?? weapons[0] }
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
    /// Party modes need the multiplayer code, which v3 does not ship yet: shown as "Soon".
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
