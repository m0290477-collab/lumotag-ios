import CryptoKit
import Foundation
import GameKit
import MultipeerConnectivity
import UIKit

/// One player as the others see them (mini profile, board, kill feed). Small: ~200 bytes as JSON.
struct NetPlayer: Codable, Equatable, Identifiable {
    var id: String            // public player number (Extras39.playerID)
    var name: String
    var level: Int
    var league: Int
    var flag: String?
    var card: String?
    var avatar: String?
    var weapon: String
    var kills: Int = 0
    var score: Int = 0
    var lifetimeKills: Int = 0
    var hours: Double = 0
    var team: Int = 0
    var host = false
    var done = false
    /// Build 41: the 3D body the player wears (optional so older builds' messages still decode).
    var suit: String?

    static func me(_ p: Profile) -> NetPlayer {
        var n = NetPlayer(id: p.x.playerID, name: p.name, level: p.level, league: p.leagueTier, flag: p.wearing(.flag), card: p.wearing(.card),
                          avatar: p.wearing(.avatar), weapon: p.equippedWeapon.id, lifetimeKills: p.kills, hours: p.x.hours)
        n.suit = p.wearing(.suit)
        return n
    }
}

/// The few messages friends play needs. Reliable: hello, start, kill, done, board, kick. Unreliable: state (2 Hz).
struct NetMsg: Codable {
    var t: String
    var p: NetPlayer?
    var mode: String?
    var seed: Int?
    var board: [NetPlayer]?
    var points: Int?
    var by: String?
    /// Build 40: own photos (96 px JPEG), sent once per player and relayed by the host (never in state / board).
    var photos: [String: Data]?
}

struct FeedLine: Identifiable, Equatable {
    let id = UUID()
    let who: String
    let level: Int
    let points: Int
}

/// Build 39 friends multiplayer (owner 15:36 / 15:42 / 15:47 PST): FRIENDS ONLY, no servers of ours.
/// - Same room: MultipeerConnectivity (local Wi-Fi / Bluetooth, encrypted), host + 4-digit room code, 2-8 players.
/// - Different places: Game Center real-time match (GKMatch, Apple's free relay), invite-only with Game Center friends
///   (no random matchmaking with strangers).
/// Every player fights the same host-seeded drone waves in their own room; scores, kills and the kill feed are shared.
/// The host is the authority for the board: kills go to the host (reliable) and the host sends the board back.
/// Tier weapon stats are NOT normalised (owner 15:49 PST).
final class Net39: NSObject, ObservableObject {
    static let shared = Net39()
    static let service = "babylon-ar"       // Bonjour: _babylon-ar._tcp / _udp (Info.plist NSBonjourServices)
    static let maxPlayers = 8

    enum Kind: Equatable { case none, room, online }
    @Published private(set) var kind: Kind = .none
    @Published private(set) var players: [NetPlayer] = []
    @Published private(set) var code = ""
    @Published private(set) var status = ""
    @Published private(set) var isHost = false
    @Published private(set) var feed: [FeedLine] = []
    /// Set when the host starts a match (the lobby moves to it).
    @Published var startMode: GameMode?
    /// Build 40: friends' own photos by player id (shown on the mini profile unless hidden / reported).
    @Published private(set) var photos: [String: Data] = [:]
    private var myPhoto: Data?
    private(set) var seed = 0
    var blocked: Set<String> = []
    private var me: NetPlayer?

    // same room
    private var peer: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    // online
    private var match: GKMatch?
    private var stateClock: Timer?
    // build 46 (audit M1, M8): who the host is, which player each connection is, kill rate limits, board at 2 Hz
    private var hostPeer: MCPeerID?
    private var invited: Set<MCPeerID> = []
    private var hostPlayer: String?
    private var senderIDs: [String: String] = [:]
    private var killTimes: [String: [TimeInterval]] = [:]
    private var lastBoard: TimeInterval = 0
    private var boardPending = false
    static let maxKillsPerSecond = 3

    // build 47 (security review): 6-character room code, only a 1-byte hint of it is advertised, the host lets each
    // player in, and many wrong codes in a minute lock the door for a minute.
    struct PendingJoin: Identifiable, Equatable {
        let id = UUID()
        let name: String
        static func == (a: PendingJoin, b: PendingJoin) -> Bool { a.id == b.id }
    }
    @Published private(set) var pending: [PendingJoin] = []
    private var pendingHandlers: [UUID: (Bool, MCSession?) -> Void] = [:]
    private var wrongCodes: [TimeInterval] = []
    private var lockedUntil: TimeInterval = 0
    static let codeLength = 6
    static let codeAlphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")   // no 0/O or 1/I
    static let maxWrongPerMinute = 8

    static func newCode() -> String {
        var g = SystemRandomNumberGenerator()
        return String((0..<codeLength).map { _ in codeAlphabet[Int(g.next() % UInt64(codeAlphabet.count))] })
    }
    static func isValidCode(_ c: String) -> Bool { c.count == codeLength && c.allSatisfy { codeAlphabet.contains($0) } }
    /// What a typed code becomes: upper case, only the code's own characters, at most 6.
    static func normalise(_ raw: String) -> String {
        String(raw.uppercased().filter { codeAlphabet.contains($0) }.prefix(codeLength))
    }
    /// The hint advertised over Bonjour: 2 hex characters of a hash of the code (256 buckets), never the code itself.
    static func tag(_ code: String) -> String {
        SHA256.hash(data: Data(("babylon-room:" + code).utf8)).prefix(1).map { String(format: "%02x", $0) }.joined()
    }
    /// Host: a fresh code (the old one stops working at once).
    func newRoomCode(_ p: inout Profile) {
        p.x40.roomCode = Self.newCode()
        guard isHost, kind == .room else { return }
        code = p.x40.roomCode
        advertiser?.stopAdvertisingPeer()
        if let id = peer {
            let adv = MCNearbyServiceAdvertiser(peer: id, discoveryInfo: ["tag": Self.tag(code)], serviceType: Self.service)
            adv.delegate = self
            adv.startAdvertisingPeer()
            advertiser = adv
        }
        for h in pendingHandlers.values { h(false, nil) }
        pendingHandlers = [:]; pending = []
    }
    /// Host: answers a player waiting at the door.
    func answer(_ j: PendingJoin, allow: Bool) {
        guard let h = pendingHandlers.removeValue(forKey: j.id) else { return }
        pending.removeAll { $0.id == j.id }
        let ok = allow && (session?.connectedPeers.count ?? 0) < Self.maxPlayers - 1
        h(ok, ok ? session : nil)
    }
    /// Counts a wrong code; too many in a minute lock the room for a minute.
    func noteWrongCode(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        wrongCodes = wrongCodes.filter { now - $0 < 60 } + [now]
        if wrongCodes.count >= Self.maxWrongPerMinute { lockedUntil = now + 60; wrongCodes = [] }
    }
    func doorLocked(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool { now < lockedUntil }

    #if DEBUG
    /// Snapshot tests only: a hosted room with players and one player at the door (no radio).
    func previewHost(code c: String, players ps: [NetPlayer], waiting: String?) {
        kind = .room; isHost = true; code = c; players = ps
        status = T("Room open. Friends nearby join with the code.", "الغرفة مفتوحة. الأصدقاء القريبين يدخلون بالرمز.")
        pending = waiting.map { [PendingJoin(name: $0)] } ?? []
    }
    #endif

    var active: Bool { kind != .none }
    var teams: Bool { startMode == .teams }

    // MARK: same room

    func host(_ p: Profile) {
        leave()
        var m = NetPlayer.me(p); m.host = true
        me = m; isHost = true; kind = .room
        blocked = Set(p.x.blocked)
        myPhoto = p.showsPhoto ? PhotoStore40.thumb() : nil
        if let ph = myPhoto { photos[m.id] = ph }
        // build 40 (owner IMG_0359: the code changed every time): the same code for this player every time
        // build 47: 6 characters (older 4-digit codes are replaced once); "New code" on the lobby changes it
        code = Self.isValidCode(p.x40.roomCode) ? p.x40.roomCode : Self.newCode()
        let id = MCPeerID(displayName: String(p.name.prefix(30)))
        peer = id
        let s = MCSession(peer: id, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s
        let adv = MCNearbyServiceAdvertiser(peer: id, discoveryInfo: ["tag": Self.tag(code)], serviceType: Self.service)
        adv.delegate = self
        adv.startAdvertisingPeer()
        advertiser = adv
        players = [m]
        status = T("Room open. Friends nearby join with the code.", "الغرفة مفتوحة. الأصدقاء القريبين يدخلون بالرمز.")
    }

    func join(_ p: Profile, code c: String) {
        leave()
        me = NetPlayer.me(p); isHost = false; kind = .room; code = c
        myPhoto = p.showsPhoto ? PhotoStore40.thumb() : nil
        blocked = Set(p.x.blocked)
        let id = MCPeerID(displayName: String(p.name.prefix(30)))
        peer = id
        let s = MCSession(peer: id, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s
        let b = MCNearbyServiceBrowser(peer: id, serviceType: Self.service)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
        players = []
        status = T("Looking for the room…", "جاري البحث عن الغرفة…")
    }

    // MARK: online (Game Center friends)

    /// Shows Game Center's invite sheet (friends only).
    func inviteFriends(_ p: Profile) {
        guard GKLocalPlayer.local.isAuthenticated else {
            status = T("Sign in to Game Center first (Settings > Account).", "سجّل دخول Game Center أول (الإعدادات > الحساب).")
            return
        }
        leave()
        var m = NetPlayer.me(p); m.host = true
        me = m; isHost = true; kind = .online; players = [m]
        blocked = Set(p.x.blocked)
        let req = GKMatchRequest()
        req.minPlayers = 2
        req.maxPlayers = Self.maxPlayers
        guard let vc = GKMatchmakerViewController(matchRequest: req) else { return }
        vc.matchmakingMode = .inviteOnly
        vc.matchmakerDelegate = self
        present(vc)
        status = T("Invite your Game Center friends.", "ادعُ أصدقاءك من Game Center.")
    }

    /// Accepting a friend's invite from Game Center's notification.
    func accept(_ invite: GKInvite, _ p: Profile) {
        leave()
        me = NetPlayer.me(p); isHost = false; kind = .online
        guard let vc = GKMatchmakerViewController(invite: invite) else { return }
        vc.matchmakerDelegate = self
        present(vc)
    }

    private func present(_ vc: UIViewController) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.flatMap(\.windows).first { $0.isKeyWindow }?.rootViewController
        while let n = top?.presentedViewController { top = n }
        top?.present(vc, animated: true)
    }

    // MARK: match flow

    func start(_ mode: GameMode) {
        guard isHost else { return }
        seed = Int.random(in: 1...999_999)
        for i in players.indices { players[i].team = i % 2; players[i].score = 0; players[i].kills = 0; players[i].done = false }
        send(NetMsg(t: "start", mode: mode.rawValue, seed: seed, board: players), reliable: true)
        startMode = mode
        startState()
    }

    /// This phone destroyed a drone (called by the match).
    func localKill(points: Int) {
        guard active, var m = me else { return }
        m.kills += 1; m.score += points; me = m
        feedAdd(FeedLine(who: m.name, level: m.level, points: points))
        if isHost { applyKill(from: m.id, points: points) } else { send(NetMsg(t: "kill", points: points, by: m.id), reliable: true) }
    }

    func localFinished(score: Int, kills: Int) {
        guard active, var m = me else { return }
        m.score = score; m.kills = kills; m.done = true; me = m
        if isHost { upsert(m); broadcastBoard() } else { send(NetMsg(t: "done", p: m), reliable: true) }
        stateClock?.invalidate()
    }

    private func applyKill(from id: String, points: Int) {
        // host authority: one kill = one message, points capped to a real drone's worth, at most 3 kills a second
        guard let i = players.firstIndex(where: { $0.id == id }) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        var times = (killTimes[id] ?? []).filter { now - $0 < 1 }
        guard times.count < Self.maxKillsPerSecond else { killTimes[id] = times; return }
        times.append(now)
        killTimes[id] = times
        players[i].kills += 1
        players[i].score += max(0, min(points, 1_000))
        broadcastBoard()
    }

    /// Build 46 (audit M8): the board goes out at most twice a second (kills in between are sent together).
    private func broadcastBoard() {
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastBoard >= 0.5 {
            lastBoard = now
            send(NetMsg(t: "board", board: players), reliable: true)
        } else if !boardPending {
            boardPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, 0.5 - (now - lastBoard))) { [weak self] in
                guard let self else { return }
                self.boardPending = false
                guard self.active else { return }
                self.lastBoard = ProcessInfo.processInfo.systemUptime
                self.send(NetMsg(t: "board", board: self.players), reliable: true)
            }
        }
    }

    private func startState() {
        stateClock?.invalidate()
        stateClock = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, let m = self.me else { return }
            self.send(NetMsg(t: "state", p: m), reliable: false)
        }
    }

    func leave() {
        stateClock?.invalidate(); stateClock = nil
        advertiser?.stopAdvertisingPeer(); advertiser = nil
        browser?.stopBrowsingForPeers(); browser = nil
        session?.disconnect(); session = nil
        match?.disconnect(); match = nil
        for h in pendingHandlers.values { h(false, nil) }
        pendingHandlers = [:]; pending = []; invited = []
        kind = .none; players = []; code = ""; isHost = false; feed = []; startMode = nil; status = ""; photos = [:]
        hostPeer = nil; hostPlayer = nil; senderIDs = [:]; killTimes = [:]; boardPending = false
    }

    func kick(_ id: String) {
        guard isHost else { return }
        players.removeAll { $0.id == id }
        send(NetMsg(t: "kick", by: id), reliable: true)
        broadcastBoard()
    }

    // MARK: wire

    private func send(_ m: NetMsg, reliable: Bool) {
        guard let d = try? JSONEncoder().encode(m) else { return }
        if let s = session, !s.connectedPeers.isEmpty {
            try? s.send(d, toPeers: s.connectedPeers, with: reliable ? .reliable : .unreliable)
        }
        if let g = match {
            try? g.sendData(toAllPlayers: d, with: reliable ? .reliable : .unreliable)
        }
    }

    fileprivate func receive(_ d: Data, sender: String, fromHost: Bool) {
        guard d.count < 200_000, let m = try? JSONDecoder().decode(NetMsg.self, from: d) else { return }
        DispatchQueue.main.async { self.handle(m, sender: sender, fromHost: fromHost) }
    }

    private func handle(_ m: NetMsg, sender: String, fromHost: Bool) {
        // build 46 (audit M1): only the host may send the board, start a match or remove a player
        if ["board", "start", "kick"].contains(m.t) && (isHost || !fromHost) { return }
        switch m.t {
        case "hello":
            guard let p = m.p, !blocked.contains(p.id) else { if let p = m.p, isHost { kick(p.id) }; return }
            if senderIDs[sender] == nil { senderIDs[sender] = p.id }
            if isHost {
                guard players.count < Self.maxPlayers else { return }
                upsert(p)
                broadcastBoard()
                if let ph = m.photos?[p.id], ph.count < 40_000 { photos[p.id] = ph }
                if !photos.isEmpty { send(NetMsg(t: "photos", photos: photos), reliable: true) }
            }
        case "photos":
            if let ph = m.photos { for (k, v) in ph where !blocked.contains(k) && v.count < 40_000 { photos[k] = v } }
        case "board":
            if let b = m.board {
                players = b.filter { !blocked.contains($0.id) }
            }
        case "start":
            if let b = m.board { players = b.filter { !blocked.contains($0.id) } }
            seed = m.seed ?? 0
            if let i = players.firstIndex(where: { $0.id == me?.id }) { me?.team = players[i].team }
            startMode = m.mode.flatMap { GameMode(rawValue: $0) }
            startState()
        case "kill":
            // the connection's own player id (from its hello), never an id written in the message by someone else
            guard let id = senderIDs[sender] ?? m.by, !blocked.contains(id) else { return }
            if let p = players.first(where: { $0.id == id }) { feedAdd(FeedLine(who: p.name, level: p.level, points: min(m.points ?? 0, 1_000))) }
            if isHost { applyKill(from: id, points: m.points ?? 0) }
        case "state":
            // between board updates: only fills in a friend's live numbers when they are ahead of the board (and close)
            guard let p = m.p, !blocked.contains(p.id), let i = players.firstIndex(where: { $0.id == p.id }) else { return }
            if !isHost && p.score > players[i].score && p.score <= players[i].score + 3_000 { players[i].score = p.score; players[i].kills = p.kills }
        case "done":
            guard isHost, var p = m.p else { return }
            if let id = senderIDs[sender], id != p.id { return }
            // a final score is clamped to what the host counted (+10 %, a little slack for the last kill in flight)
            if let cur = players.first(where: { $0.id == p.id }) {
                p.score = min(p.score, Int(Double(cur.score) * 1.1) + 1_000)
                p.kills = min(p.kills, cur.kills + 2)
            }
            upsert(p)
            broadcastBoard()
        case "kick":
            if m.by == me?.id { leave(); status = T("You left the room.", "طلعت من الغرفة.") }
        default: break
        }
    }

    private func upsert(_ p: NetPlayer) {
        if let i = players.firstIndex(where: { $0.id == p.id }) {
            var q = p; q.team = players[i].team; q.host = players[i].host
            if !p.done { q.score = max(p.score, players[i].score); q.kills = max(p.kills, players[i].kills) }
            players[i] = q
        } else {
            var q = p; q.team = players.count % 2
            players.append(q)
        }
    }

    private func feedAdd(_ f: FeedLine) {
        feed.insert(f, at: 0)
        if feed.count > 5 { feed.removeLast(feed.count - 5) }
        let id = f.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.feed.removeAll { $0.id == id } }
    }

    private func sayHello() {
        guard let m = me else { return }
        send(NetMsg(t: "hello", p: m, photos: myPhoto.map { [m.id: $0] }), reliable: true)
    }

    /// Ranked board (score, then kills). Teams: team totals.
    var board: [NetPlayer] { players.sorted { $0.score != $1.score ? $0.score > $1.score : $0.kills > $1.kills } }
    func teamScore(_ t: Int) -> Int { players.filter { $0.team == t }.reduce(0) { $0 + $1.score } }
}

// MARK: - Multipeer delegates

extension Net39: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                // b47: the host is the one room that let us in (several rooms may share the 1-byte hint)
                if !self.isHost && self.kind == .room && self.hostPeer == nil { self.hostPeer = peerID }
                self.status = T("Connected", "متصل")
                self.sayHello()
                if self.isHost { self.broadcastBoard() }
            case .notConnected:
                if !self.isHost && session.connectedPeers.isEmpty && self.kind == .room { self.status = T("Connection lost", "انقطع الاتصال") }
            default: break
            }
        }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        receive(data, sender: "mc:\(peerID.hash)", fromHost: hostPeer.map { $0 == peerID } ?? false)
    }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // the joiner sends the room code as context; a full room, a wrong code or a locked door is declined, a right
        // code waits for the host's "Let in" (declined by itself after 30 s)
        DispatchQueue.main.async {
            let sent = context.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            guard !self.doorLocked(), (self.session?.connectedPeers.count ?? 0) + self.pending.count < Self.maxPlayers - 1 else { invitationHandler(false, nil); return }
            guard sent == self.code, !sent.isEmpty else { self.noteWrongCode(); invitationHandler(false, nil); return }
            let j = PendingJoin(name: String(peerID.displayName.prefix(30)))
            self.pendingHandlers[j.id] = invitationHandler
            self.pending.append(j)
            Haptics.shared.ui()
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.answer(j, allow: false) }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        // b47: rooms advertise only a 1-byte hint of their code; the code itself goes to the matching host only
        guard info?["tag"] == Self.tag(code), let s = session else { return }
        DispatchQueue.main.async {
            guard self.hostPeer == nil, !self.invited.contains(peerID) else { return }
            self.invited.insert(peerID)
            browser.invitePeer(peerID, to: s, withContext: self.code.data(using: .utf8), timeout: 40)
            self.status = T("Waiting for the host to let you in…", "ننتظر صاحب الغرفة يدخلك…")
        }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}

// MARK: - Game Center delegates

extension Net39: GKMatchmakerViewControllerDelegate, GKMatchDelegate {
    func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        viewController.dismiss(animated: true)
        if players.count <= 1 { leave() }
    }
    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        viewController.dismiss(animated: true)
        status = T("Game Center could not start the match.", "Game Center ما كدر يبدي الجولة.")
    }
    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        viewController.dismiss(animated: true)
        self.match = match
        match.delegate = self
        // the host is the player with the smallest Game Center id (everyone agrees without a server)
        let ids = (match.players.map(\.gamePlayerID) + [GKLocalPlayer.local.gamePlayerID]).sorted()
        isHost = ids.first == GKLocalPlayer.local.gamePlayerID
        hostPlayer = ids.first
        if var m = me { m.host = isHost; me = m; players = [m] }
        status = T("Connected", "متصل")
        sayHello()
    }
    func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        receive(data, sender: "gk:" + player.gamePlayerID, fromHost: player.gamePlayerID == hostPlayer)
    }
    func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        DispatchQueue.main.async {
            if state == .connected { self.sayHello(); if self.isHost { self.broadcastBoard() } }
        }
    }
}

/// Receives Game Center friend invites (tap on the invite notification) and opens the lobby on it.
final class InviteListener: NSObject, GKLocalPlayerListener {
    static let shared = InviteListener()
    var profile: () -> Profile = { Profile() }
    var onInvite: () -> Void = {}
    func register() { GKLocalPlayer.local.register(self) }
    func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        DispatchQueue.main.async {
            Net39.shared.accept(invite, self.profile())
            self.onInvite()
        }
    }
}
