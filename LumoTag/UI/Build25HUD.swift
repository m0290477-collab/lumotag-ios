import SwiftUI

// Build 25 minimal match HUD (default ON; Settings › HUD › Minimal HUD off = the build-24 "Detailed" HUD).
// Owner on build 24: "the screen is confusing / cluttered". Kept: tiny pause top-left, one small score chip
// top-centre, a thin vertical health bar on the left, a thin segmented ammo bar on the right, two thin ring buttons
// (AIM left, FIRE right), a small zoom chip above AIM, a small reload ring by the ammo, LOW AMMO near the gun, a small
// Pick up chip only when a pickup is in reach, and short callouts under the crosshair. No full-screen tints, no big
// banners, no damage-number spam, no radar unless turned on.

/// Ring button (AIM / FIRE). The touch surface is the instant UIKit pad (first round on touch-down).
/// Build 26: light sci-fi ring (mode-screen look): dark glass disc, glowing coloured rim, a thin segmented inner ring
/// and italic caps. AIM is cyan, FIRE magenta, recharge amber.
struct RingFace: View {
    var size: CGFloat
    var label: String
    var tint: Color
    var pressed: Bool
    var active: Bool = false
    var body: some View {
        let on = pressed || active
        ZStack {
            // build 33 Obsidian & Gold HUD: a black glass disc, an engraved double gold ring, ivory serif label; a dark
            // outline keeps it readable over a bright room (b26: glowing coloured ring + dashed inner ring)
            Circle().fill(RadialGradient(colors: [Color.black.opacity(on ? 0.55 : 0.42), Color.black.opacity(on ? 0.35 : 0.22)], center: .center, startRadius: 2, endRadius: size * 0.5))
            Circle().fill(tint.opacity(on ? 0.16 : 0.0))
            Circle().strokeBorder(Color.black.opacity(0.45), lineWidth: 3.5)
            Circle().strokeBorder(tint.opacity(on ? 1 : 0.9), lineWidth: on ? 2.2 : 1.6)
            Circle().strokeBorder(tint.opacity(0.4), lineWidth: 0.8).padding(size * 0.1)
            Text(label).font(Obsidian33.serif(max(10, size * 0.17), .semibold))
                .foregroundStyle(Color(hex: Obsidian33.ivory))
                .shadow(color: .black.opacity(0.85), radius: 2)
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, size * 0.12)
        }
        .frame(width: size, height: size)
        .scaleEffect(pressed ? 0.93 : 1)
        .animation(.spring(response: 0.14, dampingFraction: 0.6), value: pressed)
    }
}

/// Health on the left. Build 26: glowing energy capsule (cyan, red when low) with a shield mark and the number.
struct ThinBar: View {
    var value: Double        // 0...1
    var number: Int
    var tint: Color
    var height: CGFloat
    var body: some View {
        let v = CGFloat(max(0, min(1, value)))
        let c: Color = tint == .white ? Theme.cyan : tint
        VStack(spacing: 4) {
            Image(systemName: "shield.lefthalf.filled").font(.system(size: 9, weight: .bold)).foregroundStyle(c)
                .shadow(color: .black.opacity(0.8), radius: 2)
            Text("\(number)").font(.system(size: 12, weight: .semibold, design: .default)).foregroundStyle(Color(hex: Obsidian33.ivory))
                .monospacedDigit().shadow(color: .black.opacity(0.8), radius: 2)
            // build 33: black stone channel with a gold hairline, the bar in gold (red when low)
            ZStack(alignment: .bottom) {
                ChamferRect33(cut: 2).fill(Color.black.opacity(0.5))
                ChamferRect33(cut: 2).strokeBorder(Obsidian33.line, lineWidth: 0.8)
                ChamferRect33(cut: 1.5).fill(LinearGradient(colors: [c.opacity(0.95), c.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                    .frame(height: max(3, height * v))
                    .padding(1.5)
            }
            .frame(width: MinimalHUDLayout.barW + 2, height: height)
        }
        .fixedSize()
    }
}

/// Charge (ammo) on the right. Build 26: glowing gold cells (amber when low, red when empty), count on top.
struct SegmentAmmoBar: View {
    var rounds: Int
    var mag: Int
    var height: CGFloat
    var body: some View {
        let n = AmmoBar25.segments(mag: mag)
        let lit = AmmoBar25.lit(rounds: rounds, mag: mag)
        let st = AmmoBar25.state(rounds: rounds, mag: mag)
        let c: Color = st == .empty ? Color(hex: 0xE0503F) : (st == .low ? Color(hex: 0xF0D592) : Color(hex: 0xD4AF5A))   // build 33 gold cells
        VStack(spacing: 4) {
            Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(c)
                .shadow(color: c.opacity(0.8), radius: 3)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text("\(rounds)").font(.system(size: 12, weight: .semibold, design: .default)).foregroundStyle(Color(hex: Obsidian33.ivory)).monospacedDigit()
                Text("/\(mag)").font(.system(size: 8, weight: .bold, design: .default)).foregroundStyle(.white.opacity(0.6))
            }
            .shadow(color: .black.opacity(0.7), radius: 2)
            .fixedSize()
            VStack(spacing: 2) {
                ForEach(0..<n, id: \.self) { i in
                    let on = n - 1 - i < lit
                    ChamferRect33(cut: 0.9).fill(on ? c : Color.black.opacity(0.38))
                        .overlay(ChamferRect33(cut: 0.9).strokeBorder(on ? Color.black.opacity(0.35) : Obsidian33.lineSoft, lineWidth: 0.6))
                }
            }
            .frame(width: MinimalHUDLayout.barW + 2, height: height)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Small reload ring (shows progress while reloading).
struct ReloadRing: View {
    var size: CGFloat
    var progress: Double?
    var empty: Bool
    var body: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.3))
            Circle().strokeBorder(Color(hex: 0xFFD66B).opacity(0.6), lineWidth: 1.2)
            if let p = progress {
                Circle().trim(from: 0, to: CGFloat(p)).stroke(Theme.amber, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(2)
            }
            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(empty ? Theme.amber : .white.opacity(0.85))
        }
        .frame(width: size, height: size)
    }
}

/// Name + thin HP bar above each enemy, red triangles at the screen edge for enemies out of view, and small labels
/// floating over pickups.
struct EnemyTagLayer: View {
    var tags: [EnemyTag25]
    var body: some View {
        ZStack {
            ForEach(tags) { t in
                if t.onScreen {
                    if t.kind == .pickup {
                        Text(t.name.uppercased()).font(.system(size: 9.5, weight: .bold, design: .default))
                            .foregroundStyle(.white).shadow(color: .black.opacity(0.8), radius: 2)
                            .position(x: t.x, y: t.y)
                    } else {
                        VStack(spacing: 2) {
                            Text(t.name.uppercased()).font(.system(size: t.kind == .boss ? 10.5 : 9, weight: .bold, design: .default))
                                .foregroundStyle(.white.opacity(0.92)).lineLimit(1).fixedSize()
                                .shadow(color: .black.opacity(0.8), radius: 2)
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.45))
                                Capsule().fill(LinearGradient(colors: [Color(hex: 0xE0503F), Color(hex: 0xC8483E)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: (t.kind == .boss ? 70 : 42) * CGFloat(t.hp))
                                    .shadow(color: Color(hex: 0xFF3B5C).opacity(0.8), radius: 2)
                            }
                            .frame(width: t.kind == .boss ? 70 : 42, height: 3)
                        }
                        .position(x: t.x, y: t.y - 10)
                    }
                } else if t.kind != .pickup {
                    EdgeTriangle()
                        .fill(Color(hex: 0xFF3B3B))
                        .frame(width: 14, height: 12)
                        .rotationEffect(.radians(t.angle + .pi / 2))
                        .shadow(color: .black.opacity(0.5), radius: 2)
                        .position(x: t.x, y: t.y)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
        .animation(.linear(duration: 0.1), value: tags)
    }
}

struct EdgeTriangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// One short line under the crosshair (replaces the big centre banners: TRIPLE TAG, DOWN — back in 3, WAVE 5).
struct CalloutLine: View {
    var text: String?
    var color: Color = .white
    var body: some View {
        if let t = text {
            Text(Callout25.short(t)).font(.system(size: 12, weight: .bold, design: .default))
                .foregroundStyle(color)
                .shadow(color: .black.opacity(0.8), radius: 2)
                .offset(y: 44)
                .transition(.opacity)
                .allowsHitTesting(false)
                .accessibilityIdentifier("callout")
        }
    }
}

/// The controls and readouts of the minimal HUD, placed from MinimalHUDLayout (pure maths, unit-tested).
/// Build 26: what the minimal HUD needs from the running game. SoloGame is the real one; the snapshot tests pass a
/// stand-in so the in-match HUD can be pictured without starting RealityKit (the Intel Simulator cannot).
@MainActor
protocol MinimalHUDDriver25: AnyObject {
    var kind: SoloGame.Kind { get }
    var hudArenaActive: Bool { get }
    var hudTreasureTotal: Int { get }
    var hudIsAR: Bool { get }
    func setPaused(_ p: Bool)
    func inspect()
    func reload()
    func cycleZoom()
    func setTrigger(_ down: Bool)
    func scanPulse()
    func useGadget()
    func pickUpWeapon()
    func setAim(_ on: Bool)
    func toggleAim()
    func look(dx: Float, dy: Float)
}

extension SoloGame: MinimalHUDDriver25 {
    var hudArenaActive: Bool { arenaMode != nil }
    var hudTreasureTotal: Int { treasureFound.total }
    var hudIsAR: Bool { core.isAR }
}

struct MinimalHUD25: View {
    /// The parent (SoloView) observes the game and passes `hud`; this view only calls into it.
    let game: any MinimalHUDDriver25
    var hud: SoloGame.HUD
    var lefty: Bool
    var bars: CGFloat
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        GeometryReader { g in
            let ins = (top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
            let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
            let st = store.profile.settings
            let l0 = MinimalHUDLayout.make(screen: full, insets: ins, lefty: lefty, leftFire: st.minimalLeftFire,
                                          treasure: game.kind == .treasure, bars: bars, scale: CGFloat(st.hudScale),
                                          gadget: hud.gadget != nil)
            // build 28: the player's own layout (HUD layout editor: position, size, opacity per element)
            // build 29: the same saved layout in every mode, matched to this screen even if it measures a few pt off
            let tw = HUDLayout28.resolved(st.hudLayout28, screen: full)
            let l = HUDLayout28.tweaked(l0, screen: full, safe: HUDLayout28.safeRect(screen: full, insets: ins), tweaks: tw)
            let op: (HUDElement28) -> Double = { HUDLayout28.opacity($0, screen: full, tweaks: tw) }
            let dx = -ins.left, dy = -ins.top
            let empty = hud.rounds == 0
            let ammoState = AmmoBar25.state(rounds: hud.rounds, mag: hud.mag)
            ZStack {
                // pause
                Button { Haptics.shared.tap(); game.setPaused(true) } label: {
                    Image(systemName: "pause.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: Obsidian33.goldHi))
                        .frame(width: 30, height: 30)
                        .background(ChamferRect33(cut: 6).fill(Color.black.opacity(0.5)))
                        .overlay(ChamferRect33(cut: 6).strokeBorder(Obsidian33.line, lineWidth: 1))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("pauseButton")
                .accessibilityLabel(L.lang == .ar ? "إيقاف" : L.tr("Pause"))
                .position(x: l.pause.midX + dx, y: l.pause.midY + dy)
                .opacity(op(.pause))

                // score / mode chip (one line, top centre)
                Text(scoreLine)
                    .font(.system(size: 12, weight: .semibold, design: .default)).monospacedDigit()
                    .foregroundStyle(Color(hex: Obsidian33.ivory)).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 14).frame(height: 24)
                    // build 33: black stone plate with cut ends and a gold rim (b26: capsule + glowing underline)
                    .background(GoldPlate33().fill(Color.black.opacity(0.55)))
                    .overlay(GoldPlate33().stroke(Obsidian33.line, lineWidth: 1))
                    .fixedSize()
                    .environment(\.layoutDirection, .leftToRight)
                    .position(x: l.score.midX + dx, y: l.score.midY + dy)
                    .opacity(op(.score))
                    .accessibilityIdentifier("scoreChip")
                if let t = hud.tracking {
                    Text(t).font(.system(size: 10, weight: .bold, design: .default)).foregroundStyle(Theme.amber)
                        .padding(.horizontal, 8).frame(height: 18)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                        .fixedSize()
                        .position(x: l.score.midX + dx, y: l.score.maxY + 14 + dy)
                }
                if st.minimalRadar {
                    let rr = HUDLayout28.rects(l0, screen: full, safe: HUDLayout28.safeRect(screen: full, insets: ins), tweaks: tw)[.radar] ?? CGRect(x: l.pause.midX + 24, y: l.pause.midY - 4, width: 52, height: 52)
                    RadarView(blips: hud.blips).scaleEffect(0.55 * rr.width / 52).frame(width: rr.width, height: rr.height)
                        .position(x: rr.midX + dx, y: rr.midY + dy)
                        .opacity(op(.radar))
                }
                // health (left) and ammo (right)
                ThinBar(value: Double(hud.shield) / Double(max(1, hud.maxShield)), number: hud.shield,
                        tint: Double(hud.shield) / Double(max(1, hud.maxShield)) > 0.3 ? .white : Color(hex: 0xFF4A4A), height: l.health.height)
                    .position(x: l.health.midX + dx, y: l.health.midY + dy)
                    .opacity(op(.health))
                    .accessibilityIdentifier("healthBar")
                SegmentAmmoBar(rounds: hud.rounds, mag: hud.mag, height: l.ammo.height)
                    .position(x: l.ammo.midX + dx, y: l.ammo.midY + dy)
                    .opacity(op(.ammo))
                    .onTapGesture { game.inspect() }
                    .accessibilityIdentifier("ammoBar")
                if ammoState != .normal {
                    Text(ammoState == .empty ? (L.lang == .ar ? "اشحن" : L.tr("RECHARGE")) : (L.lang == .ar ? "الشحنة قليلة" : L.tr("LOW CHARGE")))
                        .font(.system(size: 10, weight: .bold, design: .default)).foregroundStyle(ammoState == .empty ? Color(hex: 0xFF4A4A) : .white)
                        .shadow(color: .black.opacity(0.8), radius: 2)
                        .position(x: l.lowAmmo.x + dx, y: l.lowAmmo.y + dy)
                        .allowsHitTesting(false)
                }
                // reload ring
                Button { game.reload() } label: { ReloadRing(size: l.reload.width, progress: hud.reload, empty: empty) }
                    .buttonStyle(.plain)
                    .frame(width: max(44, l.reload.width), height: max(44, l.reload.height))
                    .accessibilityIdentifier("reloadButton")
                    .accessibilityLabel(L.lang == .ar ? "شحن" : L.tr("Recharge"))
                    .position(x: l.reload.midX + dx, y: l.reload.midY + dy)
                    .opacity(op(.reload))
                // zoom chip above AIM
                ZoomChip(step: hud.zoomStep, aiming: hud.aiming) { game.cycleZoom() }
                    .scaleEffect(0.85)
                    .position(x: l.zoom.midX + dx, y: l.zoom.midY + dy)
                    .opacity(op(.zoom))
                // AIM ring
                aimRing(size: l.aim.width)
                    .position(x: l.aim.midX + dx, y: l.aim.midY + dy)
                    .opacity(op(.aim))
                // FIRE ring(s)
                InstantPress(minHit: max(88, l.fire.width), a11y: L.lang == .ar ? "رمي" : L.tr("Fire"), onChange: { game.setTrigger($0) }, onDrag: lookDrag) { pressed in
                    RingFace(size: l.fire.width, label: empty ? (L.lang == .ar ? "اشحن" : L.tr("CHARGE")) : (L.lang == .ar ? "رمي" : L.tr("FIRE")),
                             tint: empty ? Color(hex: Obsidian33.danger) : Theme.amber, pressed: pressed)
                }
                .accessibilityIdentifier("fireButton")
                .position(x: l.fire.midX + dx, y: l.fire.midY + dy)
                .opacity(op(.fire))
                if let lf = l.fireLeft {
                    InstantPress(minHit: max(72, lf.width), a11y: L.lang == .ar ? "رمي" : L.tr("Fire"), onChange: { game.setTrigger($0) }, onDrag: lookDrag) { pressed in
                        RingFace(size: lf.width, label: L.lang == .ar ? "رمي" : L.tr("FIRE"), tint: Theme.amber, pressed: pressed)
                    }
                    .accessibilityIdentifier("fireLeft")
                    .position(x: lf.midX + dx, y: lf.midY + dy)
                    .opacity(op(.fireLeft))
                }
                if let sc = l.scan {
                    Button { game.scanPulse() } label: {
                        ZStack {
                            Circle().strokeBorder(Theme.goldHi.opacity(hud.scanWait == 0 ? 0.95 : 0.4), lineWidth: 1.5)
                            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.goldHi)
                        }
                        .frame(width: sc.width, height: sc.height)
                        .overlay(CooldownRing(frac: hud.scanWait))
                    }
                    .accessibilityIdentifier("scanButton")
                    .position(x: sc.midX + dx, y: sc.midY + dy)
                }
                // build 25: gadget ring (charges left as a small number, cool-down sweep)
                if let gr = l.gadget, let gid = hud.gadget, let g = Gadget(rawValue: gid) {
                    Button { game.useGadget() } label: {
                        GadgetRing(gadget: g, charges: hud.gadgetCharges, wait: hud.gadgetWait, active: hud.gadgetOn, size: gr.width)
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(48, gr.width), height: max(48, gr.height))
                    .accessibilityIdentifier("gadgetButton")
                    .accessibilityLabel(g.name)
                    .position(x: gr.midX + dx, y: gr.midY + dy)
                    .opacity(op(.gadget))
                }
                // pick up: only when a pickup is aimed at / in reach (the game decides), small
                if let pk = hud.pickupName {
                    Button { Haptics.shared.tap(); game.pickUpWeapon() } label: {
                        Label((L.lang == .ar ? "شيل " : L.tr("Pick up ")) + pk, systemImage: "hand.raised.fill")
                            .font(.system(size: 11, weight: .bold, design: .default)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10).frame(height: 28)
                            .background(Capsule().fill(Color(hex: 0xFFC13D).opacity(0.92)))
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("pickupButton")
                    .position(x: l.pickup.midX + dx, y: l.pickup.midY + dy)
                }
                // mission / toast: small, top-right, short
                if let t = hud.toast {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(t.title).font(.system(size: 10, weight: .bold, design: .default)).foregroundStyle(Theme.lime)
                        Text(t.detail).font(.system(size: 9.5, weight: .semibold, design: .default)).foregroundStyle(.white.opacity(0.85))
                    }
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(ChamferRect33(cut: 3).fill(Color.black.opacity(0.35)))
                    .position(x: full.width - ins.right - 110 + dx, y: l.score.midY + 30 + dy)
                    .transition(.opacity)
                    .id(t.id)
                    .allowsHitTesting(false)
                }
            }
        }
    }

    /// The one-line chip at the top: what matters in this mode, nothing else.
    private var scoreLine: String {
        let ar = L.lang == .ar
        var parts: [String] = []
        if game.hudArenaActive {
            if let line = hud.arenaLine { parts.append(line) } else if let t = hud.arenaTitle { parts.append(t) }
            if hud.timeLeft > 0 && hud.timeLeft < 3000 { parts.append(SoloModeMenu.clock(Double(hud.timeLeft))) }
            if let r = hud.respawnIn { parts.append(ar ? "ترجع بعد \(r)" : L.trf("BACK IN {0}", "\(r)")) }
        } else {
            switch game.kind {
            case .solo:
                parts.append(ar ? "الموجة \(max(1, hud.wave))" : L.trf("WAVE {0}", "\(max(1, hud.wave))"))
                parts.append("\(hud.score)")
                if let b = hud.bossName { parts.append(b) }
            case .practice:
                parts.append("\(hud.timeLeft)s"); parts.append(ar ? "حلقات \(hud.rings)" : L.trf("RINGS {0}", "\(hud.rings)"))
            case .timeAttack:
                parts.append("\(hud.timeLeft)s"); parts.append(ar ? "تاغ \(hud.tags)" : L.trf("TAGS {0}", "\(hud.tags)"))
            case .defend:
                parts.append(ar ? "الموجة \(max(1, hud.modeWave))/\(DefendRules.waves)" : L.trf("WAVE {0}/{1}", "\(max(1, hud.modeWave))", "\(DefendRules.waves)"))
                parts.append((ar ? "النواة " : L.tr("CORE ")) + "\(Int(((hud.coreFrac ?? 1) * 100).rounded()))%")
            case .bossRush:
                parts.append(ar ? "زعيم \(min(BossRushRules.order.count, hud.rushIndex + 1))/\(BossRushRules.order.count)" : L.trf("BOSS {0}/{1}", "\(min(BossRushRules.order.count, hud.rushIndex + 1))", "\(BossRushRules.order.count)"))
                parts.append(SoloModeMenu.clock(Double(hud.elapsed)))
            case .treasure:
                parts.append(SoloModeMenu.clock(Double(hud.timeLeft)))
                parts.append((ar ? "الآثار " : L.tr("ARTIFACTS ")) + "\(hud.found)/\(game.hudTreasureTotal)")
            }
        }
        if hud.combo >= 3 { parts.append("x\(hud.mult)") }
        return parts.joined(separator: "  ·  ")
    }

    private func aimRing(size: CGFloat) -> some View {
        let label = L.lang == .ar ? "تنشين" : L.tr("AIM")
        return Group {
            if store.profile.settings.adsHold {
                InstantPress(minHit: max(72, size), a11y: label, onChange: { game.setAim($0) }) { pressed in
                    RingFace(size: size, label: label, tint: Theme.cyan, pressed: pressed, active: hud.aiming)
                }
            } else {
                Button { game.toggleAim() } label: {
                    RingFace(size: size, label: label, tint: Theme.cyan, pressed: false, active: hud.aiming)
                        .frame(width: max(72, size), height: max(72, size)).contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityIdentifier("aimButton")
    }

    private var lookDrag: ((CGFloat, CGFloat) -> Void)? {
        guard !game.hudIsAR else { return nil }
        return { dx, dy in game.look(dx: Float(dx), dy: Float(dy)) }
    }
}

/// Build 25: the gadget's small ring button.
struct GadgetRing: View {
    var gadget: Gadget
    var charges: Int
    var wait: Double
    var active: Bool
    var size: CGFloat
    var body: some View {
        let c = Color(hex: gadget.hex)
        let ready = charges > 0 && wait == 0
        ZStack {
            Circle().fill(Color.black.opacity(active ? 0.32 : 0.18))
            Circle().strokeBorder(c.opacity(ready ? 0.95 : 0.35), lineWidth: 1.6)
            if wait > 0 {
                Circle().trim(from: 0, to: CGFloat(wait)).stroke(c.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(2)
            }
            Image(systemName: gadget.symbol).font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(c.opacity(ready ? 1 : 0.45))
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            Text("\(charges)").font(.system(size: 9, weight: .bold, design: .default)).monospacedDigit()
                .foregroundStyle(.black).padding(.horizontal, 4).frame(minWidth: 14, minHeight: 14)
                .background(Capsule().fill(charges > 0 ? c : Color.gray))
                .offset(x: 3, y: -3)
        }
        .shadow(color: .black.opacity(0.35), radius: 3)
        .environment(\.layoutDirection, .leftToRight)
    }
}
