import AuthenticationServices
import Foundation
import UIKit

/// Build 39 (owner 15:38 PST: "every account tied to the player's Apple ID so nothing is lost"): the whole save
/// (progress, Sparks, inventory, history) is mirrored to the player's own iCloud key-value store
/// (NSUbiquitousKeyValueStore, private to their Apple ID, free, no server of ours). A reinstall or a new phone on the
/// same Apple ID restores it automatically at launch. Sign in with Apple links the save to the Apple ID user id.
final class CloudSave {
    static let shared = CloudSave()
    static let key = "babylon.v39.save"
    static let stampKey = "babylon.v39.savedAt"

    private var kv: NSUbiquitousKeyValueStore? {
        #if targetEnvironment(simulator)
        return nil
        #else
        // no iCloud account on the phone: nothing to sync (the local save still works)
        return FileManager.default.ubiquityIdentityToken == nil ? nil : NSUbiquitousKeyValueStore.default
        #endif
    }
    static let sigKey = "babylon.v46.sig"
    private var pending: (data: Data, sig: String)?
    private var scheduled = false
    /// Tests and snapshots switch it off.
    var enabled = true
    private(set) var lastPush: Date?
    /// Build 46: called with the iCloud copy and its seal when another device changed it.
    var onRemoteChange: ((Data, String?) -> Void)?

    private init() {
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let d = self.remote(), let cb = self.onRemoteChange else { return }
            cb(d.data, d.sig)
        }
    }

    /// Called on every local save; written to iCloud at most every 4 seconds.
    func push(_ data: Data, sig: String, profile: Profile) {
        guard enabled, kv != nil else { return }
        // build 46 (audit §7): a save too big for iCloud is never silently dropped from sync without a trace
        guard data.count < 900_000 else { UserDefaults.standard.set(data.count, forKey: "babylon.v46.cloudTooBig"); return }
        pending = (data, sig)
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.flush() }
    }

    func flush() {
        scheduled = false
        guard let p = pending, let kv else { return }
        pending = nil
        let now = Date().timeIntervalSince1970
        kv.set(p.data, forKey: Self.key)
        kv.set(p.sig, forKey: Self.sigKey)
        kv.set(now, forKey: Self.stampKey)
        UserDefaults.standard.set(now, forKey: Self.stampKey)
        kv.synchronize()
        lastPush = Date()
    }

    /// The iCloud copy, its seal and when it was written.
    func remote() -> (data: Data, sig: String?, stamp: Double)? {
        guard enabled, let kv, let d = kv.data(forKey: Self.key) else { return nil }
        return (d, kv.string(forKey: Self.sigKey), kv.double(forKey: Self.stampKey))
    }

    /// At launch (and when another device writes): the iCloud copy is MERGED into this phone's save field by field
    /// (build 46, audit C1). A whole copy never replaces the save any more.
    @discardableResult
    func restoreIfNewer(into store: ProfileStore) -> Bool {
        guard let kv else { return false }
        kv.synchronize()
        guard let r = remote() else { return false }
        return Self.mergeRemote(r.data, sig: r.sig, into: store)
    }

    /// Merges a remote copy into the store. A copy whose seal was made with this phone's key but does not match was
    /// edited and is ignored; another player's save goes to the vault instead of being mixed in.
    @discardableResult
    static func mergeRemote(_ data: Data, sig: String?, into store: ProfileStore) -> Bool {
        guard let remote = try? JSONDecoder().decode(Profile.self, from: data) else { return false }
        let v = SaveSeal.check(data, sig: sig, store.defaults)
        guard v != .tampered else { return false }
        var incoming = remote
        if v != .valid { incoming.x46.bestRuns = [:]; incoming.x46.rankedBests = [:] }
        let local = store.profile
        guard SaveMerge46.sameLineage(local, incoming) else {
            // a different player's save: a fresh local save takes it, otherwise it is kept in the vault
            if local.looksFresh && !incoming.looksFresh { store.profile = incoming; return true }
            SaveVault41.keep(incoming, data: data, in: store.defaults)
            return false
        }
        let merged = SaveMerge46.merge(local, incoming)
        guard merged != local else { return false }
        store.profile = merged
        return true
    }

    var available: Bool { kv != nil }
}

/// Sign in with Apple (build 39: switched on; the capability is on the bundle id and the entitlement in the app).
final class AppleSignIn: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    static let shared = AppleSignIn()
    private var done: ((String?, String?) -> Void)?

    func start(_ completion: @escaping (_ user: String?, _ name: String?) -> Void) {
        done = completion
        let req = ASAuthorizationAppleIDProvider().createRequest()
        req.requestedScopes = [.fullName]
        let c = ASAuthorizationController(authorizationRequests: [req])
        c.delegate = self
        c.presentationContextProvider = self
        c.performRequests()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential else { finish(nil, nil); return }
        let name = [cred.fullName?.givenName, cred.fullName?.familyName].compactMap { $0 }.joined(separator: " ")
        finish(cred.user, name.isEmpty ? nil : name)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) { finish(nil, nil) }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    private func finish(_ u: String?, _ n: String?) {
        DispatchQueue.main.async { [weak self] in self?.done?(u, n); self?.done = nil }
    }

    /// Re-checks a saved Apple ID user at launch (revoked = signed out, the save stays on the phone).
    static func check(_ user: String, _ completion: @escaping (Bool) -> Void) {
        ASAuthorizationAppleIDProvider().getCredentialState(forUserID: user) { state, _ in
            DispatchQueue.main.async { completion(state == .authorized) }
        }
    }
}

extension ProfileStore {
    func signInWithApple(_ completion: @escaping (Bool) -> Void) {
        AppleSignIn.shared.start { [weak self] user, name in
            guard let self, let user else { completion(false); return }
            self.update { p in
                p.signIn = .apple
                p.x.appleUser = user
                if let n = name { p.x.appleName = n; if p.name == "Guest" { p.name = String(n.prefix(16)) } }
            }
            CloudSave.shared.flush()
            completion(true)
        }
    }
}
