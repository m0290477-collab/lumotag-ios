import Foundation
import SwiftUI

enum Rarity: String, Codable, CaseIterable, Comparable {
    case common, rare, epic, legendary, mythic
    var title: String {
        switch self {
        // build 39 tiers (owner 15:49 PST): Normal < Special < Pro < Legendary < Mythic, each with its own colour
        case .common: return T("NORMAL", "عادي")
        case .rare: return T("SPECIAL", "خاص")
        case .epic: return T("PRO", "برو")
        case .legendary: return T("LEGENDARY", "أسطوري")
        case .mythic: return T("MYTHIC", "خرافي")
        }
    }
    var color: Color {
        switch self {
        case .common: return Color(hex: 0x9FB3BF)
        case .rare: return Color(hex: 0x4FD36A)
        case .epic: return Color(hex: 0x3F9EFF)
        case .legendary: return Color(hex: 0xFFB43C)
        case .mythic: return Color(hex: 0xFF4F7A)
        }
    }
    var rank: Int { Rarity.allCases.firstIndex(of: self) ?? 0 }
    static func < (a: Rarity, b: Rarity) -> Bool { a.rank < b.rank }
    /// Sparks price in the store for a cosmetic of this rarity. Build 38 economy (owner 12:12 PST: 300k Sparks bought the
    /// whole store): the full store now costs many times the biggest pack; Mythic is crate / event only (never sold).
    var price: Int { [300, 900, 2_500, 6_000, 15_000][rank] }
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
    /// The 3D model / picture set (every weapon has its own since build 38; build-39 tier variants "storm@2" use their base).
    var model: String { Arsenal41.modelBase(Tiers.base(id)) }
    /// Build 39 tier 0 (Normal) ... 4 (Mythic).
    var tier: Int { Tiers.tier(id) }
    var name: String { T(nameEN, nameAR) }
    var desc: String { T(descEN, descAR) }
    /// Display stats 0...100 (Armory bars).
    var power: Int { min(100, Int((Double(damage) / 1.5).rounded())) }
    var speed: Int { max(5, min(100, Int((100 - (interval - 0.07) / 1.03 * 95).rounded()))) }
    /// Shots per second while FIRE is held.
    var fireRate: Double { 1 / interval }
    /// Light aim help cone in degrees (only used when Settings > Controls > Aim help is on; off by default in build 38).
    var assist: Float { style == .rail ? 0.8 : 1.6 }
    var maxDistance: Float { 12 + Float(range) * 0.1 }   // build 39: drones fly at 6-12 m
    /// Splash radius (m) for the cannon, chain jumps for the arc gun.
    var splash: Float { FireClass41.of(self) == .launcher ? Arsenal41.orbSplash : (style == .cannon ? 0.9 : 0) }
    var chains: Int { style == .arc ? 2 : 0 }
    var scoped: Bool { zoom >= 3 }
    var beamColor: Color { Color(.sRGB, red: Double(beam.x), green: Double(beam.y), blue: Double(beam.z), opacity: 1) }
    var styleName: String {
        // build 41: the new fire classes name themselves
        if Arsenal41.newIDs.contains(Tiers.base(id)) { return FireClass41.of(self).title }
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
               range: 45, price: 3_000, defaultSkin: "factory", sound: "shot_pulse", style: .rapid, beam: [1.0, 0.85, 0.2], kick: 0.45, zoom: 1.5,
               descEN: "A stream of golden needles. Highest fire rate; it heats up fast, so fire in bursts.", descAR: "سيل إبر ذهبية. أسرع رمي؛ يسخن بسرعة فارمي على دفعات."),
        Weapon(id: "duals", nameEN: "DUAL LASER PISTOLS", nameAR: "مسدسات الليزر المزدوجة", rarity: .rare, damage: 26, interval: 0.12, magazine: 32, reload: 1.0, overheats: false,
               range: 48, price: 4_000, defaultSkin: "violet", sound: "shot_duals", style: .dual, beam: [1.0, 0.3, 0.8], kick: 0.6, zoom: 1.5,
               descEN: "One pistol in each hand, firing in turn. Fast and agile, best up close.", descAR: "مسدس بكل إيد يرمون بالتناوب. سريع وخفيف، أحسن شي من قريب."),
        Weapon(id: "storm", nameEN: "RED ENERGY RIFLE", nameAR: "بندقية الطاقة الحمراء", rarity: .rare, damage: 40, interval: 0.15, magazine: 30, reload: 1.1, overheats: false,
               range: 70, price: 2_500, defaultSkin: "factory", sound: "shot_rifle", style: .pulse, beam: [1.0, 0.2, 0.15], kick: 1.0, zoom: 1.8,
               descEN: "Crimson assault rifle with a holo sight. Steady pulses that reach far.", descAR: "بندقية قرمزية بمنظار هولوغرامي. نبضات ثابتة توصل بعيد."),
        Weapon(id: "arc", nameEN: "ELECTRIC ENERGY GUN", nameAR: "سلاح الطاقة الكهربائي", rarity: .epic, damage: 30, interval: 0.3, magazine: 20, reload: 1.1, overheats: true,
               range: 60, price: 9_000, defaultSkin: "violet", sound: "shot_arc", style: .arc, beam: [0.55, 0.5, 1.0], kick: 0.9, zoom: 1.6,
               descEN: "Tesla emitter: every hit arcs on to two more drones nearby.", descAR: "باعث تسلا: كل إصابة ينط برقها لدرونين قريبين."),
        Weapon(id: "lance", nameEN: "ADVANCED SNIPER LASER", nameAR: "قناص الليزر المتطور", rarity: .epic, damage: 110, interval: 0.9, magazine: 6, reload: 1.1, overheats: false,
               range: 98, price: 7_000, defaultSkin: "ivory", sound: "shot_lance", style: .rail, beam: [0.7, 1.0, 1.0], kick: 1.6, zoom: 4.0,
               descEN: "Charged rail with a 4x scope. One shot takes down a scout drone.", descAR: "سكة مشحونة بمنظار ٤x. طلقة وحدة تطيّح درون الاستطلاع."),
        Weapon(id: "cannon", nameEN: "GREEN LASER CANNON", nameAR: "مدفع الليزر الأخضر", rarity: .legendary, damage: 150, interval: 1.1, magazine: 4, reload: 1.1, overheats: false,
               range: 75, price: 15_000, defaultSkin: "factory", sound: "shot_cannon", style: .cannon, beam: [0.3, 1.0, 0.35], kick: 1.8, zoom: 1.6,
               descEN: "Shoulder cannon. A heavy green blast that also hurts every drone near the target.", descAR: "مدفع كتف. انفجار أخضر ثقيل يضر كل درون قريب من الهدف."),
        Weapon(id: "warden", nameEN: "HEAVY PLASMA RIFLE", nameAR: "بندقية البلازما الثقيلة", rarity: .legendary, damage: 60, interval: 0.2, magazine: 24, reload: 1.1, overheats: true,
               range: 82, price: 22_000, defaultSkin: "obsidian", sound: "shot_beamc", style: .heavy, beam: [1.0, 0.5, 0.1], kick: 1.3, zoom: 2.0,
               descEN: "Drum-fed heavy plasma. Big damage at speed until it overheats.", descAR: "بلازما ثقيلة بمخزن أسطواني. ضرر كبير وسريع لحد ما يسخن."),
    ] + Arsenal41.weapons
    static let skins: [Skin] = [
        Skin(id: "factory", nameEN: "Factory", nameAR: "المصنع", price: 300, body: [0.78, 0.78, 0.77], bodyMetal: 0.8, bodyRough: 0.2, frame: [0.07, 0.075, 0.08], core: [1.0, 0.42, 0.04], accent: [0.05, 0.9, 0.8]),
        Skin(id: "obsidian", nameEN: "Obsidian", nameAR: "سبج", price: 2_500, body: [0.035, 0.035, 0.04], bodyMetal: 0.3, bodyRough: 0.18, frame: [0.75, 0.55, 0.22], core: [1.0, 0.62, 0.18], accent: [1.0, 0.75, 0.3]),
        Skin(id: "crimson", nameEN: "Crimson", nameAR: "قرمزي", price: 900, body: [0.42, 0.04, 0.05], bodyMetal: 0.5, bodyRough: 0.3, frame: [0.06, 0.06, 0.065], core: [1.0, 0.18, 0.1], accent: [1.0, 0.35, 0.25]),
        Skin(id: "ivory", nameEN: "Ivory", nameAR: "عاجي", price: 900, body: [0.86, 0.83, 0.76], bodyMetal: 0.25, bodyRough: 0.3, frame: [0.78, 0.56, 0.22], core: [1.0, 0.5, 0.08], accent: [1.0, 0.62, 0.15]),
        Skin(id: "violet", nameEN: "Violet", nameAR: "بنفسجي", price: 2_500, body: [0.20, 0.08, 0.34], bodyMetal: 0.6, bodyRough: 0.25, frame: [0.05, 0.05, 0.06], core: [0.85, 0.35, 1.0], accent: [0.6, 0.4, 1.0]),
        Skin(id: "solar", nameEN: "Solar", nameAR: "شمسي", price: 6_000, body: [0.85, 0.62, 0.22], bodyMetal: 1.0, bodyRough: 0.22, frame: [0.03, 0.03, 0.035], core: [1.0, 0.7, 0.2], accent: [1.0, 0.8, 0.35]),
    ]
    static func weapon(_ id: String) -> Weapon {
        if id.contains("@") { return Tiers.variant(id) }
        return weapons.first { $0.id == id } ?? weapons[0]
    }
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
    // build 39: the old game's solo modes are back (owner 15:28 PST), all solo against drones / bots
    case training, vsBots, survival, ladder, zone, core, sniperDuel, oneShot
    // build 41 (owner 20:22 PST): Galaxy Play, a seated / lying-down rail shooter through space (no camera)
    case astro, nebula, station, tunnel, trial, route
    var id: String { rawValue }

    /// Mode picker tabs (build 39).
    enum Group: String, CaseIterable, Identifiable {
        case solo, challenge, party
        // build 41: the non-AR space modes
        case galaxy
        var id: String { rawValue }
        var title: String {
            switch self {
            case .solo: return T("SOLO", "فردي")
            case .challenge: return T("CHALLENGES", "تحديات")
            case .party: return T("WITH FRIENDS", "ويا الأصدقاء")
            case .galaxy: return T("GALAXY PLAY", "لعب المجرة")
            }
        }
        /// Camera Play = every AR mode (the room through the camera); Galaxy Play = no camera.
        var camera: Bool { self != .galaxy }
        static var cameraGroups: [Group] { [.solo, .challenge, .party] }
    }
    var group: Group {
        switch self {
        case .waves, .timeAttack, .bossRush, .survival: return .solo
        case .ffa, .teams: return .party
        case .astro, .nebula, .station, .tunnel, .trial, .route: return .galaxy
        default: return .challenge
        }
    }
    /// Build 41: Galaxy Play modes (rail shooter, no camera / AR, works seated or lying down).
    var galaxy: Bool { group == .galaxy }
    var title: String {
        switch self {
        case .waves: return T("SOLO WAVES", "موجات فردية")
        case .timeAttack: return T("TIME ATTACK", "سباق الوقت")
        case .bossRush: return T("BOSS RUSH", "هجوم الزعماء")
        case .ffa: return T("FREE FOR ALL", "الكل ضد الكل")
        case .teams: return T("TEAMS", "فرق")
        case .training: return T("TRAINING RANGE", "ساحة التدريب")
        case .vsBots: return T("VS BOTS", "ضد البوتات")
        case .survival: return T("ROBOT SURVIVAL", "النجاة من الروبوتات")
        case .ladder: return T("WEAPON LADDER", "سلّم الأسلحة")
        case .zone: return T("ZONE CONTROL", "السيطرة على المنطقة")
        case .core: return T("CAPTURE THE CORE", "اسحب النواة")
        case .sniperDuel: return T("SNIPER DUEL", "مبارزة القنص")
        case .oneShot: return T("ONE SHOT", "طلقة وحدة")
        case .astro: return T("SURVIVAL", "الصمود")
        case .nebula: return T("NEBULA CHASE", "مطاردة السديم")
        case .station: return T("BOSS BATTLE", "معركة الزعيم")
        case .tunnel: return T("ENDLESS GALAXY", "المجرة اللانهائية")
        case .trial: return T("MISSION", "المهمة")
        case .route: return T("DAILY ROUTE", "مسار اليوم")
        }
    }
    var rule: String {
        switch self {
        case .waves: return T("Survive wave after wave of drones.", "صمد موجة ورا موجة من الدرونات.")
        case .timeAttack: return T("90 seconds. Score as much as you can.", "٩٠ ثانية. اجمع أعلى نقاط.")
        case .bossRush: return T("Take down 3 bosses as fast as you can.", "طيّح ٣ زعماء بأسرع وقت.")
        case .ffa: return T("Every player for themselves, in the same room or online with Game Center friends.", "كل لاعب لنفسه، بنفس الغرفة أو أونلاين ويا أصدقاء Game Center.")
        case .teams: return T("Two teams, in the same room or online with Game Center friends.", "فريقين، بنفس الغرفة أو أونلاين ويا أصدقاء Game Center.")
        case .training: return T("Practice targets. Drones do not shoot back. 2 minutes.", "أهداف تدريب. الدرونات ما ترمي. دقيقتين.")
        case .vsBots: return T("Race 3 bots for the highest score in 2 minutes.", "تسابق ٣ بوتات على أعلى نقاط بدقيقتين.")
        case .survival: return T("Endless drones that never stop coming. How long can you last?", "درونات ما تخلص أبد. شكد تصمد؟")
        case .ladder: return T("Every 3 kills your weapon changes. Finish all 8 weapons.", "كل ٣ تدميرات يتغير سلاحك. خلّص الثمانية.")
        case .zone: return T("Drones drain your zone. Keep control above zero for 2 minutes.", "الدرونات تسحب منطقتك. خلي السيطرة فوق الصفر دقيقتين.")
        case .core: return T("Every kill drops a core. Capture 25 cores in 150 seconds.", "كل تدمير يطيّح نواة. اجمع ٢٥ نواة بـ١٥٠ ثانية.")
        case .sniperDuel: return T("Sniper laser only. 15 kills before they take you down.", "قناص الليزر بس. ١٥ تدمير قبل لا يطيحوك.")
        case .oneShot: return T("Every hit destroys, but three hits and you are out.", "كل إصابة تدمّر، بس ثلاث إصابات وتطلع.")
        case .astro: return T("Waves of drones and rocks for 2 minutes in an asteroid field or a nebula. Stay alive.", "موجات درونات وصخور دقيقتين بحقل كويكبات أو سديم. اصمد.")
        case .nebula: return T("Chase the raider ship through the nebula and take it down in 100 seconds.", "طارد سفينة المغير بالسديم وطيّحها بـ١٠٠ ثانية.")
        case .station: return T("The Etemen ziggurat fortress in 3 phases: turrets, shields, then its glowing core.", "قلعة إيتيمين الزقورة بثلاث مراحل: أبراج، دروع، وبعدين نواتها.")
        case .tunnel: return T("An endless plasma tunnel through the galaxy that keeps getting faster. Beat your high score.", "نفق بلازما ما يخلص بالمجرة ويصير أسرع. كسّر أعلى نتيجة.")
        case .trial: return T("Mission: fly through 20 gold gates fast. A missed gate costs 3 seconds.", "المهمة: اعبر ٢٠ بوابة ذهبية بسرعة. البوابة الفايتة تكلف ٣ ثواني.")
        case .route: return T("Today's route is the same for every player. One run, best score counts.", "مسار اليوم نفسه لكل اللاعبين. أفضل نتيجة تنحسب.")
        }
    }
    var poster: String {
        switch self {
        case .waves: return "poster_waves"
        case .timeAttack: return "poster_timeattack"
        case .bossRush: return "poster_bossrush"
        case .ffa: return "poster_ffa"
        case .teams: return "poster_teams"
        case .astro, .nebula, .station, .tunnel, .trial, .route: return "mode41_" + rawValue
        default: return "poster_" + rawValue
        }
    }
    var tint: Color {
        switch self {
        case .waves: return Color(hex: 0xFFD45A)
        case .timeAttack: return Color(hex: 0xFFB04A)
        case .bossRush: return Color(hex: 0xFF5A4E)
        case .ffa: return Color(hex: 0xFFC65A)
        case .teams: return Color(hex: 0x6CB8FF)
        case .training: return Color(hex: 0x45E6D6)
        case .vsBots: return Color(hex: 0xFF6F8A)
        case .survival: return Color(hex: 0xFF4F4F)
        case .ladder: return Color(hex: 0xFFC94A)
        case .zone: return Color(hex: 0xA98CFF)
        case .core: return Color(hex: 0xFF5AA8)
        case .sniperDuel: return Color(hex: 0x7FFFA0)
        case .oneShot: return Color(hex: 0xFFE07A)
        case .astro: return Color(hex: 0x6FD3FF)
        case .nebula: return Color(hex: 0xFF6FCF)
        case .station: return Color(hex: 0xFF5A4E)
        case .tunnel: return Color(hex: 0x8F7CFF)
        case .trial: return Color(hex: 0xFFC94A)
        case .route: return Color(hex: 0x5BFF9A)
        }
    }
    /// Every mode is playable in build 39 (party modes open the multiplayer lobby).
    var available: Bool { true }
    var party: Bool { self == .ffa || self == .teams }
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
    /// Solo modes shown in the picker (party modes are listed under their own tab).
    static var playable: [GameMode] { allCases.filter { $0.available && !$0.party && !$0.galaxy } }
    /// Build 41: the Galaxy Play modes in menu order.
    /// Build 42 (owner spec 2027-01-01 00:49): four Galaxy modes - Survival, Mission, Boss Battle, Endless Galaxy. Nebula Chase
    /// and Daily Route live on as environments (Survival's nebula days) and stay in the enum for saved records.
    static var galaxyModes: [GameMode] { [.astro, .trial, .station, .tunnel] }
    static func modes(_ g: Group) -> [GameMode] { g == .galaxy ? galaxyModes : allCases.filter { $0.group == g } }
    /// Modes whose best goes on a podium / Ranks.
    static var ranked: [GameMode] { [.waves, .timeAttack, .bossRush, .survival, .vsBots, .ladder, .zone, .core, .sniperDuel, .oneShot] }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}
