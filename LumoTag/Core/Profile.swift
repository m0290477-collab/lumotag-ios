import Foundation
import Combine

enum SignInKind: String, Codable { case gameCenter, guest, apple }

extension KeyedDecodingContainer {
    /// Tolerant read: a missing or wrong-typed key keeps the default (old saves never fail to load).
    func v<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        if let x = try? decodeIfPresent(T.self, forKey: key) { return x }
        return fallback
    }
}

/// One HUD control in the layout editor: centre (fraction of the screen), size multiplier, opacity, shown.
struct HUDItem: Codable, Equatable {
    var x: Double
    var y: Double
    var scale: Double = 1
    var opacity: Double = 1
    var shown = true
}

/// Every setting of the game (build 37 brings back the old 8-tab Settings). Tolerant decoding: new keys default.
struct GameSettings: Codable, Equatable {
    var lang: Lang = .system
    var sound = true
    var music = true
    var haptics = true
    /// Battery saver: the lowest quality tier all the time.
    var batterySaver = false
    // graphics
    var qualityPreset = 0          // 0 auto, 1 low, 2 medium, 3 high
    var fps60 = true
    var effectsDensity = 1.0       // 0.3 ... 1
    var shotMarks = true
    var cinematic = true           // kill shake + slow-mo on bosses
    var showFPS = false
    // controls
    var aimHelp = 0                // 0 off (build 38 default: hits only on the crosshair), 1 low, 2 normal, 3 strong
    var fireMode = 0               // 0 auto, 1 single, 2 burst
    var leftHanded = false
    var secondFire = false
    var dodgeButton = true
    var switchButton = true
    var fireSize = 1.0
    var weaponSize = 1.0
    var weaponDistance = 1.0
    var sensitivity = 1.0
    var steadyAim = true
    // audio
    var master = 1.0
    var musicVolume = 0.6
    var musicInMatch = false       // build 39: off by default (owner: in-match music very annoying)
    var sfxVolume = 1.0
    var voiceVolume = 1.0
    var hapticStrength = 1.0
    // HUD / gameplay
    var crosshair = 0              // 0 cross, 1 dot, 2 circle, 3 chevron
    var crossColor = 0             // CrossColors index
    var crossSize = 1.0
    var hitMarker = 0              // 0 X, 1 ring, 2 off
    var minimalHUD = false
    var enemyTags = true
    var offscreenArrows = true
    var callouts = true
    var spokenCallouts = false
    var radar = true
    var damageNumbers = true
    var overheatWarning = true
    var leagueNotes = true
    var introOnLaunch = true
    var dailyReminder = false
    // accessibility
    var colorBlind = 0             // 0 off, 1 protan, 2 deutan, 3 tritan
    var reduceMotion = false
    var captions = false
    var hudSize = 1.0
    var hudOpacity = 1.0
    /// Saved HUD layouts per screen size key ("844x390") -> control -> item.
    var hudLayouts: [String: [String: HUDItem]] = [:]
    /// Build 38 marker: saves from before build 38 get aim help switched off once (owner: aim mismatch bug).
    var v38 = true
    /// Build 39 marker: in-match music switched off once for older saves.
    var v39 = true

    init() {}
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        lang = c.v(.lang, lang); sound = c.v(.sound, sound); music = c.v(.music, music); haptics = c.v(.haptics, haptics)
        batterySaver = c.v(.batterySaver, batterySaver)
        qualityPreset = c.v(.qualityPreset, qualityPreset); fps60 = c.v(.fps60, fps60); effectsDensity = c.v(.effectsDensity, effectsDensity)
        shotMarks = c.v(.shotMarks, shotMarks); cinematic = c.v(.cinematic, cinematic); showFPS = c.v(.showFPS, showFPS)
        aimHelp = c.v(.aimHelp, aimHelp); fireMode = c.v(.fireMode, fireMode); leftHanded = c.v(.leftHanded, leftHanded)
        secondFire = c.v(.secondFire, secondFire); dodgeButton = c.v(.dodgeButton, dodgeButton); switchButton = c.v(.switchButton, switchButton)
        fireSize = c.v(.fireSize, fireSize); weaponSize = c.v(.weaponSize, weaponSize); weaponDistance = c.v(.weaponDistance, weaponDistance)
        sensitivity = c.v(.sensitivity, sensitivity); steadyAim = c.v(.steadyAim, steadyAim)
        master = c.v(.master, master); musicVolume = c.v(.musicVolume, musicVolume); musicInMatch = c.v(.musicInMatch, musicInMatch)
        sfxVolume = c.v(.sfxVolume, sfxVolume); voiceVolume = c.v(.voiceVolume, voiceVolume); hapticStrength = c.v(.hapticStrength, hapticStrength)
        crosshair = c.v(.crosshair, crosshair); crossColor = c.v(.crossColor, crossColor); crossSize = c.v(.crossSize, crossSize)
        hitMarker = c.v(.hitMarker, hitMarker); minimalHUD = c.v(.minimalHUD, minimalHUD); enemyTags = c.v(.enemyTags, enemyTags)
        offscreenArrows = c.v(.offscreenArrows, offscreenArrows); callouts = c.v(.callouts, callouts); spokenCallouts = c.v(.spokenCallouts, spokenCallouts)
        radar = c.v(.radar, radar); damageNumbers = c.v(.damageNumbers, damageNumbers); overheatWarning = c.v(.overheatWarning, overheatWarning)
        leagueNotes = c.v(.leagueNotes, leagueNotes); introOnLaunch = c.v(.introOnLaunch, introOnLaunch); dailyReminder = c.v(.dailyReminder, dailyReminder)
        colorBlind = c.v(.colorBlind, colorBlind); reduceMotion = c.v(.reduceMotion, reduceMotion); captions = c.v(.captions, captions)
        hudSize = c.v(.hudSize, hudSize); hudOpacity = c.v(.hudOpacity, hudOpacity); hudLayouts = c.v(.hudLayouts, hudLayouts)
        if !c.contains(.v38) { aimHelp = 0 }
        v38 = true
        if !c.contains(.v39) { musicInMatch = false }
        v39 = true
    }
}

/// One line of the Sparks history (Settings > Account > Sparks history). `source` is a key (SparkEntry.text).
struct SparkEntry: Codable, Equatable, Identifiable {
    var id: Double { date + Double(balance) * 1e-9 + Double(amount) * 1e-12 }
    var amount: Int
    var source: String
    var balance: Int
    var date: Double
    var test: Bool
    var text: String {
        switch source {
        case "start": return T("Balance before the history started", "الرصيد قبل بدء السجل")
        case "old": return T("Carried over from the old game", "منقول من اللعبة القديمة")
        case "match": return T("Match reward", "جائزة جولة")
        case "spin": return T("Daily spin", "اللفة اليومية")
        case "premium": return T("Premium spin", "اللفة المميزة")
        case "crate": return T("Crate", "صندوق")
        case "season": return T("Season reward", "جائزة الموسم")
        case "login": return T("Daily login reward", "جائزة الدخول اليومي")
        case "mission": return T("Daily mission", "مهمة يومية")
        case "tester": return T("Tester tool (TestFlight)", "أداة اختبار (TestFlight)")
        case "reset": return T("Test balance reset", "تصفير رصيد الاختبار")
        case "weapon": return T("Weapon unlocked", "فتح سلاح")
        case "skin": return T("Weapon skin", "شكل سلاح")
        case "cosmetic": return T("Store item", "غرض من المتجر")
        case "bundle": return T("Bundle", "باقة")
        default:
            if source.hasPrefix("iap:") { return T("Sparks pack", "باقة شرارات") + " · " + String(source.dropFirst(4)) }
            return source
        }
    }
}

/// One finished match in the history list (Profile screen).
struct MatchRecord: Codable, Equatable, Identifiable {
    var id: Double { date }
    var mode: String
    var score: Int
    var kills: Int
    var accuracy: Int
    var wave: Int
    var victory: Bool
    var date: Double
    /// Build 39: how long the run lasted (s) and whether it counts as a win (MatchResult.isWin). Nil in older saves.
    var seconds: Double?
    var won: Bool?
    var win: Bool { won ?? false }
}

/// League progress kept on the phone (Game Center boards come later, behind Flags.leaguesGC).
struct LeagueState: Codable, Equatable {
    var lp = 0                 // total League Points this season
    var week = ""              // ISO week key the weekly LP belongs to
    var weekLP = 0
    var season = ""            // season key (4-week block)
    var day = ""
    var runsToday = 0
    var tourney = ""           // weekend key
    var tourneyTries = 0
    var tourneyBest = 0
    var claimed: [String] = [] // season keys whose rewards were paid
    var lastSeasonTier: Int?
    init() {}
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        lp = c.v(.lp, lp); week = c.v(.week, week); weekLP = c.v(.weekLP, weekLP); season = c.v(.season, season)
        day = c.v(.day, day); runsToday = c.v(.runsToday, runsToday); tourney = c.v(.tourney, tourney)
        tourneyTries = c.v(.tourneyTries, tourneyTries); tourneyBest = c.v(.tourneyBest, tourneyBest); claimed = c.v(.claimed, claimed)
        lastSeasonTier = (try? c.decodeIfPresent(Int.self, forKey: .lastSeasonTier)) ?? nil
    }
}

/// Everything the game keeps on the phone (v3 starts a fresh save; Sparks from the old game carry over once).
struct Profile: Codable, Equatable {
    var name = "Guest"
    var signIn: SignInKind?
    /// Build 46: the spendable balance, always equal to the Sparks ledger's (x46.ledger); setting it records the
    /// difference in the ledger, so every path that changes Sparks stays mergeable across devices.
    var sparks = 0 { didSet { reconcileSparks() } }
    var xp = 0
    var ownedWeapons: [String] = ["vex"]
    /// "weapon.skin" keys bought or won (each weapon's default skin is always owned).
    var ownedSkins: [String] = []
    var equipped = "vex"
    var skins: [String: String] = [:]
    /// Best per mode (score; Boss Rush = clear time in centiseconds).
    var bests: [String: Int] = [:]
    /// Top three runs per mode (best first) for the results podium.
    var top3: [String: [Int]] = [:]
    var lastSpinDay: String?
    var matches = 0
    var shots = 0
    var hits = 0
    var kills = 0
    var settings = GameSettings()
    // build 37
    var onboarded = false
    var birthYear: Int?
    var safetyOK = false
    /// Cosmetic ids owned (beams, frames, backgrounds, gloves, emotes, titles ...).
    var cos: [String] = []
    /// Equipped cosmetic per category (Cosmetic.Cat raw value -> item id).
    var worn: [String: String] = [:]
    var shards = 0
    /// Crate pity counters ("premium.epic" -> opens since the last Epic or better).
    var pity: [String: Int] = [:]
    var crates = 0
    var history: [MatchRecord] = []
    var league = LeagueState()
    var bestWave = 0
    // build 38
    /// Where every Spark came from and went (newest first, last 200).
    var sparkLog: [SparkEntry] = []
    var tutorialSeen = false
    var loginDay: String?
    var loginStreak = 0
    var missionsDay = ""
    var missions: [String] = []
    var missionProgress: [String: Int] = [:]
    var missionsClaimed: [String] = []
    // build 39
    var x = Extras39()
    // build 40
    var x40 = Extras40()
    // build 41
    var x41 = Extras41()
    // build 43: Galaxy Play progress (credits, ships, weapons, missions, bosses, achievements, settings)
    var x43 = Extras43()
    // build 46: Sparks ledger, pass lock/restore, Game Center run records, trusted time
    var x46 = Extras46()

    init() {}

    /// Adds (or with a negative amount spends) Sparks and writes the reason in the history.
    /// Build 44 (owner: one currency): any Shards become Sparks 1:1. Returns how many were converted.
    mutating func convertShards() -> Int {
        guard shards > 0 else { return 0 }
        let n = shards
        shards = 0
        addSparks(n, "shards")
        return n
    }

    mutating func addSparks(_ n: Int, _ source: String, test: Bool = false) {
        guard n != 0 else { return }
        x46.ledger.add(n, device: Device46.id)
        sparks = x46.ledger.balance
        sparkLog.insert(SparkEntry(amount: n, source: source, balance: sparks, date: Date().timeIntervalSince1970, test: test), at: 0)
        if sparkLog.count > 200 { sparkLog = Array(sparkLog.prefix(200)) }
    }

    /// Years old this calendar year (nil = not asked yet).
    func age(now: Date = Date()) -> Int? {
        guard let y = birthYear else { return nil }
        return Calendar(identifier: .gregorian).component(.year, from: now) - y
    }
    /// Paid crates / premium spins are for adults only (Apple 3.1.1 + age 17+ rating).
    var adult: Bool { (age() ?? 0) >= 18 }
    func ownsCos(_ id: String) -> Bool {
        if Cosmetics.isDefault(id) || id.hasPrefix("flag.") || (id.hasPrefix("suit.") && Suits41.owned(id, level: level)) { return true }
        return cos.contains(id) && !passLocked(id)
    }
    func wearing(_ c: Cosmetic.Cat) -> String? {
        guard let w = worn[c.rawValue], !passLocked(w) else { return nil }
        return w
    }


    func owns(weapon id: String) -> Bool { ownedWeapons.contains(id) && !passLocked("weapon:" + id) }
    func owns(skin: String, of weapon: String) -> Bool {
        Catalog.weapon(weapon).defaultSkin == skin || (ownedSkins.contains(Catalog.skinKey(weapon, skin)) && !passLocked("skin:" + Catalog.skinKey(weapon, skin)))
    }
    func skin(for weapon: String) -> String {
        let s = skins[weapon] ?? Catalog.weapon(weapon).defaultSkin
        return owns(skin: s, of: weapon) ? s : Catalog.weapon(weapon).defaultSkin
    }
    var equippedWeapon: Weapon { Catalog.weapon(owns(weapon: equipped) ? equipped : "vex") }
    var equippedSkin: String { skin(for: equippedWeapon.id) }

    enum CodingKeys: String, CodingKey {
        case name, signIn, sparks, xp, ownedWeapons, ownedSkins, equipped, skins, bests, top3, lastSpinDay, matches, shots, hits, kills, settings
        case onboarded, birthYear, safetyOK, cos, worn, shards, pity, crates, history, league, bestWave
        case sparkLog, tutorialSeen, loginDay, loginStreak, missionsDay, missions, missionProgress, missionsClaimed
        case x, x40, x41, x43, x46
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Guest"
        signIn = try? c.decodeIfPresent(SignInKind.self, forKey: .signIn)
        sparks = (try? c.decodeIfPresent(Int.self, forKey: .sparks)) ?? 0
        xp = (try? c.decodeIfPresent(Int.self, forKey: .xp)) ?? 0
        ownedWeapons = (try? c.decodeIfPresent([String].self, forKey: .ownedWeapons)) ?? ["vex"]
        if !ownedWeapons.contains("vex") { ownedWeapons.insert("vex", at: 0) }
        ownedSkins = (try? c.decodeIfPresent([String].self, forKey: .ownedSkins)) ?? []
        equipped = (try? c.decodeIfPresent(String.self, forKey: .equipped)) ?? "vex"
        skins = (try? c.decodeIfPresent([String: String].self, forKey: .skins)) ?? [:]
        bests = (try? c.decodeIfPresent([String: Int].self, forKey: .bests)) ?? [:]
        top3 = (try? c.decodeIfPresent([String: [Int]].self, forKey: .top3)) ?? [:]
        lastSpinDay = try? c.decodeIfPresent(String.self, forKey: .lastSpinDay)
        matches = (try? c.decodeIfPresent(Int.self, forKey: .matches)) ?? 0
        shots = (try? c.decodeIfPresent(Int.self, forKey: .shots)) ?? 0
        hits = (try? c.decodeIfPresent(Int.self, forKey: .hits)) ?? 0
        kills = (try? c.decodeIfPresent(Int.self, forKey: .kills)) ?? 0
        settings = (try? c.decodeIfPresent(GameSettings.self, forKey: .settings)) ?? GameSettings()
        onboarded = c.v(.onboarded, false)
        birthYear = (try? c.decodeIfPresent(Int.self, forKey: .birthYear)) ?? nil
        safetyOK = c.v(.safetyOK, false)
        cos = c.v(.cos, [String]())
        worn = c.v(.worn, [String: String]())
        shards = c.v(.shards, 0)
        pity = c.v(.pity, [String: Int]())
        crates = c.v(.crates, 0)
        history = c.v(.history, [MatchRecord]())
        league = c.v(.league, LeagueState())
        bestWave = c.v(.bestWave, 0)
        sparkLog = c.v(.sparkLog, [SparkEntry]())
        tutorialSeen = c.v(.tutorialSeen, false)
        loginDay = (try? c.decodeIfPresent(String.self, forKey: .loginDay)) ?? nil
        loginStreak = c.v(.loginStreak, 0)
        missionsDay = c.v(.missionsDay, "")
        missions = c.v(.missions, [String]())
        missionProgress = c.v(.missionProgress, [String: Int]())
        missionsClaimed = c.v(.missionsClaimed, [String]())
        x = c.v(.x, Extras39())
        x40 = c.v(.x40, Extras40())
        x41 = c.v(.x41, Extras41())
        x43 = c.v(.x43, Extras43())
        x46 = c.v(.x46, Extras46())
        if !c.contains(.x46) {
            // build 46: the balance so far becomes the ledger's shared base (the same on every device that migrates the
            // same save, so a merge never counts it twice); the premium items already claimed are remembered for refunds
            x46 = Extras46()
            x46.ledger.base = max(0, sparks)
            x46.passItems = x.seasonPaid.sorted().compactMap { Season39.premium($0).item }
            x46.passSparks = x.seasonPaid.reduce(0) { $0 + Season39.premium($1).sparks }
            if x.season == "P1" || x.season.hasPrefix("S") {
                x46.s1Level = Season39.level(x.seasonXP)
                x46.s1Owned = x.seasonPremium
            }
        }
        sparks = x46.ledger.balance
        if !x.seconds.isFinite { x.seconds = 0 }
        if !x40.timeFixed {
            // build 40 (owner: hours played always 0.0): the time of the matches already in the history counts
            x.seconds = max(x.seconds, history.reduce(0.0) { sum, h in let t = h.seconds ?? 0; return sum + (t.isFinite ? max(0, t) : 0) })
            x40.timeFixed = true
        }
        if !c.contains(.x) {
            // build 39 (owner: levels must be earned the hard way): the old easy XP is re-counted on the new curve
            // from the matches already played, and the old league points are re-earned under the new rules
            xp = min(xp, Progression.xpToReach(3))
            league.lp = min(league.lp, 150)
            x.playerID = Extras39.newPlayerID()
        }
        // build 38: a save from before the history starts with one line for the balance it already had
        if sparkLog.isEmpty && sparks > 0 {
            sparkLog = [SparkEntry(amount: sparks, source: "start", balance: sparks, date: Date().timeIntervalSince1970, test: false)]
        }
        // players from build 36 already went through sign-in: they skip the new first-launch steps once
        if signIn != nil && !c.contains(.onboarded) { onboarded = true; safetyOK = true }
    }
}

final class ProfileStore: ObservableObject {
    static let key = "babylon.v3.profile"
    static let oldKey = "lumotag.profile.v1"
    /// Build 40: the richest save seen on this phone (a fresh-looking save never silently replaces it).
    static let backupKey = "babylon.v40.profile.best"
    let defaults: UserDefaults
    /// Set by an intended reset / account deletion: the next save may have less progress than the backup.
    var allowDowngradeOnce = false
    /// Build 41: the weight last written to the vault this session.
    private var vaultWeight = 0

    @Published var profile: Profile {
        didSet {
            if profile != oldValue { save() }
            if profile.settings.lang != oldValue.settings.lang { L.current = L.resolve(profile.settings.lang) }
        }
    }

    /// Build 46: how the save was found at launch (Settings > Account shows a line when a copy was refused).
    private(set) var integrity: SaveSeal.Verdict = .valid
    private(set) var quarantined = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let strict = SaveSeal.strict(defaults)
        let cp = SaveSeal.backend(defaults).checkpoint()
        func read(_ k: String) -> (p: Profile, v: SaveSeal.Verdict)? {
            guard let d = defaults.data(forKey: k), let p = try? JSONDecoder().decode(Profile.self, from: d) else { return nil }
            return (p, SaveSeal.check(d, sig: defaults.string(forKey: k + ".sig"), defaults))
        }
        let main = read(Self.key)
        let backup = read(Self.backupKey)
        var chosen: Profile?
        var verdict = SaveSeal.Verdict.valid
        if let m = main, SaveSeal.accepts(m.v, strict: strict) {
            // build 40 (bug A1): a save that looks never-played while the backup holds real progress comes back
            if m.p.looksFresh, let b = backup, !b.p.looksFresh, SaveSeal.accepts(b.v, strict: strict) { chosen = b.p; verdict = b.v } else { chosen = m.p; verdict = m.v }
        } else if let m = main {
            // build 46 (audit H1): an edited save is kept aside (never deleted) and the newest valid copy is used
            defaults.set(defaults.data(forKey: Self.key), forKey: Self.key + ".quarantine")
            quarantined = true
            let vaultOK = SaveVault41.load(defaults).filter { SaveSeal.accepts(SaveSeal.check($0.data, sig: $0.sig, defaults), strict: strict) }
            if let b = backup, SaveSeal.accepts(b.v, strict: strict) {
                chosen = b.p; verdict = b.v
            } else if let e = vaultOK.first(where: { $0.playerID == m.p.x.playerID }) ?? vaultOK.first,
                      let p = try? JSONDecoder().decode(Profile.self, from: e.data) {
                chosen = p; verdict = .valid
            } else {
                var p = m.p
                p.sanitizeUntrusted(checkpoint: cp)
                chosen = p; verdict = .tampered
            }
        } else if let d = defaults.data(forKey: Self.key), main == nil {
            // unreadable save: keep the bytes, never overwrite them with an empty profile
            defaults.set(d, forKey: Self.key + ".unreadable")
            if let b = backup, SaveSeal.accepts(b.v, strict: strict) { chosen = b.p; verdict = b.v }
        } else if let b = backup, SaveSeal.accepts(b.v, strict: strict) {
            chosen = b.p; verdict = b.v
        }
        if var p = chosen {
            if verdict == .foreignKey || verdict == .unsigned { p.sanitizeUntrusted(checkpoint: strict ? cp : nil) }
            profile = p
        } else {
            var p = Profile()
            if !defaults.bool(forKey: Self.oldImportedKey) {
                let old = Self.oldSparks(defaults)
                if old > 0 { p.addSparks(old, "old") }
                defaults.set(true, forKey: Self.oldImportedKey)
            }
            profile = p
        }
        integrity = verdict
        L.current = L.resolve(profile.settings.lang)
        if defaults === UserDefaults.standard { TrustedClock.shared.adoptSaved(profile.x46.timeHW) }
        writeNow()
        // build 41: every richer copy on this phone (any player ID) is kept so it can be brought back
        collectOldCopies()
    }
    static let oldImportedKey = "babylon.v46.oldImported"

    /// Sparks balance of the pre-v3 save (read once, best effort; the old save is left as it was).
    static let oldCap = 20_000
    static func oldSparks(_ d: UserDefaults) -> Int {
        var data = d.data(forKey: oldKey)
        if data == nil, let s = d.string(forKey: oldKey) { data = s.data(using: .utf8) }
        guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return 0 }
        // build 46 (audit H1): capped at what the old game could really hold for a free player, once per phone
        if let n = obj["sparks"] as? Int { return max(0, min(n, oldCap)) }
        if let n = obj["sparks"] as? Double, n.isFinite { return max(0, min(Int(n), oldCap)) }
        return 0
    }

    /// Build 46 (audit M3): saves are coalesced (one write per 0.3 s burst of changes) on the phone; tests and
    /// previews (other UserDefaults) still write at once.
    lazy var debounced: Bool = defaults === UserDefaults.standard && NSClassFromString("XCTestCase") == nil
    private var pendingSave: DispatchWorkItem?

    func save() {
        if !profile.x.seconds.isFinite { profile.x.seconds = 0; return }
        guard debounced else { writeNow(); return }
        pendingSave?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.pendingSave = nil; self?.writeNow() }
        pendingSave = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
    }

    /// Writes a pending save now (app going to the background).
    func flushSave() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        writeNow()
    }

    /// Encodes, seals (HMAC) and writes the save, its backup, the vault and the iCloud copy.
    func writeNow() {
        if !profile.x.seconds.isFinite { profile.x.seconds = 0 }
        let hw = TrustedClock.shared.highWater
        if hw > profile.x46.timeHW + 3_600 { profile.x46.timeHW = hw }
        guard let d = try? JSONEncoder().encode(profile) else { return }
        let sig = SaveSeal.seal(d, defaults)
        defaults.set(d, forKey: Self.key)
        defaults.set(sig, forKey: Self.key + ".sig")
        CloudSave.shared.push(d, sig: sig, profile: profile)
        // build 41: the richest save of this player ID also goes to the vault (cheap: only when it grew)
        if profile.progressWeight > vaultWeight {
            vaultWeight = profile.progressWeight
            SaveVault41.keep(profile, data: d, in: defaults)
        }
        // build 40: keep the richest save as a backup (an intended reset / delete replaces it)
        let bw = defaults.integer(forKey: Self.backupKey + ".w")
        if allowDowngradeOnce || profile.progressWeight >= bw {
            defaults.set(d, forKey: Self.backupKey)
            defaults.set(sig, forKey: Self.backupKey + ".sig")
            defaults.set(profile.progressWeight, forKey: Self.backupKey + ".w")
            allowDowngradeOnce = false
        }
        SaveSeal.backend(defaults).setCheckpoint(Checkpoint46(keyID: SaveSeal.keyID(defaults), sparks: profile.x46.ledger.balance, premium: profile.x.seasonPremium))
    }

    static let convertedKey = "babylon.shardsConverted.pending.v44"
    func update(_ change: (inout Profile) -> Void) {
        var p = profile
        change(&p)
        let n = p.convertShards()
        if n > 0 { UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.convertedKey) + n, forKey: Self.convertedKey) }
        profile = p
    }

    // MARK: - Spending

    @discardableResult
    func buyWeapon(_ id: String) -> Bool {
        let w = Catalog.weapon(id)
        guard !profile.owns(weapon: id), w.sellable, w.price > 0 || w.tier == 0, profile.sparks >= w.price, profile.level >= w.unlockLevel else { return false }
        update { $0.addSparks(-w.price, "weapon"); $0.ownedWeapons.append(id); $0.logPurchase("weapon:" + id, w.price) }
        return true
    }

    @discardableResult
    func buySkin(_ skin: String, for weapon: String) -> Bool {
        let s = Catalog.skin(skin)
        guard profile.owns(weapon: weapon), !profile.owns(skin: skin, of: weapon), profile.sparks >= s.price else { return false }
        update { $0.addSparks(-s.price, "skin"); $0.ownedSkins.append(Catalog.skinKey(weapon, skin)); $0.logPurchase("skin:" + Catalog.skinKey(weapon, skin), s.price) }
        return true
    }

    func equip(_ weapon: String, skin: String) {
        guard profile.owns(weapon: weapon), profile.owns(skin: skin, of: weapon) else { return }
        update { $0.equipped = weapon; $0.skins[weapon] = skin }
    }

    // MARK: - Match results

    /// Records a finished run; returns (new best?, place on the podium 0...2 or nil).
    /// Build 46: the value to send to Game Center after the last `record` (nil = nothing new that may be sent).
    var lastRankedBest: Int?

    @discardableResult
    func record(_ r: MatchResult, difficulty: GameDifficulty = .current) -> (newBest: Bool, place: Int?) {
        var newBest = false
        var place: Int?
        var rankedNew: Int?
        let now = TrustedClock.now()
        defer { lastRankedBest = rankedNew }
        update { p in
            p.matches += 1
            p.shots += r.shots
            p.hits += r.hits
            p.kills += r.kills
            // b46: run Sparks follow the daily curve (full for 8 runs, then half, a quarter, a fifth)
            p.addSparks(Int((Double(r.sparks) * Progression.dailyFactor(p.x.xpDay == Progression.dayKey(now) ? p.x.xpRuns : 0)).rounded()), "match")
            // b43: the only bigger per-run Sparks: the first win of each UTC day
            if r.isWin && !r.mode.party, p.x43.firstWinDay != Progression.dayKey(now) {
                p.x43.firstWinDay = Progression.dayKey(now)
                p.addSparks(Progression.firstWinSparks, "firstwin")
            }
            let got = p.gainXP(r.xp, now: now)
            p.x.lastXP = got
            p.x.seconds += max(0, r.seconds)
            if r.isWin { p.x.winsTotal += 1 }
            p.bestWave = max(p.bestWave, r.mode == .waves ? r.wave : 0)
            p.history.insert(MatchRecord(mode: r.mode.rawValue, score: r.score, kills: r.kills, accuracy: r.accuracy, wave: r.wave,
                                         victory: r.victory, date: Date().timeIntervalSince1970, seconds: r.seconds, won: r.isWin), at: 0)
            if p.history.count > 30 { p.history = Array(p.history.prefix(30)) }
            Season41.addMatch(&p, got: got, now: now)
            Season39.apply(r, to: &p)
            guard r.ranked, let v = r.rankValue else { return }
            let lower = r.mode.lowerIsBetter
            let key = r.mode.rawValue
            if let old = p.bests[key] {
                if lower ? v < old : v > old { p.bests[key] = v; newBest = true }
            } else { p.bests[key] = v; newBest = true }
            var list = p.top3[key] ?? []
            list.append(v)
            list.sort { lower ? $0 < $1 : $0 > $1 }
            list = Array(list.prefix(3))
            p.top3[key] = list
            place = list.firstIndex(of: v)
            // build 46 (audit C2): Game Center only gets plausible, non-Easy runs, each backed by a sealed run record
            if difficulty != .easy, GCIntegrity.plausible(r) {
                let old = p.x46.rankedBests[key]
                if old == nil || (lower ? v < (old ?? 0) : v > (old ?? 0)) {
                    p.x46.rankedBests[key] = v
                    p.x46.bestRuns[key] = RunRecord46(value: v, seconds: r.seconds, diff: difficulty.rawValue, t: now.timeIntervalSince1970)
                    rankedNew = v
                }
            }
        }
        return (newBest, place)
    }
}
