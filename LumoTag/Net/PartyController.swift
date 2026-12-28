import Foundation
import MultipeerConnectivity
import QuartzCore

/// Lobby + match coordination for a same-room party. The host's MatchEngine is the single source of truth.
final class PartyController: ObservableObject {
    enum Role { case none, host, guest }
    /// Build 9: per-peer message budget (beams + lobby + snapshots stay far below it; floods are dropped).
    private var partyLimiter = RateLimiter(rate: 40, burst: 60)
    /// Build 21: shot numbers (no replays), fire rate, damage range, gear count / position per player.
    private var wireGuard = WireGuard()
    enum Phase: Equatable { case browsing, lobby, sync, countdown(Int), playing, results }

    @Published private(set) var role: Role = .none
    @Published private(set) var phase: Phase = .browsing
    @Published private(set) var rooms: [FoundRoom] = []
    @Published private(set) var lobby: LobbyState?
    @Published private(set) var start: MatchStart?
    @Published private(set) var snapshot: MatchSnapshot?
    @Published private(set) var snapshotReceivedAt: Double = 0
    @Published var notice: String?
    @Published private(set) var glareUntil: Double = 0
    @Published private(set) var joining: String?
    @Published private(set) var lastAward: ProfileStore.Award?

    /// AR session id -> player id (for ARParticipantAnchor lookups)
    @Published private(set) var sessionToPlayer: [String: String] = [:]

    var onCollab: ((Data) -> Void)?
    var onRemoteBeam: ((String, String?) -> Void)?    // shooter, target (for visual tracer)

    let store: ProfileStore
    private var link: PeerLink?
    private var peerToPlayer: [MCPeerID: String] = [:]
    private var engine: MatchEngine?
    private var ticker: Timer?
    private var countdownTimer: Timer?
    private var shotCounter = 0
    private var awarded = false
    private var myARSession: String?
    private var invited: Set<String> = []

    init(store: ProfileStore) { self.store = store }

    var myID: String { store.profile.playerID }
    var isHost: Bool { role == .host }
    static func now() -> Double { CACurrentMediaTime() }

    // MARK: - Lobby

    func openHost() {
        teardown()
        let l = PeerLink(displayName: "\(store.profile.name)·\(myID.prefix(4))")
        link = l
        wire(l)
        role = .host
        var state = LobbyState(code: RoomCode.make(), rules: MatchRules.squad(.ffa), players: [store.card(isHost: true)], started: false)
        state.players[0].team = 0
        lobby = state
        phase = .lobby
        l.shouldAccept = { [weak self] peer in
            guard let self, let s = self.lobby else { return false }
            // build 23: a kicked or blocked player cannot come back into this room
            if self.kicked.contains(peer.displayName) { return false }
            return !s.started && s.canAdd()
        }
        advertise()
    }

    func openBrowser() {
        teardown()
        let l = PeerLink(displayName: "\(store.profile.name)·\(myID.prefix(4))")
        link = l
        wire(l)
        role = .guest
        phase = .browsing
        l.onRooms = { [weak self] rooms in
            guard let self else { return }
            self.rooms = rooms
            if let code = self.joining, !self.invited.contains(code), let r = rooms.first(where: { $0.code == code }),
               self.link?.connected.isEmpty == true {
                self.invited.insert(code)
                self.link?.join(r)
            }
        }
        l.browse()
    }

    func join(_ room: FoundRoom) {
        joining = room.code
        invited.insert(room.code)
        link?.join(room)
    }

    func join(code: String) {
        let c = RoomCode.normalize(code)
        if let r = rooms.first(where: { $0.code == c }) { join(r) } else { joining = c }
    }

    private func advertise() {
        guard let s = lobby, isHost else { return }
        if s.started { link?.stopAdvertising(); return }
        link?.updateAdvert(code: s.code, hostName: store.profile.name, mode: s.rules.mode, count: s.players.count)
    }

    func setMode(_ m: GameMode) {
        guard isHost, var s = lobby else { return }
        s.rules.mode = m
        if m == .teams { s.rebalance() }
        lobby = s
        pushLobby()
        advertise()
    }

    /// Build 18: Teams respawn switch (off = team elimination, the default).
    func setRespawn(_ on: Bool) { guard isHost else { return }; lobby?.rules.respawn = on; pushLobby() }
    func setFairPlay(_ on: Bool) { guard isHost else { return }; lobby?.rules.fairPlay = on; pushLobby() }
    func setTimeLimit(_ t: Int) { guard isHost else { return }; lobby?.rules.timeLimit = t; pushLobby() }
    func setTeamTarget(_ t: Int) { guard isHost else { return }; lobby?.rules.teamTarget = t; pushLobby() }

    func swapTeam(_ id: String? = nil) {
        let who = id ?? myID
        if isHost { lobby?.swapTeam(who); pushLobby() }
        else { send(.teamSwap(who), reliable: true) }
    }

    private(set) var amReady = false
    // MARK: Build 23: kick / block (local only, nothing leaves the phone)

    /// Peer names the host removed from this room (refused if they try to join again).
    private var kicked: Set<String> = []

    /// Host only: remove a player from the room.
    func kick(_ id: String) {
        guard isHost, id != myID else { return }
        if let peer = peerToPlayer.first(where: { $0.value == id })?.key {
            kicked.insert(peer.displayName)
            link?.session.cancelConnectPeer(peer)
        }
        lobby?.players.removeAll { $0.id == id }
        if var e = engine { e.remove(id); engine = e; publish() }
        pushLobby()
        advertise()
    }

    /// Anyone: block a player on this phone. Host: they are removed and refused; guest: blocking the host leaves.
    func block(_ id: String) {
        guard id != myID else { return }
        BlockList.block(id)
        if isHost { kick(id) }
        else if lobby?.players.first(where: { $0.isHost })?.id == id {
            notice = L.lang == .ar ? "حظرت صاحب الغرفة، فطلعت منها." : L.tr("You blocked the host, so you left the room.")
            leave()
        }
    }

    func toggleReady() { amReady.toggle(); refreshMyCard() }

    /// Re-send my card after a loadout change.
    func refreshMyCard() {
        var card = store.card(isHost: isHost)
        card.ready = amReady
        if isHost { lobby?.upsert(card); pushLobby() } else { send(.hello(card), reliable: true) }
    }

    private func pushLobby() {
        guard isHost, let s = lobby else { return }
        send(.lobby(s), reliable: true)
    }

    // MARK: - Match

    func startMatch() {
        guard isHost, var s = lobby, s.canStart else { return }
        s.started = true
        lobby = s
        link?.stopAdvertising()
        let ms = MatchStart(rules: s.rules, players: s.players, seed: UInt64.random(in: 1...UInt64.max))
        send(.start(ms), reliable: true)
        begin(ms)
    }

    private func begin(_ ms: MatchStart) {
        start = ms
        wireGuard.reset()
        awarded = false
        lastAward = nil
        snapshot = nil
        phase = .sync
        if let mine = myARSession { send(.arSession(player: myID, session: mine), reliable: true) }
    }

    /// Called by the AR arena once its ARSession is running.
    func announceARSession(_ id: String) {
        myARSession = id
        sessionToPlayer[id] = myID
        send(.arSession(player: myID, session: id), reliable: true)
    }

    func hostBegin() {
        guard isHost, phase == .sync, let ms = start else { return }
        send(.go(at: 0), reliable: true)
        runCountdown()
        engine = MatchEngine(rules: ms.rules, cards: ms.players, now: Self.now() + 3)
    }

    private func runCountdown() {
        phase = .countdown(3)
        SFX.shared.play(.count)
        countdownTimer?.invalidate()
        var n = 3
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            n -= 1
            if n <= 0 {
                t.invalidate()
                self.phase = .playing
                SFX.shared.play(.go)
                if self.isHost { self.startTicker() }
            } else {
                self.phase = .countdown(n)
                SFX.shared.play(.count)
            }
        }
    }

    private func startTicker() {
        ticker?.invalidate()
        publish()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, var e = self.engine else { return }
            e.advance(to: Self.now())
            self.engine = e
            self.publish()
        }
    }

    private func publish() {
        guard isHost, let e = engine else { return }
        let snap = e.snapshot()
        send(.snapshot(snap), reliable: true)
        apply(snap)
    }

    private func apply(_ snap: MatchSnapshot) {
        let before = snapshot
        snapshot = snap
        snapshotReceivedAt = Self.now()
        if let b = before, snap.feed.count > 0, snap.feed != b.feed, let last = snap.feed.last {
            let parts = last.split(separator: ">").map(String.init)
            if parts.count == 2 {
                if parts[1] == myID { SFX.shared.play(.tagged); Haptics.shared.heavy() }
                else if parts[0] == myID { SFX.shared.play(.tag); Haptics.shared.success() }
            }
        }
        if snap.over && phase != .results {
            ticker?.invalidate()
            phase = .results
            award(snap)
        }
    }

    private func award(_ snap: MatchSnapshot) {
        guard !awarded, let me = snap.players.first(where: { $0.id == myID }) else { return }
        awarded = true
        let won = snap.winners.contains(myID)
        lastAward = store.recordMatch(tags: me.tags, won: won, fired: me.beamsFired, landed: me.beamsLanded)
        store.recordBoard(snap.players, winners: snap.winners)
        SFX.shared.play(won ? .win : .lose)
    }

    /// Local player fired. `target` is the player id the AR arena resolved (nil = miss).
    func localBeam(target: String?, damage: Int) {
        shotCounter += 1
        let msg = Wire.beam(shooter: myID, target: target, damage: damage, shot: shotCounter)
        if isHost { handleBeam(shooter: myID, target: target, damage: damage) }
        send(msg, reliable: target != nil)
    }

    func useCore(_ c: PowerCore) {
        send(.core(player: myID, core: c), reliable: true)
        if isHost, var e = engine { e.applyCore(c, by: myID, at: Self.now()); engine = e; publish() }
    }

    private func handleBeam(shooter: String, target: String?, damage: Int) {
        guard isHost, phase == .playing, var e = engine else { return }
        e.registerShot(from: shooter)
        if let t = target {
            let fair = start?.rules.fairPlay ?? false
            let cap = fair ? Blaster.fairCap : MatchEngine.maxBeamDamage   // weapon points; the engine scales to HP
            _ = e.applyHit(from: shooter, to: t, damage: min(damage, cap), at: Self.now())
        }
        engine = e
        if target != nil { publish() }
    }

    func backToLobby() {
        engine = nil
        ticker?.invalidate()
        start = nil
        snapshot = nil
        if isHost, var s = lobby {
            s.started = false
            lobby = s
            pushLobby()
            advertise()
        }
        phase = .lobby
    }

    func leave() {
        send(.leave(myID), reliable: true)
        teardown()
    }

    private func teardown() {
        ticker?.invalidate(); countdownTimer?.invalidate()
        link?.shutdown()
        link = nil
        peerToPlayer = [:]
        sessionToPlayer = [:]
        engine = nil
        lobby = nil
        start = nil
        snapshot = nil
        rooms = []
        role = .none
        phase = .browsing
        joining = nil
        invited = []
        myARSession = nil
    }

    // MARK: - Networking

    func sendCollab(_ data: Data, reliable: Bool) {
        var d = Data([Wire.collabTag])
        d.append(data)
        link?.send(d, reliable: reliable)
    }

    private func send(_ w: Wire, reliable: Bool) {
        link?.send(w.encoded(), reliable: reliable)
    }

    private func wire(_ l: PeerLink) {
        l.onData = { [weak self] data, peer in self?.receive(data, from: peer) }
        l.onState = { [weak self] peer, state in self?.peerChanged(peer, state) }
    }

    private func peerChanged(_ peer: MCPeerID, _ state: MCSessionState) {
        switch state {
        case .connected:
            if role == .guest {
                joining = nil
                link?.stopBrowsing()
                send(.hello(store.card()), reliable: true)
                if phase == .browsing { phase = .lobby }
            } else if isHost {
                pushLobby()
            }
        case .notConnected:
            let pid = peerToPlayer[peer]
            peerToPlayer[peer] = nil
            if isHost, let pid {
                lobby?.players.removeAll { $0.id == pid }
                if var e = engine { e.remove(pid); engine = e; publish() }
                pushLobby()
                advertise()
            } else if role == .guest, let host = lobby?.players.first(where: { $0.isHost }), pid == host.id || link?.connected.isEmpty == true {
                notice = L.t("lobby.hostLeft")
                teardown()
            }
        default: break
        }
    }

    private func receive(_ data: Data, from peer: MCPeerID) {
        if data.first == Wire.collabTag {
            onCollab?(data.dropFirst())
            return
        }
        guard let msg = Wire.decode(data) else { return }
        // build 9: hostile-peer limits — per-peer rate limit, and a peer may only speak for its own player
        guard partyLimiter.allow(peer.displayName, now: Self.now()) else { return }
        if let known = peerToPlayer[peer] {
            switch msg {
            case .beam(let shooter, _, _, _) where shooter != known: return
            case .gear(let player, _, _, _, _) where player != known: return
            case .core(let player, _) where player != known: return
            case .teamSwap(let id) where id != known: return
            case .leave(let id) where id != known && role == .host: return
            default: break
            }
        }
        // build 21: guests take lobby / start / go / snapshots only from the host's phone
        if role == .guest, let known = peerToPlayer[peer], let hostID = lobby?.players.first(where: { $0.isHost })?.id, known != hostID {
            switch msg {
            case .lobby, .start, .go, .snapshot: return
            default: break
            }
        }
        switch msg {
        case .beam(let shooter, let target, let damage, let shot):
            guard wireGuard.allowBeam(shooter: shooter, target: target, damage: damage, shot: shot, now: Self.now()) else { return }
        case .gear(let player, _, let x, let y, let z):
            guard wireGuard.allowGear(player: player, x: x, y: y, z: z) else { return }
        default: break
        }
        switch msg {
        case .hello(let incoming):
            var card = incoming
            card.name = NameFilter.sanitised(card.name) ?? (L.lang == .ar ? "لاعب" : L.tr("Player"))
            card.tier = NameTier.clamp(card.tier).rawValue   // build 24: name tier from the wire is clamped
            wireGuard.forget(card.id)
            peerToPlayer[peer] = card.id
            // build 23: a player this phone blocked is refused (host) — nothing is sent about it
            if isHost && BlockList.isBlocked(card.id) { kicked.insert(peer.displayName); link?.session.cancelConnectPeer(peer); return }
            if isHost, var s = lobby {
                if !s.players.contains(where: { $0.id == card.id }) && !s.canAdd() { return }
                s.upsert(card)
                lobby = s
                pushLobby()
                advertise()
            }
        case .lobby(let s):
            guard role == .guest else { return }
            if let host = s.players.first(where: { $0.isHost }), BlockList.isBlocked(host.id) {
                notice = L.lang == .ar ? "هذي غرفة لاعب حظرته." : L.tr("This room belongs to a player you blocked.")
                leave()
                return
            }
            lobby = s
            if let host = s.players.first(where: { $0.isHost }) { peerToPlayer[peer] = peerToPlayer[peer] ?? host.id }
            if phase == .browsing { phase = .lobby }
        case .teamSwap(let id):
            if isHost { lobby?.swapTeam(id); pushLobby() }
        case .start(let ms):
            guard role == .guest else { return }
            begin(ms)
        case .arSession(let player, let session):
            sessionToPlayer[session] = player
        case .go:
            guard role == .guest, phase == .sync else { return }
            runCountdown()
        case .beam(let shooter, let target, let damage, _):
            onRemoteBeam?(shooter, target)
            if isHost { handleBeam(shooter: shooter, target: target, damage: max(0, min(damage, MatchEngine.maxBeamDamage))) }
        case .core(let player, let core):
            if isHost, var e = engine { e.applyCore(core, by: player, at: Self.now()); engine = e; publish() }
            if core == .glare, player != myID, isRival(player) {
                glareUntil = Self.now() + 1.5
                SFX.shared.play(.glare)
            }
        case .snapshot(let snap):
            guard role == .guest else { return }
            var waiting = phase == .sync
            if case .countdown = phase { waiting = true }
            if waiting { countdownTimer?.invalidate(); phase = .playing }
            apply(snap)
        case .leave(let id):
            if isHost {
                lobby?.players.removeAll { $0.id == id }
                if var e = engine { e.remove(id); engine = e; publish() }
                pushLobby()
            }
        case .gear(let player, let kind, let x, let y, let z):
            guard phase == .playing, x.isFinite, y.isFinite, z.isFinite else { return }
            onRemoteGear?(player, kind, SIMD3<Float>(x, y, z))
        }
    }

    // MARK: - Gear (build 18)

    /// Remote gear landed (thrower, kind, world point): the arena draws it and applies flash / smoke locally.
    var onRemoteGear: ((String, GearKind, SIMD3<Float>) -> Void)?

    /// Local player threw gear: tell every phone where it landed. Grenade damage is sent as normal hits by the
    /// thrower's arena (the host checks them like any beam).
    func throwGear(_ kind: GearKind, at p: SIMD3<Float>) {
        send(.gear(player: myID, kind: kind, x: p.x, y: p.y, z: p.z), reliable: true)
    }

    func isRival(_ id: String) -> Bool {
        guard let ms = start else { return true }
        if ms.rules.mode == .ffa { return id != myID }
        let mine = ms.players.first { $0.id == myID }?.team
        let theirs = ms.players.first { $0.id == id }?.team
        return mine != theirs
    }

    func card(_ id: String) -> PlayerCard? { start?.players.first { $0.id == id } ?? lobby?.players.first { $0.id == id } }

    var myCard: PlayerCard? { card(myID) }

    /// Seconds left on the match clock, interpolated between host snapshots.
    func timeLeft(now: Double = PartyController.now()) -> Double {
        guard let s = snapshot, let r = start?.rules else { return Double(start?.rules.timeLimit ?? 300) }
        if s.over { return 0 }
        return max(0, Double(r.timeLimit) - s.elapsed - (now - snapshotReceivedAt))
    }
}
