import Foundation
import StoreKit
import Combine

// Build 8: Lumo Shop (real money) with StoreKit 2. Direct items only: Spark packs (consumable), premium finish
// bundles and the Founder Pack (non-consumable). No random rewards for money, no ads, no account, no server:
// every transaction is checked on the iPhone by StoreKit 2 (`VerificationResult.verified`, signed by Apple).
// Everything in the game stays earnable by playing; paid items are cosmetic or Spark shortcuts.

enum PurchaseIDs {
    static let sparks500 = "com.irqus.lumotag.sparks.500"
    static let sparks1200 = "com.irqus.lumotag.sparks.1200"
    static let sparks3000 = "com.irqus.lumotag.sparks.3000"
    static let midnight = "com.irqus.lumotag.bundle.midnight"
    static let inferno = "com.irqus.lumotag.bundle.inferno"
    static let founder = "com.irqus.lumotag.founder"

    static let all = [sparks500, sparks1200, sparks3000, midnight, inferno, founder] + SparkPacks28.newPacks
    /// Build 28: five bigger Spark packs ($9.99 … $99.99) join the three from build 8.
    static let consumables: Set<String> = Set([sparks500, sparks1200, sparks3000] + SparkPacks28.newPacks)
    /// Build 19: everything StoreKit loads (the Babylon Shop items + the 30 Pro looks).
    static var loadable: [String] { all + ProCatalog.products }

    /// Sparks a product adds (consumables every purchase; the Founder Pack once).
    static func sparks(for id: String) -> Int {
        switch id {
        case sparks500: return 500
        case sparks1200: return 1200
        case sparks3000: return 3000
        case founder: return 2000
        default: return SparkPacks28.sparks(id)
        }
    }
    /// Premium finishes a product unlocks.
    static func skins(for id: String) -> [String] { WeaponSkin.all.filter { $0.product == id }.map(\.id) }

    static func title(_ id: String) -> String {
        let ar = L.lang == .ar
        switch id {
        case sparks500: return ar ? "500 شرارة" : L.tr("500 Sparks")
        case sparks1200: return ar ? "1200 شرارة" : L.tr("1,200 Sparks")
        case sparks3000: return ar ? "3000 شرارة" : L.tr("3,000 Sparks")
        case midnight: return ar ? "تشطيبات ليل اللازورد" : L.tr("Lapis Night Finishes")
        case inferno: return ar ? "تشطيبات لهب عشتار" : L.tr("Ishtar Flame Finishes")
        case founder: return ar ? "حزمة المؤسس" : L.tr("Founder Pack")
        default:
            let n = SparkPacks28.sparks(id)
            if n > 0 { return ar ? "\(n) شرارة" : L.trf("{0} Sparks", n.formatted()) }
            return ProCatalog.pack(product: id)?.name ?? id
        }
    }
    /// Shown while the App Store price has not loaded yet (US prices).
    static func fallbackPrice(_ id: String) -> String {
        switch id {
        case sparks500: return "$0.99"
        case sparks1200, midnight: return "$1.99"
        case inferno: return "$2.99"
        case _ where SparkPacks28.sparks(id) > 0: return SparkPacks28.fallbackPrice(id)
        default: return ProCatalog.pack(product: id)?.fallbackPrice ?? "$4.99"
        }
    }
}

/// On-device ledger of what was bought (kept apart from the game profile, so "Reset progress" never takes a
/// purchase away and a restore never pays Sparks twice). Pure logic, unit-tested with a private UserDefaults.
final class Entitlements {
    static let shared = Entitlements()
    private let defaults: UserDefaults
    private let key: String
    private(set) var owned: Set<String> = []
    private(set) var granted: Set<String> = []

    /// Build 9: the live ledger is kept in the Keychain (this device only), not in UserDefaults, so it cannot be
    /// edited from a backup to grant Sparks. Tests pass their own UserDefaults suite.
    private let useKeychain: Bool

    init(defaults: UserDefaults? = nil, key: String = "lumotag.entitlements.v1") {
        self.useKeychain = defaults == nil
        self.defaults = defaults ?? .standard
        self.key = key
        if useKeychain {
            if let d = Keychain.data(key), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: [String]] {
                owned = Set(obj["owned"] ?? [])
                granted = Set(obj["granted"] ?? [])
            } else if let d = self.defaults.dictionary(forKey: key) {
                // one-time move from build 8's UserDefaults copy
                owned = Set(d["owned"] as? [String] ?? [])
                granted = Set(d["granted"] as? [String] ?? [])
                save()
                self.defaults.removeObject(forKey: key)
            }
        } else if let d = self.defaults.dictionary(forKey: key) {
            owned = Set(d["owned"] as? [String] ?? [])
            granted = Set(d["granted"] as? [String] ?? [])
        }
    }

    func owns(_ product: String) -> Bool { owned.contains(product) }

    /// Records a verified transaction. Returns the Sparks to add now (0 when this transaction was already paid out,
    /// e.g. a restore or a repeated update).
    func record(transactionID: String, originalID: String, product: String) -> Int {
        var sparks = 0
        if PurchaseIDs.consumables.contains(product) {
            if !granted.contains(transactionID) {
                granted.insert(transactionID)
                sparks = PurchaseIDs.sparks(for: product)
            }
        } else {
            owned.insert(product)
            let k = "once:" + originalID
            if PurchaseIDs.sparks(for: product) > 0 && !granted.contains(k) {
                granted.insert(k)
                sparks = PurchaseIDs.sparks(for: product)
            }
        }
        save()
        return sparks
    }

    /// Refunded / revoked by Apple: the item is taken back (Sparks already spent are not clawed back).
    func revoke(product: String) { owned.remove(product); save() }

    private func save() {
        let obj = ["owned": Array(owned).sorted(), "granted": Array(granted).sorted()]
        if useKeychain {
            if let d = try? JSONSerialization.data(withJSONObject: obj) { Keychain.set(d, key) }
        } else {
            defaults.set(obj, forKey: key)
        }
    }
}

final class PurchaseStore: ObservableObject {
    static let shared = PurchaseStore()

    enum Phase: Equatable { case idle, loading, buying(String), restoring }

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var phase: Phase = .loading
    @Published var message: String? {
        didSet {
            // build 18: shop / restore messages clear themselves after a few seconds
            guard let m = message, m != oldValue else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + MessageRule.showFor + 1.5) { [weak self] in
                if self?.message == m { self?.message = nil }
            }
        }
    }
    weak var store: ProfileStore?
    private var updates: Task<Void, Never>?

    private init() {}

    /// Call once at launch: listens for transactions (Ask to Buy, purchases on another device, refunds), loads the
    /// products and re-checks current entitlements.
    @MainActor
    func start(store: ProfileStore) {
        self.store = store
        guard updates == nil else { return }
        updates = Task { @MainActor [weak self] in
            for await result in StoreKit.Transaction.updates { await self?.handle(result) }
        }
        Task { @MainActor in await self.load(); await self.refreshEntitlements() }
    }

    @MainActor
    func load() async {
        phase = .loading
        do {
            let list = try await Product.products(for: PurchaseIDs.loadable)
            var m: [String: Product] = [:]
            for p in list { m[p.id] = p }
            products = m
        } catch {
            // offline / not available yet: the shop shows US fallback prices and retries on the next open
        }
        phase = .idle
    }

    @MainActor
    func price(_ id: String) -> String { products[id]?.displayPrice ?? PurchaseIDs.fallbackPrice(id) }

    @MainActor
    func buy(_ id: String) async {
        // build 25: money buys Spark packs only; old Pro / bundle products are never offered (restore still grants them)
        guard SparkStore25.sellable(id) else { return }
        guard phase == .idle || phase == .loading else { return }
        if products[id] == nil { await load() }
        guard let p = products[id] else {
            message = L.lang == .ar ? "المتجر مو متوفر هسه. جرّب بعدين." : L.tr("The store isn't available right now. Try again later.")
            return
        }
        phase = .buying(id)
        defer { phase = .idle }
        do {
            switch try await p.purchase() {
            case .success(let v):
                await handle(v)
            case .pending:
                message = L.lang == .ar ? "الشراء ينتظر موافقة." : L.tr("Purchase is waiting for approval.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = L.lang == .ar ? "ما كمل الشراء." : L.tr("The purchase didn't go through.")
        }
    }

    /// Settings › Account › Restore Purchases.
    @MainActor
    func restore() async {
        // build 25 (audit I2): one restore at a time (a second tap while it runs does nothing), and honest results
        guard phase == .idle || phase == .loading else { return }
        phase = .restoring
        defer { phase = .idle }
        var outcome: RestoreOutcome25.Sync = .ok
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            outcome = .cancelled
        } catch {
            outcome = .failed
        }
        let n = await refreshEntitlements()
        message = RestoreOutcome25.message(sync: outcome, restored: n, ar: L.lang == .ar)
    }

    @discardableResult
    @MainActor
    func refreshEntitlements() async -> Int {
        var n = 0
        for await r in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = r, t.revocationDate == nil {
                apply(t)
                n += 1
            }
        }
        return n
    }

    @MainActor
    private func handle(_ r: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let t) = r else {
            message = L.lang == .ar ? "ما قدرنا نتأكد من الشراء." : L.tr("The purchase couldn't be verified.")
            return
        }
        if t.revocationDate != nil {
            Entitlements.shared.revoke(product: t.productID)
        } else {
            apply(t)
            message = L.lang == .ar ? "تم! \(PurchaseIDs.title(t.productID))" : L.trf("Done! {0}", "\(PurchaseIDs.title(t.productID))")
        }
        await t.finish()
        objectWillChange.send()
    }

    @MainActor
    private func apply(_ t: StoreKit.Transaction) {
        let sparks = Entitlements.shared.record(transactionID: String(t.id), originalID: String(t.originalID), product: t.productID)
        guard let store else { return }
        var p = store.profile
        if sparks > 0 { p.sparks += sparks }
        for s in PurchaseIDs.skins(for: t.productID) where !p.ownedSkins.contains(s) { p.ownedSkins.append(s) }
        ProfileStore.grantingPurchase = true
        if p != store.profile { store.profile = p }
        ProfileStore.grantingPurchase = false
    }
}
