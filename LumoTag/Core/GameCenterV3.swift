import GameKit
import UIKit

/// Game Center: sign-in, leaderboards (existing ids), bests sync. Apple holds all of this data.
final class GameCenter: ObservableObject {
    static let shared = GameCenter()
    enum State: Equatable { case idle, signingIn, signedIn, failed }
    @Published private(set) var state: State = .idle
    @Published private(set) var alias = ""
    private var started = false
    private var pendingLogin: UIViewController?
    var onSignedIn: (() -> Void)?

    var isSignedIn: Bool { state == .signedIn }
    static var disabled: Bool { ProcessInfo.processInfo.arguments.contains("-uitest") || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    /// Starts Game Center. `interactive` = the player tapped the Game Center button (Apple's sheet may show).
    func signIn(interactive: Bool) {
        guard !Self.disabled else { state = .failed; return }
        if isSignedIn { onSignedIn?(); return }
        if let vc = pendingLogin, interactive { present(vc); return }
        guard !started else { return }
        started = true
        state = .signingIn
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if let vc {
                    self.pendingLogin = vc
                    if interactive { self.present(vc) } else { self.state = .failed }
                    return
                }
                self.pendingLogin = nil
                if GKLocalPlayer.local.isAuthenticated {
                    self.state = .signedIn
                    self.alias = GKLocalPlayer.local.alias
                    GKAccessPoint.shared.isActive = false
                    self.onSignedIn?()
                } else {
                    self.state = .failed
                }
            }
        }
    }

    private func present(_ vc: UIViewController) {
        guard vc.presentingViewController == nil,
              let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        var top = root
        while let p = top.presentedViewController { top = p }
        top.present(vc, animated: true)
    }

    func submit(_ value: Int, mode: GameMode) {
        guard isSignedIn, let board = mode.board, GCIntegrity.valueOK(mode, value) else { return }
        GKLeaderboard.submitScore(value, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [board]) { _ in }
    }

    struct Row: Identifiable, Equatable {
        let id: String
        let rank: Int
        let name: String
        let value: Int
        let me: Bool
    }

    /// Top players and your own entry for a mode.
    func load(_ mode: GameMode) async -> (rows: [Row], mine: Int?)? {
        guard isSignedIn, let board = mode.board else { return nil }
        do {
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: [board])
            guard let lb = boards.first else { return ([], nil) }
            let me = GKLocalPlayer.local.gamePlayerID
            let (local, entries, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 10))
            let rows = entries.map { e in
                Row(id: e.player.gamePlayerID + "-\(e.rank)", rank: e.rank, name: e.player.displayName, value: e.score, me: e.player.gamePlayerID == me)
            }
            return (rows, local?.score)
        } catch {
            return nil
        }
    }

    /// Pushes local bests Game Center does not have yet and pulls better remote bests into the save.
    func syncBests(_ store: ProfileStore) async {
        guard isSignedIn else { return }
        for mode in GameMode.allCases where mode.board != nil {
            guard let r = await load(mode) else { continue }
            let key = mode.rawValue
            let local = store.profile.bests[key]
            // b46 (audit C2): only bests backed by a sealed, plausible, non-Easy run record are sent
            let ranked = GCIntegrity.submittable(store.profile).first { $0.mode == mode }?.value
            if BestsSync.shouldSubmit(local: ranked, remote: r.mine, lowerIsBetter: mode.lowerIsBetter), let l = ranked {
                submit(l, mode: mode)
            }
            let merged = BestsSync.merge(local: local, remote: r.mine, lowerIsBetter: mode.lowerIsBetter)
            if let m = merged, m != local {
                await MainActor.run { store.update { $0.bests[key] = m } }
            }
        }
    }
}
