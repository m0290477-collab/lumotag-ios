import Foundation
import Security
import StoreKit

/// Sparks packs: the 10 consumable products in App Store Connect (no others). StoreKit 2 verifies every transaction on the
/// phone; a Keychain ledger (same key as before) makes sure a transaction never pays out twice.
enum SparkPacks {
    static let all: [(id: String, sparks: Int, usd: String)] = [
        ("com.irqus.lumotag.sparks.500", 500, "$0.99"),
        ("com.irqus.lumotag.sparks.1200", 1_200, "$1.99"),
        ("com.irqus.lumotag.sparks.3000", 3_000, "$4.99"),
        ("com.irqus.lumotag.sparks.6500", 6_500, "$9.99"),
        ("com.irqus.lumotag.sparks.10000", 10_000, "$14.99"),
        ("com.irqus.lumotag.sparks.14000", 14_000, "$19.99"),
        ("com.irqus.lumotag.sparks.37500", 37_500, "$49.99"),
        ("com.irqus.lumotag.sparks.80000", 80_000, "$99.99"),
        ("com.irqus.lumotag.sparks.180000", 180_000, "$199.99"),
        ("com.irqus.lumotag.sparks.300000", 300_000, "$299.99"),
    ]
    static var ids: [String] { all.map(\.id) }
    static func sparks(_ id: String) -> Int { all.first { $0.id == id }?.sparks ?? 0 }
    /// The pack marked BEST: the one with the most Sparks per dollar (build 46, audit L3: was the 3,000 pack).
    static let bestID = "com.irqus.lumotag.sparks.300000"
    /// Picture used for a pack (four crystal piles, growing).
    static func art(_ id: String) -> String {
        guard let i = ids.firstIndex(of: id) else { return "pack_0" }
        return "pack_\(min(i, 3))"
    }
}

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
}

/// Which transactions already paid out (same Keychain key as the old game, so nothing pays twice).
final class Ledger {
    static let shared = Ledger()
    private let key = "lumotag.entitlements.v1"
    private let defaults: UserDefaults?
    private(set) var granted: Set<String> = []
    private var owned: [String] = []

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        let raw: Data? = defaults == nil ? Keychain.data(key) : defaults?.data(forKey: key)
        if let d = raw, let obj = try? JSONSerialization.jsonObject(with: d) as? [String: [String]] {
            granted = Set(obj["granted"] ?? [])
            owned = obj["owned"] ?? []
        }
    }

    /// Sparks to add for a verified transaction (0 when it was already paid).
    func record(transactionID: String, product: String) -> Int {
        let n = SparkPacks.sparks(product)
        guard n > 0, !granted.contains(transactionID) else { return 0 }
        granted.insert(transactionID)
        save()
        return n
    }

    private func save() {
        let obj: [String: [String]] = ["owned": owned, "granted": Array(granted).sorted()]
        guard let d = try? JSONSerialization.data(withJSONObject: obj) else { return }
        if let defaults { defaults.set(d, forKey: key) } else { Keychain.set(d, key) }
    }
}

final class Shop: ObservableObject {
    static let shared = Shop()
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var buying: String?
    @Published var message: String?
    weak var store: ProfileStore?
    private var updates: Task<Void, Never>?

    @MainActor
    func start(store: ProfileStore) {
        self.store = store
        guard updates == nil, !GameCenter.disabled else { return }
        updates = Task { @MainActor [weak self] in
            for await r in StoreKit.Transaction.updates { await self?.handle(r, announce: false) }
        }
        Task { @MainActor in await self.load(); await self.checkPass() }
    }

    /// Build 41: the Season Pass (non-consumable) the Apple ID already owns unlocks the premium track again
    /// (reinstall / new phone / restore).
    @MainActor
    func checkPass() async {
        var owned = false
        for await r in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = r, t.revocationDate == nil, let n = Season41.season(ofProduct: t.productID) else { continue }
            TrustedClock.shared.raiseFloor(t.signedDate)
            owned = true
            store?.unlockPass(season: n)
        }
        // build 46 (audit H3): a refunded pass locks its items (kept, never deleted) until it is bought again
        guard !owned else { return }
        for await r in StoreKit.Transaction.all {
            guard case .verified(let t) = r, t.productID == Season41.productSeason1, t.revocationDate != nil else { continue }
            store?.update { $0.revokePass() }
            break
        }
    }

    @MainActor
    var passPrice: String { products[Season41.productSeason1]?.displayPrice ?? "$4.99" }

    @MainActor
    func load() async {
        guard let list = try? await Product.products(for: SparkPacks.ids + [Season41.productSeason1]) else { return }
        var m: [String: Product] = [:]
        for p in list { m[p.id] = p }
        products = m
    }

    @MainActor
    /// The App Store's own local price; nothing (no made-up dollar price) until StoreKit has answered.
    func price(_ id: String) -> String { products[id]?.displayPrice ?? "…" }

    @MainActor
    func buy(_ id: String) async {
        guard buying == nil else { return }
        if products[id] == nil { await load() }
        guard let p = products[id] else { message = T("The store isn't available right now.", "المتجر مو متوفر هسه."); return }
        buying = id
        defer { buying = nil }
        do {
            switch try await p.purchase() {
            case .success(let v): await handle(v, announce: true)
            case .pending: message = T("Purchase is waiting for approval.", "الشراء ينتظر موافقة.")
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            message = T("The purchase didn't go through.", "ما كمل الشراء.")
        }
    }

    @MainActor
    func restore() async {
        try? await AppStore.sync()
        await checkPass()
        message = T("Purchases are up to date.", "المشتريات محدّثة.")
    }

    /// TestFlight / Xcode builds buy with Apple's sandbox (no money is charged).
    static var sandboxBuild: Bool { Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" }

    static func isSandbox(_ t: StoreKit.Transaction) -> Bool {
        if #available(iOS 16.0, *) { return t.environment != .production }
        return sandboxBuild
    }

    @MainActor
    private func handle(_ r: VerificationResult<StoreKit.Transaction>, announce: Bool) async {
        guard case .verified(let t) = r else { message = T("The purchase couldn't be verified.", "ما قدرنا نتأكد من الشراء."); return }
        // no save to pay into yet: leave the transaction unfinished so StoreKit delivers it again (never lost)
        guard let store else { return }
        TrustedClock.shared.raiseFloor(t.signedDate)
        // build 41: the Season Pass is a non-consumable: it unlocks the premium track (no Sparks)
        if let n = Season41.season(ofProduct: t.productID) {
            if t.revocationDate == nil {
                store.unlockPass(season: n)
                if announce { message = T("Premium pass unlocked", "انفتحت التذكرة المميزة") }
            } else {
                // build 46 (audit H3): refunded: premium items are locked (not deleted), premium-track Sparks come off
                store.update { $0.revokePass() }
            }
            await t.finish()
            return
        }
        if t.revocationDate != nil {
            // build 46 (audit H3): a refunded Sparks pack takes its Sparks back (the balance shows 0 at the lowest)
            let id = String(t.id)
            let n = SparkPacks.sparks(t.productID)
            var took = 0
            store.update { took = $0.revokeIAP(tx: id, sparks: n, legacyGranted: Ledger.shared.granted.contains(id)) }
            if took > 0 { message = T("A refunded Sparks pack was taken back (−\(took.grouped)).", "انسحبت باقة شرارات مسترجعة (−\(took.grouped)).") }
        }
        if t.revocationDate == nil {
            let test = Self.isSandbox(t)
            // build 38 (owner: Sparks appeared without buying): an old TEST purchase that StoreKit replays at launch is
            // finished without paying out again; real App Store purchases are always paid.
            let replayedTest = test && !announce && t.purchaseDate < Date().addingTimeInterval(-600)
            if replayedTest {
                _ = Ledger.shared.record(transactionID: String(t.id), product: t.productID)
                store.update { p in
                    p.sparkLog.insert(SparkEntry(amount: 0, source: "iap:" + T("old TEST purchase not paid again", "شراء تجريبي قديم ما انحسب مرة ثانية"),
                                                 balance: p.sparks, date: Date().timeIntervalSince1970, test: true), at: 0)
                }
            } else {
                let n = Ledger.shared.record(transactionID: String(t.id), product: t.productID)
                if n > 0 {
                    // build 46: paid into the synced ledger by transaction id (a second phone never counts it again)
                    var paid = false
                    let src = "iap:" + (test ? "TEST" : t.productID.replacingOccurrences(of: "com.irqus.lumotag.", with: ""))
                    store.update { paid = $0.addIAP(tx: String(t.id), sparks: n, source: src, test: test) }
                    if announce && paid { message = (test ? "TEST · " : "") + T("+\(n.grouped) Sparks", "+\(n.grouped) شرارة") }
                }
            }
        }
        await t.finish()
    }
}
