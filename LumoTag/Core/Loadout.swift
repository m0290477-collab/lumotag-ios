import Foundation

/// Two weapon slots (primary + sidearm) with magazines, reloads and weapon switching. Pure rules, unit-tested.
struct Loadout: Equatable {
    enum Shot: Equatable { case fired, empty, busy }

    let weapons: [Blaster]
    let tunes: [Int]
    private(set) var ammo: [Int]
    private(set) var slot = 0
    private(set) var reloadStart: Double? = nil
    private(set) var reloadEnd: Double? = nil
    private(set) var switchEnd: Double = 0
    private(set) var lastShot: Double = -100

    static let switchTime = 0.45

    init(primary: Blaster, secondary: Blaster, tunes: [Int] = [0, 0]) {
        weapons = [primary, secondary]
        self.tunes = tunes.count == 2 ? tunes : [0, 0]
        ammo = [primary.mag, secondary.mag]
    }

    var current: Blaster { weapons[slot] }
    var other: Blaster { weapons[1 - slot] }
    var currentTune: Int { tunes[slot] }
    var rounds: Int { ammo[slot] }
    var isReloading: Bool { reloadEnd != nil }

    func reloadProgress(now: Double) -> Double? {
        guard let s = reloadStart, let e = reloadEnd, e > s else { return nil }
        return min(1, max(0, (now - s) / (e - s)))
    }

    mutating func update(now: Double) {
        if let e = reloadEnd, now >= e {
            ammo[slot] = current.mag
            reloadStart = nil
            reloadEnd = nil
        }
    }

    /// Try to fire one shot. Empty magazines start a reload automatically.
    mutating func fire(now: Double, rateMultiplier: Double = 1) -> Shot {
        update(now: now)
        if isReloading || now < switchEnd { return .busy }
        guard now - lastShot >= current.interval * rateMultiplier else { return .busy }
        guard ammo[slot] > 0 else {
            _ = startReload(now: now)
            return .empty
        }
        ammo[slot] -= 1
        lastShot = now
        return .fired
    }

    @discardableResult
    mutating func startReload(now: Double) -> Bool {
        update(now: now)
        guard !isReloading, ammo[slot] < current.mag, now >= switchEnd else { return false }
        reloadStart = now
        reloadEnd = now + current.reload(tune: currentTune)
        return true
    }

    /// Instant full magazine (Quick Reload core).
    mutating func refill() {
        ammo[slot] = current.mag
        reloadStart = nil
        reloadEnd = nil
    }

    @discardableResult
    mutating func switchWeapon(now: Double) -> Bool {
        guard now >= switchEnd else { return false }
        reloadStart = nil
        reloadEnd = nil
        slot = 1 - slot
        switchEnd = now + Self.switchTime
        return true
    }
}
