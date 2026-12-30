import SwiftUI

// Build 10 in-match HUD pieces, in the Babylon style (lapis plate, thin gold edge), kept small and quiet.

extension Theme {
    static let lapisGlow = Color(hex: 0xD4AF5A)   // build 33 gold (b10 lapis 0x3D6BFF)
}

/// The shared HUD backing: deep lapis glass with a thin gold edge.
struct BabylonPlate: View {
    var corner: CGFloat = 10
    var opacity: Double = 0.5
    var body: some View {
        RoundedRectangle(cornerRadius: corner)
            .fill(LinearGradient(colors: [Theme.lapisDeep.opacity(opacity), Color.black.opacity(opacity * 0.8)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Theme.gold.opacity(0.45), lineWidth: 0.8))
    }
}

/// "محمي": a real object is between you and every drone that could shoot.
struct CoveredBadge: View {
    var pulse: Int
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "shield.checkered").font(.system(size: 11, weight: .bold))
            Text(L.lang == .ar ? "محمي" : L.tr("COVERED")).font(Theme.body(12, .heavy))
        }
        .foregroundStyle(Theme.teal)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().strokeBorder(Theme.teal.opacity(0.8), lineWidth: 1))
        .scaleEffect(1 + 0.08 * CGFloat(pulse % 2))
        .animation(.spring(response: 0.25, dampingFraction: 0.5), value: pulse)
        .transition(.scale.combined(with: .opacity))
        .allowsHitTesting(false)
        .accessibilityIdentifier("coveredBadge")
    }
}

/// Cooldown sweep over a round HUD button (0 = ready).
struct CooldownRing: View {
    var frac: Double
    var body: some View {
        Circle().trim(from: 0, to: CGFloat(max(0, min(1, frac))))
            .stroke(Color.black.opacity(0.55), style: StrokeStyle(lineWidth: 5, lineCap: .butt))
            .rotationEffect(.degrees(-90))
            .padding(3)
            .allowsHitTesting(false)
    }
}

/// Microphone on + the last word heard.
struct VoiceChip: View {
    var on: Bool
    var heard: String?
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: on ? "mic.fill" : "mic.slash.fill").font(.system(size: 10, weight: .bold))
            if let h = heard { Text(h).font(Theme.body(11, .heavy)).lineLimit(1) }
        }
        .foregroundStyle(heard != nil ? Theme.goldHi : .white.opacity(0.75))
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(BabylonPlate(corner: 8, opacity: 0.45))
        .allowsHitTesting(false)
        .accessibilityIdentifier("voiceChip")
    }
}

/// The space check failed (a car, a corridor, a corner): move somewhere bigger.
struct SmallRoomCard: View {
    var recheck: () -> Void
    var anyway: () -> Void
    var leave: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 30)).foregroundStyle(Theme.amber)
                Text(ar ? "المكان ضيّق" : L.tr("NOT ENOUGH SPACE")).font(Theme.title(24)).foregroundStyle(.white)
                Text(ar ? "روح لغرفة أوسع: تحتاج تقريباً 3 متر فاضية قدامك. لا تلعب بالسيارة أو وانت سايق، وابتعد عن الدرج والزجاج." :
                        L.tr("Move to a bigger room: you need about 3 m of clear space in front of you. Never play in a car or while driving; keep away from stairs and glass."))
                    .font(Theme.body(14, .semibold)).foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center).frame(maxWidth: 440)
                HStack(spacing: 10) {
                    Button(ar ? "افحص من جديد" : L.tr("Check again")) { recheck() }
                        .buttonStyle(NeonButtonStyle(color: Theme.lime))
                        .accessibilityIdentifier("roomRecheck")
                    Button(ar ? "العب على مسؤوليتي" : L.tr("Play anyway")) { anyway() }
                        .buttonStyle(NeonButtonStyle(color: Theme.amber, filled: false))
                        .accessibilityIdentifier("roomAnyway")
                    Button(L.t("common.leave")) { leave() }
                        .buttonStyle(NeonButtonStyle(color: Theme.magenta, filled: false))
                }
            }
            .padding(22)
            .background(BabylonPlate(corner: 22, opacity: 0.92))
            .padding(30)
        }
        .accessibilityIdentifier("smallRoomCard")
    }
}
