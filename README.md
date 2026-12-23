# Lumo Tag (iOS)

An original augmented-reality light-tag party game. SwiftUI + RealityKit + ARKit, iOS 17+, XcodeGen.

- Solo vs drone waves and bosses, Practice range, Party matches (Free-for-all 2-4, Teams 3v3) for phones in the
  same room over MultipeerConnectivity + ARKit collaborative sessions. No server, no accounts, no ads, no purchases.
- Hits register only on the glowing beacon over another player's phone (ARKit participant anchors) or on an
  optional printed badge (ARKit image detection). Never on people or faces. Rear camera only, all on device,
  nothing recorded, saved or uploaded.
- Arabic (default, RTL) and English.
- CI: `.github/workflows/ci.yml` (manual; simulator unit + UI tests, then TestFlight upload only).
