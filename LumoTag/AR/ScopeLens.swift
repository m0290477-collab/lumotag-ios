import ARKit
import Metal
import RealityKit
import UIKit

/// Sniper scope lens. A disc in front of the camera (far behind every drone, so they still draw over it) shows a
/// magnified crop of the live camera frame, rendered with Metal into a RealityKit texture every frame while scoped.
/// Only the inside of the lens is a crop; the rest of the screen is the untouched camera feed. Nothing is recorded.
final class ScopeLens {
    /// Lens radius as a fraction of the shorter screen side (the SwiftUI scope ring uses the same value).
    static let radiusFraction: CGFloat = 0.40
    /// Metres in front of the camera: beyond the play space, so drones, orbs and beams render over the lens.
    static let distance: Float = 7

    let entity = Entity()
    var zoom: Float = 2.6
    var active = false { didSet { entity.isEnabled = active } }

    private let disc: ModelEntity
    private var texture: TextureResource?
    private var queue: TextureResource.DrawableQueue?
    private let device: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    private var cache: CVMetalTextureCache?
    private var radiusWorld: Float = 1
    static let size = 768

    struct Uniforms {
        var c0: SIMD4<Float>     // lens (x, y-down, 1) -> camera image uv, rows of a 3x3 (padded)
        var c1: SIMD4<Float>
        var texel: SIMD4<Float>  // 1/width, 1/height of the luma texture, sharpen amount, unused
    }

    init() {
        device = MTLCreateSystemDefaultDevice()
        disc = ModelEntity(mesh: ScopeLens.discMesh(), materials: [UnlitMaterial(color: .black)])
        entity.addChild(disc)
        entity.position = [0, 0, -Self.distance]
        entity.isEnabled = false
        setupMetal()
    }

    /// Unit disc in the XY plane, UVs spanning the square around it.
    private static func discMesh(segments: Int = 72) -> MeshResource {
        var pos: [SIMD3<Float>] = [.zero]
        var uv: [SIMD2<Float>] = [SIMD2<Float>(0.5, 0.5)]
        var nrm: [SIMD3<Float>] = [SIMD3<Float>(0, 0, 1)]
        var idx: [UInt32] = []
        for i in 0..<segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            pos.append(SIMD3<Float>(cos(a), sin(a), 0))
            uv.append(SIMD2<Float>(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5))
            nrm.append(SIMD3<Float>(0, 0, 1))
        }
        for i in 0..<segments {
            idx += [0, UInt32(1 + i), UInt32(1 + (i + 1) % segments)]
        }
        var d = MeshDescriptor(name: "scopeLens")
        d.positions = MeshBuffers.Positions(pos)
        d.normals = MeshBuffers.Normals(nrm)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(uv)
        d.primitives = .triangles(idx)
        return (try? MeshResource.generate(from: [d])) ?? .generatePlane(width: 2, height: 2, cornerRadius: 1)
    }

    private func setupMetal() {
        guard let device else { return }
        commandQueue = device.makeCommandQueue()
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        do {
            let lib = try device.makeLibrary(source: Self.shader, options: nil)
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: "lensVertex")
            p.fragmentFunction = lib.makeFunction(name: "lensFragment")
            p.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
            pipeline = try device.makeRenderPipelineState(descriptor: p)
            // a 1x1 placeholder texture whose contents the drawable queue replaces
            let cs = CGColorSpaceCreateDeviceRGB()
            if let ctx = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.setFillColor(UIColor.black.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
                if let img = ctx.makeImage(), let tex = try? TextureResource.generate(from: img, options: .init(semantic: .color)) {
                    let desc = TextureResource.DrawableQueue.Descriptor(pixelFormat: .bgra8Unorm_srgb, width: Self.size, height: Self.size,
                                                                        usage: [.renderTarget, .shaderRead], mipmapsMode: .none)
                    let q = try TextureResource.DrawableQueue(desc)
                    q.allowsNextDrawableTimeout = false
                    tex.replace(withDrawables: q)
                    queue = q
                    texture = tex
                    var m = UnlitMaterial()
                    m.color = .init(tint: .white, texture: .init(tex))
                    disc.model?.materials = [m]
                }
            }
        } catch {
            pipeline = nil
        }
    }

    /// Lens texture for this frame: a zoomed crop of `frame.capturedImage` around the screen centre.
    func update(frame: ARFrame, view: ARView) {
        let b = view.bounds
        guard b.width > 10, b.height > 10 else { return }
        let orientation = view.window?.windowScene?.interfaceOrientation ?? .landscapeRight
        // size the disc to cover the lens circle on screen
        let proj = frame.camera.projectionMatrix(for: orientation, viewportSize: b.size, zNear: 0.01, zFar: 100)
        let fy = proj.columns.1.y * Float(b.height) / 2            // focal length in points
        let rPts = Float(min(b.width, b.height) * Self.radiusFraction)
        radiusWorld = rPts * Self.distance / max(fy, 1)
        disc.scale = SIMD3<Float>(radiusWorld, radiusWorld, 1)

        guard let pipeline, let queue, let cache, let cmdQ = commandQueue else { return }
        let pb = frame.capturedImage
        guard CVPixelBufferGetPlaneCount(pb) >= 2 else { return }
        func tex(_ plane: Int, _ fmt: MTLPixelFormat) -> (MTLTexture, CVMetalTexture)? {
            let w = CVPixelBufferGetWidthOfPlane(pb, plane), h = CVPixelBufferGetHeightOfPlane(pb, plane)
            var out: CVMetalTexture?
            guard CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, fmt, w, h, plane, &out) == kCVReturnSuccess,
                  let out, let mt = CVMetalTextureGetTexture(out) else { return nil }
            return (mt, out)
        }
        guard let yPair = tex(0, .r8Unorm), let cPair = tex(1, .rg8Unorm) else { return }
        let yT = yPair.0, cT = cPair.0

        // lens (x, y-down in [0,1]) -> screen point -> zoomed toward the centre -> normalised view -> camera image uv
        let W = Float(b.width), H = Float(b.height), cx = W / 2, cy = H / 2, z = max(1, zoom)
        let a = (cx - rPts / z) / W, bx = 2 * rPts / (z * W)
        let c = (cy - rPts / z) / H, dy = 2 * rPts / (z * H)
        let inv = frame.displayTransform(for: orientation, viewportSize: b.size).inverted()
        // image = inv * (a + bx*x, c + dy*y)
        let A = Float(inv.a), B = Float(inv.b), C = Float(inv.c), D = Float(inv.d), tx = Float(inv.tx), ty = Float(inv.ty)
        let ux = SIMD4<Float>(A * bx, C * dy, A * a + C * c + tx, 0)
        let uy = SIMD4<Float>(B * bx, D * dy, B * a + D * c + ty, 0)
        var u = Uniforms(c0: ux, c1: uy, texel: SIMD4<Float>(1 / Float(yT.width), 1 / Float(yT.height), 0.55, 0))

        guard let drawable = try? queue.nextDrawable(), let cmd = cmdQ.makeCommandBuffer() else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = drawable.texture
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(yT, index: 0)
        enc.setFragmentTexture(cT, index: 1)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        // keep the camera textures alive until the GPU is done with them
        let keep = (yPair.1, cPair.1)
        cmd.addCompletedHandler { _ in _ = keep }
        cmd.commit()
        // called from the scene-update callback, which runs on the main thread
        MainActor.assumeIsolated { drawable.presentOnSceneUpdate() }
    }

    /// Pure maths used by `update` (unit-tested): lens point -> normalised view point for a zoom.
    static func lensToView(x: Float, y: Float, viewSize: CGSize, zoom: Float) -> SIMD2<Float> {
        let W = Float(viewSize.width), H = Float(viewSize.height)
        let r = Float(min(viewSize.width, viewSize.height) * radiusFraction)
        let sx = W / 2 + (2 * x - 1) * r, sy = H / 2 + (2 * y - 1) * r
        let zx = W / 2 + (sx - W / 2) / max(1, zoom), zy = H / 2 + (sy - H / 2) / max(1, zoom)
        return SIMD2<Float>(zx / W, zy / H)
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct VOut { float4 pos [[position]]; float2 uv; };
    struct LensU { float4 c0; float4 c1; float4 texel; };
    vertex VOut lensVertex(uint vid [[vertex_id]]) {
        float2 p = float2((vid << 1) & 2, vid & 2);
        VOut o;
        o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
        o.uv = float2(p.x, 1.0 - p.y);
        return o;
    }
    fragment half4 lensFragment(VOut in [[stage_in]], texture2d<float> yTex [[texture(0)]], texture2d<float> cTex [[texture(1)]],
                                constant LensU &u [[buffer(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);
        float3 l = float3(in.uv, 1.0);
        float2 uv = float2(dot(u.c0.xyz, l), dot(u.c1.xyz, l));
        float2 t = u.texel.xy;
        float y = yTex.sample(s, uv).r;
        float yb = 0.25 * (yTex.sample(s, uv + float2(t.x, 0)).r + yTex.sample(s, uv - float2(t.x, 0)).r +
                           yTex.sample(s, uv + float2(0, t.y)).r + yTex.sample(s, uv - float2(0, t.y)).r);
        y = clamp(y + (y - yb) * u.texel.z, 0.0, 1.0);
        float2 cbcr = cTex.sample(s, uv).rg - 0.5;
        float3 rgb = float3(y + 1.402 * cbcr.y, y - 0.344136 * cbcr.x - 0.714136 * cbcr.y, y + 1.772 * cbcr.x);
        rgb = clamp(rgb, 0.0, 1.0);
        float3 lin = select(pow((rgb + 0.055) / 1.055, float3(2.4)), rgb / 12.92, rgb <= 0.04045);
        // darken the rim slightly like real glass
        float2 d = in.uv - 0.5;
        float rim = 1.0 - smoothstep(0.40, 0.5, length(d));
        return half4(half3(lin * (0.55 + 0.45 * rim)), 1.0);
    }
    """
}
