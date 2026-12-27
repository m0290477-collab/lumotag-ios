import GameKit
import SwiftUI
import UIKit

/// Build 9: Game Center (Apple). Sign-in, avatar + alias, leaderboards (per solo mode + weekly + online),
/// achievements wired to real play, and restrictions (under-age / multiplayer restricted) respected.
/// Apple handles all Game Center data; the game itself runs no server and collects nothing.
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    enum State: Equatable { case unknown, signingIn, signedIn, guest, unavailable }
    @Published private(set) var state: State = .unknown
    @Published private(set) var alias: String = ""
    @Published private(set) var avatar: UIImage?
    @Published private(set) var multiplayerRestricted = false
    @Published private(set) var underage = false
    /// Apple asked to show its sign-in screen.
    @Published var loginController: UIViewController?

    var isSignedIn: Bool { state == .signedIn }
    private var started = false

    func authenticate() {
        guard !started, !AppEnv.uiTest else { if AppEnv.uiTest { state = .guest }; return }
        started = true
        state = .signingIn
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let vc { self.loginController = vc; self.presentLoginIfWanted(); return }
                self.loginController = nil
                let p = GKLocalPlayer.local
                if p.isAuthenticated {
                    self.state = .signedIn
                    self.alias = p.alias
                    self.multiplayerRestricted = p.isMultiplayerGamingRestricted
                    self.underage = p.isUnderage
                    GKAccessPoint.shared.isActive = false
                    p.loadPhoto(for: .small) { img, _ in DispatchQueue.main.async { self.avatar = img } }
                } else {
                    // build 18: closing Apple's sheet is a choice (guest), not "Game Center unavailable"
                    let cancelled = (error as? GKError)?.code == .cancelled || (error as NSError?)?.code == GKError.Code.cancelled.rawValue
                    self.state = (error == nil || cancelled) ? .guest : .unavailable
                }
            }
        }
    }

    /// Build 12: Apple's sign-in sheet is only shown after the player taps a Game Center button (never a wall).
    @Published var wantsLogin = false
    /// Build 18: shown under a Sign in button when GameKit will not show its sheet again this launch.
    @Published var hint: String?
    func signIn() {
        switch GCSignInRule.action(started: started, signedIn: isSignedIn, hasLoginSheet: loginController != nil) {
        case .none: return
        case .startAuth: wantsLogin = true; authenticate()
        case .present: wantsLogin = true; presentLoginIfWanted()
        case .explain: hint = GCSignInRule.hint(ar: L.lang == .ar)
        }
    }
    /// Presents Apple's sign-in sheet over whatever is on screen (home or a sheet), only after a tap.
    func presentLoginIfWanted() {
        guard wantsLogin, let vc = loginController, vc.presentingViewController == nil,
              let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        var top = root
        while let p = top.presentedViewController { top = p }
        wantsLogin = false
        top.present(vc, animated: true)
    }

    func continueAsGuest() {
        loginController = nil
        if state != .signedIn { state = .guest }
    }

    // MARK: - Scores (sanity-checked before they leave the phone)

    func submit(mode: SoloModeKind, score: Int, seconds: Double, wave: Int, rushClear: Double? = nil) {
        guard isSignedIn, !SaveGuard.shared.rankingBlocked else { return }
        if mode == .bossRush {
            guard let t = rushClear, ScoreSanity.plausibleRush(seconds: t) else { return }
            submit(Int((t * 100).rounded()), to: [.bossRush])
            return
        }
        // build 21: per-mode caps on top of the time check (client side only; the leaderboards are unchanged)
        guard ScoreCaps.ok(mode: mode, score: score, wave: wave, seconds: seconds) else { return }
        var boards: [GCBoard] = [GCBoard.board(for: mode)]
        if mode == .waves { boards.append(.wavesWeekly) }
        submit(score, to: boards)
    }

    func submitOnline(score: Int, seconds: Double) {
        guard isSignedIn, !SaveGuard.shared.rankingBlocked, score <= ScoreCaps.absolute, ScoreSanity.plausible(score: score, seconds: seconds) else { return }
        submit(score, to: [.online])
    }

    private func submit(_ value: Int, to boards: [GCBoard]) {
        GKLeaderboard.submitScore(value, context: 0, player: GKLocalPlayer.local, leaderboardIDs: boards.map(\.rawValue)) { _ in }
    }

    // MARK: - Achievements (ids = "babylon.ach." + local achievement id)

    static func achievementID(_ local: String) -> String { "babylon.ach." + local }

    func report(achievements ids: [String]) {
        guard isSignedIn, !ids.isEmpty, !TesterMode.active else { return }
        let list = ids.map { id -> GKAchievement in
            let a = GKAchievement(identifier: Self.achievementID(id))
            a.percentComplete = 100
            a.showsCompletionBanner = true
            return a
        }
        GKAchievement.report(list) { _ in }
    }

    // MARK: - Reading leaderboards

    struct Row: Identifiable, Equatable {
        let id: String
        let rank: Int
        let name: String
        let score: String
        let me: Bool
    }

    enum Scope: String, CaseIterable { case global, friends, aroundMe }

    func load(_ board: GCBoard, scope: Scope) async -> [Row]? {
        guard isSignedIn else { return nil }
        do {
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: [board.rawValue])
            guard let lb = boards.first else { return [] }
            let me = GKLocalPlayer.local.gamePlayerID
            let range: NSRange
            let playerScope: GKLeaderboard.PlayerScope = scope == .friends ? .friendsOnly : .global
            if scope == .aroundMe {
                let (local, _, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1))
                let r = max(1, (local?.rank ?? 1) - 5)
                range = NSRange(location: r, length: 11)
            } else {
                range = NSRange(location: 1, length: 25)
            }
            let (_, entries, _) = try await lb.loadEntries(for: playerScope, timeScope: .allTime, range: range)
            return entries.map { e in
                Row(id: e.player.gamePlayerID + "\(e.rank)", rank: e.rank, name: PlayerName.shown(e.player.displayName),
                    score: board == .bossRush ? SoloModeMenu.clock(Double(e.score) / 100) : e.formattedScore,
                    me: e.player.gamePlayerID == me)
            }
        } catch {
            return nil
        }
    }

    /// Opens Apple's own Game Center dashboard for a board.
    func showDashboard(_ board: GCBoard?) {
        guard isSignedIn, let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        var top = root
        while let p = top.presentedViewController { top = p }
        let vc: GKGameCenterViewController
        if let board { vc = GKGameCenterViewController(leaderboardID: board.rawValue, playerScope: .global, timeScope: .allTime) }
        else { vc = GKGameCenterViewController(state: .dashboard) }
        vc.gameCenterDelegate = GCDismisser.shared
        top.present(vc, animated: true)
    }
}

final class GCDismisser: NSObject, GKGameCenterControllerDelegate {
    static let shared = GCDismisser()
    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        gameCenterViewController.dismiss(animated: true)
    }
}

/// Presents Apple's Game Center sign-in controller when GameKit asks for it.
struct GCLoginPresenter: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }
    func updateUIViewController(_ host: UIViewController, context: Context) {
        guard host.presentedViewController == nil, controller.presentingViewController == nil else { return }
        DispatchQueue.main.async { if host.view.window != nil { host.present(controller, animated: true) } }
    }
}

/// Small round Game Center avatar (or a rosette when signed out).
struct PlayerAvatar: View {
    @ObservedObject var gc = GameCenter.shared
    var size: CGFloat = 40
    var body: some View {
        ZStack {
            Circle().fill(Theme.lapisDeep)
            if let a = gc.avatar {
                Image(uiImage: a).resizable().scaledToFill().clipShape(Circle())
            } else {
                Rosette().fill(Theme.gold).padding(size * 0.2)
            }
            Circle().strokeBorder(Theme.gold, lineWidth: 1.5)
        }
        .frame(width: size, height: size)
    }
}
