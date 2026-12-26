import Metal
import RealityKit
import UIKit

/// Build 9: patterned weapon skins (see SkinShader.metal). Falls back to the PBR tint finish if the shader cannot
/// be made (no Metal device, e.g. the Simulator without a GPU).
enum SkinMaterial {
    private static let library: MTLLibrary? = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary()
    private static var shader: CustomMaterial.SurfaceShader? = {
        guard let lib = library else { return nil }
        return CustomMaterial.SurfaceShader(named: "babylonSkin", in: lib)
    }()
    private static var failed = false
    /// 1 / length of the model being built (set by ModelLibrary.entity before its materials are made).
    static var invLength: Float = 2

    /// Packs 0xRRGGBB into a float the shader unpacks exactly (24-bit integers are exact in Float).
    static func pack(_ c: UInt32) -> Float { Float(c & 0xFFFFFF) }

    private static func tex(_ t: PhysicallyBasedMaterial.Texture?) -> CustomMaterial.Texture? {
        guard let t else { return nil }
        return CustomMaterial.Texture(t.resource)
    }

    static func make(_ s: WeaponSkin, from pbr: PhysicallyBasedMaterial) -> RealityKit.Material? {
        guard s.pattern != .solid, !failed, let shader else { return nil }
        do {
            var m = try CustomMaterial(surfaceShader: shader, lightingModel: .lit)
            m.baseColor = CustomMaterial.BaseColor(tint: UIColor(hex: s.tint ?? 0x808080), texture: tex(pbr.baseColor.texture))
            m.normal = CustomMaterial.Normal(texture: tex(pbr.normal.texture))
            m.ambientOcclusion = CustomMaterial.AmbientOcclusion(texture: tex(pbr.ambientOcclusion.texture))
            m.roughness = CustomMaterial.Roughness(scale: s.roughness, texture: nil)
            m.metallic = CustomMaterial.Metallic(scale: s.metallic, texture: nil)
            m.emissiveColor = CustomMaterial.EmissiveColor(color: UIColor(hex: s.colorB))
            m.custom = CustomMaterial.Custom(value: SIMD4<Float>(Float(s.pattern.rawValue), pack(s.colorC), invLength, (s.glow == nil && !s.pattern.isPro) ? 0 : 1), texture: nil)
            m.faceCulling = .none
            return m
        } catch {
            failed = true
            return nil
        }
    }
}
