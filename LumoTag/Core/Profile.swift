import Foundation
import Combine

enum SignInKind: String, Codable { case gameCenter, guest, apple }

struct GameSettings: Codable, Equatable {
    var lang: Lang = .system
    var sound = true
    var music = true
    var haptics = true
    /// Battery saver: the lowest quality tier all the time.
    var batterySaver = false

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        lang = (try? c.decodeIfPresent(Lang.self, forKey: .lang)) ?? .system
        sound = (try? c.decodeIfPresent(Bool.self, forKey: .sound)) ?? true
        music = (try? c.decodeIfPresent(Bool.self, forKey: .music)) ?? true
        haptics = (try? c.decodeIfPresent(Bool.self, forKey: .haptics)) ?? true
        batterySaver = (try? c.decodeIfPresent(Bool.self, forKey: .batterySaver)) ?? false
    }
}

/// Everything the game keeps on the phone (v3 starts a fresh save; Sparks from the old game carry over once).
struct Profile: Codable, Equatable {
    var name = "Guest"
    var signIn: SignInKind?
    var sparks = 0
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

    init() {}

    var level: Int { 1 + xp / 1_000 }
    var levelProgress: Double { Double(xp % 1_000) / 1_000 }

    func owns(weapon id: String) -> Bool { ownedWeapons.contains(id) }
    func owns(skin: String, of weapon: String) -> Bool {
        Catalog.weapon(weapon).defaultSkin == skin || ownedSkins.contains(Catalog.skinKey(weapon, skin))
    }
    func skin(for weapon: String) -> String {
        let s = skins[weapon] ?? Catalog.weapon(weapon).defaultSkin
        return owns(skin: s, of: weapon) ? s : Catalog.weapon(weapon).defaultSkin
    }
    var equippedWeapon: Weapon { Catalog.weapon(owns(weapon: equipped) ? equipped : "vex") }
    var equippedSkin: String { skin(for: equippedWeapon.id) }

    enum CodingKeys: String, CodingKey {
        case name, signIn, sparks, xp, ownedWeapons, ownedSkins, equipped, skins, bests, top3, lastSpinDay, matches, shots, hits, kills, settings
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
    }
}

final class ProfileStore: ObservableObject {
    static let key = "babylon.v3.profile"
    static let oldKey = "lumotag.profile.v1"
    let defaults: UserDefaults

    @Published var profile: Profile {
        didSet {
            if profile != oldValue { save() }
            if profile.settings.lang != oldValue.settings.lang { L.current = L.resolve(profile.settings.lang) }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let d = defaults.data(forKey: Self.key), let p = try? JSONDecoder().decode(Profile.self, from: d) {
            profile = p
        } else {
            var p = Profile()
            p.sparks = Self.oldSparks(defaults)
            profile = p
        }
        L.current = L.resolve(profile.settings.lang)
        save()
    }

    /// Sparks balance of the pre-v3 save (read once, best effort; the old save is left as it was).
    static func oldSparks(_ d: UserDefaults) -> Int {
        var data = d.data(forKey: oldKey)
        if data == nil, let s = d.string(forKey: oldKey) { data = s.data(using: .utf8) }
        guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return 0 }
        if let n = obj["sparks"] as? Int { return max(0, min(n, 1_000_000)) }
        if let n = obj["sparks"] as? Double { return max(0, min(Int(n), 1_000_000)) }
        return 0
    }

    func save() {
        if let d = try? JSONEncoder().encode(profile) { defaults.set(d, forKey: Self.key) }
    }

    func update(_ change: (inout Profile) -> Void) {
        var p = profile
        change(&p)
        profile = p
    }

    // MARK: - Spending

    @discardableResult
    func buyWeapon(_ id: String) -> Bool {
        let w = Catalog.weapon(id)
        guard !profile.owns(weapon: id), profile.sparks >= w.price else { return false }
        update { $0.sparks -= w.price; $0.ownedWeapons.append(id) }
        return true
    }

    @discardableResult
    func buySkin(_ skin: String, for weapon: String) -> Bool {
        let s = Catalog.skin(skin)
        guard profile.owns(weapon: weapon), !profile.owns(skin: skin, of: weapon), profile.sparks >= s.price else { return false }
        update { $0.sparks -= s.price; $0.ownedSkins.append(Catalog.skinKey(weapon, skin)) }
        return true
    }

    func equip(_ weapon: String, skin: String) {
        guard profile.owns(weapon: weapon), profile.owns(skin: skin, of: weapon) else { return }
        update { $0.equipped = weapon; $0.skins[weapon] = skin }
    }

    // MARK: - Match results

    /// Records a finished run; returns (new best?, place on the podium 0...2 or nil).
    @discardableResult
    func record(_ r: MatchResult) -> (newBest: Bool, place: Int?) {
        var newBest = false
        var place: Int?
        update { p in
            p.matches += 1
            p.shots += r.shots
            p.hits += r.hits
            p.kills += r.kills
            p.sparks += r.sparks
            p.xp += r.xp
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
        }
        return (newBest, place)
    }
}
