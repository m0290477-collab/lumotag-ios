import Foundation
import SwiftUI

/// Build 38: country flags (UN member states only: a neutral list), free for every player to pick.
enum Flags38 {
    static let codes: [String] = "AF AL DZ AD AO AG AR AM AU AT AZ BS BH BD BB BY BE BZ BJ BT BO BA BW BR BN BG BF BI CV KH CM CA CF TD CL CN CO KM CG CD CR CI HR CU CY CZ DK DJ DM DO EC EG SV GQ ER EE SZ ET FJ FI FR GA GM GE DE GH GR GD GT GN GW GY HT HN HU IS IN ID IR IQ IE IL IT JM JP JO KZ KE KI KP KR KW KG LA LV LB LS LR LY LI LT LU MG MW MY MV ML MT MH MR MU MX FM MD MC MN ME MA MZ MM NA NR NP NL NZ NI NE NG MK NO OM PK PW PA PG PY PE PH PL PT QA RO RU RW KN LC VC WS SM ST SA SN RS SC SL SG SK SI SB SO ZA SS ES LK SD SR SE CH SY TJ TZ TH TL TG TO TT TN TR TM TV UG UA AE GB US UY UZ VU VE VN YE ZM ZW"
        .split(separator: " ").map(String.init)

    /// Regional-indicator emoji for an ISO code ("IQ" -> 🇮🇶).
    static func emoji(_ code: String) -> String {
        var s = ""
        for u in code.uppercased().unicodeScalars {
            if let r = UnicodeScalar(127_397 + u.value) { s.unicodeScalars.append(r) }
        }
        return s
    }

    /// Country name in the game's language (the phone's own region names; English when the system has none).
    static func name(_ code: String) -> String {
        let id: String
        switch L.current {
        case .system, .en: id = "en"
        default: id = L.current.rawValue
        }
        return Locale(identifier: id).localizedString(forRegionCode: code) ?? Locale(identifier: "en").localizedString(forRegionCode: code) ?? code
    }

    static func code(of flagID: String?) -> String? {
        guard let f = flagID, f.hasPrefix("flag."), f != "flag.default" else { return nil }
        return String(f.dropFirst(5))
    }
}

/// Build 38: a reward for opening the game each UTC day; a 7-day streak (missing a day starts again at day 1).
enum DailyLogin {
    static let rewards: [Int] = [10, 10, 15, 15, 20, 25, 60]   // b43 economy: was 150...1,200 (3,450 a week), now 155 a week

    static func due(_ p: Profile, now: Date = TrustedClock.now()) -> Bool { p.loginDay != SpinWheel.dayKey(now) }

    /// Day of the streak (0...6) the next claim pays.
    static func nextIndex(_ p: Profile, now: Date = TrustedClock.now()) -> Int {
        let yesterday = SpinWheel.dayKey(now.addingTimeInterval(-86_400))
        guard let last = p.loginDay, last == yesterday else { return 0 }
        return p.loginStreak % rewards.count
    }

    /// Pays today's reward once (pure on the profile; returns Sparks given, 0 when already claimed today).
    @discardableResult
    static func claim(_ p: inout Profile, now: Date = TrustedClock.now()) -> Int {
        guard due(p, now: now) else { return 0 }
        let i = nextIndex(p, now: now)
        let n = rewards[i]
        p.addSparks(n, "login")
        p.loginStreak = i + 1
        p.loginDay = SpinWheel.dayKey(now)
        return n
    }
}

/// Build 38: three daily missions (same for everyone on a UTC day), paid in Sparks + XP.
struct Mission: Identifiable, Equatable {
    let id: String
    let goal: Int
    let sparks: Int
    let xp: Int
    var title: String {
        switch id {
        case "kills": return T("Destroy \(goal) drones", "دمّر \(goal) درون")
        case "matches": return T("Play \(goal) matches", "العب \(goal) جولات")
        case "hits": return T("Land \(goal) hits", "صيب \(goal) إصابة")
        case "wave": return T("Reach wave \(goal) in Solo Waves", "وصل الموجة \(goal) بالموجات الفردية")
        case "score": return T("Score \(goal.grouped) in one match", "اجمع \(goal.grouped) نقطة بجولة وحدة")
        case "boss": return T("Take down \(goal) boss", "طيّح \(goal) زعيم")
        case "accuracy": return T("Finish a match with \(goal)% accuracy", "خلّص جولة بدقة \(goal)%")
        default: return T("Play Time Attack \(goal) times", "العب سباق الوقت \(goal) مرات")
        }
    }
}

enum Missions {
    static let pool: [Mission] = [
        // b46: Sparks doubled with the weapon-price cut (median weapon in ~12 days at 30 min a day)
        Mission(id: "kills", goal: 30, sparks: 30, xp: 120),
        Mission(id: "matches", goal: 3, sparks: 20, xp: 100),
        Mission(id: "hits", goal: 60, sparks: 20, xp: 100),
        Mission(id: "wave", goal: 6, sparks: 40, xp: 140),
        Mission(id: "score", goal: 2_500, sparks: 40, xp: 140),
        Mission(id: "boss", goal: 1, sparks: 50, xp: 160),
        Mission(id: "accuracy", goal: 70, sparks: 30, xp: 120),
        Mission(id: "timeattack", goal: 2, sparks: 20, xp: 100),
    ]
    static func mission(_ id: String) -> Mission? { pool.first { $0.id == id } }

    /// Today's three missions (seeded by the UTC day).
    static func today(_ d: Date = TrustedClock.now()) -> [String] {
        var g = StoreRotation.Seeded(s: UInt64(max(0, StoreRotation.dayIndex(d))) &* 92_821 &+ 5)
        var out: [String] = []
        var n = 0
        while out.count < 3 && n < 100 {
            n += 1
            let m = pool[min(pool.count - 1, Int(g.next() * Double(pool.count)))]
            if !out.contains(m.id) { out.append(m.id) }
        }
        return out
    }

    /// New day: new missions, progress back to zero.
    static func roll(_ p: inout Profile, now: Date = TrustedClock.now()) {
        let day = SpinWheel.dayKey(now)
        guard p.missionsDay != day else { return }
        p.missionsDay = day
        p.missions = today(now)
        p.missionProgress = [:]
        p.missionsClaimed = []
    }

    /// Counts a finished match toward today's missions.
    static func apply(_ r: MatchResult, to p: inout Profile, now: Date = TrustedClock.now()) {
        roll(&p, now: now)
        guard r.sparks > 0 || r.ranked else { return }   // a run left early counts for nothing
        for id in p.missions {
            guard let m = mission(id) else { continue }
            var v = p.missionProgress[id] ?? 0
            switch id {
            case "kills": v += r.kills
            case "matches": v += 1
            case "hits": v += r.hits
            case "wave": if r.mode == .waves { v = max(v, r.wave) }
            case "score": v = max(v, r.score)
            case "boss":
                if r.mode == .bossRush { v += r.victory ? 3 : max(0, r.wave - 1) } else if r.mode == .waves && r.wave > 5 { v += 1 }
            case "accuracy": if r.shots >= 10 { v = max(v, r.accuracy) }
            default: if r.mode == .timeAttack { v += 1 }
            }
            p.missionProgress[id] = min(v, m.goal)
        }
    }

    static func done(_ p: Profile, _ id: String) -> Bool { (p.missionProgress[id] ?? 0) >= (mission(id)?.goal ?? .max) }

    /// Pays a finished mission once.
    @discardableResult
    static func claim(_ p: inout Profile, _ id: String) -> Bool {
        guard let m = mission(id), p.missions.contains(id), done(p, id), !p.missionsClaimed.contains(id) else { return false }
        p.missionsClaimed.append(id)
        p.addSparks(m.sparks, "mission")
        p.addBonusXP(m.xp)   // b46 (audit L1): counts for lifetime XP too
        return true
    }

    static func unclaimed(_ p: Profile) -> Int { p.missions.filter { done(p, $0) && !p.missionsClaimed.contains($0) }.count }
}

extension ProfileStore {
    /// Settings > Account > Reset test balance & items (build 38, owner's TestFlight Sparks): Sparks to zero, every
    /// bought / won item removed (weapons back to the starter), records and settings kept.
    func resetTestEconomy() {
        allowDowngradeOnce = true
        update { p in
            let n = p.sparks
            p.addSparks(-n, "reset")
            p.ownedWeapons = ["vex"]
            p.ownedSkins = []
            p.equipped = "vex"
            p.skins = [:]
            p.cos = p.cos.filter { $0.hasPrefix("title.") || $0.hasPrefix("frame.league") }
            p.worn = p.worn.filter { $0.key == Cosmetic.Cat.title.rawValue || $0.key == Cosmetic.Cat.flag.rawValue }
            p.shards = 0
            p.pity = [:]
        }
    }

    /// Can this store item be bought right now (on sale today, level reached, not owned)?
    func canBuy(_ c: Cosmetic, now: Date = TrustedClock.now()) -> Bool {
        !profile.ownsCos(c.id) && StoreRotation.onSale(c, now) && profile.level >= c.unlockLevel
    }

    func claimLogin() -> Int {
        var n = 0
        update { n = DailyLogin.claim(&$0) }
        return n
    }

    func claimMission(_ id: String) -> Bool {
        var ok = false
        update { ok = Missions.claim(&$0, id) }
        return ok
    }

    func rollMissions() { update { Missions.roll(&$0) } }
}
