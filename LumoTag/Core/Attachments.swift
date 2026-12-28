import Foundation

// Build 8: weapon attachments and upgrade levels. Pure rules (unit-tested); the 3D fittings are built by
// AttachmentFactory. Everything here is bought with Sparks earned by playing.

enum AttachmentSlot: String, Codable, CaseIterable {
    case optic, muzzle, mag, under
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .optic: return ar ? "عدسة" : L.tr("Lens")
        case .muzzle: return ar ? "باعث" : L.tr("Emitter")
        case .mag: return ar ? "خلية طاقة" : L.tr("Power cell")
        case .under: return ar ? "تحت الهيكل" : L.tr("Under-rail")
        }
    }
}

enum Attachment: String, Codable, CaseIterable, Identifiable {
    case redDot, holo, scope4x, suppressor, extMag, grip, laser
    var id: String { rawValue }

    var slot: AttachmentSlot {
        switch self {
        case .redDot, .holo, .scope4x: return .optic
        case .suppressor: return .muzzle
        case .extMag: return .mag
        case .grip, .laser: return .under
        }
    }

    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .redDot: return ar ? "نقطة تركيز" : L.tr("Focus Dot")
        case .holo: return ar ? "عدسة هولو" : L.tr("Holo Lens")
        case .scope4x: return ar ? "عين النجمة" : L.tr("Star Eye")   // build 26b: an imaginary far-sight crystal, not a scope
        case .suppressor: return ar ? "مخمِد الوهج" : L.tr("Glow Damper")
        case .extMag: return ar ? "خلية كبيرة" : L.tr("Big Cell")
        case .grip: return ar ? "مقبض عائم" : L.tr("Hover Grip")
        case .laser: return ar ? "شعاع توجيه" : L.tr("Guide Beam")
        }
    }

    var detail: String {
        let ar = L.lang == .ar
        switch self {
        case .redDot: return ar ? "تصويب أسهل +6٪" : L.tr("+6% aim help")
        case .holo: return ar ? "تصويب +10٪، هزّة أقل 5٪" : L.tr("+10% aim help, -5% kick")
        case .scope4x: return ar ? "بلّورة تقرّب البعيد لحد 4 مرات بالتصويب، دقة أعلى" : L.tr("Crystal that brings far targets up to 4 times closer when aiming, tighter aim")
        case .suppressor: return ar ? "طنين أهدأ ووهج أصغر، هزّة أقل 10٪" : L.tr("Quieter hum, smaller glow, -10% kick")
        case .extMag: return ar ? "شحنة +50٪، إعادة شحن أبطأ 12٪" : L.tr("+50% charge, 12% slower recharge")
        case .grip: return ar ? "هزّة أقل 28٪، انتشار أقل 15٪" : L.tr("-28% kick, -15% spread")
        case .laser: return ar ? "انتشار أقل 30٪ بدون تصويب، شعاع ظاهر" : L.tr("-30% hip spread, visible beam")
        }
    }

    var symbol: String {
        switch self {
        case .redDot: return "smallcircle.filled.circle"
        case .holo: return "viewfinder"
        case .scope4x: return "eye.circle.fill"
        case .suppressor: return "speaker.wave.1.fill"
        case .extMag: return "rectangle.portrait.bottomhalf.filled"
        case .grip: return "hand.raised.fill"
        case .laser: return "rays"
        }
    }

    /// Sparks.
    var price: Int {
        switch self {
        case .redDot: return 250
        case .holo: return 400
        case .scope4x: return 700
        case .suppressor: return 550
        case .extMag: return 450
        case .grip: return 350
        case .laser: return 420
        }
    }

    /// Weapon upgrade level (1...5) needed before this fitting can be bought for a weapon.
    var needsLevel: Int {
        switch self {
        case .redDot, .grip: return 1
        case .holo, .laser, .extMag: return 2
        case .suppressor: return 3
        case .scope4x: return 4
        }
    }

    /// Which weapons take it.
    func fits(_ b: Blaster) -> Bool {
        switch b.cls {
        case .launcher: return false
        case .sniper: return self == .suppressor || self == .extMag || self == .laser
        case .shotgun: return self != .suppressor && self != .scope4x
        case .pistol: return self == .redDot || self == .suppressor || self == .extMag || self == .laser
        case .smg, .rifle: return true
        }
    }
}

extension Blaster {
    /// Upgrade level 1...5 shown in the Armory (tune 0...4).
    static func level(tune: Int) -> Int { min(max(tune, 0), maxTune) + 1 }

    /// Everything fitted: built-in parts plus the player's choices (one per slot; the player's choice wins).
    func fitted(_ chosen: [Attachment]) -> [Attachment] {
        var out: [AttachmentSlot: Attachment] = [:]
        for a in builtIn { out[a.slot] = a }
        for a in chosen where a.fits(self) { out[a.slot] = a }
        return AttachmentSlot.allCases.compactMap { out[$0] }
    }

    /// The weapon with its attachments applied to its stats (solo modes).
    func modded(_ chosen: [Attachment]) -> Blaster {
        var b = self
        let all = fitted(chosen)
        b.attachments = all
        for a in all {
            switch a {
            case .redDot: b.assist *= 1.06
            case .holo: b.assist *= 1.10; b.recoil *= 0.95
            case .scope4x: b.zoom = max(b.zoom, 2.0); b.spread *= 0.8
            case .suppressor: b.recoil *= 0.9
            case .extMag: b.mag = Int((Double(b.mag) * 1.5).rounded()); b.reload *= 1.12
            case .grip: b.recoil *= 0.72; b.spread *= 0.85
            case .laser: b.spread *= 0.7
            }
        }
        return b
    }

    var suppressed: Bool { attachments.contains(.suppressor) }
    /// Aiming shows the magnifying lens (sniper, or a 4x scope fitted).
    var usesScopeLens: Bool { cls == .sniper || attachments.contains(.scope4x) }
}

extension ProfileStore {
    func attachments(for b: Blaster) -> [Attachment] {
        (profile.attachments[b.id] ?? []).compactMap { Attachment(rawValue: $0) }
    }
    func ownsAttachment(_ a: Attachment, for b: Blaster) -> Bool {
        b.builtIn.contains(a) || profile.ownedAttachments.contains("\(b.id):\(a.rawValue)")
    }
    func canBuyAttachment(_ a: Attachment, for b: Blaster) -> Bool {
        a.fits(b) && !ownsAttachment(a, for: b) && isUnlocked(b) && Blaster.level(tune: tune(b.id)) >= a.needsLevel && profile.sparks >= a.price
    }

    @discardableResult
    func buyAttachment(_ a: Attachment, for b: Blaster) -> Bool {
        guard canBuyAttachment(a, for: b) else { return false }
        var p = profile
        p.sparks -= a.price
        p.ownedAttachments.append("\(b.id):\(a.rawValue)")
        profile = p
        toggleAttachment(a, for: b)
        return true
    }

    /// Fit (or take off) an owned attachment; one per slot.
    func toggleAttachment(_ a: Attachment, for b: Blaster) {
        guard ownsAttachment(a, for: b), a.fits(b) else { return }
        var list = attachments(for: b)
        if list.contains(a) { list.removeAll { $0 == a } } else {
            list.removeAll { $0.slot == a.slot }
            list.append(a)
        }
        profile.attachments[b.id] = list.map(\.rawValue)
    }

    /// Weapons as solo plays them: attachments fitted and their stat changes applied.
    var moddedPrimary: Blaster { blaster.modded(attachments(for: blaster)) }
    var moddedSecondary: Blaster { secondary.modded(attachments(for: secondary)) }
}
