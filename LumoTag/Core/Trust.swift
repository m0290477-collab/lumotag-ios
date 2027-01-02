import CryptoKit
import Foundation
import Security

// MARK: - Build 46 "Trust & Stability" (audit ECON-SEC 2027-01-02: C1, C2, H1-H4)
//
// Everything here runs on the phone, free, with no server of ours:
// - the save is sealed with an HMAC-SHA256 whose 32-byte key lives in the Keychain (iCloud Keychain brings it to a new
//   phone); a copy whose seal does not match is quarantined and an older valid copy is used instead;
// - Sparks are a per-device counter ledger (earned / spent per device, purchases by transaction id) so two phones on one
//   Apple ID merge without losing paid Sparks and without bringing spent Sparks back;
// - day-based rewards read a trusted clock that never goes backwards and ignores clock jumps inside one boot;
// - Game Center only ever receives plausible, non-Easy bests that a sealed run record backs.

// MARK: Device id

enum Device46 {
    static let key = "babylon.v46.device"
    /// A random id for this install (never the hardware id). Names this phone's counters in the Sparks ledger.
    static var id: String = {
        if let s = UserDefaults.standard.string(forKey: key), !s.isEmpty { return s }
        let s = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased()
        UserDefaults.standard.set(s, forKey: key)
        return s
    }()
}

// MARK: Sparks ledger

/// Sparks as a mergeable ledger: `base` (the balance carried over from before build 46), what each device earned and
/// spent (only ever grows), every App Store purchase by its transaction id, and the refunded transaction ids.
/// Merging two copies takes the larger counter of each device and the union of purchases / refunds, so the balance of a
/// merge is exact: nothing paid is lost and nothing spent comes back.
struct SparkLedger46: Codable, Equatable {
    var base = 0
    var earned: [String: Int] = [:]
    var spent: [String: Int] = [:]
    var iap: [String: Int] = [:]
    var revoked: [String] = []

    init() {}
    enum CodingKeys: String, CodingKey { case base, earned, spent, iap, revoked }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        base = c.v(.base, 0); earned = c.v(.earned, [String: Int]()); spent = c.v(.spent, [String: Int]())
        iap = c.v(.iap, [String: Int]()); revoked = c.v(.revoked, [String]())
    }

    /// The real balance; negative after a refund of Sparks already spent (a debt that later earnings pay off).
    var raw: Int {
        let gone = Set(revoked)
        let paid = iap.reduce(0) { $0 + (gone.contains($1.key) ? 0 : max(0, $1.value)) }
        return base + earned.values.reduce(0) { $0 + max(0, $1) } - spent.values.reduce(0) { $0 + max(0, $1) } + paid
    }
    /// What the player sees and can spend (never below zero).
    var balance: Int { max(0, raw) }

    mutating func add(_ n: Int, device: String) {
        if n > 0 { earned[device, default: 0] += n } else if n < 0 { spent[device, default: 0] += -n }
    }
    /// A verified App Store purchase. False when this transaction was already counted (on any device).
    @discardableResult
    mutating func credit(tx: String, _ n: Int) -> Bool {
        guard n > 0, !tx.isEmpty, iap[tx] == nil, !revoked.contains(tx) else { return false }
        iap[tx] = n
        return true
    }
    /// A refunded purchase: its Sparks come off the balance once. `legacyGranted` = paid by a build before 46 (not in
    /// `iap`), taken back through this device's spent counter. Returns the Sparks taken back.
    @discardableResult
    mutating func revoke(tx: String, amount: Int, legacyGranted: Bool, device: String) -> Int {
        guard !tx.isEmpty, !revoked.contains(tx) else { return 0 }
        revoked.append(tx)
        if let n = iap[tx] { return n }
        if legacyGranted && amount > 0 { spent[device, default: 0] += amount; return amount }
        return 0
    }
    static func merge(_ a: SparkLedger46, _ b: SparkLedger46) -> SparkLedger46 {
        var m = SparkLedger46()
        m.base = max(a.base, b.base)
        m.earned = a.earned.merging(b.earned) { max($0, $1) }
        m.spent = a.spent.merging(b.spent) { max($0, $1) }
        m.iap = a.iap.merging(b.iap) { max($0, $1) }
        m.revoked = Array(Set(a.revoked).union(b.revoked)).sorted()
        return m
    }
}

/// One ranked run that backs a Game Center best (kept in the sealed save).
struct RunRecord46: Codable, Equatable {
    var value: Int
    var seconds: Double
    var diff: String
    var t: Double
}

/// Everything build 46 adds to the save (tolerant; older saves decode with defaults).
struct Extras46: Codable, Equatable {
    var ledger = SparkLedger46()
    /// False only while an older save still has to move its balance into the ledger (set by Profile decoding).
    var migrated = true
    /// Reward strings the premium pass gave ("suit.15", "weapon:arc@3", "skin:storm.solar").
    var passItems: [String] = []
    /// The pass was refunded: its items are locked (kept, not deleted) until it is bought / restored again.
    var passRevoked = false
    /// Sparks the premium track paid (taken back once on a refund, given back on a restore).
    var passSparks = 0
    var passClawed = 0
    /// Highest Season 1 level reached, and whether Season 1 premium was ever owned (restore in any season).
    var s1Level = 0
    var s1Owned = false
    /// Game Center bests: only non-Easy, plausible runs, each with its run record.
    var rankedBests: [String: Int] = [:]
    var bestRuns: [String: RunRecord46] = [:]
    /// The trusted clock's high-water mark (a reinstall keeps it through the save).
    var timeHW: Double = 0
    /// Weapons whose Mythic version was earned through mastery.
    var mythicEarned: [String] = []
    /// Codex entries already opened (only the "new" dot).
    var codexSeen: [String] = []

    init() {}
    enum CodingKeys: String, CodingKey {
        case ledger, migrated, passItems, passRevoked, passSparks, passClawed, s1Level, s1Owned, rankedBests, bestRuns, timeHW, mythicEarned, codexSeen
    }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        ledger = c.v(.ledger, SparkLedger46()); migrated = c.v(.migrated, true)
        passItems = c.v(.passItems, [String]()); passRevoked = c.v(.passRevoked, false)
        passSparks = c.v(.passSparks, 0); passClawed = c.v(.passClawed, 0)
        s1Level = c.v(.s1Level, 0); s1Owned = c.v(.s1Owned, false)
        rankedBests = c.v(.rankedBests, [String: Int]()); bestRuns = c.v(.bestRuns, [String: RunRecord46]())
        timeHW = c.v(.timeHW, 0.0); if !timeHW.isFinite { timeHW = 0 }
        mythicEarned = c.v(.mythicEarned, [String]()); codexSeen = c.v(.codexSeen, [String]())
    }
}

// MARK: - Seal (HMAC-SHA256, Keychain key)

struct Checkpoint46: Codable, Equatable {
    var keyID: String
    var sparks: Int
    var premium: Bool
}

protocol SealBackend: AnyObject {
    func loadKey() -> Data?
    func storeKey(_ d: Data)
    func checkpoint() -> Checkpoint46?
    func setCheckpoint(_ c: Checkpoint46)
}

/// The phone's real store: the key in the Keychain (synchronizable, so iCloud Keychain carries it to a new phone),
/// the checkpoint in the Keychain (this device only).
final class KeychainSealBackend: SealBackend {
    static let service = "com.irqus.lumotag.seal"
    static let keyAccount = "babylon.savekey.v46"
    static let cpAccount = "babylon.checkpoint.v46"
    static let fallbackKey = "babylon.v46.k.fallback"
    private var cached: Data?

    func loadKey() -> Data? {
        if let c = cached { return c }
        // b47 (security review): the key lives ONLY in the Keychain. A build-46 phone that had to keep it in
        // UserDefaults moves it into the Keychain once (so its sealed save stays valid); the plain copy is always erased.
        let legacy = UserDefaults.standard.data(forKey: Self.fallbackKey)
        if legacy != nil { UserDefaults.standard.removeObject(forKey: Self.fallbackKey) }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Self.service,
                                kSecAttrAccount as String: Self.keyAccount, kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data, d.count == 32 { cached = d; return d }
        if let d = legacy, d.count == 32, addToKeychain(d) { cached = d; return d }
        return nil
    }

    /// Writes the key to the Keychain (iCloud Keychain first, then this device only). Never to UserDefaults.
    @discardableResult
    private func addToKeychain(_ d: Data) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Self.service,
                                   kSecAttrAccount as String: Self.keyAccount, kSecValueData as String: d]
        var sync = base
        sync[kSecAttrSynchronizable as String] = kCFBooleanTrue
        sync[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        if SecItemAdd(sync as CFDictionary, nil) == errSecSuccess { return true }
        var local = base
        local[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(local as CFDictionary, nil) == errSecSuccess
    }

    func storeKey(_ d: Data) {
        // b47: no UserDefaults fallback. If the Keychain refuses (very rare), the key stays in memory for this launch
        // only: the save is still written, and next launch treats it as unsigned (non-strict, since the checkpoint
        // also lives in the Keychain) instead of trusting a key anyone could read from the app's preferences.
        cached = d
        addToKeychain(d)
    }

    func checkpoint() -> Checkpoint46? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Self.service,
                                kSecAttrAccount as String: Self.cpAccount, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return try? JSONDecoder().decode(Checkpoint46.self, from: d)
    }

    func setCheckpoint(_ c: Checkpoint46) {
        guard let d = try? JSONEncoder().encode(c) else { return }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Self.service, kSecAttrAccount as String: Self.cpAccount]
        let upd: [String: Any] = [kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let s = SecItemUpdate(base as CFDictionary, upd as CFDictionary)
        guard s == errSecItemNotFound else { return }
        var add = base
        for (k, v) in upd { add[k] = v }
        _ = SecItemAdd(add as CFDictionary, nil)
    }
}

/// Tests and previews (any UserDefaults other than .standard): key and checkpoint live next to the save.
final class DefaultsSealBackend: SealBackend {
    let d: UserDefaults
    init(_ d: UserDefaults) { self.d = d }
    func loadKey() -> Data? { d.data(forKey: "babylon.v46.k") }
    func storeKey(_ k: Data) { d.set(k, forKey: "babylon.v46.k") }
    func checkpoint() -> Checkpoint46? { d.data(forKey: "babylon.v46.cp").flatMap { try? JSONDecoder().decode(Checkpoint46.self, from: $0) } }
    func setCheckpoint(_ c: Checkpoint46) { if let x = try? JSONEncoder().encode(c) { d.set(x, forKey: "babylon.v46.cp") } }
}

enum SaveSeal {
    enum Verdict: Equatable { case valid, unsigned, foreignKey, tampered }
    static let keychain = KeychainSealBackend()

    static func backend(_ d: UserDefaults) -> SealBackend {
        d === UserDefaults.standard ? keychain : DefaultsSealBackend(d)
    }

    static func key(_ d: UserDefaults) -> SymmetricKey {
        let b = backend(d)
        if let k = b.loadKey() { return SymmetricKey(data: k) }
        var bytes = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            bytes = (0..<32).map { _ in UInt8.random(in: 0...255) }
        }
        let k = Data(bytes)
        b.storeKey(k)
        return SymmetricKey(data: b.loadKey() ?? k)
    }

    static func keyID(_ k: SymmetricKey) -> String {
        let raw = k.withUnsafeBytes { Data($0) }
        return SHA256.hash(data: raw).prefix(6).map { String(format: "%02x", $0) }.joined()
    }
    static func keyID(_ d: UserDefaults) -> String { keyID(key(d)) }

    /// "v1:<key id>:<base64 HMAC>".
    static func seal(_ data: Data, _ d: UserDefaults) -> String {
        let k = key(d)
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: k)
        return "v1:" + keyID(k) + ":" + Data(mac).base64EncodedString()
    }

    static func check(_ data: Data, sig: String?, _ d: UserDefaults) -> Verdict {
        guard let sig, sig.hasPrefix("v1:") else { return .unsigned }
        let parts = sig.split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count == 3 else { return .tampered }
        let k = key(d)
        guard parts[1] == keyID(k) else { return .foreignKey }
        guard let mac = Data(base64Encoded: parts[2]) else { return .tampered }
        return HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: data, using: k) ? .valid : .tampered
    }

    /// True once this phone has written sealed saves with its current key: from then on an unsigned or foreign copy
    /// is treated as edited.
    static func strict(_ d: UserDefaults) -> Bool { backend(d).checkpoint()?.keyID == keyID(d) }

    /// Can a copy be trusted on this phone?
    static func accepts(_ v: Verdict, strict: Bool) -> Bool {
        switch v {
        case .valid: return true
        case .unsigned, .foreignKey: return !strict
        case .tampered: return false
        }
    }
}

// MARK: - Trusted clock

/// Build 46 (audit H2): the time every daily / weekly reward reads. It never goes back below the latest moment it has
/// seen, ignores clock jumps inside one boot (it follows the monotonic uptime instead), is re-anchored by the Date of
/// an apple.com answer and by App Store signed dates, and after a reboot with no internet moves at most 26 hours past
/// the last trusted moment (fail closed: rewards wait for the real day instead of trusting the phone clock).
final class TrustedClock {
    static let shared = TrustedClock()
    static func now() -> Date { shared.now() }

    var wall: () -> Date = { Date() }
    var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    var bootID: () -> String = { TrustedClock.bootSession() }
    var defaults: UserDefaults = .standard
    static let storeKey = "babylon.v46.clock"
    static let tolerance: Double = 300
    static let maxOfflineJump: Double = 26 * 3_600

    enum Trust: String { case fresh, continuous, offlineBoot, verified }
    struct Sample: Codable, Equatable { var trusted: Double; var uptime: Double; var boot: String; var verified: Bool }
    private struct Stored: Codable { var hw: Double; var sample: Sample? }

    private let lock = NSLock()
    private var loaded = false
    private var sample: Sample?
    private(set) var highWater: Double = 0
    private(set) var trust: Trust = .fresh
    private var persistedAt: Double = -1_000
    private var lastNet: Double = -1_000

    /// Tests: forget everything and read from `defaults` again.
    func reset(defaults d: UserDefaults? = nil) {
        lock.lock(); defer { lock.unlock() }
        if let d { defaults = d }
        loaded = false; sample = nil; highWater = 0; trust = .fresh; persistedAt = -1_000; lastNet = -1_000
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let d = defaults.data(forKey: Self.storeKey), let s = try? JSONDecoder().decode(Stored.self, from: d) {
            highWater = s.hw.isFinite ? s.hw : 0
            sample = s.sample
        }
    }

    private func persist(_ up: Double, force: Bool = false) {
        guard force || up - persistedAt > 30 || up < persistedAt else { return }
        persistedAt = up
        if let d = try? JSONEncoder().encode(Stored(hw: highWater, sample: sample)) { defaults.set(d, forKey: Self.storeKey) }
    }

    func now() -> Date {
        lock.lock(); defer { lock.unlock() }
        load()
        let w = wall().timeIntervalSince1970, up = uptime(), boot = bootID()
        var t: Double
        var newSample = false
        if let s = sample, s.boot == boot, up >= s.uptime {
            let expected = s.trusted + (up - s.uptime)
            if abs(w - expected) <= Self.tolerance {
                t = w
            } else {
                t = expected
            }
            trust = s.verified ? .verified : .continuous
        } else if highWater > 0 {
            t = min(max(w, highWater), highWater + Self.maxOfflineJump)
            trust = .offlineBoot
            newSample = true
        } else {
            t = w
            trust = .fresh
            newSample = true
        }
        if trust != .verified { t = max(t, highWater) }
        if newSample { sample = Sample(trusted: t, uptime: up, boot: boot, verified: false) }
        highWater = max(highWater, t)
        persist(up, force: newSample)
        return Date(timeIntervalSince1970: t)
    }

    /// A time Apple vouched for (HTTP Date of apple.com): it becomes the anchor, even when it is earlier.
    func verified(_ date: Date) {
        lock.lock(); defer { lock.unlock() }
        load()
        let up = uptime()
        let t = date.timeIntervalSince1970
        guard t.isFinite, t > 1_700_000_000 else { return }
        sample = Sample(trusted: t, uptime: up, boot: bootID(), verified: true)
        highWater = t
        trust = .verified
        persist(up, force: true)
    }

    /// A reinstall: the high-water mark kept in the (sealed) save becomes the floor when this phone has none.
    func adoptSaved(_ t: Double) {
        lock.lock(); defer { lock.unlock() }
        load()
        guard t.isFinite, t > 1_700_000_000, highWater == 0 else { return }
        highWater = t
        persist(uptime(), force: true)
    }

    /// A signed App Store date (a purchase cannot be signed in the future): the clock never reads earlier than it.
    func raiseFloor(_ date: Date) {
        lock.lock(); defer { lock.unlock() }
        load()
        let t = date.timeIntervalSince1970
        guard t.isFinite, t > highWater else { return }
        highWater = t
        if var s = sample, s.boot == bootID() {
            let up = uptime()
            let expected = s.trusted + (up - s.uptime)
            if expected < t { s.trusted = t; s.uptime = up; sample = s }
        }
        persist(uptime(), force: true)
    }

    /// Asks apple.com for the time (HEAD, no data sent but the request itself), at most every 10 minutes.
    func refreshFromNetwork() {
        let up = uptime()
        lock.lock()
        let due = up - lastNet > 600 || up < lastNet
        if due { lastNet = up }
        lock.unlock()
        guard due, let url = URL(string: "https://www.apple.com/") else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 8)
        req.httpMethod = "HEAD"
        let sent = uptime()
        URLSession.shared.dataTask(with: req) { [weak self] _, resp, _ in
            guard let self, let h = resp as? HTTPURLResponse, let s = h.value(forHTTPHeaderField: "Date"), let d = Self.parseHTTPDate(s) else { return }
            let rtt = max(0, self.uptime() - sent)
            self.verified(d.addingTimeInterval(min(rtt / 2, 5)))
        }.resume()
    }

    static func parseHTTPDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: s)
    }

    /// The kernel's boot session id (changes only on a reboot, not when the clock is changed).
    static func bootSession() -> String {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0, size < 256 else { return "?" }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buf, &size, nil, 0) == 0 else { return "?" }
        return String(cString: buf)
    }
}

// MARK: - Game Center integrity

enum GCIntegrity {
    /// Most points a second a real run can make (kills + wave bonuses, generous).
    static func maxPerSecond(_ m: GameMode) -> Double { m.galaxy ? 900 : 450 }
    /// Absolute ceilings per board (generous: several times the best runs measured in tests).
    static let ceiling: [GameMode: Int] = [.waves: 400_000, .timeAttack: 90_000, .astro: 600_000, .trial: 200_000, .station: 250_000, .tunnel: 1_500_000]
    /// Boss Rush: the fastest clear a human can make (centiseconds).
    static let bossRushMin = 4_500

    static func valueOK(_ mode: GameMode, _ v: Int) -> Bool {
        guard v > 0 else { return false }
        if mode.lowerIsBetter { return v >= bossRushMin && v <= 360_000 }
        return v <= (ceiling[mode] ?? 250_000)
    }

    /// A finished run that may count for Game Center.
    static func plausible(_ r: MatchResult) -> Bool {
        guard r.ranked, r.seconds.isFinite, let v = r.rankValue, valueOK(r.mode, v) else { return false }
        if r.mode.lowerIsBetter { return r.seconds * 100 >= Double(bossRushMin) - 1 }
        return Double(v) <= maxPerSecond(r.mode) * max(10, r.seconds) + 5_000
    }

    /// The bests the game may send to Game Center: non-Easy, plausible, backed by a run record.
    static func submittable(_ p: Profile) -> [(mode: GameMode, value: Int)] {
        GameMode.allCases.compactMap { m -> (mode: GameMode, value: Int)? in
            guard m.board != nil, let v = p.x46.rankedBests[m.rawValue], let run = p.x46.bestRuns[m.rawValue],
                  run.value == v, run.diff != GameDifficulty.easy.rawValue, valueOK(m, v) else { return nil }
            if !m.lowerIsBetter && Double(v) > maxPerSecond(m) * max(10, run.seconds) + 5_000 { return nil }
            return (mode: m, value: v)
        }
    }
}

// MARK: - Profile helpers

extension Profile {
    /// Keeps `sparks` and the ledger in step (called by the `sparks` observer).
    mutating func reconcileSparks() {
        let b = x46.ledger.balance
        guard sparks != b else { return }
        x46.ledger.add(sparks - x46.ledger.raw, device: Device46.id)
        sparks = x46.ledger.balance
    }

    /// A verified Sparks pack; false when this transaction was already paid (on any device of this save).
    @discardableResult
    mutating func addIAP(tx: String, sparks n: Int, source: String, test: Bool) -> Bool {
        guard x46.ledger.credit(tx: tx, n) else { return false }
        sparks = x46.ledger.balance
        sparkLog.insert(SparkEntry(amount: n, source: source, balance: sparks, date: Date().timeIntervalSince1970, test: test), at: 0)
        if sparkLog.count > 200 { sparkLog = Array(sparkLog.prefix(200)) }
        return true
    }

    /// A refunded Sparks pack: its Sparks come off (the shown balance stops at 0; the rest is paid off by play).
    @discardableResult
    mutating func revokeIAP(tx: String, sparks n: Int, legacyGranted: Bool) -> Int {
        let took = x46.ledger.revoke(tx: tx, amount: n, legacyGranted: legacyGranted, device: Device46.id)
        guard took > 0 else { return 0 }
        sparks = x46.ledger.balance
        sparkLog.insert(SparkEntry(amount: -took, source: "refund", balance: sparks, date: Date().timeIntervalSince1970, test: false), at: 0)
        if sparkLog.count > 200 { sparkLog = Array(sparkLog.prefix(200)) }
        return took
    }

    /// XP from missions, the daily spin and mastery: no daily curve, but it counts for lifetime XP (audit L1).
    mutating func addBonusXP(_ n: Int) {
        guard n > 0 else { return }
        xp = min(xp + n, Progression.xpToReach(Progression.maxLevel))
        x.lifetimeXP += n
    }

    /// Is this reward locked because the pass that gave it was refunded?
    func passLocked(_ reward: String) -> Bool { x46.passRevoked && x46.passItems.contains(reward) }

    /// Reward string of a weapon id / cosmetic id.
    static func weaponReward(_ id: String) -> String { "weapon:" + id }

    /// Build 46: lock every premium-pass item and take back the premium-track Sparks (refund).
    mutating func revokePass() {
        guard !x46.passRevoked else { return }
        x46.passRevoked = true
        x.seasonPremium = false
        let owe = max(0, x46.passSparks - x46.passClawed)
        if owe > 0 { addSparks(-owe, "refund"); x46.passClawed += owe }
        if passLocked(Profile.weaponReward(equipped)) { equipped = "vex" }
        for (k, v) in worn where passLocked(v) { worn[k] = nil }
    }

    /// The pass is owned again (bought again / restored): items unlock and the Sparks come back.
    mutating func unrevokePass() {
        guard x46.passRevoked else { return }
        x46.passRevoked = false
        if x46.passClawed > 0 { addSparks(x46.passClawed, "season"); x46.passClawed = 0 }
    }

    /// Records a reward the premium track gave.
    mutating func notePassReward(_ r: Season39.Reward) {
        if let i = r.item, !x46.passItems.contains(i) { x46.passItems.append(i) }
        x46.passSparks += max(0, r.sparks)
    }

    /// Season 1 premium owned but the season is over: grant its premium items (up to the level reached in Season 1,
    /// or all of them when this phone never saw that level, the Apple-safe choice for a restore).
    mutating func restoreSeason1Items() {
        x46.s1Owned = true
        let top = x46.s1Level > 0 ? min(Season39.levels, x46.s1Level) : Season39.levels
        guard top >= 1 else { return }
        for lv in 1...top {
            let r = Season39.premium(lv)
            guard let i = r.item else { continue }
            if !x46.passItems.contains(i) { x46.passItems.append(i) }
            if !Crates.owns(self, i) { Crates.grant(&self, i) }
        }
    }

    /// Fields a copy we could not verify may not bring along (premium comes back from StoreKit, Game Center runs are
    /// recorded again).
    mutating func sanitizeUntrusted(checkpoint cp: Checkpoint46?) {
        x46.bestRuns = [:]
        x46.rankedBests = [:]
        if let cp {
            if sparks > cp.sparks { sparks = cp.sparks }
            if !cp.premium { x.seasonPremium = false }
        } else {
            x.seasonPremium = false
        }
    }
}

// MARK: - Field-by-field merge (iCloud, two phones on one Apple ID)

enum SaveMerge46 {
    static func union(_ a: [String], _ b: [String]) -> [String] {
        var out = a
        var seen = Set(a)
        for x in b where !seen.contains(x) { out.append(x); seen.insert(x) }
        return out
    }
    static func maxDict(_ a: [String: Int], _ b: [String: Int]) -> [String: Int] { a.merging(b) { max($0, $1) } }
    static func later(_ a: String?, _ b: String?) -> String? {
        switch (a, b) {
        case (nil, nil): return nil
        case (let x?, nil): return x
        case (nil, let y?): return y
        case (let x?, let y?): return x >= y ? x : y
        }
    }
    static func seasonNumber(_ k: String) -> Int { k.hasPrefix("P") ? (Int(k.dropFirst()) ?? 0) : 0 }

    /// The merge of two copies of the SAME player (same player id). Lists are unions, counters maxima, Sparks the
    /// ledger merge, settings and looks from the newer copy. Different players are never merged (see `sameLineage`).
    static func merge(_ a: Profile, _ b: Profile) -> Profile {
        let bNewer = b.x.savedAt > a.x.savedAt
        let newer = bNewer ? b : a
        let older = bNewer ? a : b
        var m = newer
        m.x46.ledger = SparkLedger46.merge(a.x46.ledger, b.x46.ledger)
        m.sparks = m.x46.ledger.balance
        m.ownedWeapons = union(newer.ownedWeapons, older.ownedWeapons)
        m.ownedSkins = union(newer.ownedSkins, older.ownedSkins)
        m.cos = union(newer.cos, older.cos)
        m.xp = max(a.xp, b.xp)
        m.matches = max(a.matches, b.matches); m.shots = max(a.shots, b.shots); m.hits = max(a.hits, b.hits); m.kills = max(a.kills, b.kills)
        m.bestWave = max(a.bestWave, b.bestWave)
        m.crates = max(a.crates, b.crates)
        m.pity = maxDict(a.pity, b.pity)
        for (k, v) in older.bests {
            let lower = GameMode(rawValue: k)?.lowerIsBetter ?? false
            if let cur = m.bests[k] { m.bests[k] = lower ? min(cur, v) : max(cur, v) } else { m.bests[k] = v }
        }
        for (k, v) in older.top3 {
            let lower = GameMode(rawValue: k)?.lowerIsBetter ?? false
            var list = Array(Set((m.top3[k] ?? []) + v))
            list.sort { lower ? $0 < $1 : $0 > $1 }
            m.top3[k] = Array(list.prefix(3))
        }
        m.lastSpinDay = later(a.lastSpinDay, b.lastSpinDay)
        if (later(a.loginDay, b.loginDay) ?? "") == (b.loginDay ?? "") && b.loginDay != nil {
            m.loginDay = b.loginDay; m.loginStreak = b.loginStreak
        } else { m.loginDay = a.loginDay; m.loginStreak = a.loginStreak }
        if a.missionsDay == b.missionsDay {
            m.missionsClaimed = union(a.missionsClaimed, b.missionsClaimed)
            m.missionProgress = maxDict(a.missionProgress, b.missionProgress)
        } else {
            let lt = a.missionsDay > b.missionsDay ? a : b
            m.missionsDay = lt.missionsDay; m.missions = lt.missions; m.missionProgress = lt.missionProgress; m.missionsClaimed = lt.missionsClaimed
        }
        var hist: [MatchRecord] = newer.history
        let seenH = Set(hist.map { $0.date })
        for h in older.history where !seenH.contains(h.date) { hist.append(h) }
        hist.sort { $0.date > $1.date }
        m.history = Array(hist.prefix(30))
        var log = newer.sparkLog
        let key: (SparkEntry) -> String = { "\($0.date)|\($0.amount)|\($0.source)" }
        let seenL = Set(log.map(key))
        for e in older.sparkLog where !seenL.contains(key(e)) { log.append(e) }
        log.sort { $0.date > $1.date }
        m.sparkLog = Array(log.prefix(200))
        // x (build 39)
        m.x.lifetimeXP = max(a.x.lifetimeXP, b.x.lifetimeXP)
        m.x.seconds = max(a.x.seconds.isFinite ? a.x.seconds : 0, b.x.seconds.isFinite ? b.x.seconds : 0)
        m.x.winsTotal = max(a.x.winsTotal, b.x.winsTotal)
        m.x.prestige = max(a.x.prestige, b.x.prestige)
        m.x.savedAt = max(a.x.savedAt, b.x.savedAt)
        var purch = newer.x.purchases
        let seenP = Set(purch.map { $0.id })
        for q in older.x.purchases where !seenP.contains(q.id) { purch.append(q) }
        purch.sort { $0.date > $1.date }
        m.x.purchases = Array(purch.prefix(300))
        m.x.lookedAt = union(a.x.lookedAt, b.x.lookedAt)
        m.x.specialsGone = union(a.x.specialsGone, b.x.specialsGone)
        m.x.specialsSeen = union(a.x.specialsSeen, b.x.specialsSeen)
        if a.x.season == b.x.season {
            m.x.seasonXP = max(a.x.seasonXP, b.x.seasonXP)
            m.x.seasonPremium = a.x.seasonPremium || b.x.seasonPremium
            m.x.seasonFree = Array(Set(a.x.seasonFree).union(b.x.seasonFree)).sorted()
            m.x.seasonPaid = Array(Set(a.x.seasonPaid).union(b.x.seasonPaid)).sorted()
            m.x.seasonMissions = maxDict(a.x.seasonMissions, b.x.seasonMissions)
        } else {
            let lt = seasonNumber(a.x.season) >= seasonNumber(b.x.season) ? a : b
            m.x.season = lt.x.season; m.x.seasonXP = lt.x.seasonXP; m.x.seasonPremium = lt.x.seasonPremium
            m.x.seasonFree = lt.x.seasonFree; m.x.seasonPaid = lt.x.seasonPaid; m.x.seasonMissions = lt.x.seasonMissions
        }
        m.x.seasonBest = max(a.x.seasonBest, b.x.seasonBest)
        if a.x.xpDay == b.x.xpDay { m.x.xpRuns = max(a.x.xpRuns, b.x.xpRuns) }
        // x40
        m.x40.weaponKills = maxDict(a.x40.weaponKills, b.x40.weaponKills)
        m.x40.weaponMatches = maxDict(a.x40.weaponMatches, b.x40.weaponMatches)
        m.x40.masteryPaid = maxDict(a.x40.masteryPaid, b.x40.masteryPaid)
        m.x40.modePlays = maxDict(a.x40.modePlays, b.x40.modePlays)
        m.x40.achievementsSeen = union(a.x40.achievementsSeen, b.x40.achievementsSeen)
        // x41
        if a.x41.seasonDay == b.x41.seasonDay { m.x41.seasonDayXP = max(a.x41.seasonDayXP, b.x41.seasonDayXP) }
        if a.x41.weekKey == b.x41.weekKey {
            m.x41.weekly = maxDict(a.x41.weekly, b.x41.weekly)
            m.x41.weeklyDone = union(a.x41.weeklyDone, b.x41.weeklyDone)
        }
        // x43 (Galaxy): owned things are unions, levels maxima; credits follow the newer copy (separate currency)
        m.x43.ships = union(a.x43.ships, b.x43.ships)
        m.x43.ownedSkins = union(a.x43.ownedSkins, b.x43.ownedSkins)
        m.x43.weapons = maxDict(a.x43.weapons, b.x43.weapons)
        m.x43.upgrades = maxDict(a.x43.upgrades, b.x43.upgrades)
        m.x43.stars = a.x43.stars.merging(b.x43.stars) { max($0, $1) }
        m.x43.bosses = Array(Set(a.x43.bosses).union(b.x43.bosses)).sorted()
        m.x43.achievements = union(a.x43.achievements, b.x43.achievements)
        m.x43.bestWave = max(a.x43.bestWave, b.x43.bestWave)
        m.x43.endlessBest = max(a.x43.endlessBest, b.x43.endlessBest)
        m.x43.kills = max(a.x43.kills, b.x43.kills)
        if a.x43.dailyDay == b.x43.dailyDay {
            m.x43.daily = maxDict(a.x43.daily, b.x43.daily)
            m.x43.dailyClaimed = union(a.x43.dailyClaimed, b.x43.dailyClaimed)
        }
        m.x43.firstWinDay = max(a.x43.firstWinDay, b.x43.firstWinDay)
        // x46
        m.x46.passItems = union(a.x46.passItems, b.x46.passItems)
        m.x46.passSparks = max(a.x46.passSparks, b.x46.passSparks)
        m.x46.passClawed = max(a.x46.passClawed, b.x46.passClawed)
        m.x46.s1Level = max(a.x46.s1Level, b.x46.s1Level)
        m.x46.s1Owned = a.x46.s1Owned || b.x46.s1Owned
        m.x46.mythicEarned = union(a.x46.mythicEarned, b.x46.mythicEarned)
        m.x46.timeHW = max(a.x46.timeHW, b.x46.timeHW)
        m.x46.codexSeen = union(a.x46.codexSeen, b.x46.codexSeen)
        for (k, v) in older.x46.rankedBests {
            let lower = GameMode(rawValue: k)?.lowerIsBetter ?? false
            let cur = m.x46.rankedBests[k]
            if cur == nil || (lower ? v < cur! : v > cur!), let run = older.x46.bestRuns[k] {
                m.x46.rankedBests[k] = v; m.x46.bestRuns[k] = run
            }
        }
        return m
    }

    /// Two copies belong to the same player and may be merged.
    static func sameLineage(_ a: Profile, _ b: Profile) -> Bool {
        a.x.playerID == b.x.playerID || a.x.playerID.isEmpty || b.x.playerID.isEmpty
    }
}
