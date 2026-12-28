import GameKit
import SwiftUI
import UIKit

/// Build 9 Online Arena (GameKit real-time, 2–6 players). Players are in different rooms, so each one plays the
/// same seeded waves in their own room and it is a 5-minute score race with a live board of the others' real scores.
/// No bots are ever shown as people. Every incoming packet is size-checked, decoded defensively, rate-limited and
/// clamped (see OnlinePacket / RateLimiter / PeerScore), so a hostile peer cannot crash the game or fake a lead.
final class OnlineSession: NSObject, ObservableObject, GKMatchDelegate {
    static var current: OnlineSession?
    static let duration: Double = 300

    enum Phase: Equatable { case waiting, starting(Double), playing, finished }
    struct Opponent: Identifiable, Equatable { let id: String; let name: String; var score: PeerScore; var emote: Int?; var left = false }

    @Published private(set) var phase: Phase = .waiting
    @Published private(set) var opponents: [Opponent] = []
    @Published private(set) var seed: UInt64?
    @Published private(set) var myScore = 0
    private(set) var match: GKMatch?
    private var limiter = RateLimiter()
    private var lastSent: Double = -10
    private var clock0: Double = 0
    var playing: Bool { phase == .playing }

    /// Build 25 (audit I3): the match starts only when every player has joined (expectedPlayerCount == 0) and the
    /// host has an acknowledgement of the seed from each of them; the seed proposal is re-sent every second until
    /// then. Nothing after 15 s = a clear message and a way out (no endless "Waiting…").
    @Published private(set) var failed: String?
    private var acked = Set<String>()
    private var waitStarted: Double = 0
    private var proposal: UInt64?
    private var ticker: Timer?
    static let joinTimeout: Double = 15

    init(match: GKMatch) {
        self.match = match
        super.init()
        match.delegate = self
        opponents = match.players.map { Opponent(id: $0.gamePlayerID, name: PlayerName.shown($0.displayName), score: PeerScore()) }
        waitStarted = Self.clock()
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.handshakeTick() }
        handshakeTick()
    }

    deinit { ticker?.invalidate() }

    private var localID: String { GKLocalPlayer.local.gamePlayerID }
    private var liveIDs: [String] { opponents.filter { !$0.left }.map(\.id) }
    private var isHost: Bool { OnlineSeed.host(of: liveIDs + [localID]) == localID }

    /// Every second while waiting: host proposes / starts; everyone checks the timeout.
    private func handshakeTick() {
        guard phase == .waiting else { ticker?.invalidate(); ticker = nil; return }
        if OnlineHandshake25.timedOut(started: waitStarted, now: Self.clock(), limit: Self.joinTimeout) {
            failed = L.lang == .ar ? "ما كدرنا نجمع كل اللاعبين خلال 15 ثانية. ارجع وجرّب مرة ثانية." : L.tr("Couldn't get every player together within 15 seconds. Go back and try again.")
            ticker?.invalidate(); ticker = nil
            return
        }
        guard (match?.expectedPlayerCount ?? 1) == 0, !liveIDs.isEmpty, isHost else { return }
        let s = proposal ?? UInt64.random(in: 1...UInt64(1 << 40))
        proposal = s
        if OnlineHandshake25.allAcked(players: liveIDs, acked: acked) {
            start(seed: s)
        } else {
            send(OnlinePacket(k: .hello, seed: s), reliable: true)
        }
    }

    /// Host: everyone has the seed — count down together (sent three times, duplicates are ignored).
    private func start(seed s: UInt64) {
        guard phase == .waiting else { return }
        seed = s
        let startAt = Self.clock() + 3
        begin(in: 3)
        for delay in [0.0, 0.5, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.send(OnlinePacket(k: .seed, seed: s, startIn: max(0, startAt - Self.clock())), reliable: true)
            }
        }
    }

    private static func clock() -> Double { CACurrentMediaTime() }

    private func begin(in s: Double) {
        phase = .starting(Self.clock() + s)
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
            guard let self, case .starting = self.phase else { return }
            self.phase = .playing
            self.clock0 = Self.clock()
        }
    }

    /// Called by the game every frame; sends the real score at most twice a second.
    func tick(score: Int, wave: Int, alive: Bool) {
        guard phase == .playing else { return }
        if myScore != score { myScore = score }
        let t = Self.clock() - clock0
        guard t - lastSent >= 0.5 else { return }
        lastSent = t
        send(OnlinePacket(k: .score, score: score, wave: wave, alive: alive, t: t), reliable: false)
    }

    var elapsed: Double { phase == .playing ? Self.clock() - clock0 : 0 }
    var timeUp: Bool { phase == .playing && elapsed >= Self.duration }

    func emote(_ i: Int) { guard Emote.all.indices.contains(i) else { return }; send(OnlinePacket(k: .emote, emote: i), reliable: true) }

    /// The run ended (time up or the player went down). Returns whether the player has the top score so far.
    @discardableResult
    func finish(score: Int) -> Bool {
        myScore = score
        send(OnlinePacket(k: .done, score: score), reliable: true)
        phase = .finished
        return opponents.allSatisfy { $0.score.score <= score }
    }

    func leave() {
        ticker?.invalidate(); ticker = nil
        match?.disconnect()
        match?.delegate = nil
        match = nil
        if Self.current === self { Self.current = nil }
    }

    private func send(_ p: OnlinePacket, reliable: Bool) {
        let d = p.encoded()
        guard d.count <= OnlinePacket.maxBytes else { return }
        try? match?.sendData(toAllPlayers: d, with: reliable ? .reliable : .unreliable)
    }

    // MARK: GKMatchDelegate (hostile-peer safe)

    func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        let id = player.gamePlayerID
        DispatchQueue.main.async { [weak self] in self?.receive(data, from: id) }
    }

    private func receive(_ data: Data, from id: String) {
        guard limiter.allow(id, now: Self.clock()), let p = OnlinePacket.decode(data),
              let i = opponents.firstIndex(where: { $0.id == id }) else { return }
        let hostID = OnlineSeed.host(of: liveIDs + [localID])
        switch p.k {
        case .hello:
            guard let s = p.seed else { return }
            if isHost {
                // an acknowledgement of our proposal
                if s == proposal { acked.insert(id) }
            } else if id == hostID, phase == .waiting {
                // the host's proposal: keep it and acknowledge (every time, the host may have missed one)
                proposal = s
                send(OnlinePacket(k: .hello, seed: s), reliable: true)
            }
        case .seed:
            // only the agreed host starts the match, once, with the seed it proposed
            guard phase == .waiting, hostID == id, let s = p.seed, let st = p.startIn, proposal == nil || proposal == s else { return }
            seed = s
            begin(in: st)
        case .score:
            opponents[i].score.apply(p)
        case .emote:
            opponents[i].emote = p.emote
            let current = p.emote
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                guard let self, let j = self.opponents.firstIndex(where: { $0.id == id }), self.opponents[j].emote == current else { return }
                self.opponents[j].emote = nil
            }
        case .done:
            var q = p
            q.wave = opponents[i].score.wave
            q.t = max(opponents[i].score.t, elapsed)
            q.alive = false
            opponents[i].score.apply(q)
        }
    }

    func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        let id = player.gamePlayerID
        let shownName = player.displayName
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let i = self.opponents.firstIndex(where: { $0.id == id }) {
                if state == .disconnected { self.opponents[i].left = true }
            } else if state == .connected {
                // build 25: a player who joined after the match object was made (was ignored before)
                self.opponents.append(Opponent(id: id, name: PlayerName.shown(shownName), score: PeerScore()))
            }
        }
    }

    func match(_ match: GKMatch, didFailWithError error: Error?) {
        DispatchQueue.main.async { [weak self] in self?.opponents.indices.forEach { self?.opponents[$0].left = true } }
    }
}

// MARK: - Matchmaking UI (Apple's own matchmaker: invite friends, or auto-match for adults)

struct MatchmakerSheet: UIViewControllerRepresentable {
    var allowAutoMatch: Bool
    var onMatch: (GKMatch) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onMatch: onMatch, onCancel: onCancel) }

    func makeUIViewController(context: Context) -> UIViewController {
        let r = GKMatchRequest()
        r.minPlayers = 2
        r.maxPlayers = 6
        r.inviteMessage = L.lang == .ar ? "تعال نلعب بساحة بابل أونلاين!" : L.tr("Join me in the Babylon AR online arena!")
        guard let vc = GKMatchmakerViewController(matchRequest: r) else { return UIViewController() }
        vc.matchmakingMode = allowAutoMatch ? .default : .inviteOnly
        vc.matchmakerDelegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIViewController, context: Context) {}

    final class Coordinator: NSObject, GKMatchmakerViewControllerDelegate {
        let onMatch: (GKMatch) -> Void
        let onCancel: () -> Void
        init(onMatch: @escaping (GKMatch) -> Void, onCancel: @escaping () -> Void) { self.onMatch = onMatch; self.onCancel = onCancel }
        func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) { onCancel() }
        func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) { onCancel() }
        func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) { onMatch(match) }
    }
}

/// Online Arena entry: explains the honest rules, checks Game Center and age, then opens Apple's matchmaker.
struct OnlineArenaView: View {
    var close: () -> Void
    var play: () -> Void
    @ObservedObject var gc = GameCenter.shared
    @State private var showMatchmaker = false
    @State private var session: OnlineSession?
    private var bracket: AgeBracket { AgeGate().stored ?? .teen }
    private var ar: Bool { L.lang == .ar }

    var body: some View {
        ZStack {
            HeritageBackdrop()
            VStack(alignment: .leading, spacing: 12) {
                MenuHeader(title: ar ? "ساحة بابل أونلاين" : L.tr("Babylon Online Arena"), back: { session?.leave(); close() })
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        rule("globe.asia.australia.fill", ar ? "2 إلى 6 لاعبين حقيقيين عن طريق Game Center. كل واحد يلعب بغرفته." : L.tr("2–6 real players through Game Center. Everyone plays in their own room."))
                        rule("dice.fill", ar ? "نفس الموجات بالضبط للكل (نفس البذرة)، سباق نقاط 5 دقايق." : L.tr("Exactly the same waves for everyone (shared seed), a 5-minute score race."))
                        rule("list.number", ar ? "لوحة نقاط حية بنقاط الخصوم الحقيقية. ماكو بوتات." : L.tr("Live board with the others' real scores. No bots."))
                        rule("face.smiling", ar ? "تواصل بالإيموجي الجاهزة بس، ماكو دردشة كتابة." : L.tr("Preset emotes only, no text chat."))
                        if bracket == .teen || gc.underage {
                            rule("figure.and.child.holdinghands", ar ? "لعمرك: اللعب ويا الأصدقاء والدعوات بس. ولي الأمر يقدر يتحكم من إعدادات Screen Time." : L.tr("For your age: friends and invites only. A parent can manage this in Screen Time."))
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HeritagePanel())
                    VStack(spacing: 10) {
                        PlayerAvatar(size: 56)
                        Text(gc.isSignedIn ? gc.alias : (ar ? "مو مسجّل بـ Game Center" : L.tr("Not signed in to Game Center")))
                            .font(Theme.body(13, .heavy)).foregroundStyle(.white).lineLimit(1)
                        if let s = session {
                            OnlineStatus(session: s, onStart: play)
                        } else if !gc.isSignedIn {
                            // build 18: a real Sign in button (before: text only, nothing to tap)
                            Button(ar ? "سجّل بـ Game Center" : L.tr("Sign in to Game Center")) { gc.signIn() }
                                .buttonStyle(PlayButtonStyle())
                                .accessibilityIdentifier("onlineSignIn")
                            Text(gc.hint ?? (ar ? "تحتاج Game Center حتى تلعب أونلاين." : L.tr("Online play needs Game Center.")))
                                .font(Theme.body(11)).foregroundStyle(gc.hint == nil ? Theme.dim : Theme.amber).multilineTextAlignment(.center)
                        } else if gc.multiplayerRestricted {
                            Text(ar ? "اللعب الجماعي مقيّد بإعدادات Screen Time." : L.tr("Multiplayer is restricted by Screen Time."))
                                .font(Theme.body(11)).foregroundStyle(Theme.amber).multilineTextAlignment(.center)
                        } else {
                            Button(ar ? "ابحث عن ساحة" : L.tr("Find an arena")) { showMatchmaker = true }
                                .buttonStyle(PlayButtonStyle())
                                .accessibilityIdentifier("onlineFind")
                        }
                    }
                    .frame(width: 250)
                    .padding(14)
                    .background(HeritagePanel(tint: Theme.teal))
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .sheet(isPresented: $showMatchmaker) {
            MatchmakerSheet(allowAutoMatch: bracket.autoMatch && !gc.underage, onMatch: { m in
                showMatchmaker = false
                let s = OnlineSession(match: m)
                OnlineSession.current = s
                session = s
            }, onCancel: { showMatchmaker = false })
            .ignoresSafeArea()
        }
    }

    private func rule(_ sym: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: sym).foregroundStyle(Theme.gold).frame(width: 22)
            Text(text).font(Theme.body(13, .medium)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct OnlineStatus: View {
    @ObservedObject var session: OnlineSession
    var onStart: () -> Void
    @State private var started = false
    var body: some View {
        VStack(spacing: 6) {
            ForEach(session.opponents) { o in
                Text(o.name).font(Theme.body(12, .bold)).foregroundStyle(.white).lineLimit(1)
            }
            if let f = session.failed {
                Text(f).font(Theme.body(11, .heavy)).foregroundStyle(Theme.amber).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onlineFailed")
            } else {
                Text(L.lang == .ar ? "ننتظر كل اللاعبين…" : L.tr("Waiting for every player…")).font(Theme.body(11)).foregroundStyle(Theme.dim)
            }
        }
        .onAppear { if case .starting = session.phase, !started { started = true; onStart() } }
        .onChange(of: session.phase) { _, p in
            if case .starting = p, !started { started = true; onStart() }
        }
    }
}

/// In-match live board (top-centre) + emote buttons.
struct OnlineScoreboard: View {
    @ObservedObject var session: OnlineSession
    var body: some View {
        let rows = ([("me", L.lang == .ar ? "إنت" : L.tr("You"), session.myScore, true, nil as Int?, false)] +
                    session.opponents.map { ($0.id, $0.name, $0.score.score, false, $0.emote, $0.left) })
            .sorted { $0.2 > $1.2 }
        VStack(alignment: .leading, spacing: 2) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(timeText).font(Theme.num(14)).foregroundStyle(Theme.goldHi)
            }
            ForEach(Array(rows.enumerated()), id: \.element.0) { i, r in
                HStack(spacing: 6) {
                    Text("\(i + 1)").font(Theme.num(12)).foregroundStyle(Theme.gold).frame(width: 14)
                    Text(r.1).font(Theme.body(11, .heavy)).foregroundStyle(r.3 ? Theme.teal : .white).lineLimit(1).frame(maxWidth: 110, alignment: .leading)
                    if let e = r.4, Emote.all.indices.contains(e) { Image(systemName: Emote.all[e].symbol).foregroundStyle(Theme.goldHi) }
                    Spacer(minLength: 4)
                    Text("\(r.2)").font(Theme.num(13)).foregroundStyle(r.5 ? Theme.dim : .white)
                }
            }
            HStack(spacing: 6) {
                ForEach(Emote.all.indices, id: \.self) { i in
                    Button { session.emote(i); Haptics.shared.tap() } label: {
                        Image(systemName: Emote.all[i].symbol).font(.system(size: 12, weight: .bold)).frame(width: 28, height: 24)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                    }
                    .foregroundStyle(.white)
                }
            }
        }
        .padding(8)
        .frame(width: 210)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.gold.opacity(0.5)))
        .environment(\.layoutDirection, .leftToRight)
    }

    private var timeText: String {
        let left = max(0, OnlineSession.duration - session.elapsed)
        return SoloModeMenu.clock(left)
    }
}
