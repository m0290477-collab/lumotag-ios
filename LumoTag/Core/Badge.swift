import UIKit

/// Generates each player's tag badge: a high-contrast, asymmetric pattern that ARKit can recognise as a
/// reference image. Deterministic per player id, so every phone draws the same badge without sending images.
enum BadgeMaker {
    static let physicalWidth: CGFloat = 0.15   // metres, when printed ~15 cm wide

    static func seed(for playerID: String) -> UInt64 {
        // FNV-1a, stable across launches and devices
        var h: UInt64 = 0xcbf29ce484222325
        for b in playerID.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return h
    }

    static func image(playerID: String, name: String, color: UIColor, size: CGFloat = 768) -> UIImage {
        var g = SeededRandom(seed: seed(for: playerID))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { ctx in
            let c = ctx.cgContext
            let s = size
            UIColor.white.setFill(); c.fill(CGRect(x: 0, y: 0, width: s, height: s))
            // thick dark frame
            UIColor(white: 0.06, alpha: 1).setFill()
            c.fill(CGRect(x: 0, y: 0, width: s, height: s))
            UIColor.white.setFill()
            c.fill(CGRect(x: s * 0.07, y: s * 0.07, width: s * 0.86, height: s * 0.86))

            let inner = CGRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
            // asymmetric blocks grid (6x6) for strong features
            let cells = 6
            let cw = inner.width / CGFloat(cells)
            for r in 0..<cells {
                for col in 0..<cells {
                    let v = Int(g.next() % 7)
                    let rect = CGRect(x: inner.minX + CGFloat(col) * cw, y: inner.minY + CGFloat(r) * cw, width: cw, height: cw)
                    switch v {
                    case 0, 1:
                        UIColor(white: 0.06, alpha: 1).setFill(); c.fill(rect)
                    case 2:
                        color.setFill(); c.fill(rect)
                    case 3:
                        UIColor(white: 0.06, alpha: 1).setFill()
                        c.fillEllipse(in: rect.insetBy(dx: cw * 0.12, dy: cw * 0.12))
                    case 4:
                        color.withAlphaComponent(1).setFill()
                        let p = UIBezierPath()
                        p.move(to: CGPoint(x: rect.minX, y: rect.maxY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY)); p.close(); p.fill()
                    default:
                        break
                    }
                }
            }
            // orientation corner marker
            UIColor(white: 0.06, alpha: 1).setFill()
            c.fill(CGRect(x: s * 0.07, y: s * 0.07, width: s * 0.2, height: s * 0.2))
            color.setFill()
            c.fillEllipse(in: CGRect(x: s * 0.11, y: s * 0.11, width: s * 0.12, height: s * 0.12))
            // initial in a center disc
            let disc = CGRect(x: s * 0.36, y: s * 0.36, width: s * 0.28, height: s * 0.28)
            UIColor.white.setFill(); c.fillEllipse(in: disc)
            UIColor(white: 0.06, alpha: 1).setStroke(); c.setLineWidth(s * 0.02); c.strokeEllipse(in: disc)
            let initial = String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
            let font = UIFont.systemFont(ofSize: s * 0.17, weight: .black)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(white: 0.06, alpha: 1)]
            let t = (initial.isEmpty ? "L" : initial) as NSString
            let ts = t.size(withAttributes: attrs)
            t.draw(at: CGPoint(x: disc.midX - ts.width / 2, y: disc.midY - ts.height / 2), withAttributes: attrs)
        }
    }
}
