import Foundation
import SwiftUI

// MARK: - Colors

struct BeamColor: Identifiable, Codable, Hashable {
    let id: String
    let en: String
    let ar: String
    let hex: UInt32
    /// Build 19: Pro tracer (App Store product); nil = earned with Sparks.
    var product: String? = nil
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    var isPro: Bool { product != nil }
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
        BeamColor(id: "lapis", en: "Lapis", ar: "لازورد", hex: 0x3D6BFF),
        BeamColor(id: "ember", en: "Ember", ar: "جمر", hex: 0xFF6A2B),
        BeamColor(id: "date", en: "Date Palm", ar: "تمر", hex: 0xC98B3C),
        BeamColor(id: "pearl", en: "Pearl", ar: "لؤلؤ", hex: 0xEDE6FF),
    ]
    static let starter: Set<String> = ["cyan", "magenta", "lime", "amber"]
    static func by(_ id: String) -> BeamColor { all.first { $0.id == id } ?? ProCatalog.tracers.first { $0.id == id } ?? all[0] }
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

// MARK: - Gear (build 25: original sci-fi energy gear, shots are light beams; no real-world firearms)

enum FireStyle: String, Codable { case single, auto, charge, spread, burst }

enum WeaponClass: String, Codable, CaseIterable {
    case pistol, smg, rifle, shotgun, sniper, launcher
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .pistol: return ar ? "باعث يدوي" : L.tr("Hand emitter")
        case .smg: return ar ? "مكرّر التدفّق" : L.tr("Flux repeater")
        case .rifle: return ar ? "كاربين النبض" : L.tr("Pulse carbine")
        case .shotgun: return ar ? "باعث التشتّت" : L.tr("Scatter emitter")
        case .sniper: return ar ? "رمح الضوء" : L.tr("Light lance")
        case .launcher: return ar ? "مدفع النوفا" : L.tr("Nova cannon")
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
    /// Build 27: the weapon's archetype (how it fires, sounds and feels).
    var arch: Archetype27 = .blaster
    var name: String { L.lang == .ar ? ar : en }
    var isAuto: Bool { style == .auto }
    var isBurst: Bool { style == .burst }
    /// Rounds per trigger pull for burst weapons.
    static let burstCount = 3

    /// Build 28: the 14 build-27 weapons plus 12 new ones (Arsenal28.extra), every one its own shape.
    static let all: [Blaster] = core27 + Arsenal28.extra
    static let core27: [Blaster] = [
        // Build 27 Babylon arsenal: 14 archetypes (ids kept so saves, upgrades and loadouts carry over)
        Blaster(id: "ar", en: "Marduk Storm", ar: "عاصفة مردوخ", cls: .rifle, model: "w_ar", damage: 13, interval: 0.11, mag: 30, reload: 1.9,
                pellets: 1, spread: 0.005, assist: 1.0, style: .auto, zoom: 1.35, splash: 0, recoil: 0.55, unlockLevel: 1,
                symbol: "bolt.horizontal.fill", sound: "shot_rifle", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .heavyBlaster),
        Blaster(id: "p9", en: "Nabu Spark", ar: "شرارة نابو", cls: .pistol, model: "w_p9", damage: 16, interval: 0.2, mag: 14, reload: 1.2,
                pellets: 1, spread: 0.003, assist: 1.05, style: .single, zoom: 1.25, splash: 0, recoil: 0.6, unlockLevel: 1,
                symbol: "bolt.fill", sound: "shot_pistol", reloadSound: "foley_slide", hold: WeaponHold(scale: 0.74, x: 0.074, y: -0.076, z: -0.49), arch: .blaster),
        Blaster(id: "smg", en: "Euphrates Stream", ar: "تيار الفرات", cls: .smg, model: "w_smg", damage: 5, interval: 0.05, mag: 80, reload: 2.0,
                pellets: 1, spread: 0.002, assist: 1.15, style: .auto, zoom: 1.2, splash: 0, recoil: 0.15, unlockLevel: 3,
                symbol: "water.waves", sound: "shot_smg", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.7, x: 0.085, y: -0.08, z: -0.33), arch: .beam),
        Blaster(id: "shotgun", en: "Gilgamesh Fist", ar: "قبضة كلكامش", cls: .shotgun, model: "w_shotgun", damage: 10, interval: 0.8, mag: 6, reload: 2.2,
                pellets: 7, spread: 0.07, assist: 1.3, style: .spread, zoom: 1.15, splash: 0, recoil: 1.3, unlockLevel: 5,
                symbol: "hand.raised.fill", sound: "shot_shotgun", reloadSound: "foley_shell", hold: WeaponHold(scale: 0.55, x: 0.095, y: -0.085, z: -0.37), arch: .gauntlet),
        Blaster(id: "magnum", en: "Crescent of Sin", ar: "هلال سين", cls: .pistol, model: "w_magnum", damage: 30, interval: 0.6, mag: 6, reload: 1.8,
                pellets: 1, spread: 0.002, assist: 1.1, style: .single, zoom: 1.25, splash: 0, recoil: 1.0, unlockLevel: 7,
                symbol: "moon.fill", sound: "shot_magnum", reloadSound: "foley_close", hold: WeaponHold(scale: 0.72, x: 0.075, y: -0.068, z: -0.52), arch: .disc),
        Blaster(id: "ak", en: "Lamassu Swarm", ar: "سرب لاماسو", cls: .launcher, model: "w_ak", damage: 22, interval: 1.4, mag: 4, reload: 2.4,
                pellets: 1, spread: 0.0, assist: 1.3, style: .single, zoom: 1.2, splash: 0.35, recoil: 1.4, unlockLevel: 9,
                symbol: "paperplane.fill", sound: "shot_ak", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .smart),
        Blaster(id: "sniper", en: "Shamash Ray", ar: "شعاع شمش", cls: .sniper, model: "w_sniper", damage: 75, interval: 1.1, mag: 5, reload: 2.4,
                pellets: 1, spread: 0.0, assist: 0.75, style: .charge, zoom: 2.4, splash: 0, recoil: 1.6, unlockLevel: 12,
                symbol: "sun.max.fill", sound: "shot_sniper", reloadSound: "foley_bolt", hold: WeaponHold(scale: 0.5, x: 0.095, y: -0.085, z: -0.37), arch: .railgun),
        Blaster(id: "launcher", en: "Nergal Furnace", ar: "أتون نركال", cls: .launcher, model: "w_launcher", damage: 55, interval: 1.5, mag: 3, reload: 2.6,
                pellets: 1, spread: 0.0, assist: 1.4, style: .single, zoom: 1.2, splash: 0.9, recoil: 1.8, unlockLevel: 16,
                symbol: "flame.fill", sound: "shot_launcher", reloadSound: "foley_shell", hold: WeaponHold(scale: 0.32, x: 0.11, y: -0.095, z: -0.48), arch: .plasma),
        Blaster(id: "tempest", en: "Ishtar Bow", ar: "قوس عشتار", cls: .sniper, model: "w_ar", damage: 60, interval: 0.9, mag: 8, reload: 1.6,
                pellets: 1, spread: 0.0, assist: 0.9, style: .charge, zoom: 1.6, splash: 0, recoil: 0.8, unlockLevel: 6,
                symbol: "star.fill", sound: "shot_bow", reloadSound: "foley_draw", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .bow),
        Blaster(id: "lmg", en: "Enki Frost", ar: "صقيع إنكي", cls: .smg, model: "w_ak", damage: 7, interval: 0.07, mag: 60, reload: 2.6,
                pellets: 1, spread: 0.004, assist: 1.1, style: .auto, zoom: 1.25, splash: 0, recoil: 0.2, unlockLevel: 14,
                symbol: "snowflake", sound: "shot_cryo", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .cryo),
        Blaster(id: "blade", en: "Enlil Edge", ar: "نصل إنليل", cls: .shotgun, model: "w_p9", damage: 38, interval: 0.5, mag: 12, reload: 0.8,
                pellets: 1, spread: 0.0, assist: 1.6, style: .single, zoom: 1.1, splash: 0, recoil: 0.5, unlockLevel: 4,
                symbol: "wind", sound: "shot_blade", reloadSound: "foley_draw", hold: WeaponHold(scale: 0.74, x: 0.074, y: -0.076, z: -0.49), arch: .blade),
        Blaster(id: "stun", en: "Ninurta Pulse", ar: "نبض ننورتا", cls: .pistol, model: "w_p9", damage: 12, interval: 0.3, mag: 10, reload: 1.4,
                pellets: 1, spread: 0.003, assist: 1.1, style: .single, zoom: 1.25, splash: 0, recoil: 0.5, unlockLevel: 8,
                symbol: "bolt.circle.fill", sound: "shot_stun", reloadSound: "foley_slide", hold: WeaponHold(scale: 0.74, x: 0.074, y: -0.076, z: -0.49), arch: .stun),
        Blaster(id: "maul", en: "Adad Thunder", ar: "مطرقة أدد", cls: .launcher, model: "w_magnum", damage: 45, interval: 1.1, mag: 1, reload: 1.0,
                pellets: 1, spread: 0.0, assist: 1.4, style: .single, zoom: 1.15, splash: 0, recoil: 1.2, unlockLevel: 11,
                symbol: "hammer.fill", sound: "shot_maul", reloadSound: "foley_close", hold: WeaponHold(scale: 0.72, x: 0.075, y: -0.068, z: -0.52), arch: .maul),
        Blaster(id: "gravity", en: "Ereshkigal Grip", ar: "قبضة إريشكيكال", cls: .launcher, model: "w_shotgun", damage: 24, interval: 1.2, mag: 4, reload: 2.2,
                pellets: 1, spread: 0.0, assist: 1.3, style: .single, zoom: 1.15, splash: 1.6, recoil: 1.0, unlockLevel: 18,
                symbol: "tornado", sound: "shot_gravity", reloadSound: "foley_charge", hold: WeaponHold(scale: 0.55, x: 0.095, y: -0.085, z: -0.37), arch: .gravity),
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
    static func tuneCost(next: Int) -> Int { [0, 250, 550, 950, 1500][min(max(next, 0), maxTune)] }
}

// MARK: - Weapon skins (earned/bought with Sparks only)

/// Build 9: every skin is a different material pattern drawn in object space by a RealityKit surface shader
/// (not a colour tint). The raw value is the shader's pattern index.
enum SkinPattern: Int, CaseIterable {
    case solid = 0, glazedBrick, mosaic, spiral, anodised, scales, goldInlay, cuneiform, gradient, reedCamo, palmCamo, neonFlow, carbon, damascus
    // build 19: animated Pro finishes (14-23) and three new static free patterns (24-26)
    case proComet, proCryo, proHive, proLance, proNova, proPrism, proBreaker, proSingularity, proWeaver, proNeedle
    case zigzag, tigerStripe, honeycomb
    var animated: Bool { self == .neonFlow || isPro }
    var isPro: Bool { rawValue >= SkinPattern.proComet.rawValue && rawValue <= SkinPattern.proNeedle.rawValue }
}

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
    /// Build 9: procedural pattern (see SkinShader.metal) and its second / third colours.
    var pattern: SkinPattern = .solid
    var colorB: UInt32 = 0
    var colorC: UInt32 = 0
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    var color: Color { Color(hex: tint ?? 0x3A3D45) }
    var isPremium: Bool { product != nil }

    static let all: [WeaponSkin] = [
        WeaponSkin(id: "factory", en: "Factory", ar: "الأصلي", tint: nil, metallic: 0, roughness: 0, glow: nil, price: 0, unlockLevel: 1),
        WeaponSkin(id: "desert", en: "Sumer Clay", ar: "سومر", tint: 0xB0784A, metallic: 0.05, roughness: 0.8, glow: nil, price: 300, unlockLevel: 2,
                   pattern: .cuneiform, colorB: 0x6E4426, colorC: 0xD9A877),
        WeaponSkin(id: "arctic", en: "Tigris", ar: "دجلة", tint: 0x0E5A7A, metallic: 0.6, roughness: 0.3, glow: nil, price: 450, unlockLevel: 4,
                   pattern: .gradient, colorB: 0x2CE0C8, colorC: 0x0A1E3A),
        WeaponSkin(id: "jungle", en: "Marshes", ar: "أهوار", tint: 0x3E5A2C, metallic: 0.1, roughness: 0.75, glow: nil, price: 500, unlockLevel: 6,
                   pattern: .reedCamo, colorB: 0x8A8A4A, colorC: 0x1E2A16),
        WeaponSkin(id: "crimson", en: "Basra Palms", ar: "نخيل البصرة", tint: 0x5C4A2A, metallic: 0.15, roughness: 0.65, glow: nil, price: 700, unlockLevel: 8,
                   pattern: .palmCamo, colorB: 0x2F4A1E, colorC: 0xC9A45C),
        WeaponSkin(id: "neon", en: "Euphrates Glow", ar: "الفرات", tint: 0x0B1030, metallic: 0.6, roughness: 0.3, glow: 0x2CE0C8, price: 1000, unlockLevel: 10,
                   pattern: .neonFlow, colorB: 0x2CE0C8, colorC: 0x1D3A9E),
        WeaponSkin(id: "obsidian", en: "Baghdad Night Carbon", ar: "ليل بغداد", tint: 0x121318, metallic: 0.3, roughness: 0.35, glow: nil, price: 1400, unlockLevel: 14,
                   pattern: .carbon, colorB: 0x2A2C34, colorC: 0x07080B),
        WeaponSkin(id: "gold", en: "Mosul Gold", ar: "ذهب الموصل", tint: 0xD9A441, metallic: 1.0, roughness: 0.22, glow: nil, price: 2200, unlockLevel: 20,
                   pattern: .damascus, colorB: 0x8C5E1A, colorC: 0xFFE2A0),
        // build 19: three more free finishes (static patterns)
        WeaponSkin(id: "assyria", en: "Assyrian Zigzag", ar: "زكزاك آشوري", tint: 0x6E2A1E, metallic: 0.2, roughness: 0.55, glow: nil, price: 900, unlockLevel: 11,
                   pattern: .zigzag, colorB: 0xE2B04A, colorC: 0x1D2A5C),
        WeaponSkin(id: "tiger", en: "Hamrin Tiger", ar: "نمر حمرين", tint: 0xD98A2B, metallic: 0.1, roughness: 0.6, glow: nil, price: 1200, unlockLevel: 13,
                   pattern: .tigerStripe, colorB: 0x1A1208, colorC: 0xF2D9A0),
        WeaponSkin(id: "honey", en: "Hive Honey", ar: "عسل الخلية", tint: 0x8C5E1A, metallic: 0.5, roughness: 0.35, glow: nil, price: 1700, unlockLevel: 17,
                   pattern: .honeycomb, colorB: 0xFFD04A, colorC: 0x2A1A06),
        // premium (Lumo Shop) — cosmetic only
        WeaponSkin(id: "midnight", en: "Babylon Lapis", ar: "بابل", tint: 0x1D3A9E, metallic: 0.2, roughness: 0.18, glow: nil, price: 0, unlockLevel: 1, product: PurchaseIDs.midnight,
                   pattern: .glazedBrick, colorB: 0xE2B04A, colorC: 0x0F1F5C),
        WeaponSkin(id: "ghost", en: "Ur Mosaic", ar: "أور", tint: 0x23408F, metallic: 0.3, roughness: 0.3, glow: nil, price: 0, unlockLevel: 1, product: PurchaseIDs.midnight,
                   pattern: .mosaic, colorB: 0xF2EAD8, colorC: 0xB3542E),
        WeaponSkin(id: "magma", en: "Samarra Spiral", ar: "سامراء", tint: 0xC08A52, metallic: 0.25, roughness: 0.5, glow: nil, price: 0, unlockLevel: 1, product: PurchaseIDs.inferno,
                   pattern: .spiral, colorB: 0x6B3E1E, colorC: 0xF0D2A0),
        WeaponSkin(id: "ember", en: "Ishtar Anodised", ar: "عشتار", tint: 0x2A4FD0, metallic: 1.0, roughness: 0.28, glow: nil, price: 0, unlockLevel: 1, product: PurchaseIDs.inferno,
                   pattern: .anodised, colorB: 0x6A8BFF, colorC: 0x10204F),
        WeaponSkin(id: "plasma", en: "Mushhushshu Scales", ar: "تنين بابل", tint: 0x18306E, metallic: 0.7, roughness: 0.25, glow: 0xE2B04A, price: 0, unlockLevel: 1, product: PurchaseIDs.inferno,
                   pattern: .scales, colorB: 0xE2B04A, colorC: 0x0A1430),
        WeaponSkin(id: "founder", en: "Lamassu Founder", ar: "لاماسو المؤسس", tint: 0x0D0E14, metallic: 0.9, roughness: 0.2, glow: 0xE2B04A, price: 0, unlockLevel: 1, product: PurchaseIDs.founder,
                   pattern: .goldInlay, colorB: 0xE2B04A, colorC: 0x1D3A9E),
    ]
    /// Free + Babylon Shop finishes, then the ten animated Pro set finishes.
    static let catalogue: [WeaponSkin] = all + ProCatalog.finishes
    var isPro: Bool { id.hasPrefix("pro_") }
    static func by(_ id: String) -> WeaponSkin { catalogue.first { $0.id == id } ?? all[0] }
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
        case .coolant: return L.lang == .ar ? "شحن سريع" : L.tr("Quick Recharge")
        case .aegis: return L.lang == .ar ? "حصن" : L.tr("Aegis")
        case .overcharge: return L.lang == .ar ? "شحنة زايدة" : L.tr("Overcharge")
        case .mend: return L.lang == .ar ? "ترميم" : L.tr("Mend")
        case .glare: return L.lang == .ar ? "وهج" : L.tr("Glare")
        }
    }
    var detail: String {
        switch self {
        case .coolant: return L.lang == .ar ? "يشحن خلية الطاقة فوراً" : L.tr("Instantly recharges your power cell")
        case .aegis: return L.lang == .ar ? "4 ثواني ما ينحسب عليك أي إصابة" : L.tr("4 s where hits don't count")
        case .overcharge: return L.lang == .ar ? "الخمس أشعة الجاية +50٪ قوة" : L.tr("Next 5 beams +50% power")
        case .mend: return L.lang == .ar ? "يرجّع 40 من الدرع" : L.tr("Restores 40 shield")
        case .glare: return L.lang == .ar ? "يوهّج شاشات الخصوم ثانية ونص" : L.tr("Glares rivals' screens for 1.5 s")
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
    /// Build 18: Teams respawn after `recoverSeconds` (true, the old rule) or are knocked out for the round (false =
    /// team elimination, the squad default from build 18).
    var respawn: Bool = true
}

extension MatchRules {
    /// Build 18 squad rules (same structure as the big same-room laser-tag games): 500 HP each, FFA last one
    /// standing, Teams = team elimination (the host can switch respawn on in the lobby).
    static let squadHP = 500
    static func squad(_ mode: GameMode) -> MatchRules {
        MatchRules(mode: mode, fairPlay: false, timeLimit: 300, teamTarget: 10, startShield: squadHP, recoverSeconds: 5, respawn: false)
    }
    /// Damage points per weapon point: weapons are tuned for 100 HP, squads play at 500.
    var damageScale: Int { max(1, startShield / 100) }

    // Tolerant decoding (an extension keeps the memberwise init): a key missing from an older peer gets its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        mode = (try? c.decodeIfPresent(GameMode.self, forKey: .mode)) ?? .ffa
        fairPlay = (try? c.decodeIfPresent(Bool.self, forKey: .fairPlay)) ?? false
        timeLimit = (try? c.decodeIfPresent(Int.self, forKey: .timeLimit)) ?? 300
        teamTarget = (try? c.decodeIfPresent(Int.self, forKey: .teamTarget)) ?? 10
        startShield = min(1000, max(50, (try? c.decodeIfPresent(Int.self, forKey: .startShield)) ?? 100))
        recoverSeconds = (try? c.decodeIfPresent(Double.self, forKey: .recoverSeconds)) ?? 5
        respawn = (try? c.decodeIfPresent(Bool.self, forKey: .respawn)) ?? true
    }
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
    /// Build 21: card looks other players see (optional, older phones simply leave them out).
    var frameID: String? = nil
    var bgID: String? = nil
    var avatarID: String? = nil
    /// Build 24: name colour tier and PRO badge (older phones leave them out; clamped on receipt).
    var tier: Int? = nil
    var pro: Bool? = nil
    var nameTier: NameTier { NameTier.clamp(tier) }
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
