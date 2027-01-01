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
    private var pending: Data?
    private var scheduled = false
    /// Tests and snapshots switch it off.
    var enabled = true
    private(set) var lastPush: Date?
    var onRemoteChange: ((Data) -> Void)?

    private init() {
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let d = self.remote(), let cb = self.onRemoteChange else { return }
            cb(d.data)
        }
    }

    /// Called on every local save; written to iCloud at most every 4 seconds.
    func push(_ data: Data, profile: Profile) {
        guard enabled, kv != nil, data.count < 900_000 else { return }
        pending = data
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.flush() }
    }

    func flush() {
        scheduled = false
        guard let d = pending, let kv else { return }
        pending = nil
        let now = Date().timeIntervalSince1970
        kv.set(d, forKey: Self.key)
        kv.set(now, forKey: Self.stampKey)
        UserDefaults.standard.set(now, forKey: Self.stampKey)
        kv.synchronize()
        lastPush = Date()
    }

    /// The iCloud copy and when it was written.
    func remote() -> (data: Data, stamp: Double)? {
        guard enabled, let kv, let d = kv.data(forKey: Self.key) else { return nil }
        return (d, kv.double(forKey: Self.stampKey))
    }

    /// At launch: the iCloud copy wins when it is newer than this phone's last write (reinstall / new phone).
    func restoreIfNewer(into store: ProfileStore) -> Bool {
        guard let kv else { return false }
        kv.synchronize()
        guard let r = remote() else { return false }
        let local = UserDefaults.standard.double(forKey: Self.stampKey)
        guard r.stamp > local + 1, let p = try? JSONDecoder().decode(Profile.self, from: r.data) else { return false }
        // never replace a richer local save with an emptier one from another device by mistake
        if store.profile.matches > p.matches + 3 && local > 0 { return false }
        // build 40 (bug A1): an emptier copy never replaces a richer save on this phone
        if p.progressWeight < store.profile.progressWeight && !store.profile.looksFresh { return false }
        UserDefaults.standard.set(r.stamp, forKey: Self.stampKey)
        store.profile = p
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
