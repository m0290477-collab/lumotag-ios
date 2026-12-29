import Foundation
import SwiftUI

struct Settings: Codable, Equatable {
    var lang: Lang = Lang.deviceDefault
    var sound = true
    var music = true
    var haptics = true
    var lefty = false
    var safetyAccepted = false
    /// Cinematic edge effects. Off by default from build 5 (older saved "on" values are reset once).
    var cinematic = false
    var intro = true
    /// People occlusion (people in front of drones/beams hide them). Heavy; off by default.
    var occlusion = false
    /// Small FPS meter in matches.
    var showFPS = false
    /// Settings schema version (5 = build 5 performance defaults, 11 = build 11 light defaults, 16 = 30 fps default).
    var fxVersion = 25

    // Build 8: advanced settings (all persisted; tolerant decoding keeps older saves working)
    // Graphics
    var quality: QualityPreset = .auto
    var hiResTextures = true
    var effectsDensity: Double = 1
    var roomDamage = true
    /// Build 16: 30 fps by default (cooler, less battery); 60 = "Performance".
    var frameRate = 30
    /// Build 16: Battery saver: no room mesh / people occlusion / blob shadows / HDR / cinematic edges, half the
    /// particles, effects capped at the reduced level, 30 fps. Build 25: ON by default (off = High performance).
    var batterySaver = true
    // Controls
    var lookSensitivity: Double = 1
    var adsSensitivity: Double = 0.7
    var fireScale: Double = 1
    var fireOffsetX: Double = 0
    var fireOffsetY: Double = 0
    var autoFire = false
    var steadyAim = false
    /// Build 9: how strongly Steady aim smooths hand shake (0 light ... 1 strong). Replaces the AR "sensitivity".
    var steadyStrength: Double = 0.5
    /// Build 9 debug: main-thread stall watchdog overlay (off by default).
    var hangWatchdog = false
    // Audio
    var masterVolume: Double = 1
    var musicVolume: Double = 0.8
    var sfxVolume: Double = 1
    var voiceVolume: Double = 1
    var hapticStrength: Double = 1
    // HUD
    var hudScale: Double = 1
    var hudOpacity: Double = 1
    var minimap = true
    var damageNumbers = true
    // Gameplay
    var crosshair: CrosshairStyle = .cross
    var crosshairColor: UInt32 = 0xFFFFFF
    var hitMarker: HitMarkerStyle = .cross
    var colorBlind: ColorBlindMode = .off
    // Build 10
    /// First-person weapon size (0.6...1.2) and reach / weapon FOV (0.9...1.4): bigger reach = further and smaller.
    var weaponSize: Double = ViewmodelFit.defaultSize
    var weaponReach: Double = ViewmodelFit.defaultReach
    /// Iraqi Arabic voice commands (on-device speech only). Off by default.
    var voiceCommands = false
    /// Ghost of your best run replays in the next one. Build 11: optional, off by default (nothing recorded when off).
    var ghost = false
    /// Build 11 optional extras, all off by default so the match stays simple and light:
    /// Treasure hunt mode in the solo menu.
    var treasureHunt = false
    /// Drones hide behind real furniture and real objects block shots (LiDAR room scan; heavier).
    var roomCover = false
    /// Build 15: how much of the camera picture the match shows (Wide by default; Fill was the old crop).
    var cameraView: CameraView = .fill
    /// Build 16: a second fire button on the left (off by default; the left side has the aim button only).
    var leftFire = true
    // Build 17 (Settings redesign): new options, all saved, older saves get the defaults
    /// Aim help (hit-test generosity): Standard = exactly as before. Online/party always use Standard.
    var aimAssist: AimAssistLevel = .standard
    /// Reduce motion: no screen shake, calmer menu backdrop, less gun kick from explosions. iOS Reduce Motion also counts.
    var reduceMotion = false
    /// Text captions for the sounds that matter (hit, boss, incoming fire...). Off by default.
    var captions = false
    // Build 23 (COD / PUBG-style controls)
    /// AIM: tap toggles (default) or hold to aim.
    var adsHold = false
    /// Preview stage only (in AR you aim by moving the iPhone): invert the vertical drag.
    var invertLook = false
    /// Crosshair size (0.7...1.5).
    var crosshairSize: Double = 1
    // Build 25 (owner: "the screen is confusing", "music during matches is very annoying")
    /// Minimal HUD (default ON): thin health / ammo bars, two thin ring buttons, one small score chip. Off = the
    /// build-24 "Detailed" HUD.
    var hudMinimal = true
    /// Frame rate Auto (default): 60 fps on A15+ while cool, 30 otherwise; off = the manual 30 / 60 choice.
    var autoFrameRate = true
    /// Music during matches (default OFF; sound effects always play). Menus keep a quieter track.
    var matchMusic = false
    /// Minimal HUD: optional second FIRE ring above AIM (off by default; Simple = one FIRE).
    var minimalLeftFire = false
    /// Minimal HUD: tiny radar top-left (off by default).
    var minimalRadar = false
    /// Name + thin HP bar above each enemy and red arrows at the screen edge for enemies out of view.
    var enemyTags = true
    /// Build 26: a local daily reminder when the free daily gift is ready (off until the player turns it on).
    var dailyReminder = false
    /// Build 26: birth month / year from the age check (kept on this device only, never sent anywhere; 0 = not set).
    var birthYear = 0
    var birthMonth = 0
    /// Build 27: the first-launch language picker was answered (shown before the age check).
    var langChosen = false
    /// Build 28: HUD layout editor (every element: centre, size, opacity), per device size ("956x440.fire").
    var hudLayout28: [String: HUDTweak28] = [:]
    /// Build 28: in-match callouts ("Behind you!", arrows) on screen, and spoken.
    var callouts28 = true
    var voiceCallouts28 = true
    /// Build 28: owner wants the match truly full screen: every save moves to Fill once (marker).
    var fullScreen28 = true
    /// Fire mode: Simple = auto-fire on target (stored in `autoFire` so older saves keep their choice).
    var fireMode: FireMode {
        get { autoFire ? .simple : .advanced }
        set { autoFire = newValue == .simple }
    }

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? d }
        lang = v(.lang, Lang.deviceDefault)
        sound = v(.sound, true)
        music = v(.music, true)
        haptics = v(.haptics, true)
        lefty = v(.lefty, false)
        safetyAccepted = v(.safetyAccepted, false)
        let ver = v(.fxVersion, 0)
        cinematic = ver >= 5 ? v(.cinematic, false) : false
        intro = v(.intro, true)
        occlusion = v(.occlusion, false)
        showFPS = v(.showFPS, false)
        fxVersion = 25
        quality = v(.quality, QualityPreset.auto)
        hiResTextures = v(.hiResTextures, true)
        effectsDensity = min(1, max(0.3, v(.effectsDensity, 1.0)))
        roomDamage = v(.roomDamage, true)
        frameRate = v(.frameRate, 30) == 60 ? 60 : 30
        // build 16: the owner's phone got hot at 60 fps: older saves go to 30 fps once (60 stays one tap away)
        if ver < 16 { frameRate = 30 }
        // build 25: owner measured ~30 %/hour on build 24 — Battery saver goes on once for older saves
        batterySaver = ver < 25 ? true : v(.batterySaver, true)
        // build 23: the owner wants a FIRE button for each thumb (like COD / PUBG): on once for older saves
        leftFire = ver < 23 ? true : v(.leftFire, true)
        lookSensitivity = min(2, max(0.3, v(.lookSensitivity, 1.0)))
        adsSensitivity = min(1.5, max(0.2, v(.adsSensitivity, 0.7)))
        fireScale = min(1.4, max(0.7, v(.fireScale, 1.0)))
        fireOffsetX = min(1, max(-1, v(.fireOffsetX, 0.0)))
        fireOffsetY = min(1, max(-1, v(.fireOffsetY, 0.0)))
        autoFire = v(.autoFire, false)
        steadyAim = v(.steadyAim, false)
        steadyStrength = min(1, max(0, v(.steadyStrength, 0.5)))
        hangWatchdog = v(.hangWatchdog, false)
        masterVolume = min(1, max(0, v(.masterVolume, 1.0)))
        musicVolume = min(1, max(0, v(.musicVolume, 0.8)))
        sfxVolume = min(1, max(0, v(.sfxVolume, 1.0)))
        voiceVolume = min(1, max(0, v(.voiceVolume, 1.0)))
        hapticStrength = min(1, max(0, v(.hapticStrength, 1.0)))
        // build 9: the on/off toggles are gone; an old "off" becomes volume / strength 0 (0 = muted)
        if !sound { sfxVolume = 0; voiceVolume = 0; sound = true }
        if !music { musicVolume = 0; music = true }
        if !haptics { hapticStrength = 0; haptics = true }
        hudScale = min(1.25, max(0.75, v(.hudScale, 1.0)))
        hudOpacity = min(1, max(0.4, v(.hudOpacity, 1.0)))
        minimap = v(.minimap, true)
        damageNumbers = v(.damageNumbers, true)
        crosshair = v(.crosshair, CrosshairStyle.cross)
        crosshairColor = v(.crosshairColor, UInt32(0xFFFFFF))
        hitMarker = v(.hitMarker, HitMarkerStyle.cross)
        colorBlind = v(.colorBlind, ColorBlindMode.off)
        weaponSize = min(1.2, max(0.6, v(.weaponSize, ViewmodelFit.defaultSize)))
        weaponReach = min(1.4, max(0.9, v(.weaponReach, ViewmodelFit.defaultReach)))
        voiceCommands = v(.voiceCommands, false)
        ghost = v(.ghost, false)
        treasureHunt = v(.treasureHunt, false)
        roomCover = v(.roomCover, false)
        cameraView = CameraZoom25.migrate(v(.cameraView, CameraView.wide), fromVersion: ver)
        // build 28: the match fills the whole screen (no side bars) — once for every older save
        if !v(.fullScreen28, false) { cameraView = .fill }
        fullScreen28 = true
        hudLayout28 = v(.hudLayout28, [String: HUDTweak28]())
        callouts28 = v(.callouts28, true)
        voiceCallouts28 = v(.voiceCallouts28, true)
        hudMinimal = ver < 25 ? true : v(.hudMinimal, true)
        autoFrameRate = ver < 25 ? true : v(.autoFrameRate, true)
        matchMusic = ver < 25 ? false : v(.matchMusic, false)
        minimalLeftFire = v(.minimalLeftFire, false)
        minimalRadar = v(.minimalRadar, false)
        enemyTags = v(.enemyTags, true)
        dailyReminder = v(.dailyReminder, false)
        birthYear = v(.birthYear, 0)
        birthMonth = v(.birthMonth, 0)
        langChosen = v(.langChosen, false)
        aimAssist = v(.aimAssist, AimAssistLevel.standard)
        reduceMotion = v(.reduceMotion, false)
        captions = v(.captions, false)
        adsHold = v(.adsHold, false)
        invertLook = v(.invertLook, false)
        crosshairSize = min(1.5, max(0.7, v(.crosshairSize, 1.0)))
        // build 11: the heavy build 9/10 extras go back to off once for older saves (the owner wants a light match)
        if ver < 11 {
            ghost = false
            voiceCommands = false
            treasureHunt = false
            roomCover = false
        }
    }
}

struct Stats: Codable, Equatable {
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func i(_ k: CodingKeys) -> Int { (try? c.decodeIfPresent(Int.self, forKey: k)) ?? 0 }
        matches = i(.matches); wins = i(.wins); tags = i(.tags); beamsFired = i(.beamsFired); beamsLanded = i(.beamsLanded)
        drones = i(.drones); bosses = i(.bosses); bestWave = i(.bestWave); bestScore = i(.bestScore); practiceBest = i(.practiceBest)
    }
    var matches = 0
    var wins = 0
    var tags = 0
    var beamsFired = 0
    var beamsLanded = 0
    var drones = 0
    var bosses = 0
    var bestWave = 0
    var bestScore = 0
    var practiceBest = 0
}

enum CacheReward: Equatable {
    case sparks(Int), color(String), xp(Int)
}

struct Profile: Codable, Equatable {
    var playerID = UUID().uuidString
    var name = ""
    var xp = 0
    var sparks = 0
    var caches = 0
    var colorID = "cyan"
    var ownedColors: [String] = Array(BeamColor.starter).sorted()
    var blasterID = "ar"
    var secondaryID = "p9"
    var tunes: [String: Int] = [:]
    var skins: [String: String] = [:]          // weapon id -> skin id
    var ownedSkins: [String] = ["factory"]
    var cores: [PowerCore] = [.coolant, .mend]
    var streak = 0
    var lastClaimDay: String? = nil
    var achievements: [String] = []
    var stats = Stats()
    var settings = Settings()
    var tagEffect = "spark"
    var ownedEffects: [String] = ["spark"]
    var lastSpinDay: String? = nil
    var runs: [RunRecord] = []
    var board: [BoardEntry] = []
    /// Best result per solo mode (`SoloModeKind.rawValue` -> rank value), plus defend wins / time-attack gold medals.
    var modeBest: [String: Int] = [:]
    var modeWins: [String: Int] = [:]
    /// Build 8: fitted attachments per weapon id, and owned ones as "weaponID:attachment".
    var attachments: [String: [String]] = [:]
    var ownedAttachments: [String] = []
    /// Build 9: chosen player title, daily challenges (stats snapshot at the start of the day + claimed ids).
    var titleID: String? = nil
    var dailyDay: String? = nil
    var dailyBase = Stats()
    var dailyClaimed: [String] = []
    /// Build 19: weekly challenges (stats snapshot at the start of the ISO week, local time) and charms.
    var weekKey: String? = nil
    var weekBase = Stats()
    var weekClaimed: [String] = []
    var ownedCharms: [String] = []
    var charmID: String? = nil
    /// Accepted terms version (the gate shows again when the terms change).
    var termsVersion = 0
    /// Build 20: one free daily reroll ("day|fromKind|toKind"), the challenge streak (consecutive days with a claim)
    /// and the highest rank whose rank-up celebration was shown.
    var reroll: String? = nil
    var chStreak = 0
    var chStreakDay: String? = nil
    var rankSeen = -1
    /// Build 20: player-card looks (frames, backgrounds, avatars) owned and equipped.
    var ownedLooks: [String] = []
    /// Build 25: Pro sets / effects / medals bought with Sparks (product ids). Money buys Spark packs only.
    var ownedPro: [String] = []
    /// Build 25: sci-fi gadgets owned (bought with Sparks) and the one carried into matches.
    var ownedGadgets: [String] = []
    var gadgetID: String? = nil
    /// Build 28: weapons unlocked early with Sparks, emotes owned and the ones on the wheel.
    var ownedWeapons28: [String] = []
    var ownedEmotes28: [String] = Emote28.starter.map(\.rawValue)
    var emoteSlots28: [String] = Emote28.starter.map(\.rawValue)
    var frameID: String? = nil
    var bgID: String? = nil
    var avatarID: String? = nil
    /// Build 24: kills, weak spots, longest shot, play time, recent matches, mastery, name tier, Sparks earned.
    var career = Career()

    init() {}

    /// Tolerant decoding so saved progress from older builds keeps working when fields are added.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? d }
        playerID = v(.playerID, UUID().uuidString)
        name = v(.name, "")
        xp = v(.xp, 0); sparks = v(.sparks, 0); caches = v(.caches, 0)
        colorID = v(.colorID, "cyan")
        ownedColors = v(.ownedColors, Array(BeamColor.starter).sorted())
        blasterID = v(.blasterID, "ar")
        if !Blaster.exists(blasterID) { blasterID = "ar" }
        secondaryID = v(.secondaryID, "p9")
        if !Blaster.exists(secondaryID) || secondaryID == blasterID { secondaryID = blasterID == "p9" ? "ar" : "p9" }
        tunes = v(.tunes, [:])
        skins = v(.skins, [:])
        ownedSkins = v(.ownedSkins, ["factory"])
        cores = v(.cores, [.coolant, .mend])
        streak = v(.streak, 0)
        lastClaimDay = v(.lastClaimDay, nil as String?)
        achievements = v(.achievements, [])
        stats = v(.stats, Stats())
        settings = v(.settings, Settings())
        tagEffect = v(.tagEffect, "spark")
        ownedEffects = v(.ownedEffects, ["spark"])
        lastSpinDay = v(.lastSpinDay, nil as String?)
        runs = v(.runs, [])
        board = v(.board, [])
        modeBest = v(.modeBest, [:])
        modeWins = v(.modeWins, [:])
        attachments = v(.attachments, [:])
        ownedAttachments = v(.ownedAttachments, [])
        titleID = v(.titleID, nil as String?)
        dailyDay = v(.dailyDay, nil as String?)
        dailyBase = v(.dailyBase, Stats())
        dailyClaimed = v(.dailyClaimed, [])
        weekKey = v(.weekKey, nil as String?)
        weekBase = v(.weekBase, Stats())
        weekClaimed = v(.weekClaimed, [])
        ownedCharms = v(.ownedCharms, [])
        charmID = v(.charmID, nil as String?)
        termsVersion = v(.termsVersion, 0)
        reroll = v(.reroll, nil as String?)
        chStreak = v(.chStreak, 0)
        chStreakDay = v(.chStreakDay, nil as String?)
        rankSeen = v(.rankSeen, -1)
        ownedLooks = v(.ownedLooks, [])
        ownedPro = v(.ownedPro, [])
        ownedGadgets = v(.ownedGadgets, [])
        gadgetID = v(.gadgetID, nil as String?)
        ownedWeapons28 = v(.ownedWeapons28, [String]())
        ownedEmotes28 = v(.ownedEmotes28, Emote28.starter.map(\.rawValue))
        emoteSlots28 = v(.emoteSlots28, Emote28.starter.map(\.rawValue))
        frameID = v(.frameID, nil as String?)
        bgID = v(.bgID, nil as String?)
        avatarID = v(.avatarID, nil as String?)
        career = v(.career, Career())
    }
}

/// One finished solo run (kept on this iPhone for the Standings screen).
struct RunRecord: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var wave: Int
    var score: Int
    var date: Date
    /// nil = classic Waves (runs saved by builds 1-5)
    var mode: String? = nil
    /// Boss Rush clear time / Defend waves held, Time Attack tags (shown on the standings line)
    var seconds: Double? = nil
    var tags: Int? = nil
    var won: Bool? = nil
    var modeKind: SoloModeKind { SoloModeKind(rawValue: mode ?? "waves") ?? .waves }
}

/// A player met in local party matches (name as they chose it; nothing leaves the device).
struct BoardEntry: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var matches: Int
    var wins: Int
    var tags: Int
}

/// Hit effect styles (cosmetic, earned with Sparks).
enum TagEffect: String, CaseIterable, Identifiable {
    case spark, prism, nova, star
    var id: String { rawValue }
    var price: Int { switch self { case .spark: return 0; case .prism: return 400; case .nova: return 650; case .star: return 900 } }
    var symbol: String { switch self { case .spark: return "sparkle"; case .prism: return "rainbow"; case .nova: return "circle.dashed"; case .star: return "star.fill" } }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .spark: return ar ? "شرارة عشتار" : L.tr("Ishtar Spark")
        case .prism: return ar ? "ضوء القمر" : L.tr("Moonlight")
        case .nova: return ar ? "رمال الصحراء" : L.tr("Desert Sands")
        case .star: return ar ? "نجمة بابل" : L.tr("Star of Babylon")
        }
    }
}


enum Progression {
    /// XP needed to go from `level` to `level+1`.
    /// Build 19: same as before up to level 9, then steeper (+6·(level-9)² on top) so the high ranks take weeks.
    static func cost(for level: Int) -> Int { 200 + (level - 1) * 120 + 6 * max(0, level - 9) * max(0, level - 9) + lateExtra(level) }

    static func level(for xp: Int) -> (level: Int, into: Int, needed: Int) {
        var lvl = 1, left = max(0, xp)
        while left >= cost(for: lvl) && lvl < maxLevel { left -= cost(for: lvl); lvl += 1 }
        return (lvl, left, cost(for: lvl))
    }

    /// 7-day streak table: (sparks, xp, cache, color)
    static let daily: [(sparks: Int, xp: Int, cache: Int)] = [
        (40, 50, 0), (60, 60, 0), (80, 80, 0), (100, 100, 1), (120, 120, 0), (150, 150, 0), (200, 250, 1),
    ]

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

struct Achievement: Identifiable {
    let id: String, en: String, ar: String, symbol: String
    let test: (Profile) -> Bool
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    static let all: [Achievement] = [
        Achievement(id: "first_match", en: "First party match", ar: "أول مباراة جماعية", symbol: "person.3.fill") { $0.stats.matches >= 1 },
        Achievement(id: "first_win", en: "First win", ar: "أول فوز", symbol: "trophy.fill") { $0.stats.wins >= 1 },
        Achievement(id: "tags_25", en: "25 tags", ar: "25 لمسة", symbol: "scope") { $0.stats.tags >= 25 },
        Achievement(id: "wave_5", en: "Reach wave 5", ar: "وصلت الموجة 5", symbol: "water.waves") { $0.stats.bestWave >= 5 },
        Achievement(id: "wave_15", en: "Reach wave 15", ar: "وصلت الموجة 15", symbol: "tornado") { $0.stats.bestWave >= 15 },
        Achievement(id: "boss_1", en: "Beat a boss", ar: "هزمت زعيم", symbol: "crown.fill") { $0.stats.bosses >= 1 },
        Achievement(id: "drones_100", en: "Clear 100 drones", ar: "طفّيت 100 درون", symbol: "circle.hexagongrid.fill") { $0.stats.drones >= 100 },
        Achievement(id: "streak_7", en: "7-day streak", ar: "سبع أيام ورا بعض", symbol: "flame.fill") { $0.streak >= 7 },
        Achievement(id: "level_10", en: "Level 10", ar: "المستوى 10", symbol: "star.circle.fill") { Progression.level(for: $0.xp).level >= 10 },
        Achievement(id: "core_keeper", en: "Defend the Core: hold all 6 waves", ar: "احمِ النواة: صمدت 6 موجات", symbol: "shield.lefthalf.filled") {
            ($0.modeWins["defend"] ?? 0) >= 1
        },
        Achievement(id: "time_gold", en: "Time Attack gold medal", ar: "ميدالية ذهبية بسباق الوقت", symbol: "timer") { ($0.modeWins["timeAttack"] ?? 0) >= 1 },
        Achievement(id: "rush_clear", en: "Boss Rush cleared", ar: "خلّصت تحدي الزعماء", symbol: "flame.fill") { ($0.modeWins["bossRush"] ?? 0) >= 1 },
        Achievement(id: "sharp", en: "70% accuracy (100+ beams)", ar: "دقة 70٪ (100+ شعاع)", symbol: "target") {
            $0.stats.beamsFired >= 100 && $0.stats.accuracyPercent >= 70
        },
        Achievement(id: "online_first", en: "First online arena", ar: "أول ساحة أونلاين", symbol: "globe.asia.australia.fill") { ($0.modeWins["_online"] ?? 0) >= 1 },
        Achievement(id: "collector", en: "Own 4 weapon finishes", ar: "عندك 4 أشكال أسلحة", symbol: "paintpalette.fill") { $0.ownedSkins.count >= 4 },
    ]
}

/// Persistent player profile (UserDefaults, on device only).
final class ProfileStore: ObservableObject {
    @Published var profile: Profile {
        didSet {
            // build 24: Wealth League counts Sparks EARNED by playing (not bought, not tester mode)
            let gain = profile.sparks - oldValue.sparks
            if gain > 0 && !ProfileStore.grantingPurchase && !TesterMode.active { profile.career.sparksEarned += gain }
            if usesDeviceStore, profile.ownedPro != oldValue.ownedPro { ProCatalog.sparkOwned = Set(profile.ownedPro) }
            // build 28: weapon upgrades show on the 3D model (menus and matches read this)
            if usesDeviceStore, profile.tunes != oldValue.tunes { UpgradeLook28.tunes = profile.tunes }
            save()
        }
    }
    /// True while a StoreKit purchase pays out Sparks (those never count as earned).
    static var grantingPurchase = false
    /// Build 19: what the last wheel gift was (shown on the wheel), not saved.
    var lastSpinNote: String?
    private let key: String
    private let defaults: UserDefaults

    /// Build 21: HMAC key for the save seal (device-only Keychain key for the real save; a fixed one in tests).
    private let sealKey: Data
    /// Build 21: true for the real on-device save (Keychain-backed checks); false for test / preview stores.
    let usesDeviceStore: Bool

    init(defaults: UserDefaults = .standard, key: String = "lumotag.profile.v1") {
        self.defaults = defaults
        self.key = key
        let device = defaults === UserDefaults.standard
        usesDeviceStore = device
        let sk = device ? SecureValues.sealKey() : (Data(repeating: 7, count: 32), false)
        sealKey = sk.0
        if device, Keychain.data("save.flag") != nil { SaveGuard.shared.tampered = true }
        if let d = defaults.data(forKey: key), let p = try? JSONDecoder().decode(Profile.self, from: d) {
            // build 21: a save edited outside the game keeps working, but its scores stop going to Game Center
            let verdict = SaveSeal.check(data: d, signature: defaults.string(forKey: key + ".seal"), key: sk.0, keyIsNew: sk.1)
            if verdict == .tampered {
                if device { SaveGuard.shared.tampered = true; Keychain.set(Data("1".utf8), "save.flag") } else { lastSealVerdict = .tampered }
            } else { lastSealVerdict = verdict }
            profile = p
        } else {
            var p = Profile()
            p.name = Self.defaultName()
            // build 25 (audit I8): a new install starts in the device's language (Arabic devices Arabic, others English)
            if device { p.settings.lang = LangDefault25.from(preferred: Locale.preferredLanguages) }
            profile = p
        }
        // build 26: a save that names a language that is not translated yet plays in English
        if !profile.settings.lang.available { profile.settings.lang = .en }
        L.lang = profile.settings.lang
        if device { ProCatalog.sparkOwned = Set(profile.ownedPro); UpgradeLook28.tunes = profile.tunes }
        LiveSettings.shared.update(profile.settings)
        if device { MenuBackground.shared.sync(equippedLook(.background)) }
    }

    static func defaultName() -> String {
        let names = ["Nova", "Orbit", "Comet", "Pixel", "Vega", "Lumen", "Echo", "Quasar"]
        return names.randomElement()! + "\(Int.random(in: 10...99))"
    }

    /// Build 21 (tests): what the seal check said when this store loaded.
    private(set) var lastSealVerdict: SaveSeal.Verdict = .unsigned

    private func save() {
        if let d = try? JSONEncoder().encode(profile) {
            defaults.set(d, forKey: key)
            defaults.set(SaveSeal.sign(d, key: sealKey), forKey: key + ".seal")
        }
        L.lang = profile.settings.lang
        LiveSettings.shared.update(profile.settings)
        if usesDeviceStore || SnapshotEnv.active { MenuBackground.shared.sync(equippedLook(.background)) }
    }

    var level: Int { Progression.level(for: profile.xp).level }
    var blaster: Blaster { Blaster.by(profile.blasterID) }
    var secondary: Blaster { Blaster.by(profile.secondaryID) }
    func skin(for b: Blaster) -> WeaponSkin { WeaponSkin.by(profile.skins[b.id] ?? "factory") }
    /// Build 25: a Pro / premium product counts as owned when bought with money before (StoreKit) or with Sparks.
    func ownsPro(_ product: String) -> Bool { ProCatalog.owns(product) || profile.ownedPro.contains(product) }
    func ownsSkin(_ s: WeaponSkin) -> Bool { (s.price == 0 && !s.isPremium) || profile.ownedSkins.contains(s.id) || (s.product.map { ownsPro($0) } ?? false) }
    func canBuy(_ s: WeaponSkin) -> Bool { !s.isPremium && !ownsSkin(s) && level >= s.unlockLevel && profile.sparks >= s.price }

    @discardableResult
    func buySkin(_ s: WeaponSkin) -> Bool {
        guard canBuy(s) else { return false }
        var p = profile
        p.sparks -= s.price
        p.ownedSkins.append(s.id)
        profile = p
        return true
    }

    func applySkin(_ s: WeaponSkin, to b: Blaster) {
        guard ownsSkin(s) else { return }
        profile.skins[b.id] = s.id
    }
    func tune(_ id: String) -> Int { profile.tunes[id, default: 0] }

    func isUnlocked(_ b: Blaster) -> Bool { level >= b.unlockLevel || profile.ownedWeapons28.contains(b.id) }
    func isUnlocked(_ c: PowerCore) -> Bool { level >= c.unlockLevel }

    func setLang(_ l: Lang) { guard l.available else { return }; profile.settings.lang = l }

    // MARK: loadout
    /// Equip as primary (or secondary). The two slots always hold different weapons.
    func equip(_ b: Blaster, secondary: Bool = false) {
        guard isUnlocked(b) else { return }
        var p = profile
        if secondary {
            if b.id == p.blasterID { p.blasterID = p.secondaryID }
            p.secondaryID = b.id
        } else {
            if b.id == p.secondaryID { p.secondaryID = p.blasterID }
            p.blasterID = b.id
        }
        profile = p
    }

    func toggleCore(_ c: PowerCore) {
        guard isUnlocked(c) else { return }
        if let i = profile.cores.firstIndex(of: c) { profile.cores.remove(at: i) }
        else {
            if profile.cores.count >= 2 { profile.cores.removeFirst() }
            profile.cores.append(c)
        }
    }

    @discardableResult
    func tuneUp(_ b: Blaster) -> Bool {
        let cur = tune(b.id)
        guard cur < Blaster.maxTune, isUnlocked(b) else { return false }
        let cost = Blaster.tuneCost(next: cur + 1)
        guard profile.sparks >= cost else { return false }
        profile.sparks -= cost
        profile.tunes[b.id] = cur + 1
        return true
    }

    func ownsColor(_ id: String) -> Bool { profile.ownedColors.contains(id) || ProCatalog.ownsContent(id) || (ProCatalog.tracers.first { $0.id == id }?.product.map { ownsPro($0) } ?? false) }
    func selectColor(_ id: String) { if ownsColor(id) { profile.colorID = id } }

    // MARK: daily
    func canClaim(today: Date = Date()) -> Bool { profile.lastClaimDay != Progression.dayKey(today) }

    /// Day index (0-6) that the next claim pays.
    func nextDayIndex(today: Date = Date()) -> Int {
        guard let last = profile.lastClaimDay else { return 0 }
        let yesterday = Progression.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today)
        if last == Progression.dayKey(today) { return max(0, (profile.streak - 1) % 7) }
        return last == yesterday ? profile.streak % 7 : 0
    }

    @discardableResult
    func claimDaily(today: Date = Date()) -> (sparks: Int, xp: Int, cache: Int)? {
        guard canClaim(today: today) else { return nil }
        let idx = nextDayIndex(today: today)
        let r = Progression.daily[idx]
        var p = profile
        let yesterday = Progression.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today)
        p.streak = p.lastClaimDay == yesterday ? p.streak + 1 : 1
        p.lastClaimDay = Progression.dayKey(today)
        p.sparks += r.sparks
        p.xp += r.xp
        p.caches += r.cache
        profile = p
        checkAchievements()
        return r
    }

    // MARK: daily spin
    func canSpin(today: Date = Date()) -> Bool {
        let k = Progression.dayKey(today)
        // build 20: no free spin while the iPhone's date is set back before a day already seen
        // build 21: also closed while the clock is behind the latest time this phone has shown (Keychain)
        if usesDeviceStore && ClockRule.rolledBack(now: Date().timeIntervalSince1970, highWater: SecureValues.clockHighWater()) { return false }
        return profile.lastSpinDay != k && !ClockGuard.rolledBack(today: k, maxSeen: profile.modeWins["_maxDay"] ?? 0)
    }

    /// Spins the wheel (weighted, odds shown on screen): returns the segment index and applies the reward. Gifts are
    /// real earnable items you don't own yet (never Pro or Babylon Shop items); when you own them all, Sparks instead.
    func spin<G: RandomNumberGenerator>(today: Date = Date(), using g: inout G) -> Int? {
        guard canSpin(today: today) else { return nil }
        let i = SpinReward.pick(using: &g)
        var p = profile
        p.lastSpinDay = Progression.dayKey(today)
        lastSpinNote = nil
        switch SpinReward.wheel[i] {
        case .sparks(let n): p.sparks += n
        case .xp(let n): p.xp += n
        case .cache: p.caches += 1
        case .gift(let kind):
            let note = Self.grantGift(kind, to: &p, using: &g)
            lastSpinNote = note
        }
        profile = p
        checkAchievements()
        return i
    }
    func spin(today: Date = Date()) -> Int? { var g = SystemRandomNumberGenerator(); return spin(today: today, using: &g) }

    /// Gives one earnable item the player doesn't own. Returns what was given (for the wheel's result line).
    static func grantGift<G: RandomNumberGenerator>(_ kind: GiftKind, to p: inout Profile, using g: inout G) -> String {
        let ar = L.lang == .ar
        switch kind {
        case .tracer:
            if let c = BeamColor.all.filter({ !p.ownedColors.contains($0.id) }).randomElement(using: &g) {
                p.ownedColors.append(c.id)
                return ar ? "لون شعاع: \(c.name)" : L.trf("Beam: {0}", "\(c.name)")
            }
        case .look:
            let skins = WeaponSkin.all.filter { !$0.isPremium && $0.price > 0 && !p.ownedSkins.contains($0.id) }
            let effects = TagEffect.allCases.filter { $0.price > 0 && !p.ownedEffects.contains($0.rawValue) }
            let charms = Charm.free.filter { !p.ownedCharms.contains($0.id) }
            let roll = Int.random(in: 0..<3, using: &g)
            if roll == 0, let sk = skins.randomElement(using: &g) {
                p.ownedSkins.append(sk.id); return ar ? "شكل سلاح: \(sk.name)" : L.trf("Finish: {0}", "\(sk.name)")
            }
            if roll <= 1, let e = effects.randomElement(using: &g) {
                p.ownedEffects.append(e.rawValue); return ar ? "تأثير إصابة: \(e.name)" : L.trf("Hit effect: {0}", "\(e.name)")
            }
            if let c = charms.randomElement(using: &g) {
                p.ownedCharms.append(c.id); return ar ? "ميدالية: \(c.name)" : L.trf("Charm: {0}", "\(c.name)")
            }
            if let sk = skins.randomElement(using: &g) {
                p.ownedSkins.append(sk.id); return ar ? "شكل سلاح: \(sk.name)" : L.trf("Finish: {0}", "\(sk.name)")
            }
            if let e = effects.randomElement(using: &g) {
                p.ownedEffects.append(e.rawValue); return ar ? "تأثير إصابة: \(e.name)" : L.trf("Hit effect: {0}", "\(e.name)")
            }
        }
        p.sparks += 200
        return ar ? "عندك كلشي! ✦200 بدالها" : L.tr("You own them all! ✦200 instead")
    }

    // MARK: cosmetics bought with Sparks (earned only)
    static func colorPrice(_ c: BeamColor) -> Int { BeamColor.starter.contains(c.id) ? 0 : Economy.tracerPrice }

    @discardableResult
    func buyColor(_ c: BeamColor) -> Bool {
        let price = Self.colorPrice(c)
        guard !c.isPro, !profile.ownedColors.contains(c.id), profile.sparks >= price else { return false }
        var p = profile
        p.sparks -= price
        p.ownedColors.append(c.id)
        profile = p
        return true
    }

    @discardableResult
    func buyEffect(_ e: TagEffect) -> Bool {
        guard !profile.ownedEffects.contains(e.rawValue), profile.sparks >= e.price else { return false }
        var p = profile
        p.sparks -= e.price
        p.ownedEffects.append(e.rawValue)
        profile = p
        return true
    }

    func selectEffect(_ e: TagEffect) { if profile.ownedEffects.contains(e.rawValue) { profile.tagEffect = e.rawValue } }
    /// Build 19: Pro effects ("pro_<key>") equip when bought.
    func selectProEffect(_ id: String) { if ownsProContent(id) { profile.tagEffect = id } }
    func ownsProContent(_ id: String) -> Bool { ProCatalog.pack(content: id).map { ownsPro($0.product) } ?? false }

    // MARK: charms
    func ownsCharm(_ c: Charm) -> Bool { c.isPro ? (c.product.map { ownsPro($0) } ?? false) : profile.ownedCharms.contains(c.id) }
    func canBuyCharm(_ c: Charm) -> Bool { !c.isPro && !ownsCharm(c) && level >= c.unlockLevel && profile.sparks >= c.price }
    @discardableResult
    func buyCharm(_ c: Charm) -> Bool {
        guard canBuyCharm(c) else { return false }
        var p = profile
        p.sparks -= c.price
        p.ownedCharms.append(c.id)
        profile = p
        return true
    }
    func equipCharm(_ c: Charm?) {
        guard let c else { profile.charmID = nil; return }
        if ownsCharm(c) { profile.charmID = c.id }
    }

    /// Remembers who you played with (local standings only).
    func recordBoard(_ players: [MatchPlayer], winners: [String]) {
        var p = profile
        for m in players where m.id != p.playerID {
            if let i = p.board.firstIndex(where: { $0.id == m.id }) {
                p.board[i].name = m.name
                p.board[i].matches += 1
                p.board[i].tags += m.tags
                p.board[i].wins += winners.contains(m.id) ? 1 : 0
            } else {
                p.board.append(BoardEntry(id: m.id, name: m.name, matches: 1, wins: winners.contains(m.id) ? 1 : 0, tags: m.tags))
            }
        }
        if p.board.count > 50 { p.board = Array(p.board.sorted { $0.wins > $1.wins }.prefix(50)) }
        profile = p
    }

    // MARK: caches (earned only, odds shown in the UI)
    func openCache<G: RandomNumberGenerator>(using g: inout G) -> CacheReward? {
        guard profile.caches > 0 else { return nil }
        var p = profile
        p.caches -= 1
        let roll = Int.random(in: 0..<100, using: &g)
        let missing = BeamColor.all.map(\.id).filter { !p.ownedColors.contains($0) }
        let reward: CacheReward
        if roll < 60 || (roll < 85 && missing.isEmpty) {
            reward = .sparks(Int.random(in: 60...180, using: &g))
        } else if roll < 85 {
            reward = .color(missing.randomElement(using: &g)!)
        } else {
            reward = .xp(150)
        }
        switch reward {
        case .sparks(let s): p.sparks += s
        case .color(let c): p.ownedColors.append(c)
        case .xp(let x): p.xp += x
        }
        profile = p
        return reward
    }

    func openCache() -> CacheReward? { var g = SystemRandomNumberGenerator(); return openCache(using: &g) }

    // MARK: results
    struct Award: Equatable { var xp: Int; var sparks: Int; var caches: Int }

    @discardableResult
    func recordMatch(tags: Int, won: Bool, fired: Int, landed: Int) -> Award {
        let a = Award(xp: 60 + tags * 25 + (won ? 120 : 0), sparks: 20 + tags * 6 + (won ? 50 : 0), caches: won ? 1 : 0)
        var p = profile
        p.stats.matches += 1
        p.stats.wins += won ? 1 : 0
        p.stats.tags += tags
        p.stats.beamsFired += fired
        p.stats.beamsLanded += landed
        p.career.kills += max(0, tags)
        p.career.finish(mode: "party", won: won, score: tags * 100, seconds: 0)
        p.xp += a.xp; p.sparks += a.sparks; p.caches += a.caches
        profile = p
        checkAchievements()
        return a
    }

    @discardableResult
    func recordSolo(wave: Int, score: Int, drones: Int, bosses: Int, fired: Int, landed: Int) -> Award {
        let a = Award(xp: 20 + wave * 18 + bosses * 60, sparks: 10 + score / 40, caches: bosses)
        var p = profile
        p.stats.drones += drones
        p.stats.bosses += bosses
        p.stats.bestWave = max(p.stats.bestWave, wave)
        p.stats.bestScore = max(p.stats.bestScore, score)
        if wave > 0 {
            p.runs.append(RunRecord(wave: wave, score: score, date: Date()))
            let classic = p.runs.filter { $0.modeKind == .waves }.sorted { ($0.wave, $0.score) > ($1.wave, $1.score) }.prefix(20)
            p.runs = Array(classic) + p.runs.filter { $0.modeKind != .waves }
        }
        p.stats.beamsFired += fired
        p.stats.beamsLanded += landed
        p.career.kills += max(0, drones)
        p.career.finish(mode: "waves", won: false, score: score, seconds: 0)
        p.xp += a.xp; p.sparks += a.sparks; p.caches += a.caches
        profile = p
        checkAchievements()
        return a
    }

    /// Defend the Core, Time Attack, Boss Rush: rewards, standings line, best-per-mode, mode wins.
    @discardableResult
    func recordMode(_ o: ModeOutcome, drones: Int, fired: Int, landed: Int) -> Award {
        let a = o.award
        var p = profile
        p.stats.drones += drones
        p.stats.bosses += o.bosses
        p.stats.beamsFired += fired
        p.stats.beamsLanded += landed
        let key = o.mode.rawValue
        p.modeBest[key] = max(p.modeBest[key] ?? Int.min, o.rankValue)
        let win = o.mode == .timeAttack ? o.medal >= 3 : o.won
        if win { p.modeWins[key, default: 0] += 1 }
        if o.score > 0 || o.bosses > 0 || o.tags > 0 || o.waves > 0 {
            p.runs.append(RunRecord(wave: o.mode == .defend ? o.waves : o.bosses, score: o.score, date: Date(), mode: key,
                                    seconds: o.mode == .bossRush ? o.seconds : nil, tags: o.tags, won: o.won))
            // keep the best 20 per mode
            var kept: [RunRecord] = []
            for m in SoloModeKind.allCases {
                let mine = p.runs.filter { $0.modeKind == m }
                let sorted: [RunRecord]
                switch m {
                case .waves: sorted = mine.sorted { ($0.wave, $0.score) > ($1.wave, $1.score) }
                case .bossRush: sorted = mine.sorted { Self.rushRank($0) > Self.rushRank($1) }
                default: sorted = mine.sorted { $0.score > $1.score }
                }
                kept += sorted.prefix(20)
            }
            p.runs = kept
        }
        p.career.kills += max(0, drones)
        p.career.finish(mode: key, won: o.won, score: o.score, seconds: 0)
        p.xp += a.xp; p.sparks += a.sparks; p.caches += a.caches
        profile = p
        checkAchievements()
        return a
    }

    static func rushRank(_ r: RunRecord) -> Int {
        (r.won ?? false) ? 100_000 - Int((r.seconds ?? 0).rounded()) : r.wave * 1000 + r.score / 100
    }

    @discardableResult
    func recordPractice(rings: Int) -> Award {
        let a = Award(xp: min(rings * 4, 80), sparks: min(rings, 30), caches: 0)
        var p = profile
        p.stats.practiceBest = max(p.stats.practiceBest, rings)
        p.xp += a.xp; p.sparks += a.sparks
        profile = p
        checkAchievements()
        return a
    }

    /// Build 23: Long Range challenge finished (hits at 50 / 75 / 100 m, points include long-shot bonuses).
    @discardableResult
    func recordLongRange(hits: Int, points: Int) -> Award {
        let a = Award(xp: min(max(0, points) / 5, 120), sparks: min(max(0, hits) * 2, 40), caches: 0)
        var p = profile
        p.xp += a.xp; p.sparks += a.sparks
        profile = p
        checkAchievements()
        return a
    }

    /// Build 10: a treasure hunt finished (found = artifacts found out of TreasureRules.count).
    @discardableResult
    func recordTreasure(found: Int, score: Int) -> Award {
        let all = found >= TreasureRules.count
        let a = Award(xp: 30 + found * 20 + (all ? 60 : 0), sparks: 10 + found * 8 + (all ? 40 : 0), caches: all ? 1 : 0)
        var p = profile
        p.modeBest["treasure"] = max(p.modeBest["treasure"] ?? 0, score)
        p.xp += a.xp; p.sparks += a.sparks; p.caches += a.caches
        profile = p
        checkAchievements()
        return a
    }

    func checkAchievements() {
        let got = Achievement.all.filter { $0.test(profile) && !profile.achievements.contains($0.id) }.map(\.id)
        if !got.isEmpty { profile.achievements.append(contentsOf: got) }
        // Game Center gets every unlocked achievement (re-reporting is harmless; Apple keeps the first date)
        let all = profile.achievements
        DispatchQueue.main.async { GameCenter.shared.report(achievements: all) }
    }

    /// Build 9: an online match finished (counted for achievements and daily challenges).
    func recordOnline(score: Int, won: Bool) {
        var p = profile
        p.modeWins["_online", default: 0] += 1
        p.stats.matches += 1
        if won { p.stats.wins += 1 }
        p.career.finish(mode: "online", won: won, score: score, seconds: 0)
        p.xp += 40 + (won ? 80 : 0)
        p.sparks += 15 + (won ? 40 : 0)
        profile = p
        checkAchievements()
    }

    func reset() {
        let keep = profile.settings
        var p = Profile()
        p.name = profile.name
        p.playerID = profile.playerID
        p.settings = keep
        profile = p
    }

    func card(team: Int = 0, arSession: String? = nil, isHost: Bool = false) -> PlayerCard {
        PlayerCard(id: profile.playerID, name: profile.name.isEmpty ? "Player" : profile.name, colorID: profile.colorID,
                   blasterID: profile.blasterID, tune: tune(profile.blasterID), cores: profile.cores, team: team,
                   arSession: arSession, isHost: isHost, secondaryID: profile.secondaryID, skinID: profile.skins[profile.blasterID],
                   frameID: equippedLook(.frame)?.id, bgID: equippedLook(.background)?.id, avatarID: equippedLook(.avatar)?.id,
                   tier: nameTier.rawValue, pro: ownsAnyPro)
    }
}
