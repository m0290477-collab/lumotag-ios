import Foundation
import SwiftUI

// MARK: - Colors

struct BeamColor: Identifiable, Codable, Hashable {
    let id: String
    let en: String
    let ar: String
    let hex: UInt32
    var name: String { L.lang == .ar ? ar : en }
    var color: Color { Color(hex: hex) }
    var ui: UIColor { UIColor(hex: hex) }

    static let all: [BeamColor] = [
        BeamColor(id: "cyan", en: "Glacier", ar: "جليدي", hex: 0x3DF5FF),
        BeamColor(id: "magenta", en: "Orchid", ar: "أوركيد", hex: 0xFF4FD8),
        BeamColor(id: "lime", en: "Volt", ar: "فولت", hex: 0xB6FF3B),
        BeamColor(id: "amber", en: "Sunrise", ar: "شروق", hex: 0xFFB547),
        BeamColor(id: "violet", en: "Nebula", ar: "سديم", hex: 0x8A7CFF),
        BeamColor(id: "coral", en: "Coral", ar: "مرجان", hex: 0xFF7A6B),
        BeamColor(id: "mint", en: "Mint", ar: "نعناع", hex: 0x4DFFB0),
        BeamColor(id: "gold", en: "Gold", ar: "ذهبي", hex: 0xFFE066),
        BeamColor(id: "ice", en: "Frost", ar: "صقيع", hex: 0xC9F1FF),
        BeamColor(id: "rose", en: "Rose", ar: "وردي", hex: 0xFF8FB1),
    ]
    static let starter: Set<String> = ["cyan", "magenta", "lime", "amber"]
    static func by(_ id: String) -> BeamColor { all.first { $0.id == id } ?? all[0] }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - Weapons (laser-tag taggers: realistic 3D models, shots are light tracers)

enum FireStyle: String, Codable { case single, auto, charge, spread, burst }

enum WeaponClass: String, Codable, CaseIterable {
    case pistol, smg, rifle, shotgun, sniper, launcher
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .pistol: return ar ? "مسدس" : "Pistol"
        case .smg: return ar ? "رشاش صغير" : "SMG"
        case .rifle: return ar ? "بندقية هجومية" : "Assault rifle"
        case .shotgun: return ar ? "شوزن" : "Shotgun"
        case .sniper: return ar ? "قنّاص" : "Sniper"
        case .launcher: return ar ? "قاذف" : "Launcher"
        }
    }
}

/// How the first-person model sits in front of the camera (metres, camera space: +x right, +y up, -z forward).
struct WeaponHold: Hashable {
    var scale: Float
    var x: Float, y: Float, z: Float
    var position: SIMD3<Float> { SIMD3<Float>(x, y, z) }
}

struct Blaster: Identifiable, Hashable {
    let id: String
    let en: String
    let ar: String
    let cls: WeaponClass
    let model: String        // Resources/Models/<model>.lmsh
    var damage: Int          // shield points per hit (party) / drone damage (solo), per pellet for shotguns
    var interval: Double     // seconds between shots
    var mag: Int             // rounds per magazine
    var reload: Double       // seconds
    let pellets: Int
    var spread: Float        // radians, random cone for pellets / hip fire
    var assist: Float        // aim tolerance multiplier
    let style: FireStyle
    var zoom: Double         // view zoom while aiming
    let splash: Float        // metres (solo only)
    var recoil: Float        // kick strength
    let unlockLevel: Int
    let symbol: String
    let sound: String
    let reloadSound: String
    let hold: WeaponHold
    /// Fitted attachments (build 8). Solo applies their stat changes; party keeps fair base stats.
    var attachments: [Attachment] = []
    /// Attachments every copy of this weapon carries (part of its look, not bought).
    var builtIn: [Attachment] = []
    var name: String { L.lang == .ar ? ar : en }
    var isAuto: Bool { style == .auto }
    var isBurst: Bool { style == .burst }
    /// Rounds per trigger pull for burst weapons.
    static let burstCount = 3

    static let all: [Blaster] = [
        Blaster(id: "ar", en: "Falcon AR", ar: "فالكون AR", cls: .rifle, model: "w_ar", damage: 13, interval: 0.11, mag: 30, reload: 1.9,
                pellets: 1, spread: 0.004, assist: 1.0, style: .auto, zoom: 1.35, splash: 0, recoil: 0.55, unlockLevel: 1,
                symbol: "scope", sound: "shot_rifle", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36)),
        Blaster(id: "p9", en: "P9 Vega", ar: "P9 فيغا", cls: .pistol, model: "w_p9", damage: 16, interval: 0.22, mag: 12, reload: 1.3,
                pellets: 1, spread: 0.003, assist: 1.05, style: .single, zoom: 1.25, splash: 0, recoil: 0.7, unlockLevel: 1,
                symbol: "smallcircle.filled.circle", sound: "shot_pistol", reloadSound: "foley_slide", hold: WeaponHold(scale: 0.74, x: 0.074, y: -0.076, z: -0.49)),
        Blaster(id: "smg", en: "Viper SMG", ar: "فايبر SMG", cls: .smg, model: "w_smg", damage: 9, interval: 0.075, mag: 32, reload: 1.6,
                pellets: 1, spread: 0.008, assist: 1.1, style: .auto, zoom: 1.25, splash: 0, recoil: 0.4, unlockLevel: 2,
                symbol: "bolt.horizontal.fill", sound: "shot_smg", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.7, x: 0.085, y: -0.08, z: -0.33)),
        Blaster(id: "shotgun", en: "Breaker 12", ar: "بريكر 12", cls: .shotgun, model: "w_shotgun", damage: 11, interval: 0.85, mag: 6, reload: 2.4,
                pellets: 6, spread: 0.06, assist: 1.3, style: .spread, zoom: 1.2, splash: 0, recoil: 1.4, unlockLevel: 3,
                symbol: "circle.grid.cross.fill", sound: "shot_shotgun", reloadSound: "foley_shell", hold: WeaponHold(scale: 0.55, x: 0.095, y: -0.085, z: -0.37)),
        Blaster(id: "magnum", en: "Thunder .44", ar: "ثاندر 44", cls: .pistol, model: "w_magnum", damage: 34, interval: 0.55, mag: 6, reload: 2.0,
                pellets: 1, spread: 0.003, assist: 0.95, style: .single, zoom: 1.3, splash: 0, recoil: 1.3, unlockLevel: 4,
                symbol: "bolt.circle.fill", sound: "shot_magnum", reloadSound: "foley_close", hold: WeaponHold(scale: 0.72, x: 0.075, y: -0.068, z: -0.52)),
        Blaster(id: "ak", en: "Storm AK", ar: "ستورم AK", cls: .rifle, model: "w_ak", damage: 17, interval: 0.13, mag: 30, reload: 2.1,
                pellets: 1, spread: 0.006, assist: 0.92, style: .auto, zoom: 1.35, splash: 0, recoil: 0.75, unlockLevel: 5,
                symbol: "flame.fill", sound: "shot_ak", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36)),
        Blaster(id: "sniper", en: "Longshot SR", ar: "لونغشوت SR", cls: .sniper, model: "w_sniper", damage: 70, interval: 1.3, mag: 5, reload: 2.6,
                pellets: 1, spread: 0.0, assist: 0.7, style: .single, zoom: 2.6, splash: 0, recoil: 1.6, unlockLevel: 6,
                symbol: "scope", sound: "shot_sniper", reloadSound: "foley_bolt", hold: WeaponHold(scale: 0.5, x: 0.095, y: -0.085, z: -0.37)),
        Blaster(id: "launcher", en: "Nova Launcher", ar: "نوفا لانشر", cls: .launcher, model: "w_launcher", damage: 60, interval: 1.8, mag: 1, reload: 2.6,
                pellets: 1, spread: 0.0, assist: 1.4, style: .charge, zoom: 1.2, splash: 0.7, recoil: 2.0, unlockLevel: 8,
                symbol: "burst.fill", sound: "shot_launcher", reloadSound: "foley_shell", hold: WeaponHold(scale: 0.32, x: 0.11, y: -0.095, z: -0.48)),
        // Build 8: two new variants on existing licensed bodies (new fire behaviour, built-in fittings, own finish)
        Blaster(id: "tempest", en: "Tempest BR", ar: "تيمبست BR", cls: .rifle, model: "w_ar", damage: 15, interval: 0.075, mag: 30, reload: 2.0,
                pellets: 1, spread: 0.003, assist: 1.02, style: .burst, zoom: 1.4, splash: 0, recoil: 0.5, unlockLevel: 3,
                symbol: "dot.squareshape.split.2x2", sound: "shot_rifle", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36),
                builtIn: [.holo]),
        Blaster(id: "lmg", en: "Hailstorm LMG", ar: "هيلستورم LMG", cls: .rifle, model: "w_ak", damage: 14, interval: 0.09, mag: 75, reload: 3.4,
                pellets: 1, spread: 0.011, assist: 1.05, style: .auto, zoom: 1.3, splash: 0, recoil: 0.62, unlockLevel: 7,
                symbol: "square.stack.3d.down.forward.fill", sound: "shot_ak", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36),
                builtIn: [.extMag, .grip]),
    ]
    static func by(_ id: String) -> Blaster { all.first { $0.id == id } ?? all[0] }
    static func exists(_ id: String) -> Bool { all.contains { $0.id == id } }
    /// Fair-play gear: everyone carries the same rifle + pistol.
    static let base = all[0]
    static let sidearm = all[1]
    static var fairCap: Int { max(base.damage, sidearm.damage) }

    /// Upgrade level 1...5 is tune 0...4. Each step adds +6% damage and -6% reload time.
    static let maxTune = 4
    func damage(tune: Int) -> Int { Int((Double(damage) * (1 + 0.06 * Double(min(max(tune, 0), Self.maxTune)))).rounded()) }
    func reload(tune: Int) -> Double { reload * (1 - 0.06 * Double(min(max(tune, 0), Self.maxTune))) }
    static func tuneCost(next: Int) -> Int { [0, 120, 260, 450, 700][min(max(next, 0), maxTune)] }
}

// MARK: - Weapon skins (earned/bought with Sparks only)

struct WeaponSkin: Identifiable, Hashable {
    let id: String
    let en: String
    let ar: String
    let tint: UInt32?        // nil = factory colors
    let metallic: Float
    let roughness: Float
    let glow: UInt32?        // emissive accent
    let price: Int           // Sparks; 0 = free
    let unlockLevel: Int
    /// Build 8: premium finishes come only from a Lumo Shop purchase (StoreKit product id); nil = Sparks.
    var product: String? = nil
    var name: String { L.lang == .ar ? ar : en }
    var color: Color { Color(hex: tint ?? 0x3A3D45) }
    var isPremium: Bool { product != nil }

    static let all: [WeaponSkin] = [
        WeaponSkin(id: "factory", en: "Factory", ar: "الأصلي", tint: nil, metallic: 0, roughness: 0, glow: nil, price: 0, unlockLevel: 1),
        WeaponSkin(id: "desert", en: "Desert", ar: "صحراوي", tint: 0xC2A27A, metallic: 0.2, roughness: 0.6, glow: nil, price: 150, unlockLevel: 1),
        WeaponSkin(id: "arctic", en: "Arctic", ar: "قطبي", tint: 0xE6ECF2, metallic: 0.15, roughness: 0.5, glow: nil, price: 200, unlockLevel: 2),
        WeaponSkin(id: "jungle", en: "Jungle", ar: "غابة", tint: 0x4F6B3A, metallic: 0.2, roughness: 0.65, glow: nil, price: 200, unlockLevel: 3),
        WeaponSkin(id: "crimson", en: "Crimson", ar: "قرمزي", tint: 0xB3202E, metallic: 0.45, roughness: 0.35, glow: nil, price: 300, unlockLevel: 4),
        WeaponSkin(id: "neon", en: "Neon Pulse", ar: "نيون", tint: 0x1B2240, metallic: 0.6, roughness: 0.3, glow: 0x3DF5FF, price: 450, unlockLevel: 5),
        WeaponSkin(id: "obsidian", en: "Obsidian", ar: "أوبسيديان", tint: 0x141418, metallic: 0.9, roughness: 0.15, glow: 0x8A7CFF, price: 600, unlockLevel: 7),
        WeaponSkin(id: "gold", en: "Royal Gold", ar: "ذهبي ملكي", tint: 0xE8B64A, metallic: 1.0, roughness: 0.18, glow: nil, price: 900, unlockLevel: 10),
        // premium (Lumo Shop) — cosmetic only
        WeaponSkin(id: "midnight", en: "Midnight Carbon", ar: "كاربون ليلي", tint: 0x15171C, metallic: 0.7, roughness: 0.24, glow: 0x2A6BFF, price: 0, unlockLevel: 1, product: PurchaseIDs.midnight),
        WeaponSkin(id: "ghost", en: "Ghost Steel", ar: "فولاذ شبحي", tint: 0x9DA6B2, metallic: 1.0, roughness: 0.2, glow: nil, price: 0, unlockLevel: 1, product: PurchaseIDs.midnight),
        WeaponSkin(id: "magma", en: "Magma", ar: "حمم", tint: 0x2A0E08, metallic: 0.5, roughness: 0.4, glow: 0xFF5A1F, price: 0, unlockLevel: 1, product: PurchaseIDs.inferno),
        WeaponSkin(id: "ember", en: "Ember Chrome", ar: "كروم جمري", tint: 0xB8733D, metallic: 1.0, roughness: 0.12, glow: 0xFFB547, price: 0, unlockLevel: 1, product: PurchaseIDs.inferno),
        WeaponSkin(id: "plasma", en: "Plasma", ar: "بلازما", tint: 0x140A2A, metallic: 0.6, roughness: 0.3, glow: 0xB36BFF, price: 0, unlockLevel: 1, product: PurchaseIDs.inferno),
        WeaponSkin(id: "founder", en: "Founder", ar: "المؤسس", tint: 0x0E2A33, metallic: 0.85, roughness: 0.2, glow: 0x3DF5FF, price: 0, unlockLevel: 1, product: PurchaseIDs.founder),
    ]
    static func by(_ id: String) -> WeaponSkin { all.first { $0.id == id } ?? all[0] }
}

// MARK: - Power cores (party, equipped before a match)

enum PowerCore: String, Codable, CaseIterable, Identifiable {
    case coolant, aegis, overcharge, mend, glare
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .coolant: return "arrow.triangle.2.circlepath"
        case .aegis: return "shield.lefthalf.filled"
        case .overcharge: return "bolt.circle.fill"
        case .mend: return "cross.circle.fill"
        case .glare: return "sun.max.fill"
        }
    }
    var name: String {
        switch self {
        case .coolant: return L.lang == .ar ? "تعبئة سريعة" : "Quick Reload"
        case .aegis: return L.lang == .ar ? "حصن" : "Aegis"
        case .overcharge: return L.lang == .ar ? "شحنة زايدة" : "Overcharge"
        case .mend: return L.lang == .ar ? "ترميم" : "Mend"
        case .glare: return L.lang == .ar ? "وهج" : "Glare"
        }
    }
    var detail: String {
        switch self {
        case .coolant: return L.lang == .ar ? "يعبّي المخزن فوراً" : "Instantly refills your magazine"
        case .aegis: return L.lang == .ar ? "٤ ثواني ما ينحسب عليك أي إصابة" : "4 s where hits don't count"
        case .overcharge: return L.lang == .ar ? "الخمس أشعة الجاية +٥٠٪ قوة" : "Next 5 beams +50% power"
        case .mend: return L.lang == .ar ? "يرجّع ٤٠ من الدرع" : "Restores 40 shield"
        case .glare: return L.lang == .ar ? "يوهّج شاشات الخصوم ثانية ونص" : "Glares rivals' screens for 1.5 s"
        }
    }
    var unlockLevel: Int {
        switch self { case .coolant, .mend: return 1; case .aegis: return 2; case .overcharge: return 4; case .glare: return 6 }
    }
}

// MARK: - Modes

enum GameMode: String, Codable, CaseIterable {
    case ffa, teams
    var maxPlayers: Int { self == .ffa ? 4 : 6 }
    var title: String { L.t(self == .ffa ? "lobby.ffa" : "lobby.teams") }
    var subtitle: String { L.t(self == .ffa ? "lobby.ffa.sub" : "lobby.teams.sub") }
}

struct MatchRules: Codable, Equatable {
    var mode: GameMode = .ffa
    var fairPlay: Bool = false
    var timeLimit: Int = 300      // seconds
    var teamTarget: Int = 10      // tags to win in teams
    var startShield: Int = 100
    var recoverSeconds: Double = 5
}

/// What every phone knows about a player in the lobby and match.
struct PlayerCard: Codable, Equatable, Identifiable, Hashable {
    var id: String            // stable player id (UUID string)
    var name: String
    var colorID: String
    var blasterID: String
    var tune: Int
    var cores: [PowerCore]
    var team: Int             // 0 or 1 (teams), ignored in FFA
    var arSession: String?    // ARSession.identifier, to match participant anchors
    var isHost: Bool
    var secondaryID: String? = nil
    var skinID: String? = nil
    var ready: Bool? = nil
    var color: BeamColor { BeamColor.by(colorID) }
    var blaster: Blaster { Blaster.by(blasterID) }
}

enum RoomCode {
    static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
    static func make<G: RandomNumberGenerator>(using g: inout G) -> String {
        String((0..<4).map { _ in letters.randomElement(using: &g)! })
    }
    static func make() -> String { var g = SystemRandomNumberGenerator(); return make(using: &g) }
    static func isValid(_ s: String) -> Bool {
        s.count == 4 && s.allSatisfy { letters.contains($0) }
    }
    static func normalize(_ s: String) -> String {
        String(s.uppercased().filter { letters.contains($0) }.prefix(4))
    }
}
