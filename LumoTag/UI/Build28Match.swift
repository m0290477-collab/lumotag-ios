import SwiftUI

// Build 28: the kill-streak super meter and the emote button in a match. They sit where the HUD layout editor put
// them (HUDLayout28 over the minimal HUD layout, same maths the editor draws), with the player's opacity.

struct B28Controls: View {
    let game: SoloGame
    var hud: SoloGame.HUD
    var lefty: Bool
    var bars: CGFloat
    var openEmotes: () -> Void
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        GeometryReader { g in
            let ins = (top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
            let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
            let st = store.profile.settings
            let l0 = MinimalHUDLayout.make(screen: full, insets: ins, lefty: lefty, leftFire: st.minimalLeftFire,
                                          treasure: game.kind == .treasure, bars: bars, scale: CGFloat(st.hudScale),
                                          gadget: hud.gadget != nil)
            let rects = HUDLayout28.rects(l0, screen: full, safe: HUDLayout28.safeRect(screen: full, insets: ins), tweaks: HUDLayout28.resolved(st.hudLayout28, screen: full))
            let dx = -ins.left, dy = -ins.top
            ZStack {
                if game.abilitiesAllowed, let r = rects[.ability] {
                    AbilityMeter28(b: hud.b28, size: min(r.width, r.height))
                        .position(x: r.midX + dx, y: r.midY + dy)
                        .opacity(HUDLayout28.opacity(.ability, screen: full, tweaks: HUDLayout28.resolved(st.hudLayout28, screen: full)))
                        .allowsHitTesting(false)
                }
                if let r = rects[.emote] {
                    EmoteButton28(size: min(r.width, r.height), open: openEmotes)
                        .position(x: r.midX + dx, y: r.midY + dy)
                        .opacity(HUDLayout28.opacity(.emote, screen: full, tweaks: HUDLayout28.resolved(st.hudLayout28, screen: full)))
                }
            }
        }
    }
}
