# Babylon: Light Strike (iOS)

Arabic name: بابل: معركة الضوء. Home-screen name: Babylon / بابل. Bundle ID `com.irqus.lumotag` (kept: it is tied to
the App Store Connect app). SwiftUI + RealityKit + ARKit, iOS 17+, XcodeGen (`project.yml`).

An original sci-fi laser game with a Mesopotamian look. Imaginary energy weapons only: no real guns, no blood.

- **Play with friends in the same room** (headline mode): 2-8 phones nearby over MultipeerConnectivity (local
  Wi-Fi / Bluetooth, encrypted, no internet server). The host opens a room with a 6-character code and lets each
  player in; friends far away can join through Game Center invites (friends only, no strangers).
- **Camera Play**: solo and challenge modes in your own room through the rear camera (drones, bosses, training).
- **Galaxy Play**: a seated space shooter with no camera (Survival, 30 Missions, 5 Bosses, Endless).
- Levels, a season pass, achievements, Game Center leaderboards.
- **In-app purchases** (StoreKit 2): 7 Sparks packs ($0.99 to $99.99) and the Season 1 Premium Pass ($4.99).
  Loot crates show their odds; paid crates are hidden for under-18 players and in Belgium and the Netherlands.
  Everything can also be earned by playing.
- Rear camera only, all on device. Nothing is recorded, saved or uploaded. Privacy label: Data Not Collected.
- Arabic (RTL) and English, plus menu translations.
- CI: `.github/workflows/ci.yml` (manual dispatch; simulator unit + UI tests, then TestFlight upload only, never
  App Review). Input `tools=yes` compiles the hidden TestFlight tester tools (`TESTFLIGHT_TOOLS`, also shown only on
  a sandbox receipt); an App Store build must use `tools=no`.
- Models in `Resources/**.lmsh` are packed (`LMSQ`: 16-bit quantised, delta + deflate; see `AR/Mesh.swift`).
