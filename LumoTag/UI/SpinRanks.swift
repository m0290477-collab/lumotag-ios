import SwiftUI

// MARK: - D9 Daily Spin

struct SpinView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var rotation: Double = 0
    @State private var spinning = false
    @State private var outcome: SpinOutcome?
    @State private var revealed = false
    @State private var flying = false
    @State private var shownSparks: Int?
    var previewOutcome: SpinOutcome?

    var body: some View {
        let can = SpinWheel.available(store.profile) && outcome == nil
        GeometryReader { g in
            let wheel = min(g.size.height * 0.74, g.size.width * 0.4)
            ZStack {
                Backdrop(name: "bg_spin")
                Embers()
                VStack {
                    HStack(alignment: .top) {
                        BackButton(title: "") { app.go(.home) }
                        Spacer()
                        CurrencyChip(amount: shownSparks ?? store.profile.sparks)
                    }
                    Spacer()
                }
                .padding(.horizontal, 22).padding(.top, 12)
                Text(T("DAILY SPIN", "العجلة اليومية"))
                    .font(.system(size: min(46, g.size.width * 0.045), weight: .black).width(.expanded))
                    .foregroundStyle(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.amber.opacity(0.8), radius: 10)
                    .position(x: g.size.width * 0.5, y: g.size.height * 0.1)
                WheelView(rotation: rotation, highlight: revealed ? outcome?.segment : nil)
                    .frame(width: wheel, height: wheel)
                    .position(x: g.size.width * 0.33, y: g.size.height * 0.56)
                // right side: action or reveal
                VStack(spacing: 14) {
                    if let o = outcome, revealed {
                        RewardReveal(outcome: o)
                        if !flying {
                            AmberButton(title: T("COLLECT", "استلم"), height: 54, minWidth: 230) { collect(o) }
                                .accessibilityIdentifier("spin.collect")
                        } else {
                            NextSpinText()
                        }
                    } else if can {
                        Text(T("One free spin every day.", "لفّة مجانية كل يوم.")).font(Theme.label(16, .medium)).foregroundStyle(Theme.text.opacity(0.85))
                        Text(SpinWheel.oddsLine).font(Theme.label(10)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                            .accessibilityIdentifier("odds")
                        AmberButton(title: T("SPIN", "لِف"), height: 60, minWidth: 230, enabled: !spinning) { spin() }
                            .accessibilityIdentifier("spin.go")
                    } else if !spinning {
                        NextSpinText()
                    }
                }
                .frame(width: g.size.width * 0.36)
                .position(x: g.size.width * 0.76, y: g.size.height * 0.55)
                if flying, let o = outcome, o.sparks > 0 {
                    ForEach(0..<8, id: \.self) { i in
                        FlyingCrystal(from: CGPoint(x: g.size.width * 0.76, y: g.size.height * 0.45), to: CGPoint(x: g.size.width - 120, y: 32), delay: Double(i) * 0.06)
                    }
                }
            }
        }
        .onAppear {
            if let o = previewOutcome {
                outcome = o; revealed = true
                rotation = SpinWheel.rotation(toLand: o.segment, from: 0)
            }
        }
        .accessibilityIdentifier("screen.spin")
    }

    private func spin() {
        let before = store.profile.sparks
        guard let o = SpinWheel.spin(store) else { return }
        shownSparks = before
        outcome = o
        spinning = true
        let target = SpinWheel.rotation(toLand: o.segment, from: rotation, turns: 5, jitter: Double.random(in: -1...1))
        SFX.shared.play("spin_tick", volume: 0.7)
        withAnimation(.timingCurve(0.12, 0.7, 0.18, 1, duration: 4.2)) { rotation = target }
        for k in 1...10 {
            DispatchQueue.main.asyncAfter(deadline: .now() + pow(Double(k) / 10, 2.2) * 3.9) { Haptics.shared.tick() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.3) {
            spinning = false
            withAnimation(.spring(duration: 0.5)) { revealed = true }
            SFX.shared.play("spin_win", volume: 0.9)
            Haptics.shared.reward()
        }
    }

    private func collect(_ o: SpinOutcome) {
        flying = true
        Haptics.shared.reward()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            withAnimation(.easeOut(duration: 0.4)) { shownSparks = nil }
            SFX.shared.play("spin_tick", volume: 0.6)
        }
    }
}

struct WheelView: View {
    let rotation: Double
    let highlight: Int?
    var body: some View {
        GeometryReader { g in
            let s = g.size.width
            ZStack {
                // stand
                Plate(cut: 12, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: false)
                    .fill(LinearGradient(colors: [Color(hex: 0x3B4247), Color(hex: 0x15191C)], startPoint: .top, endPoint: .bottom))
                    .frame(width: s * 0.5, height: s * 0.16).offset(y: s * 0.5)
                // outer ring: the same gold ring as the premium wheel (build 40: one wheel style)
                Circle().fill(AngularGradient(colors: [Color(hex: 0x6B5A2A), Color(hex: 0x2A2210), Color(hex: 0x9A7A3A), Color(hex: 0x2A2210), Color(hex: 0x6B5A2A)], center: .center))
                Circle().stroke(Theme.amber.opacity(0.6), lineWidth: 2).padding(s * 0.035)
                ForEach(0..<24, id: \.self) { i in
                    Circle().fill(Theme.amberHot.opacity(i % 2 == 0 ? 0.9 : 0.35)).frame(width: s * 0.018, height: s * 0.018)
                        .offset(y: -s * 0.482).rotationEffect(.degrees(Double(i) * 15))
                }
                // rotating disc
                ZStack {
                    ForEach(0..<SpinWheel.count, id: \.self) { i in
                        Slice(index: i, count: SpinWheel.count)
                            .fill(i % 2 == 0 ? Color(hex: 0x1D7C78, alpha: 0.85) : Color(hex: 0x14585A, alpha: 0.85))
                        Slice(index: i, count: SpinWheel.count).stroke(Theme.teal.opacity(0.5), lineWidth: 1)
                        if highlight == i {
                            Slice(index: i, count: SpinWheel.count).fill(Theme.amber.opacity(0.35))
                        }
                        PrizeIcon(prize: SpinWheel.segments[i], size: s * 0.11)
                            .offset(y: -s * 0.29)
                            .rotationEffect(.degrees(SpinWheel.center(i)))
                    }
                }
                .padding(s * 0.06)
                .rotationEffect(.degrees(rotation))
                // hub (build 40, owner IMG_0361: the centre was empty): a gold hub with the Babylon crystal
                Circle().fill(RadialGradient(colors: [Color(hex: 0x3A2E14), Color(hex: 0x120E06)], center: .center, startRadius: 0, endRadius: s * 0.14))
                    .frame(width: s * 0.26, height: s * 0.26)
                Circle().stroke(LinearGradient(colors: [Theme.amberHot, Theme.amberDeep], startPoint: .top, endPoint: .bottom), lineWidth: 3).frame(width: s * 0.26, height: s * 0.26)
                CrystalIcon(size: s * 0.13)
                Text("BABYLON").font(.system(size: s * 0.022, weight: .black).width(.expanded)).foregroundStyle(Theme.amberHot).offset(y: s * 0.085)
                // pointer
                Pointer().fill(LinearGradient(colors: [Theme.amberHot, Theme.amberDeep], startPoint: .top, endPoint: .bottom))
                    .frame(width: s * 0.09, height: s * 0.1)
                    .shadow(color: Theme.amber, radius: 8)
                    .offset(y: -s * 0.47)
            }
            .frame(width: s, height: s)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("wheel")
    }

    struct Slice: Shape {
        let index: Int
        let count: Int
        func path(in r: CGRect) -> Path {
            let c = CGPoint(x: r.midX, y: r.midY)
            let rad = min(r.width, r.height) / 2
            let a0 = Angle.degrees(Double(index) * 360 / Double(count) - 90)
            let a1 = Angle.degrees(Double(index + 1) * 360 / Double(count) - 90)
            var p = Path()
            p.move(to: c)
            p.addArc(center: c, radius: rad, startAngle: a0, endAngle: a1, clockwise: false)
            p.closeSubpath()
            return p
        }
    }
    struct Pointer: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }
}

struct PrizeIcon: View {
    let prize: SpinPrize
    let size: CGFloat
    var body: some View {
        VStack(spacing: 1) {
            switch prize {
            case .sparks(let n):
                CrystalIcon(size: size)
                Text(n.grouped).font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(.white)
            case .chest:
                Art.image("chest").resizable().scaledToFit().frame(width: size * 1.2, height: size)
                Text(T("CHEST", "صندوق")).font(.system(size: size * 0.28, weight: .bold)).foregroundStyle(Theme.amberHot)
            case .xp(let n):
                Image(systemName: "star.circle.fill").font(.system(size: size * 0.8)).foregroundStyle(Theme.teal)
                Text("\(n) XP").font(.system(size: size * 0.3, weight: .bold)).foregroundStyle(.white)
            case .skin:
                Image(systemName: "paintpalette.fill").font(.system(size: size * 0.78)).foregroundStyle(Theme.teal)
                Text(T("SKIN", "شكل")).font(.system(size: size * 0.3, weight: .bold)).foregroundStyle(.white)
            }
        }
    }
}

/// Build 40 (owner IMG_0361: the reward icon sat on top of "+40 XP"): the reward picture above, the number below,
/// a burst + scale reveal.
struct RewardReveal: View {
    let outcome: SpinOutcome
    @State private var pop = false
    @State private var rays = false
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                ForEach(0..<12, id: \.self) { i in
                    Capsule().fill(LinearGradient(colors: [Theme.amberHot.opacity(0), Theme.amberHot.opacity(0.5)], startPoint: .bottom, endPoint: .top))
                        .frame(width: 8, height: 80).offset(y: -55)
                        .rotationEffect(.degrees(Double(i) * 30 + (rays ? 30 : 0)))
                }
                .opacity(pop ? 1 : 0)
                Circle().fill(RadialGradient(colors: [Theme.amberHot.opacity(0.7), Theme.amber.opacity(0.15), .clear], center: .center, startRadius: 0, endRadius: 90))
                    .frame(width: 180, height: 180)
                    .blendMode(.plusLighter)
                icon
                    .scaleEffect(pop ? 1 : 0.2)
                    .rotationEffect(.degrees(pop ? 0 : -25))
            }
            .frame(height: 130)
            Text(amount).font(.system(size: 44, weight: .black).width(.expanded))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFE1A0), Theme.amber, Color(hex: 0x9C4A0C)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.7), radius: 4, y: 2)
                .lineLimit(1).minimumScaleFactor(0.5)
                .opacity(pop ? 1 : 0).offset(y: pop ? 0 : 14)
            Text(T("YOU WON", "ربحت")).font(Theme.title(24)).foregroundStyle(.white)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear {
            if SnapshotEnv.active { pop = true; return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { pop = true }
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { rays = true }
        }
        .accessibilityIdentifier("spin.reveal")
    }
    @ViewBuilder private var icon: some View {
        if let k = outcome.skinKey {
            let parts = k.split(separator: ".").map(String.init)
            Art.image(Art.thumb(parts.first ?? "vex", parts.last ?? "factory")).resizable().scaledToFit().frame(width: 180, height: 90)
        } else if outcome.chest {
            Art.image("chest").resizable().scaledToFit().frame(width: 150, height: 110)
        } else if outcome.sparks > 0 {
            CrystalIcon(size: 96)
        } else {
            Image(systemName: "star.circle.fill").font(.system(size: 90)).foregroundStyle(Theme.teal).shadow(color: Theme.teal.opacity(0.7), radius: 10)
        }
    }
    private var amount: String {
        if outcome.skinKey != nil { return T("NEW SKIN", "شكل جديد") }
        if outcome.chest { return T("CHEST", "صندوق") }
        if outcome.sparks > 0 { return "+\(outcome.sparks.grouped)" }
        return "+\(outcome.xp) XP"
    }
}

struct NextSpinText: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let s = max(0, Int(StoreRotation.nextReset(tl.date).timeIntervalSince(tl.date)))
            VStack(spacing: 4) {
                Text(T("Next spin in", "اللفة الجاية بعد")).font(Theme.label(15, .medium)).foregroundStyle(Theme.dim)
                Text(String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)).font(Theme.number(30)).foregroundStyle(Theme.amberHot)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }
}

// MARK: - Ranks (Game Center podium + your bests)

struct RanksView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @ObservedObject private var gc = GameCenter.shared
    @State private var mode: GameMode = .waves
    @State private var rows: [GameCenter.Row] = []
    @State private var loading = false
    var previewRows: [GameCenter.Row]?

    var body: some View {
        let p = store.profile
        GeometryReader { g in
            let map = ArtMap(size: g.size)
            ZStack {
                Backdrop(name: "bg_results", dim: 0.15)
                Embers(smoke: false)
                // podium: top three
                ForEach(0..<3, id: \.self) { i in
                    let c = ResultsView.faces[i]
                    VStack(spacing: 4) {
                        Text("\(i + 1)").font(.system(size: 40 * map.scale * 1.4, weight: .heavy).width(.condensed))
                            .foregroundStyle(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom))
                            .shadow(color: Theme.amber.opacity(0.9), radius: 8)
                    }
                    .position(map.point(c.x, c.y))
                    if let e = podium(p)[safe: i] {
                        VStack(spacing: 2) {
                            Text(e.name).font(Theme.label(15, .bold)).foregroundStyle(e.me ? Theme.teal : .white).lineLimit(1)
                            Text(value(e.value)).font(Theme.number(18)).foregroundStyle(Theme.amberHot)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Plate(cut: 6).fill(Color.black.opacity(0.6)))
                        .frame(maxWidth: 190)
                        .position(map.point(c.x, c.y - (i == 0 ? 150 : 120)))
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        BackButton(title: T("RANKS", "الترتيب")) { app.go(.home) }
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach(GameMode.allCases.filter { $0.board != nil }) { m in
                                Button { Haptics.shared.tick(); mode = m; reload() } label: {
                                    Text(m.title).font(Theme.label(13, .bold)).foregroundStyle(mode == m ? .black : Theme.text)
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(Hex(cut: 6).fill(mode == m ? Theme.amber : Color.black.opacity(0.5)))
                                        .overlay(Hex(cut: 6).stroke(Theme.amber.opacity(0.6), lineWidth: 1))
                                }
                                .buttonStyle(PressScale())
                            }
                        }
                    }
                    Spacer()
                    // your bests
                    HStack(spacing: 10) {
                        Text(T("YOUR BESTS", "أرقامك")).font(Theme.title(18)).foregroundStyle(Theme.text)
                        ForEach(GameMode.allCases.filter { $0.board != nil }) { m in
                            VStack(spacing: 1) {
                                Text(m.title).font(Theme.label(10, .bold)).foregroundStyle(m.tint)
                                Text(p.bests[m.rawValue].map { value($0, m) } ?? "—").font(Theme.number(16)).foregroundStyle(.white)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Plate(cut: 6).fill(Color.black.opacity(0.55)))
                            .overlay(Plate(cut: 6).stroke(m.tint.opacity(0.5), lineWidth: 1))
                        }
                        Spacer()
                        if !gc.isSignedIn {
                            GlassButton(title: T("Sign in to Game Center", "سجّل بـ Game Center"), tint: Theme.teal, height: 40, icon: "gamecontroller.fill") {
                                GameCenter.shared.onSignedIn = {
                                    store.update { $0.signIn = .gameCenter; $0.name = GameCenter.shared.alias }
                                    Task { await GameCenter.shared.syncBests(store); await MainActor.run { reload() } }
                                }
                                GameCenter.shared.signIn(interactive: true)
                            }
                            .frame(width: 260)
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
                // the rest of the board
                if rows.count > 3 {
                    GlassPanel(tint: Theme.steel) {
                        VStack(spacing: 6) {
                            ForEach(rows.dropFirst(3).prefix(6)) { r in
                                HStack {
                                    Text("\(r.rank)").font(Theme.number(14)).foregroundStyle(Theme.dim).frame(width: 26, alignment: .leading)
                                    Text(r.name).font(Theme.label(14, .semibold)).foregroundStyle(r.me ? Theme.teal : .white).lineLimit(1)
                                    Spacer()
                                    Text(value(r.value)).font(Theme.number(14)).foregroundStyle(Theme.amberHot)
                                }
                            }
                        }
                        .frame(width: 220)
                    }
                    .position(x: g.size.width - 150, y: g.size.height * 0.42)
                }
                if loading { ProgressView().tint(Theme.amber).position(x: g.size.width / 2, y: g.size.height * 0.3) }
            }
        }
        .onAppear { reload() }
        .accessibilityIdentifier("screen.ranks")
    }

    private func value(_ v: Int, _ m: GameMode? = nil) -> String {
        (m ?? mode).lowerIsBetter ? Clock.text(Double(v) / 100) : v.grouped
    }

    /// Game Center's top three, or your own top three runs when signed out.
    private func podium(_ p: Profile) -> [GameCenter.Row] {
        if !rows.isEmpty { return Array(rows.prefix(3)) }
        let mine = p.top3[mode.rawValue] ?? []
        return mine.enumerated().map { i, v in GameCenter.Row(id: "me\(i)", rank: i + 1, name: p.name == "Guest" ? T("You", "أنت") : p.name, value: v, me: true) }
    }

    private func reload() {
        if let r = previewRows { rows = r; return }
        guard gc.isSignedIn else { rows = []; return }
        loading = true
        let m = mode
        Task {
            let r = await GameCenter.shared.load(m)
            await MainActor.run {
                loading = false
                if m == mode { rows = r?.rows ?? [] }
            }
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
