import Foundation
import Security

// Build 9 pure logic (unit-tested): brand names, age gate, name filter, stat maths, wheel layout,
// Game Center mapping + score sanity, online packet validation and rate limiting, player titles, keychain ledger.

// MARK: - Brand (one place to rename the game)

enum Brand {
    static let nameEN = "Babylon AR: Light Strike"
    static let nameAR = "بابل: معركة الضوء"
    static let shortEN = "Babylon AR"
    static let shortAR = "بابل"
    static var name: String { L.lang == .ar ? nameAR : nameEN }
    static var short: String { L.lang == .ar ? shortAR : shortEN }
    static let site = "https://irqus.com/lumotag/"
    static let privacyURL = URL(string: "https://irqus.com/lumotag/privacy/")
    static let supportURL = URL(string: "https://irqus.com/lumotag/support/")
    static let termsURL = URL(string: "https://irqus.com/lumotag/terms/")
    /// Apple's standard licence (EULA) the Terms build on.
    static let appleEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    /// Only our own https pages may be opened from the app.
    static func isSafeLink(_ u: URL?) -> Bool {
        guard let u, u.scheme == "https", let h = u.host else { return false }
        return h == "irqus.com" || h == "www.apple.com"
    }
}

// MARK: - Age gate (only the bracket is kept, never the birth date)

enum AgeBracket: String, Codable, CaseIterable {
    case under12, teen, adult
    /// Online matchmaking with strangers (auto-match): adults only; teens play with friends / invites.
    var autoMatch: Bool { self == .adult }
    var canPlay: Bool { self != .under12 }
}

struct AgeGate {
    static let cooldown: TimeInterval = 24 * 3600
    /// Build 25: 17+ (was 12+).
    static let minimumAge = 17
    /// Bracket for a year/month of birth on `now` (full years, birthday month counted as reached).
    static func bracket(year: Int, month: Int, now: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> AgeBracket? {
        let c = calendar.dateComponents([.year, .month], from: now)
        guard let ny = c.year, let nm = c.month, (1...12).contains(month), year >= ny - 120, year <= ny else { return nil }
        var age = ny - year
        if nm < month { age -= 1 }
        guard age >= 0 else { return nil }
        // build 25: the App Store rating is 17+. Under 17 cannot play (the `under12` case keeps its old name so saved
        // answers decode; it now means "under the minimum age"). 17 = teen (friends / invites online), 18+ adult.
        if age < AgeGate.minimumAge { return .under12 }
        return age < 18 ? .teen : .adult
    }

    private let defaults: UserDefaults
    private let key: String
    init(defaults: UserDefaults = .standard, key: String = "babylon.ageGate.v25") { self.defaults = defaults; self.key = key }

    var stored: AgeBracket? { (defaults.string(forKey: key + ".b")).flatMap(AgeBracket.init(rawValue:)) }
    var answeredAt: Date? { defaults.object(forKey: key + ".t") as? Date }

    /// Can the question be asked (again)? Always before the first answer; after an under-12 answer only once
    /// the 24 h cooldown has passed (a reinstall also clears it). Teens and adults are not asked again.
    func canAsk(now: Date = Date()) -> Bool {
        guard let b = stored else { return true }
        guard b == .under12, let t = answeredAt else { return false }
        return now.timeIntervalSince(t) >= Self.cooldown
    }

    func save(_ b: AgeBracket, now: Date = Date()) {
        defaults.set(b.rawValue, forKey: key + ".b")
        defaults.set(now, forKey: key + ".t")
    }
}

// MARK: - Terms version (the gate is shown again when the terms change)

enum TermsInfo {
    static let version = 1
}

// MARK: - Name filter (local player names; Game Center aliases come from Apple)

enum NameFilter {
    // Short conservative lists (EN + AR). Matching ignores case, spaces, digits-for-letters and Arabic diacritics.
    private static let blocked: [String] = [
        "fuck", "shit", "bitch", "cunt", "dick", "pussy", "nigg", "fag", "whore", "slut", "rape", "nazi", "hitler", "isis", "daesh",
        "كس", "زب", "شرموط", "قحب", "منيوك", "عير", "نيج", "خرا", "داعش", "كلب", "حمار", "زق", "طيز",
    ]
    static func normalise(_ s: String) -> String {
        let map: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i",
                                           "أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي"]
        let diacritics: Set<Character> = ["\u{064B}", "\u{064C}", "\u{064D}", "\u{064E}", "\u{064F}", "\u{0650}", "\u{0651}", "\u{0652}", "ـ"]
        var out = ""
        for ch in s.lowercased() where !ch.isWhitespace && !diacritics.contains(ch) && ch != "." && ch != "_" && ch != "-" {
            out.append(map[ch] ?? ch)
        }
        return out
    }
    static func isClean(_ s: String) -> Bool {
        let n = normalise(s)
        // whole-word check for very short Arabic words, substring for the rest
        for w in blocked {
            if w.count <= 3 && w.unicodeScalars.first.map({ $0.value >= 0x0600 && $0.value <= 0x06FF }) == true {
                if n == w || n.hasPrefix(w + " ") { return false }
                continue
            }
            if n.contains(w) { return false }
        }
        return true
    }
    /// Trims to 16 characters, drops control characters, and refuses blocked words (returns nil).
    static func sanitised(_ s: String) -> String? {
        let cleaned = String(s.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.map(Character.init)).trimmingCharacters(in: .whitespaces)
        let t = String(cleaned.prefix(16))
        guard !t.isEmpty, isClean(t) else { return nil }
        return t
    }
}

// MARK: - Stats maths

extension Stats {
    /// Hits that count for accuracy can never exceed shots (shotgun pellets count once per shot).
    var hitsCounted: Int { max(0, min(beamsLanded, beamsFired)) }
    /// 0...100, 0 when nothing was fired.
    var accuracyPercent: Int {
        guard beamsFired > 0 else { return 0 }
        return Int((Double(hitsCounted) / Double(beamsFired) * 100).rounded())
    }
}

// MARK: - Daily wheel layout

struct WheelLayout {
    let count: Int
    let radius: Double
    var sweep: Double { 360 / Double(max(1, count)) }
    /// Centre angle (degrees, 0 = up, clockwise) of segment i.
    func centre(_ i: Int) -> Double { (Double(i) + 0.5) * sweep }
    /// Rotation that brings segment i under the top pointer after `turns` full turns.
    func target(for i: Int, turns: Int = 5) -> Double { Double(turns) * 360 + (360 - centre(i)) }
    /// Radius at which labels sit and the arc length (points) available there for a label of this font size.
    var labelRadius: Double { radius * 0.64 }
    var labelArc: Double { 2 * .pi * labelRadius / Double(max(1, count)) * 0.86 }
    /// Which segment sits under the pointer for a wheel rotation (inverse of `target`).
    func segment(atRotation r: Double) -> Int {
        var a = (360 - r.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
        if a < 0 { a += 360 }
        return min(count - 1, Int(a / sweep))
    }
    /// Short label that always fits: numbers only (the icon says what it is).
    static func shortLabel(_ s: String) -> String {
        let digits = s.filter { $0.isNumber }
        return digits.isEmpty ? String(s.prefix(4)) : digits
    }
}

// MARK: - Game Center ids + score sanity

enum GCBoard: String, CaseIterable {
    case waves = "babylon.lb.waves"
    case defend = "babylon.lb.defend"
    case timeAttack = "babylon.lb.timeattack"
    case bossRush = "babylon.lb.bossrush"
    case wavesWeekly = "babylon.lb.waves.weekly"
    case online = "babylon.lb.online"

    static func board(for m: SoloModeKind) -> GCBoard {
        switch m { case .waves: return .waves; case .defend: return .defend; case .timeAttack: return .timeAttack; case .bossRush: return .bossRush }
    }
    /// Lower is better (Boss Rush is stored as a time in centiseconds).
    var ascending: Bool { self == .bossRush }
}

struct ScoreSanity {
    /// Most points one real minute of play can give (generous: max wave value × max kill rate + bonuses).
    static let maxPerMinute = 60_000
    static let maxWave = 200
    /// Accepts a score for submission only if it is plausible for how long the match really ran.
    static func plausible(score: Int, seconds: Double, wave: Int = 0) -> Bool {
        guard score >= 0, seconds.isFinite, seconds >= 5, seconds <= 4 * 3600, wave >= 0, wave <= maxWave else { return false }
        return Double(score) <= Double(maxPerMinute) * max(1, seconds / 60) + 5_000
    }
    /// Boss Rush clear time in centiseconds; a full clear faster than 45 s is not possible.
    static func plausibleRush(seconds: Double) -> Bool { seconds.isFinite && seconds >= 45 && seconds <= 3600 }
}

// MARK: - Online match packets (GameKit). Small, versioned, validated, rate-limited.

struct OnlinePacket: Codable, Equatable {
    enum Kind: String, Codable { case hello, seed, score, emote, done }
    var v: Int = 1
    var k: Kind
    var seed: UInt64? = nil
    var startIn: Double? = nil
    var score: Int? = nil
    var wave: Int? = nil
    var alive: Bool? = nil
    var emote: Int? = nil
    var t: Double? = nil        // sender's match clock (seconds since start)

    static let maxBytes = 256

    func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }

    /// Hostile-peer safe: size limit, version, field ranges. Never throws or crashes.
    static func decode(_ d: Data) -> OnlinePacket? {
        guard !d.isEmpty, d.count <= maxBytes, let p = try? JSONDecoder().decode(OnlinePacket.self, from: d), p.v == 1 else { return nil }
        switch p.k {
        case .hello: return p
        case .seed:
            guard p.seed != nil, let s = p.startIn, s.isFinite, s >= 0, s <= 15 else { return nil }
            return p
        case .score:
            guard let sc = p.score, sc >= 0, sc <= 50_000_000, let w = p.wave, w >= 0, w <= ScoreSanity.maxWave,
                  let t = p.t, t.isFinite, t >= 0, t <= 3600 else { return nil }
            return p
        case .emote:
            guard let e = p.emote, Emote.all.indices.contains(e) else { return nil }
            return p
        case .done:
            guard let sc = p.score, sc >= 0, sc <= 50_000_000 else { return nil }
            return p
        }
    }
}

/// Preset emotes only (no free text chat).
enum Emote {
    static let all: [(en: String, ar: String, symbol: String)] = [
        ("Good luck!", "بالتوفيق!", "hand.thumbsup.fill"),
        ("Nice shot!", "عاشت إيدك!", "scope"),
        ("Wow!", "يا سلام!", "sparkles"),
        ("GG", "لعب حلو", "hands.clap.fill"),
    ]
}

/// Token bucket per peer: at most `rate` messages a second with a small burst.
struct RateLimiter {
    var rate: Double = 8
    var burst: Double = 12
    private var tokens: [String: Double] = [:]
    private var last: [String: Double] = [:]
    init(rate: Double = 8, burst: Double = 12) { self.rate = rate; self.burst = burst }
    mutating func allow(_ peer: String, now: Double) -> Bool {
        let t0 = last[peer] ?? now
        var tk = min(burst, (tokens[peer] ?? burst) + (now - t0) * rate)
        last[peer] = now
        guard tk >= 1 else { tokens[peer] = tk; return false }
        tk -= 1
        tokens[peer] = tk
        return true
    }
}

/// A peer's reported score may only grow as fast as real play allows; otherwise it is clamped (never trusted).
struct PeerScore: Equatable {
    var score = 0
    var wave = 0
    var alive = true
    var t: Double = 0
    mutating func apply(_ p: OnlinePacket) {
        guard let s = p.score, let w = p.wave, let tt = p.t, tt >= t else { return }
        let maxGain = Double(ScoreSanity.maxPerMinute) * max(1.0 / 60, (tt - t) / 60) + 1_000
        score = min(s, score + Int(maxGain))
        wave = min(w, wave + 3)
        alive = p.alive ?? alive
        t = tt
    }
}

/// Shared waves: every phone builds the same wave list from the host's seed.
enum OnlineSeed {
    static func host(of ids: [String]) -> String? { ids.sorted().first }
    static func plans(seed: UInt64, waves: Int) -> [WavePlan] {
        var e = SoloEngine(seed: seed)
        return (0..<waves).map { _ in e.nextWave() }
    }
}

// MARK: - Player titles (earned in play, shown on the profile)

struct PlayerTitle: Identifiable, Equatable {
    let id: String, en: String, ar: String
    let need: (Profile) -> Bool
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    static func == (a: PlayerTitle, b: PlayerTitle) -> Bool { a.id == b.id }
    /// Build 20: every rank's name is also a title (listed first so the default title stays as before).
    static let all: [PlayerTitle] = RankStep.ladder.map { r in
        PlayerTitle(id: r.titleID, en: r.en, ar: r.ar) { Progression.level(for: $0.xp).level >= r.level }
    } + [
        PlayerTitle(id: "recruit", en: "Recruit of Uruk", ar: "مستجد أوروك") { _ in true },
        PlayerTitle(id: "scout", en: "Scout of the Marshes", ar: "كشّاف الأهوار") { $0.stats.drones >= 50 },
        PlayerTitle(id: "falcon", en: "Falcon of Mesopotamia", ar: "صقر الرافدين") { $0.stats.bestWave >= 10 },
        PlayerTitle(id: "guardian", en: "Guardian of Babylon", ar: "حارس بابل") { $0.stats.bosses >= 3 },
        PlayerTitle(id: "lion", en: "Lion of the Gate", ar: "أسد البوابة") { ($0.modeWins["bossRush"] ?? 0) >= 1 },
        PlayerTitle(id: "keeper", en: "Keeper of the Ziggurat", ar: "حامي الزقورة") { ($0.modeWins["defend"] ?? 0) >= 1 },
        PlayerTitle(id: "sharp", en: "Arrow of Sumer", ar: "سهم سومر") { $0.stats.beamsFired >= 100 && $0.stats.accuracyPercent >= 60 },
        PlayerTitle(id: "legend", en: "Legend of the Two Rivers", ar: "أسطورة دجلة والفرات") { Progression.level(for: $0.xp).level >= 20 },
    ]
    static func unlocked(_ p: Profile) -> [PlayerTitle] { all.filter { $0.need(p) } }
    static func current(_ p: Profile, chosen: String?) -> PlayerTitle {
        let u = unlocked(p)
        if let c = chosen, let t = u.first(where: { $0.id == c }) { return t }
        return u.last ?? all[0]
    }
}

// MARK: - Keychain store (purchase ledger lives here, not in UserDefaults)

enum Keychain {
    static let service = "com.irqus.lumotag.ledger"
    static func data(_ account: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
    @discardableResult
    static func set(_ d: Data, _ account: String) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        let upd: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let s = SecItemUpdate(base as CFDictionary, upd as CFDictionary)
        if s == errSecSuccess { return true }
        guard s == errSecItemNotFound else { return false }
        var add = base
        for (k, v) in upd { add[k] = v }
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
    /// Build 24 (Delete account & data): removes every Keychain item this app wrote (ledger cache, save seal key,
    /// flags). Purchases themselves live with the Apple ID and come back with Restore Purchases.
    static func wipeGame() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword] as CFDictionary)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
    }
}

// MARK: - Hang watchdog (main-thread stalls > 250 ms, shown in an optional debug overlay)

final class HangWatchdog: ObservableObject {
    static let shared = HangWatchdog()
    @Published private(set) var stalls: [String] = []
    @Published private(set) var worstMS: Int = 0
    private var timer: DispatchSourceTimer?
    private let q = DispatchQueue(label: "babylon.watchdog", qos: .utility)
    private var lastPong = DispatchTime.now()
    private var flagged = false
    static let thresholdMS = 250

    var running: Bool { timer != nil }

    func start() {
        guard timer == nil else { return }
        lastPong = .now()
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now() + 0.1, repeating: 0.1)
        t.setEventHandler { [weak self] in self?.check() }
        timer = t
        t.resume()
    }

    func stop() { timer?.cancel(); timer = nil }

    private func check() {
        let gap = Int((DispatchTime.now().uptimeNanoseconds - lastPong.uptimeNanoseconds) / 1_000_000)
        if gap > Self.thresholdMS && !flagged {
            flagged = true
            let msg = "stall ≥\(gap) ms"
            DispatchQueue.main.async { [weak self] in self?.record(msg, gap) }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.q.async { self.lastPong = .now(); self.flagged = false }
        }
    }

    private func record(_ s: String, _ ms: Int) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        var a = stalls
        a.append("\(f.string(from: Date())) \(s)")
        if a.count > 12 { a.removeFirst(a.count - 12) }
        stalls = a
        worstMS = max(worstMS, ms)
    }
}
