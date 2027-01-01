import SwiftUI
import RealityKit
import Combine
import UIKit

// MARK: - Build 38 Armory
//
// Owner 11:09 PST: everything bought or won must show here so it can be equipped (INVENTORY).
// Owner 11:52-11:53 PST: weapon details on the stand: the weapon turns 360 on the platform with its parts named, its
// equipped skin / beam / charm / flag, full stats beside it, and a test fire (WEAPONS).

enum ArmoryPage: String, CaseIterable, Identifiable {
    case weapons, inventory
    var id: String { rawValue }
    var title: String { self == .weapons ? T("WEAPONS", "الأسلحة") : T("INVENTORY", "المخزن") }
}

struct ArmoryView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var page: ArmoryPage = .weapons
    @State private var index = 0
    @State private var skin = "factory"
    @State private var fireTick = 0
    @State private var beamShot = false

    private var list: [Weapon] { Tiers.armory(store.profile) }
    private var weapon: Weapon { list[max(0, min(list.count - 1, index))] }

    init(page: ArmoryPage = .weapons) { _page = State(initialValue: page) }

    var body: some View {
        let p = store.profile
        GeometryReader { g in
            ZStack {
                MenuBackdrop(fallback: "bg_armory", dim: 0.35)
                // build 40: the Armory has its own look (blue tech lab)
                ScreenAmbience(kind: .armory)
                VStack(spacing: 8) {
                    HStack(alignment: .center, spacing: 12) {
                        BackButton(title: T("ARMORY", "الأسلحة")) { app.go(.home) }
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(ArmoryPage.allCases) { pg in
                                Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.15)) { page = pg } } label: {
                                    Text(pg.title).font(Theme.label(12, .heavy))
                                        .foregroundStyle(page == pg ? Color.black : Theme.text)
                                        .frame(width: g.size.width < 700 ? 96 : 118, height: 30)
                                        .background(Plate(cut: 6).fill(page == pg ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                                        .overlay(Plate(cut: 6).stroke(Theme.steel.opacity(page == pg ? 0 : 0.3), lineWidth: 1))
                                }
                                .buttonStyle(PressScale())
                                .accessibilityIdentifier("armory.page." + pg.rawValue)
                            }
                        }
                        Spacer()
                        // build 41 fix (iPhone SE: the amount wrapped onto two lines)
                        CurrencyChip(amount: p.sparks).fixedSize()
                    }
                    if page == .weapons {
                        weaponsPage(p, g.size)
                    } else {
                        InventoryView()
                    }
                }
                .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 10)
            }
        }
        .onAppear {
            index = list.firstIndex { $0.id == store.profile.equippedWeapon.id } ?? 0
            skin = store.profile.equippedSkin
        }
        .accessibilityIdentifier("screen.armory")
    }

    // MARK: weapons page

    private func weaponsPage(_ p: Profile, _ size: CGSize) -> some View {
        let w = weapon
        let h = max(220, size.height - 70)
        // build 41 fix (iPhone SE: stats panel cut off): the stage gets what the list, the panel and the gaps leave,
        // and the skins row shrinks to fit it instead of pushing the panel off the right edge.
        let detailsW = min(240, max(168, size.width * 0.27))
        let stageW = max(240, size.width - 44 - 98 - detailsW - 20)
        return HStack(alignment: .top, spacing: 10) {
            // weapon list
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, x in
                        Button {
                            Haptics.shared.tick()
                            withAnimation(.spring(duration: 0.3)) { index = i; skin = store.profile.skin(for: x.id) }
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Art.image(Art.thumb(x.id, store.profile.skin(for: x.id))).resizable().scaledToFit().padding(4)
                                    .opacity(p.owns(weapon: x.id) ? 1 : 0.55)
                                if !p.owns(weapon: x.id) {
                                    Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.dim).padding(4)
                                } else if p.equippedWeapon.id == x.id {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.teal).padding(3)
                                }
                            }
                            .frame(width: 96, height: 40)
                            .background(Plate(cut: 5).fill(i == index ? x.rarity.color.opacity(0.25) : Color.black.opacity(0.45)))
                            .overlay(Plate(cut: 5).stroke(i == index ? x.rarity.color : Theme.steel.opacity(0.2), lineWidth: i == index ? 1.5 : 1))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("armory.weapon." + x.id)
                    }
                }
            }
            .frame(width: 98, height: h)
            // stage
            VStack(spacing: 6) {
                VStack(spacing: 2) {
                    Text(w.name).font(Theme.title(min(26, size.width * 0.03))).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    HStack(spacing: 6) {
                        RarityTag(r: w.rarity)
                        Text(w.styleName).font(Theme.label(10, .semibold)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                    // build 39 (owner: description clipped in the stats panel): the description sits under the name
                    Text(w.desc).font(Theme.label(10.5)).foregroundStyle(Theme.text.opacity(0.85)).lineLimit(2).minimumScaleFactor(0.75)
                        .multilineTextAlignment(.center).frame(maxWidth: size.width * 0.42)
                }
                ZStack {
                    Ellipse().fill(RadialGradient(colors: [w.rarity.color.opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 160))
                        .frame(height: 46).offset(y: h * 0.2)
                    Ellipse().stroke(w.rarity.color.opacity(0.6), lineWidth: 1.5).frame(width: size.width * 0.3, height: 26).offset(y: h * 0.2)
                    WeaponStage(weapon: w, skin: skin, fireTick: fireTick)
                    if beamShot && WeaponStage.twoD {
                        BeamPreview(core: .white, glow: w.beamColor).frame(width: size.width * 0.2, height: 30).rotationEffect(.degrees(8))
                            .scaleEffect(x: -1, y: 1).offset(x: -size.width * 0.2, y: -h * 0.02)
                            .transition(.opacity).allowsHitTesting(false)
                    }
                    // equipped extras on the stand: charm and flag
                    HStack(spacing: 8) {
                        if let ch = p.wearing(.charm), !Cosmetics.isDefault(ch), let c = Cosmetics.item(ch) {
                            SpaceArt(kind: c.symbol, c1: c.color, c2: c.color2).frame(width: 26, height: 26)
                        }
                        if let code = Flags38.code(of: p.wearing(.flag)) { FlagBadge(code: code, size: 18) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(6)
                }
                .frame(height: h * 0.52)
                partsRow(w).frame(maxWidth: stageW)
                skinsRow(w, p, tile: min(62, (stageW - 30) / 6))
                action(w, p)
            }
            .frame(maxWidth: .infinity)
            // details
            details(w, p).frame(width: detailsW, height: h)
        }
    }

    private func partsRow(_ w: Weapon) -> some View {
        HStack(spacing: 5) {
            ForEach(WeaponParts.list(w), id: \.self) { part in
                Text(part).font(Theme.label(9, .bold)).foregroundStyle(Theme.text.opacity(0.9))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                    .overlay(Capsule().stroke(w.beamColor.opacity(0.5), lineWidth: 1))
                    .lineLimit(1)
            }
        }
        .accessibilityIdentifier("armory.parts")
    }

    /// Build 38 (owner IMG_0328: half-visible empty row + stray arrow): one clean row of the 6 skins.
    private func skinsRow(_ w: Weapon, _ p: Profile, tile: CGFloat = 62) -> some View {
        HStack(spacing: 6) {
            ForEach(Catalog.skins) { s in
                let owned = p.owns(skin: s.id, of: w.id)
                Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.2)) { skin = s.id } } label: {
                    ZStack(alignment: .bottom) {
                        Art.image(Art.thumb(w.id, s.id)).resizable().scaledToFit().padding(3).opacity(owned ? 1 : 0.6)
                        if !owned {
                            Image(systemName: "lock.fill").font(.system(size: 8)).foregroundStyle(Theme.dim).padding(2)
                        }
                    }
                    .frame(width: tile, height: tile * 34 / 62)
                    .background(Color.white.opacity(0.05))
                    .overlay(Rectangle().stroke(s.id == skin ? Theme.amberHot : Theme.steel.opacity(0.25), lineWidth: s.id == skin ? 2 : 1))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("skin." + s.id)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func details(_ w: Weapon, _ p: Profile) -> some View {
        GlassPanel(tint: Theme.teal) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    statRow(T("Damage", "الضرر"), "\(w.damage)", w.power)
                    statRow(T("Fire rate", "سرعة الرمي"), String(format: "%.1f/s", w.fireRate), w.speed)
                    statRow(w.overheats ? T("Shots to overheat", "طلقات لحد السخونة") : T("Cell", "الخلية"), "\(w.magazine)", min(100, w.magazine * 100 / 40))
                    statRow(w.overheats ? T("Cool down", "التبريد") : T("Reload", "تبديل الخلية"), String(format: "%.1f s", w.reload), max(5, Int(100 - w.reload * 50)))
                    statRow(T("Range", "المدى"), "\(Int(w.maxDistance.rounded())) m", w.range)
                    statRow(T("Zoom", "الزوم"), String(format: "%.1f×", w.zoom), Int(min(100, w.zoom * 25)))
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(w.beamColor)
                        Text(w.styleName).font(Theme.label(10, .semibold)).foregroundStyle(w.beamColor)
                    }
                    Divider().background(Theme.steel.opacity(0.3))
                    Text(T("EQUIPPED ON IT", "المجهّز عليه")).font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim)
                    extraRow(T("Skin", "الشكل"), Catalog.skin(skin).name)
                    extraRow(T("Beam", "الشعاع"), p.wearing(.beam).flatMap { Cosmetics.item($0)?.name } ?? T("Weapon default", "لون السلاح"))
                    extraRow(T("Charm", "التعليقة"), p.wearing(.charm).flatMap { Cosmetics.item($0)?.name } ?? T("None", "بدون"))
                    extraRow(T("Flag", "العلم"), Flags38.code(of: p.wearing(.flag)).map { Flags38.emoji($0) + " " + Flags38.name($0) } ?? T("None", "بدون"))
                    Button {
                        Haptics.shared.shot(heavy: w.kick >= 1.3)
                        SFX.shared.play(w.sound, volume: 0.9)
                        fireTick += 1
                        withAnimation(.easeOut(duration: 0.08)) { beamShot = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { withAnimation { beamShot = false } }
                    } label: {
                        Label(T("TEST FIRE", "جرّب الرمي"), systemImage: "scope").font(Theme.label(12, .heavy)).foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(Capsule().fill(w.beamColor))
                    }
                    .buttonStyle(PressScale())
                    .padding(.top, 4)
                    .accessibilityIdentifier("armory.testfire")
                }
            }
        }
    }

    private func statRow(_ label: String, _ value: String, _ bar: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(Theme.label(10, .semibold)).foregroundStyle(Theme.text)
                Spacer()
                Text(value).font(Theme.number(11)).foregroundStyle(Theme.amberHot)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(weapon.rarity.color).frame(width: g.size.width * CGFloat(max(0, min(100, bar))) / 100)
                }
            }
            .frame(height: 4)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func extraRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(Theme.label(10)).foregroundStyle(Theme.dim)
            Spacer()
            Text(value).font(Theme.label(10, .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder private func action(_ w: Weapon, _ p: Profile) -> some View {
        if !p.owns(weapon: w.id) {
            PriceButton(title: T("UNLOCK", "افتح"), price: w.price, afford: p.sparks >= w.price) {
                if store.buyWeapon(w.id) { Haptics.shared.reward(); SFX.shared.play("spin_win", volume: 0.6); skin = w.defaultSkin; store.equip(w.id, skin: w.defaultSkin) }
                else { app.needSparks(w.price, have: store.profile.sparks) }
            }
            .scaleEffect(0.8)
        } else if !p.owns(skin: skin, of: w.id) {
            let s = Catalog.skin(skin)
            PriceButton(title: T("BUY", "اشترِ"), price: s.price, afford: p.sparks >= s.price) {
                if store.buySkin(skin, for: w.id) { Haptics.shared.reward(); store.equip(w.id, skin: skin) }
                else { app.needSparks(s.price, have: store.profile.sparks) }
            }
            .scaleEffect(0.8)
        } else if p.equippedWeapon.id == w.id && p.equippedSkin == skin {
            AmberButton(title: T("EQUIPPED", "مجهّز"), height: 42, minWidth: 190, enabled: false) {}
        } else {
            AmberButton(title: T("EQUIP", "جهّز"), height: 42, minWidth: 190) {
                store.equip(w.id, skin: skin)
                SFX.shared.play("foley_charge", volume: 0.7)
            }
            .accessibilityIdentifier("armory.equip")
        }
    }
}

/// The named parts of each laser (from the model sockets: emitter, core, cell, sight, grips).
enum WeaponParts {
    static func list(_ w: Weapon) -> [String] {
        var out = [T("Emitter", "الباعث"), T("Energy core", "نواة الطاقة")]
        switch Tiers.base(w.id) {
        case "duals": out = [T("2 emitters", "باعثين"), T("Twin cores", "نواتين")]
        case "arc": out.append(T("Tesla coil", "ملف تسلا"))
        case "lance": out.append(T("4× scope", "منظار ٤×")); out.append(T("Bipod", "حامل"))
        case "warden": out.append(T("Drum cell", "خلية أسطوانية"))
        case "cannon": out.append(T("Shoulder rest", "مسند كتف"))
        // build 41 arsenal
        case "minigun": out.append(T("6 spinning barrels", "٦ سبطانات دوّارة"))
        case "scatter": out.append(T("Flared pellet emitter", "باعث كريات عريض"))
        case "charge": out.append(T("Charge coils", "ملفات الشحن"))
        case "stream": out.append(T("Photon prongs", "شوكات الفوتون"))
        case "orb": out.append(T("Orb chamber", "حجرة الكرات"))
        case "homing": out.append(T("Missile pod", "حاوية الصواريخ"))
        default: break
        }
        out.append(w.overheats ? T("Heat sink", "مبرّد") : T("Energy cell", "خلية الطاقة"))
        if w.id != "lance" { out.append(T("Sight", "المنظار")) }
        out.append(T("Grip", "المقبض"))
        return out
    }
}

// MARK: - 3D stand (turns 360; drag to spin)

struct WeaponStage: View {
    let weapon: Weapon
    let skin: String
    var fireTick = 0
    static var simulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }
    static var twoD: Bool { simulator || SnapshotEnv.active }
    var body: some View {
        if Self.simulator || SnapshotEnv.active {
            WeaponHero(weapon: weapon.id, skin: skin, glow: weapon.rarity.color)
        } else {
            WeaponStage3D(weapon: weapon, skin: skin, fireTick: fireTick)
                .accessibilityIdentifier("armory.stage3d")
        }
    }
}

final class StageCoordinator: NSObject {
    weak var view: ARView?
    let pivot = Entity()
    var holder: Entity?
    var key = ""
    var yaw: Float = 0.5
    var pitch: Float = 0
    var dragging = false
    var kick: Float = 0
    var lastTick = 0
    var sub: Cancellable?
    var beam: ModelEntity?
    var muzzle: SIMD3<Float> = .zero
    private var beamLeft: Float = 0
    /// Build 40 Home stand: pinch to zoom (0.7...1.8), tap opens the Armory, slower idle turn.
    var zoom: Float = 1
    var pinchStart: Float = 1
    var onTap: (() -> Void)?
    var idleSpeed: Float = 0.45
    func fire() { kick = 1; beamLeft = 0.14; dragging = false; yaw = 0; pitch = 0 }

    func load(_ w: Weapon, _ s: String) {
        let k = w.id + "." + s
        guard k != key else { return }
        key = k
        for c in Array(pivot.children) { c.removeFromParent() }
        holder = nil
        guard let built = Models.weaponEntity(w, skin: Catalog.skin(s)) else { return }
        let m = built.1
        let ext = m.bboxMax - m.bboxMin
        let center = (m.bboxMax + m.bboxMin) / 2
        let longest = max(ext.x, max(ext.y, ext.z))
        let h = Entity()
        let e1 = built.0
        // build 39 (owner IMG_0339: pistols stood upright): the barrel (grip -> muzzle) is turned to lie along -Z,
        // so every weapon lies flat with its muzzle forward on the stand
        var d = m.muzzle - m.grip
        d.y = 0.15 * d.y
        let dir = simd_length(d) > 0.01 ? simd_normalize(d) : SIMD3<Float>(0, 0, -1)
        let q = simd_quatf(from: dir, to: [0, 0, -1])
        e1.orientation = q
        e1.position = -q.act(center)
        h.addChild(e1)
        if w.style == .dual, let b2 = Models.weaponEntity(w, skin: Catalog.skin(s)) {
            let e2 = b2.0
            e2.orientation = q
            e2.position = -q.act(center) + SIMD3<Float>(0.16, -0.03, 0.08)
            h.addChild(e2)
        }
        h.scale = SIMD3<Float>(repeating: 1.25 / max(0.05, longest))
        pivot.addChild(h)
        holder = h
        muzzle = q.act(m.muzzle - center)
        // the test-fire beam: a thin glowing bar from the muzzle along the barrel (shown for a moment per shot)
        var bm = UnlitMaterial(color: UIColor(red: CGFloat(w.beam.x), green: CGFloat(w.beam.y), blue: CGFloat(w.beam.z), alpha: 1))
        bm.blending = .transparent(opacity: .init(floatLiteral: 0.9))
        let b = ModelEntity(mesh: .generateBox(size: [0.012, 0.012, 1.6]), materials: [bm])
        b.position = muzzle + SIMD3<Float>(0, 0, -0.8)
        b.isEnabled = false
        h.addChild(b)
        beam = b
    }

    func tick(_ dt: Float) {
        beamLeft = max(0, beamLeft - dt)
        beam?.isEnabled = beamLeft > 0
        // side view while test firing (muzzle to the left, barrel flat), slow turn otherwise
        if !dragging && kick <= 0 && beamLeft <= 0 { yaw += dt * idleSpeed; pitch *= max(0, 1 - dt * 2) }
        pivot.scale = SIMD3<Float>(repeating: zoom)
        kick = max(0, kick - dt * 5)
        pivot.orientation = simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: .pi / 2 + yaw, axis: [0, 1, 0])
        holder?.position = SIMD3<Float>(0, 0.015 * kick, 0.07 * kick)
    }

    @objc func pinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began: pinchStart = zoom; dragging = true
        case .changed: zoom = max(0.7, min(1.8, pinchStart * Float(g.scale)))
        default: dragging = false
        }
    }

    @objc func tap(_ g: UITapGestureRecognizer) { onTap?() }

    @objc func pan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: g.view)
        g.setTranslation(.zero, in: g.view)
        switch g.state {
        case .began, .changed:
            dragging = true
            yaw += Float(t.x) * 0.012
            pitch = max(-0.5, min(0.5, pitch + Float(t.y) * 0.006))
        default:
            dragging = false
        }
    }
}

struct WeaponStage3D: UIViewRepresentable {
    let weapon: Weapon
    let skin: String
    let fireTick: Int
    /// Build 40 Home: pinch zoom + tap + a glow light in the beam colour.
    var home = false
    var onTap: (() -> Void)?

    func makeCoordinator() -> StageCoordinator { StageCoordinator() }

    func makeUIView(context: Context) -> ARView {
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        v.environment.background = .color(.clear)
        v.backgroundColor = .clear
        v.isOpaque = false
        let anchor = AnchorEntity(world: .zero)
        let cam = PerspectiveCamera()
        cam.camera.fieldOfViewInDegrees = 32
        cam.look(at: .zero, from: [0, 0.18, 2.3], relativeTo: nil)
        anchor.addChild(cam)
        let key = DirectionalLight()
        key.light.intensity = 2600
        key.look(at: .zero, from: [0.8, 1.2, 1.4], relativeTo: nil)
        anchor.addChild(key)
        let rim = DirectionalLight()
        rim.light.intensity = 1400
        rim.light.color = UIColor(red: 0.7, green: 0.85, blue: 1, alpha: 1)
        rim.look(at: .zero, from: [-1.2, 0.6, -1.0], relativeTo: nil)
        anchor.addChild(rim)
        anchor.addChild(context.coordinator.pivot)
        v.scene.addAnchor(anchor)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(StageCoordinator.pan(_:)))
        v.addGestureRecognizer(pan)
        let c = context.coordinator
        if home {
            v.addGestureRecognizer(UIPinchGestureRecognizer(target: c, action: #selector(StageCoordinator.pinch(_:))))
            v.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(StageCoordinator.tap(_:))))
            c.idleSpeed = 0.3
            let glow = PointLight()
            glow.light.intensity = 9_000
            glow.light.attenuationRadius = 3
            glow.light.color = UIColor(red: CGFloat(weapon.beam.x), green: CGFloat(weapon.beam.y), blue: CGFloat(weapon.beam.z), alpha: 1)
            glow.position = [0, 0.35, 0.6]
            anchor.addChild(glow)
        }
        c.onTap = onTap
        c.view = v
        c.sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak c] e in c?.tick(Float(e.deltaTime)) }
        c.load(weapon, skin)
        c.lastTick = fireTick
        return v
    }

    func updateUIView(_ v: ARView, context: Context) {
        let c = context.coordinator
        c.onTap = onTap
        c.load(weapon, skin)
        if fireTick != c.lastTick { c.lastTick = fireTick; c.fire() }
    }

    static func dismantleUIView(_ v: ARView, coordinator: StageCoordinator) {
        coordinator.sub?.cancel()
        coordinator.sub = nil
        v.scene.anchors.removeAll()
    }
}

// MARK: - Inventory: everything the player owns, equip from here

enum InvCat: Hashable, Identifiable {
    case weapons, skins, cos(Cosmetic.Cat)
    var id: String {
        switch self {
        case .weapons: return "weapons"
        case .skins: return "skins"
        case .cos(let c): return c.rawValue
        }
    }
    var title: String {
        switch self {
        case .weapons: return T("Weapons", "الأسلحة")
        case .skins: return T("Skins", "الأشكال")
        case .cos(let c): return c.title
        }
    }
    var icon: String {
        switch self {
        case .weapons: return "scope"
        case .skins: return "paintpalette.fill"
        case .cos(let c): return c.icon
        }
    }
    static var all: [InvCat] { [InvCat.weapons, InvCat.skins] + Cosmetic.Cat.allCases.map { InvCat.cos($0) } }
}

struct InventoryView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var cat: InvCat = .weapons

    var body: some View {
        let p = store.profile
        HStack(alignment: .top, spacing: 10) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(InvCat.all) { c in
                        Button { Haptics.shared.tick(); cat = c } label: {
                            HStack(spacing: 6) {
                                Image(systemName: c.icon).font(.system(size: 11, weight: .bold)).frame(width: 16)
                                Text(c.title).font(Theme.label(11, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                                Spacer(minLength: 2)
                                Text("\(count(c, p))").font(Theme.number(10)).foregroundStyle(cat == c ? Color.black.opacity(0.6) : Theme.dim)
                            }
                            .foregroundStyle(cat == c ? Color.black : Theme.text)
                            .padding(.horizontal, 8)
                            .frame(width: 132, height: 26)
                            .background(Plate(cut: 5).fill(cat == c ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("inv.cat." + c.id)
                    }
                }
            }
            .frame(width: 134)
            ScrollView(.vertical, showsIndicators: false) {
                // build 40 (owner: long names cut on inventory tiles): 4 wider tiles per row
                let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
                LazyVGrid(columns: cols, spacing: 8) {
                    switch cat {
                    case .weapons:
                        ForEach(Tiers.armory(p).filter { p.owns(weapon: $0.id) }) { w in
                            weaponCell(w, p)
                        }
                    case .skins:
                        ForEach(skinKeys(p), id: \.self) { k in
                            skinCell(k, p)
                        }
                    case .cos(let c):
                        ForEach(Cosmetics.list(c).filter { p.ownsCos($0.id) }) { item in
                            cosCell(item, p)
                        }
                    }
                }
                if count(cat, p) == 0 {
                    Text(T("Nothing here yet. Get items in the Store, from crates, spins or by playing.", "ما عندك شي هنا بعد. حصّل أغراض من المتجر أو الصناديق أو اللفات أو باللعب."))
                        .font(Theme.label(12)).foregroundStyle(Theme.dim).padding(.top, 30)
                }
            }
        }
        .accessibilityIdentifier("armory.inventory")
    }

    private func count(_ c: InvCat, _ p: Profile) -> Int {
        switch c {
        case .weapons: return Tiers.armory(p).filter { p.owns(weapon: $0.id) }.count
        case .skins: return skinKeys(p).count
        case .cos(let x): return Cosmetics.list(x).filter { p.ownsCos($0.id) }.count
        }
    }

    /// "weapon.skin" for every skin the player owns (the default skin of each owned weapon included).
    private func skinKeys(_ p: Profile) -> [String] {
        var out: [String] = []
        for w in Tiers.armory(p) where p.owns(weapon: w.id) {
            for s in Catalog.skins where p.owns(skin: s.id, of: w.id) { out.append(Catalog.skinKey(w.id, s.id)) }
        }
        return out
    }

    private func cell<V: View>(_ name: String, rarity: Rarity, worn: Bool, @ViewBuilder art: () -> V, tap: @escaping () -> Void) -> some View {
        Button(action: { Haptics.shared.tick(); tap() }) {
            VStack(spacing: 3) {
                art().frame(height: 52).frame(maxWidth: .infinity).clipped()
                Text(name).font(Theme.label(10, .semibold)).foregroundStyle(Theme.text)
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
                Text(worn ? T("EQUIPPED", "مجهّز") : T("EQUIP", "جهّز")).font(Theme.label(9, .heavy)).foregroundStyle(worn ? Theme.teal : Theme.amberHot)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(5)
            .tierFrame(rarity, selected: worn, cut: 7)
        }
        .buttonStyle(PressScale())
    }

    private func weaponCell(_ w: Weapon, _ p: Profile) -> some View {
        cell(w.name, rarity: w.rarity, worn: p.equippedWeapon.id == w.id, art: {
            Art.image(Art.thumb(w.id, p.skin(for: w.id))).resizable().scaledToFit()
        }, tap: { store.equip(w.id, skin: p.skin(for: w.id)); SFX.shared.play("foley_charge", volume: 0.6) })
        .accessibilityIdentifier("inv.weapon." + w.id)
    }

    private func skinCell(_ k: String, _ p: Profile) -> some View {
        let parts = k.split(separator: ".").map(String.init)
        let wid = parts.first ?? "vex", sid = parts.last ?? "factory"
        let worn = p.equippedWeapon.id == wid && p.equippedSkin == sid
        return cell(Catalog.weapon(wid).name + " · " + Catalog.skin(sid).name, rarity: Crates.skinRarity(sid), worn: worn, art: {
            Art.image(Art.thumb(wid, sid)).resizable().scaledToFit()
        }, tap: { store.equip(wid, skin: sid) })
        .accessibilityIdentifier("inv.skin." + k)
    }

    private func cosCell(_ c: Cosmetic, _ p: Profile) -> some View {
        let worn = (p.wearing(c.cat) ?? "\(c.cat.rawValue).default") == c.id
        return cell(c.name, rarity: c.rarity, worn: worn, art: { CosmeticVisual(item: c) }, tap: { store.wear(c.id) })
            .accessibilityIdentifier("inv.cos." + c.id)
    }
}
