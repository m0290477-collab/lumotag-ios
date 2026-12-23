import CoreImage
import Metal
import RealityKit
import UIKit

/// Cinematic post-processing on the AR view (RealityKit render callback + Core Image):
/// threshold bloom (beams, muzzle flashes, explosions glow), a light colour grade, vignette and fine film grain.
/// `slowmo` desaturates and closes the vignette for the slow-motion final tag; `hurt` adds a red edge pulse.
/// Everything is done on this iPhone's GPU; no frame is ever stored or sent anywhere.
final class PostFX {
    /// Settings › Game › Cinematic effects.
    static var enabled = true

    var slowmo: Float = 0
    var hurt: Float = 0
    private var context: CIContext?
    private var frame = 0

    func attach(to view: ARView) {
        view.renderCallbacks.prepareWithDevice = { [weak self] device in
            self?.context = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        }
        view.renderCallbacks.postProcess = { [weak self] ctx in
            guard let self else { PostFX.blit(ctx); return }
            self.process(ctx)
        }
    }

    private static func blit(_ ctx: ARView.PostProcessContext) {
        guard let enc = ctx.commandBuffer.makeBlitCommandEncoder() else { return }
        enc.copy(from: ctx.sourceColorTexture, to: ctx.targetColorTexture)
        enc.endEncoding()
    }

    private func process(_ ctx: ARView.PostProcessContext) {
        guard PostFX.enabled, let ci = context, let input = CIImage(mtlTexture: ctx.sourceColorTexture, options: nil) else {
            PostFX.blit(ctx)
            return
        }
        frame &+= 1
        let ext = input.extent
        // 1) bloom: keep only the bright parts, blur them at quarter size, add back on top
        let thr: CGFloat = 0.74
        let gain: CGFloat = 3.2
        let bright = input
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: gain, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: gain, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: gain, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: -thr * gain, y: -thr * gain, z: -thr * gain, w: 0),
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
        let q: CGFloat = 0.25
        let small = bright.transformed(by: CGAffineTransform(scaleX: q, y: q))
        let glow = small.clampedToExtent()
            .applyingGaussianBlur(sigma: 7)
            .cropped(to: small.extent)
            .transformed(by: CGAffineTransform(scaleX: 1 / q, y: 1 / q))
            .cropped(to: ext)
        var out = glow.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: input]).cropped(to: ext)
        // 2) grade: a touch more contrast and colour, cooler shadows; slow-motion drains colour
        let sat = CGFloat(max(0.15, 1.1 - Double(slowmo) * 0.85))
        out = out.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: sat, kCIInputContrastKey: 1.05, kCIInputBrightnessKey: -0.005,
        ])
        // 3) vignette (tighter in slow motion)
        out = out.applyingFilter("CIVignette", parameters: [
            kCIInputIntensityKey: 0.5 + CGFloat(slowmo) * 0.9, kCIInputRadiusKey: 1.7 - CGFloat(slowmo) * 0.5,
        ])
        // 4) red edge pulse when you are tagged
        if hurt > 0.01 {
            let center = CIVector(x: ext.midX, y: ext.midY)
            let red = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": center,
                "inputRadius0": max(ext.width, ext.height) * 0.32,
                "inputRadius1": max(ext.width, ext.height) * 0.62,
                "inputColor0": CIColor(red: 1, green: 0, blue: 0, alpha: 0),
                "inputColor1": CIColor(red: 0.85, green: 0, blue: 0, alpha: CGFloat(min(0.75, hurt))),
            ])?.outputImage?.cropped(to: ext)
            if let red { out = red.applyingFilter("CISourceOverCompositing", parameters: [kCIInputBackgroundImageKey: out]) }
        }
        // 5) fine film grain (soft-light, zero mean), moves every frame
        if let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let dx = CGFloat((frame * 37) % 211), dy = CGFloat((frame * 53) % 197)
            let grain = noise
                .transformed(by: CGAffineTransform(translationX: dx, y: dy))
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.08, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0.08, y: 0, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0.08, y: 0, z: 0, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: 0.46, y: 0.46, z: 0.46, w: 1),
                ])
                .cropped(to: ext)
            out = grain.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: out])
        }
        let dest = CIRenderDestination(mtlTexture: ctx.targetColorTexture, commandBuffer: ctx.commandBuffer)
        dest.isFlipped = false
        do {
            _ = try ci.startTask(toRender: out.cropped(to: ext), to: dest)
        } catch {
            PostFX.blit(ctx)
        }
    }
}
