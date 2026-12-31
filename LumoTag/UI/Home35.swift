import SwiftUI
import UIKit

/// Build 35: Home laid out like the owner's chosen d1 mockup (2026-12-30: "why isn't the game like the designs").
/// BABYLON wordmark, a small profile card (player name + title stay BLUE: owner rule 2026-12-30 18:16), the equipped
/// weapon floating over a gold pedestal, one big PLAY plate, gold cuneiform columns on both sides. Challenges, the
/// season track and stats moved to their own Progress tab.
enum Home35 {
    /// The weapon class line on Home stays blue (same blue as the player's name tier), not gold.
    static let classBlue: UInt32 = 0x3DA9FF
    /// What Home shows (used by the tests).
    static let elements = ["wordmark", "profileCard", "weaponStage", "pedestal", "playButton", "cuneiform",
                           "levelRing", "weaponStats", "modeSelector", "party"]   // build 36
}

struct HomeTab35: View {
    var play: (ArenaGroup) -> Void
    var start: (String) -> Void
    var progress: () -> Void
    var armory: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var selected = ModeSelection25.current

    var body: some View {
        let m = ModeCatalog25.mode(id: selected) ?? ModeCatalog25.all[0]
        let locked = m.locked(level: store.level)
        GeometryReader { g in
            let col: CGFloat = g.size.width < 760 ? 26 : 40
            let side: CGFloat = min(210, max(140, (g.size.width - col * 2) * 0.22))
            ZStack {
                columns(col)
                HStack(alignment: .top, spacing: 10) {
                    startSide.frame(width: side).frame(maxHeight: .infinity, alignment: .top)
                    centre.frame(maxWidth: .infinity, maxHeight: .infinity)
                    endSide(m, locked: locked).frame(width: side).frame(maxHeight: .infinity)
                }
                .padding(.horizontal, col + 6)
                .padding(.top, 6).padding(.bottom, 10)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .onAppear {
            selected = ModeSelection25.current
            // build 36: build the match models quietly while Home is idle, so PLAY opens straight into the camera
            let st = store
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { MatchPreload36.warm(st) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let c = ModeSelection25.current
            if c != selected { selected = c }
        }
    }

    private func columns(_ col: CGFloat) -> some View {
        HStack(spacing: 0) {
            Cuneiform35(seed: 3, edgeTrailing: true).frame(width: col)
            Spacer(minLength: 0)
            Cuneiform35(seed: 11, edgeTrailing: false).frame(width: col)
        }
        .accessibilityIdentifier("home35_cuneiform")
    }

    /// Start side: wordmark + small profile card.
    private var startSide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BABYLON")
                .font(Obsidian33.serif(30, .semibold))
                .tracking(1.5)
                .goldText33()
                .lineLimit(1).minimumScaleFactor(0.5)
                .shadow(color: Color(hex: Obsidian33.gold).opacity(0.25), radius: 6)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityIdentifier("home35_wordmark")
            ProfileCard35(progress: progress)
            Spacer(minLength: 0)
        }
    }

    /// Centre: the weapon on its gold pedestal; class (blue) + name under it.
    private var centre: some View {
        let b = store.blaster
        return VStack(spacing: 2) {
            Button { Haptics.shared.tap(); armory() } label: {
                WeaponStage35(blaster: b)
            }
            .buttonStyle(PressScale())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("homeWeaponCard")
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    ArchetypeTag27(blaster: b, tint: Home35.classBlue)
                    Text(b.name.uppercased()).font(Obsidian33.serif(17, .semibold)).foregroundStyle(Color(hex: Obsidian33.ivory))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    // build 36: damage / fire rate / range at a glance (the d1 mockup shows the weapon's stats)
                    HomeWeaponStats36(blaster: b).frame(maxWidth: 230).padding(.top, 3)
                }
                Spacer(minLength: 4)
                customise
            }
            .padding(.horizontal, 6)
        }
    }

    private var customise: some View {
        let title: String = L.lang == .ar ? "تخصيص" : L.tr("Customise")
        return Button { Haptics.shared.tap(); armory() } label: {
            Label(title, systemImage: "slider.horizontal.3")
                .font(Theme.body(MenuMetrics.caption, .heavy)).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 28)
                .foregroundStyle(Color(hex: Obsidian33.goldHi))
                .background(ChamferRect33(cut: 5).fill(Color.black.opacity(0.35)))
                .overlay(ChamferRect33(cut: 5).strokeBorder(Obsidian33.lineSoft, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeCustomise")
    }

    /// End side: the current mode (tap = change) and one big PLAY.
    private func endSide(_ m: PlayMode25, locked: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            Spacer(minLength: 0)
            partyChip
            modeChip(m)
            if locked {
                Text(m.unlockText).font(Theme.body(9, .semibold)).foregroundStyle(Color(hex: Obsidian33.ivory).opacity(0.7))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            playButton(m, locked: locked)
        }
    }

    /// Build 36: play with friends in the same room (party), one tap from Home.
    private var partyChip: some View {
        let ar = L.lang == .ar
        return Button { Haptics.shared.tap(); play(.room) } label: {
            HStack(spacing: 7) {
                Image(systemName: "person.2.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: Obsidian33.gold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(ar ? "مع الأصدقاء" : L.tr("WITH FRIENDS")).font(Theme.body(7.5, .heavy)).foregroundStyle(Color(hex: Obsidian33.gold).opacity(0.85))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(ArenaGroup.room.title).font(Obsidian33.serif(11.5, .semibold)).foregroundStyle(Color(hex: Obsidian33.ivory))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(ChamferRect33(cut: 5).fill(Color.black.opacity(0.4)))
            .overlay(ChamferRect33(cut: 5).strokeBorder(Obsidian33.lineFaint, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home36_party")
    }

    private func modeChip(_ m: PlayMode25) -> some View {
        Button { Haptics.shared.tap(); play(m.group) } label: {
            HStack(spacing: 6) {
                // build 36: the mode's own icon in a gold-rimmed tile, like the mockup's mode selector
                Image(systemName: m.group.symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: Obsidian33.goldHi))
                    .frame(width: 26, height: 26)
                    .background(ChamferRect33(cut: 4).fill(Color.black.opacity(0.5)))
                    .overlay(ChamferRect33(cut: 4).strokeBorder(Obsidian33.line, lineWidth: 1))
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.group.title.uppercased()).font(Theme.body(8.5, .heavy)).foregroundStyle(Color(hex: Obsidian33.gold))
                    Text(m.title).font(Obsidian33.serif(12.5, .semibold)).foregroundStyle(Color(hex: Obsidian33.ivory))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(hex: Obsidian33.gold))
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .padding(.horizontal, 8).frame(height: 42)
            .background(ChamferRect33(cut: 5).fill(Color.black.opacity(0.45)))
            .overlay(ChamferRect33(cut: 5).strokeBorder(Obsidian33.lineSoft, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("heroTile")
        .accessibilityLabel(m.title)
    }

    private func playButton(_ m: PlayMode25, locked: Bool) -> some View {
        let title: String = L.lang == .ar ? "العب" : L.tr("PLAY")
        return Button {
            Haptics.shared.heavy(); SFX.shared.play(.go)
            if locked { play(m.group) } else { start(m.id) }
        } label: {
            Text(title)
                .font(Obsidian33.serif(30, .semibold))
                .tracking(2)
                .goldText33()
                .frame(maxWidth: .infinity).frame(height: 62)
                .contentShape(GoldPlate33())
        }
        .buttonStyle(PlayPlate35())
        .accessibilityIdentifier("playButton")
    }
}

/// The big gold PLAY plate (black stone, double gold rim, cut ends).
struct PlayPlate35: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(GoldPlateBackground33(enabled: true, pressed: configuration.isPressed))
            .shadow(color: Color(hex: Obsidian33.gold).opacity(0.22), radius: 10)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Small profile card: avatar in an engraved frame, the player's name and title (blue, owner rule), level + XP.
/// Tap = Progress (challenges, ranks, stats).
/// Build 36 ("the Level box isn't nice"): the rank emblem sits in a gold XP ring with the level number on a gold badge,
/// serif level figure beside it, name + title in blue (they rendered white for the first tier), no plain bar.
struct ProfileCard35: View {
    var progress: () -> Void
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var gc = GameCenter.shared

    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let tier = store.nameTier
        Button { Haptics.shared.tap(); progress() } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .center, spacing: 10) {
                    LevelRing36(size: 64)
                    VStack(alignment: .leading, spacing: 0) {
                        Text((L.lang == .ar ? "المستوى" : L.tr("LEVEL"))).font(Theme.body(8, .heavy)).tracking(1.2)
                            .foregroundStyle(Color(hex: Obsidian33.gold).opacity(0.85)).lineLimit(1).minimumScaleFactor(0.6)
                        Text("\(lv.level)").font(Obsidian33.serif(26, .semibold)).goldText33()
                            .lineLimit(1).minimumScaleFactor(0.6).environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: 0)
                }
                TierName(name: gc.isSignedIn ? gc.alias : store.profile.name, tier: tier, pro: store.ownsAnyPro, size: 15, color: Home35.classBlue)
                    .accessibilityIdentifier("home36_name")
                Text(tier.title).font(Theme.body(9.5, .heavy)).foregroundStyle(Color(hex: Home35.classBlue).opacity(0.9))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("home36_title")
                Text(XPText25.line(level: lv.level, into: lv.into, needed: lv.needed))
                    .font(Theme.num(9)).foregroundStyle(Color(hex: Obsidian33.ivory).opacity(0.6))
                    .lineLimit(1).minimumScaleFactor(0.7).environment(\.layoutDirection, .leftToRight)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ObsidianPanel33())
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("progressButton")
    }
}

/// The equipped weapon (re-rendered obsidian + gold picture) floating over a gold-rimmed obsidian pedestal, with a
/// warm pool of light behind it and its soft shadow on the pedestal top.
struct WeaponStage35: View {
    var blaster: Blaster
    /// Build 36: idle life stops in a match, with Reduce Motion, in Battery saver and in snapshots.
    @ObservedObject private var activity = AppActivity.shared
    var body: some View {
        let live = HomeLife36.active(inMatch: activity.inMatch)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !live)) { ctx in
            stage(t: live ? ctx.date.timeIntervalSinceReferenceDate : 0)
        }
        .accessibilityIdentifier("home35_weaponStage")
    }

    private func stage(t: Double) -> some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let pw = min(w * 0.72, h * 1.5)
            let pulse = HomeLife36.pulse(t)
            ZStack {
                RadialGradient(colors: [Color(hex: Obsidian33.gold).opacity(0.16 + 0.08 * pulse), Color(hex: Obsidian33.gold).opacity(0.05), .clear],
                               center: UnitPoint(x: 0.5, y: 0.45), startRadius: 4, endRadius: max(w, h) * 0.55)
                Pedestal35()
                    .frame(width: pw, height: pw * 0.26)
                    .position(x: w / 2, y: h - pw * 0.13 - 2)
                    .accessibilityIdentifier("home35_pedestal")
                // build 36: the pedestal ring breathes and warm motes rise from it
                Ellipse().fill(Color(hex: Obsidian33.gold).opacity(0.08 + 0.14 * pulse))
                    .frame(width: pw * 0.78, height: max(6, pw * 0.09))
                    .blur(radius: 7)
                    .position(x: w / 2, y: h - pw * 0.215)
                    .allowsHitTesting(false)
                PedestalMotes36(t: t)
                    .frame(width: pw * 0.66, height: max(20, h * 0.72))
                    .position(x: w / 2, y: h - pw * 0.2 - max(20, h * 0.72) / 2)
                Ellipse().fill(Color.black.opacity(0.6))
                    .frame(width: pw * 0.55, height: max(6, pw * 0.04))
                    .blur(radius: 6)
                    .position(x: w / 2, y: h - pw * 0.2)
                WeaponLife36(t: t) { StageArt29(blaster: blaster, skin: nil) }
                    .frame(width: w, height: max(40, h - pw * 0.2))
                    .position(x: w / 2, y: max(40, h - pw * 0.2) / 2)
            }
            .frame(width: w, height: h)
        }
    }
}

/// Obsidian drum with a polished gold rim, a gold base ring and a soft floor glow.
struct Pedestal35: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let eh = h * 0.42
            let dw = w * 0.74
            ZStack {
                // floor ring + glow
                Ellipse().fill(Color(hex: Obsidian33.gold).opacity(0.12)).frame(width: w, height: eh * 1.25).blur(radius: 5)
                    .position(x: w / 2, y: h - eh * 0.62)
                Ellipse().stroke(Obsidian33.goldMetal, lineWidth: 1.4).frame(width: w, height: eh * 1.2)
                    .position(x: w / 2, y: h - eh * 0.62)
                // drum: bottom face, side band, top face
                Ellipse().fill(Color(hex: 0x0A0A0B)).frame(width: dw, height: eh).position(x: w / 2, y: h - eh * 0.75)
                Ellipse().stroke(Color(hex: Obsidian33.gold).opacity(0.75), lineWidth: 1.2).frame(width: dw, height: eh)
                    .position(x: w / 2, y: h - eh * 0.75)
                // side band from the top face's centre line to the bottom face's (hides the bottom rim's back half)
                Rectangle().fill(LinearGradient(colors: [Color(hex: 0x1A1916), Color(hex: 0x2A2720), Color(hex: 0x060606)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: dw, height: max(1, h - eh * 1.25))
                    .position(x: w / 2, y: (eh * 0.5 + (h - eh * 0.75)) / 2)
                Ellipse().fill(LinearGradient(colors: [Color(hex: 0x2A2720), Color(hex: 0x0C0C0C)], startPoint: .top, endPoint: .bottom))
                    .frame(width: dw, height: eh).position(x: w / 2, y: eh * 0.5)
                Ellipse().stroke(Obsidian33.goldMetal, lineWidth: 1.8).frame(width: dw, height: eh).position(x: w / 2, y: eh * 0.5)
                Ellipse().stroke(Color(hex: Obsidian33.gold).opacity(0.35), lineWidth: 0.8).frame(width: dw * 0.8, height: eh * 0.72)
                    .position(x: w / 2, y: eh * 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A column of engraved gold cuneiform (own procedural wedge marks, drawn once; nothing animates).
struct Cuneiform35: View {
    var seed: UInt64 = 3
    /// The gold border line sits on the inner edge of the column.
    var edgeTrailing = true
    var body: some View {
        Canvas { ctx, size in
            var rng = SplitMix35(seed: seed)
            let gold = Color(hex: Obsidian33.gold)
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.25)]),
                                                                                     startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            let x0: CGFloat = edgeTrailing ? size.width - 1 : 1
            var edge = Path(); edge.move(to: CGPoint(x: x0, y: 0)); edge.addLine(to: CGPoint(x: x0, y: size.height))
            ctx.stroke(edge, with: .color(gold.opacity(0.5)), lineWidth: 1)
            var edge2 = Path(); let x1 = edgeTrailing ? x0 - 3 : x0 + 3
            edge2.move(to: CGPoint(x: x1, y: 0)); edge2.addLine(to: CGPoint(x: x1, y: size.height))
            ctx.stroke(edge2, with: .color(gold.opacity(0.18)), lineWidth: 0.6)
            let cell: CGFloat = 11
            var y: CGFloat = 8
            var marks = Path()
            while y < size.height - cell {
                var x: CGFloat = edgeTrailing ? 3 : 7
                while x <= size.width - cell - 4 {
                    let n = 1 + Int(rng.next() % 3)
                    for i in 0..<n {
                        let horizontal = rng.next() % 3 == 0
                        let ox = x + CGFloat(i) * 3.2, oy = y + CGFloat(rng.next() % 3)
                        if horizontal {
                            marks.move(to: CGPoint(x: ox, y: oy + 2)); marks.addLine(to: CGPoint(x: ox + 3.4, y: oy + 0.4))
                            marks.addLine(to: CGPoint(x: ox + 3.4, y: oy + 3.6)); marks.closeSubpath()
                            marks.addRect(CGRect(x: ox + 3.4, y: oy + 1.6, width: 5, height: 0.8))
                        } else {
                            marks.move(to: CGPoint(x: ox, y: oy)); marks.addLine(to: CGPoint(x: ox + 3.2, y: oy))
                            marks.addLine(to: CGPoint(x: ox + 1.6, y: oy + 3.2)); marks.closeSubpath()
                            marks.addRect(CGRect(x: ox + 1.2, y: oy + 3.2, width: 0.8, height: 5.5))
                        }
                    }
                    x += cell
                }
                y += cell + 3
            }
            ctx.fill(marks, with: .color(gold.opacity(0.38)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Tiny deterministic random numbers for drawn ornaments (same marks every launch).
struct SplitMix35 {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Build 35: challenges, season track, ranks and stats (moved off Home into their own tab).
/// Build 36: one panel set, nothing twice: a narrow profile + ranks + stats column and Today / This week (the old left
/// card repeated today's challenges, had a dead "Challenges & ranks" button and was cut off at its edge).
struct ProgressTab35: View {
    var spin: () -> Void
    var body: some View {
        ProgressSheet(embedded: true)
            .accessibilityIdentifier("progressTab35")
    }
}
