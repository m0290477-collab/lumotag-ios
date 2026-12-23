import Foundation

/// A fixed-capacity object pool. Objects are created at most `capacity` times over the pool's whole life
/// (prewarmed on the loading screen); after that every acquire reuses a released object, or returns nil when all
/// are in use, so sustained fire can never grow memory or create objects mid-fight. Unit-tested with plain objects.
final class Pool<T: AnyObject> {
    let capacity: Int
    private let make: () -> T
    private var free: [T] = []
    private(set) var created = 0
    private(set) var inUse = 0

    init(capacity: Int, make: @escaping () -> T) {
        self.capacity = capacity
        self.make = make
        free.reserveCapacity(capacity)
    }

    /// Builds up to `n` objects ahead of play.
    func prewarm(_ n: Int) {
        while created < min(n, capacity) {
            created += 1
            free.append(make())
        }
    }

    func acquire() -> T? {
        if let x = free.popLast() { inUse += 1; return x }
        guard created < capacity else { return nil }
        created += 1
        inUse += 1
        return make()
    }

    func release(_ x: T) {
        inUse = max(0, inUse - 1)
        if free.count < capacity { free.append(x) }
    }

    var available: Int { free.count + (capacity - created) }
}

/// A ring of at most `cap` live items that recycles the oldest when full (ejected casings: hard cap, never more).
struct RecycleRing<T> {
    let cap: Int
    private(set) var items: [T] = []
    init(cap: Int) { self.cap = cap; items.reserveCapacity(cap) }

    /// Adds `x`; when the ring is full the oldest item is removed first and returned so it can be reused.
    @discardableResult
    mutating func push(_ x: T) -> T? {
        var out: T?
        if items.count >= cap { out = items.removeFirst() }
        items.append(x)
        return out
    }

    /// Keeps only the items `keep` says yes to, in place (no new array each frame).
    mutating func retain(_ keep: (inout T) -> Bool) {
        var w = 0
        for i in items.indices {
            var it = items[i]
            if keep(&it) { items[w] = it; w += 1 }
        }
        if w < items.count { items.removeLast(items.count - w) }
    }

    var count: Int { items.count }
}

/// Coalesces state publishes to a fixed rate (HUD: at most 30 per second, 20 when the phone is hot).
struct PublishThrottle {
    var interval: Double
    private(set) var last: Double = -1
    private(set) var sent = 0
    init(hz: Double) { interval = 1 / hz }

    /// True when a publish may go out at time `now`.
    mutating func ready(_ now: Double, force: Bool = false) -> Bool {
        guard force || last < 0 || now - last >= interval - 0.0005 else { return false }
        last = now
        sent += 1
        return true
    }
}
