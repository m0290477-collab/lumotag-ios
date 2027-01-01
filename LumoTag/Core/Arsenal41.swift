import Foundation

// MARK: - Build 41 arsenal (owner 20:39-20:40 PST, items 15 / 15b)

/// How a weapon fires. Every class is a sci-fi laser with its own feel; the Arena and Galaxy Play read it.
enum FireClass41: String, CaseIterable {
    /// One shot per tap (pistol).
    case semi
    /// Three-shot bursts while FIRE is held (rifle).
    case burst
    /// Full auto while FIRE is held (SMG, dual pistols, heavy plasma, arc gun, cannon).
    case auto
    /// Laser minigun: spins up, then sprays with spread; heat instead of cells.
    case spray
    /// Scatter blast: several pellets in a cone.
    case scatter
    /// Charge beam: hold to charge, release to fire (more damage the longer it charged).
    case charge
    /// Continuous beam stream (very fast ticks of low damage, heats up).
    case stream
    /// Sniper: one shot per tap, scope.
    case sniper
    /// Orb launcher: a slow energy orb that bursts on impact (big splash).
    case launcher
    /// Homing mini-missiles: lock on the nearest enemy near the crosshair.
    case homing

    static func of(_ w: Weapon) -> FireClass41 { of(Tiers.base(w.id)) }
    static func of(_ base: String) -> FireClass41 {
        switch base {
        case "vex": return .semi
        case "storm": return .burst
        case "lance": return .sniper
        case "minigun": return .spray
        case "scatter": return .scatter
        case "charge": return .charge
        case "stream": return .stream
        case "orb": return .launcher
        case "homing": return .homing
        default: return .auto
        }
    }
    /// Holding FIRE keeps shooting (semi / sniper / charge fire once per press).
    var holdRepeats: Bool {
        switch self {
        case .semi, .sniper, .charge: return false
        default: return true
        }
    }
    var title: String {
        switch self {
        case .semi: return T("Semi-auto", "نصف آلي")
        case .burst: return T("3-shot burst", "رشقة ٣ طلقات")
        case .auto: return T("Full auto", "آلي كامل")
        case .spray: return T("Spin-up spray · heat", "رشّ بعد الدوران · حرارة")
        case .scatter: return T("Scatter blast", "انفجار متشظي")
        case .charge: return T("Hold to charge", "اضغط مطوّل للشحن")
        case .stream: return T("Continuous beam", "شعاع متواصل")
        case .sniper: return T("Sniper · one per tap", "قناص · طلقة لكل ضغطة")
        case .launcher: return T("Energy orb · big splash", "كرة طاقة · انفجار واسع")
        case .homing: return T("Homing mini-missiles", "صواريخ صغيرة موجّهة")
        }
    }
}

enum Arsenal41 {
    /// The new weapons' ids (their 3D model and pictures use a base set with a new finish and their own add-on parts).
    static let newIDs = ["minigun", "scatter", "charge", "stream", "orb", "homing"]
    /// Model / picture base of a new weapon.
    static func modelBase(_ base: String) -> String {
        switch base {
        case "minigun": return "warden"
        case "scatter": return "cannon"
        case "charge": return "lance"
        case "stream": return "arc"
        case "orb": return "storm"
        case "homing": return "smg"
        default: return base
        }
    }
    /// Hue turn (degrees) of the new weapons' pictures so they read as their own guns.
    static func hue(_ base: String) -> Int {
        switch base {
        case "minigun": return 150
        case "scatter": return 200
        case "charge": return 250
        case "stream": return 100
        case "orb": return 300
        case "homing": return 40
        default: return 0
        }
    }

    /// Scatter: pellets per blast and the cone (degrees).
    static let pellets = 7
    static let scatterCone: Float = 4.5
    /// Minigun: seconds to spin up fully, the slowest rate while spinning (x interval) and spray (degrees).
    static let spinUp: Double = 0.6
    static let spinSlow: Double = 3.0
    static let spray: Float = 1.6
    /// Charge beam: seconds to full charge, damage at no / full charge (x the weapon's damage).
    static let chargeTime: Double = 1.0
    static let chargeMin: Double = 0.35
    static let chargeMax: Double = 2.2
    /// Homing lock cone (degrees).
    static let homingCone: Float = 9
    /// Orb launcher splash radius (m).
    static let orbSplash: Float = 1.5

    /// Seconds between shots of the minigun at a spin of 0...1.
    static func sprayInterval(_ w: Weapon, spin: Double) -> Double {
        let s = max(0, min(1, spin))
        return w.interval * (spinSlow - (spinSlow - 1) * s)
    }
    /// Damage multiplier of a charge beam held for `held` seconds.
    static func chargeK(_ held: Double) -> Double {
        let k = max(0, min(1, held / chargeTime))
        return chargeMin + (chargeMax - chargeMin) * k
    }
    /// Damage per second at full rate (balance check; scatter counts every pellet, charge a full charge).
    static func dps(_ w: Weapon) -> Double {
        let c = FireClass41.of(w)
        switch c {
        case .scatter: return Double(w.damage * pellets) / w.interval
        case .charge: return Double(w.damage) * chargeMax / (w.interval + chargeTime)
        case .burst: return Double(w.damage) * 3 / (w.interval * 3 + burstRest)
        default: return Double(w.damage) / w.interval
        }
    }
    /// Pause after a 3-shot burst (s).
    static let burstRest: Double = 0.3

    /// Galaxy Play (rail shooter, always full auto): damage and extra hit radius of one shot for each class.
    static func galaxyDamage(_ w: Weapon) -> Int {
        switch FireClass41.of(w) {
        case .scatter: return w.damage * pellets * 2 / 3
        case .charge: return Int(Double(w.damage) * 1.6)
        default: return w.damage
        }
    }
    static func galaxyRadius(_ w: Weapon) -> Float {
        switch FireClass41.of(w) {
        case .scatter: return 1.2
        case .homing: return 1.6
        case .launcher: return 1.0
        default: return 0
        }
    }

    /// The six new laser weapons (tier 0; the store makes the Special ... Mythic versions like every other weapon).
    static let weapons: [Weapon] = [
        Weapon(id: "minigun", nameEN: "PULSE STORM MINIGUN", nameAR: "رشاش عاصفة النبض", rarity: .epic, damage: 11, interval: 0.07, magazine: 90, reload: 1.1, overheats: true,
               range: 55, price: 9_500, defaultSkin: "obsidian", sound: "shot_minigun", style: .rapid, beam: [0.35, 1.0, 0.85], kick: 0.35, zoom: 1.5,
               descEN: "A six-barrel laser minigun. It spins up, then sprays about 14 bolts a second. Heat instead of cells.",
               descAR: "رشاش ليزر بست سبطانات. يدور أول شي وبعدين يرش حوالي ١٤ طلقة بالثانية. حرارة بدل الخلايا."),
        Weapon(id: "scatter", nameEN: "SCATTER LASER", nameAR: "الليزر المتشظي", rarity: .rare, damage: 16, interval: 0.75, magazine: 6, reload: 1.1, overheats: false,
               range: 28, price: 4_500, defaultSkin: "crimson", sound: "shot_scatter", style: .bolt, beam: [1.0, 0.55, 0.25], kick: 1.5, zoom: 1.5,
               descEN: "Seven laser pellets in a wide cone. Devastating up close, weak far away.",
               descAR: "سبع كريات ليزر بمخروط عريض. مدمّر من قريب وضعيف من بعيد."),
        Weapon(id: "charge", nameEN: "CHARGE BEAM", nameAR: "شعاع الشحن", rarity: .epic, damage: 60, interval: 0.35, magazine: 8, reload: 1.1, overheats: false,
               range: 90, price: 8_500, defaultSkin: "ivory", sound: "shot_charge", style: .rail, beam: [0.8, 0.45, 1.0], kick: 1.4, zoom: 2.0,
               descEN: "Hold FIRE to charge, let go to fire. A full charge hits more than twice as hard.",
               descAR: "اضغط مطوّل على الرمي حتى تشحن وفلّت حتى ترمي. الشحنة الكاملة تضرب أكثر من الضعف."),
        Weapon(id: "stream", nameEN: "PHOTON STREAM", nameAR: "تيار الفوتون", rarity: .epic, damage: 7, interval: 0.06, magazine: 70, reload: 1.1, overheats: true,
               range: 40, price: 8_000, defaultSkin: "violet", sound: "shot_stream", style: .pulse, beam: [0.5, 0.9, 1.0], kick: 0.15, zoom: 1.5,
               descEN: "A continuous photon beam. Keep it on the target; it heats up while it burns.",
               descAR: "شعاع فوتون متواصل. خلّيه على الهدف؛ يسخن وهو يحرق."),
        Weapon(id: "orb", nameEN: "ORB LAUNCHER", nameAR: "قاذف الكرات", rarity: .legendary, damage: 95, interval: 1.0, magazine: 4, reload: 1.1, overheats: false,
               range: 60, price: 14_000, defaultSkin: "solar", sound: "shot_orb", style: .cannon, beam: [1.0, 0.3, 0.95], kick: 1.7, zoom: 1.5,
               descEN: "Lobs an energy orb that bursts on impact and hurts everything within 1.5 m.",
               descAR: "يقذف كرة طاقة تنفجر لما تصيب وتضر كل شي بمسافة متر ونص."),
        Weapon(id: "homing", nameEN: "HOMING SWARM", nameAR: "سرب الصواريخ الموجّهة", rarity: .legendary, damage: 38, interval: 0.32, magazine: 12, reload: 1.1, overheats: false,
               range: 70, price: 16_000, defaultSkin: "factory", sound: "shot_homing", style: .bolt, beam: [1.0, 0.85, 0.35], kick: 0.9, zoom: 1.6,
               descEN: "Mini laser missiles that lock on to the nearest enemy near your crosshair.",
               descAR: "صواريخ ليزر صغيرة تقفل على أقرب عدو قريب من التصويب."),
    ]
}
