// Babylon AR — build 9 weapon skins. One RealityKit surface shader draws every skin pattern in the model's own
// space (so patterns follow the gun, not the texture atlas) and keeps the weapon's own normal / AO / detail maps.
// custom_parameter: x = pattern index (SkinPattern.rawValue), y = third colour packed as 0xRRGGBB, z = 1 / model length,
// w = glow strength. base_color_tint = colour A, emissive_color = colour B.

#include <metal_stdlib>
#include <RealityKit/RealityKit.h>
using namespace metal;

static float hash31(float3 p) {
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

static float vnoise(float3 x) {
    float3 i = floor(x);
    float3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i), n100 = hash31(i + float3(1, 0, 0)), n010 = hash31(i + float3(0, 1, 0)), n110 = hash31(i + float3(1, 1, 0));
    float n001 = hash31(i + float3(0, 0, 1)), n101 = hash31(i + float3(1, 0, 1)), n011 = hash31(i + float3(0, 1, 1)), n111 = hash31(i + float3(1, 1, 1));
    return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y), mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

static float fbm(float3 p) {
    float a = 0.5, s = 0.0;
    for (int i = 0; i < 3; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
    return s;
}

static float2 mod2(float2 x, float2 y) { return x - y * floor(x / y); }

/// Nearest hex-ish cell offset (two staggered square lattices) for the honeycomb patterns.
static float2 hexCell(float2 q) {
    float2 r = float2(1.0, 1.732);
    float2 h = r * 0.5;
    float2 a = mod2(q, r) - h;
    float2 b = mod2(q - h, r) - h;
    return dot(a, a) < dot(b, b) ? a : b;
}

static float3 unpackRGB(float v) {
    float r = floor(v / 65536.0);
    float g = floor((v - r * 65536.0) / 256.0);
    float b = v - r * 65536.0 - g * 256.0;
    return float3(r, g, b) / 255.0;
}

[[visible]]
void babylonSkin(realitykit::surface_parameters params)
{
    constexpr sampler smp(address::repeat, filter::linear, mip_filter::linear);
    float2 uv = params.geometry().uv0();
    uv.y = 1.0 - uv.y;

    float4 cp = params.uniforms().custom_parameter();
    int pattern = int(cp.x + 0.5);
    float3 A = float3(params.material_constants().base_color_tint());
    float3 B = float3(params.material_constants().emissive_color());
    float3 C = unpackRGB(cp.y);
    float3 p = params.geometry().model_position() * cp.z;   // ~ -0.5 ... 0.5 along the gun
    float t = params.uniforms().time();

    // the weapon's own painted detail (edges, wear) carried into every pattern
    half4 baseTex = params.textures().base_color().sample(smp, uv);
    float lum = dot(float3(baseTex.rgb), float3(0.299, 0.587, 0.114));
    float detail = clamp(0.55 + lum * 0.95, 0.5, 1.25);

    float3 col = A;
    float rough = params.material_constants().roughness_scale();
    float metal = params.material_constants().metallic_scale();
    float3 emit = float3(0.0);
    float clear = 0.0;

    if (pattern == 1) {            // glazed lapis brick with gold mortar
        float2 q = float2(p.z * 18.0, p.y * 26.0);
        q.x += step(1.0, fmod(floor(q.y), 2.0)) * 0.5;
        float2 f = fract(q);
        float mortar = step(f.x, 0.06) + step(f.y, 0.09);
        float v = hash31(float3(floor(q), 3.0));
        col = mix(A * (0.8 + 0.4 * v), mix(C, A, 0.4), step(0.82, v));
        col = mix(col, B, clamp(mortar, 0.0, 1.0));
        rough = mortar > 0.5 ? 0.35 : 0.12; metal = mortar > 0.5 ? 1.0 : 0.05; clear = 1.0 - clamp(mortar, 0.0, 1.0);
    } else if (pattern == 2) {     // Ur mosaic: lapis, shell and red stone tiles
        float2 q = float2(p.z * 30.0, p.y * 30.0) + float2(fbm(p * 9.0) * 0.6);
        float2 f = fract(q);
        float v = hash31(float3(floor(q), 7.0));
        col = v < 0.55 ? A : (v < 0.85 ? B : C);
        float grout = step(f.x, 0.08) + step(f.y, 0.08);
        col = mix(col, float3(0.08, 0.06, 0.05), clamp(grout, 0.0, 1.0));
        rough = 0.3; metal = 0.0; clear = 0.6;
    } else if (pattern == 3) {     // Samarra spiral bands
        float2 q = fract(float2(p.z * 5.0, p.y * 5.0)) - 0.5;
        float r = length(q);
        float a = atan2(q.y, q.x);
        float band = 0.5 + 0.5 * sin(a * 1.0 + r * 46.0);
        col = mix(A, B, smoothstep(0.35, 0.65, band));
        col = mix(col, C, smoothstep(0.92, 1.0, band) * 0.6);
        rough = 0.55; metal = 0.1;
    } else if (pattern == 4) {     // anodised metal with brushed grain
        float brush = vnoise(float3(p.z * 6.0, p.y * 420.0, p.x * 420.0));
        col = mix(A, B, clamp(p.y * 1.6 + 0.5, 0.0, 1.0)) * (0.85 + 0.3 * brush);
        rough = 0.22 + 0.12 * brush; metal = 1.0;
    } else if (pattern == 5) {     // mushhushshu dragon scales with gold rims
        float2 q = float2(p.z * 26.0, p.y * 34.0);
        q.x += step(1.0, fmod(floor(q.y), 2.0)) * 0.5;
        float d = length(fract(q) - float2(0.5, 0.2));
        float rim = smoothstep(0.42, 0.5, d);
        col = mix(A * (1.1 - d * 0.6), B, rim);
        emit = B * rim * cp.w * 0.6;
        rough = 0.25; metal = mix(0.6, 1.0, rim);
    } else if (pattern == 6) {     // black with gold star-lattice inlay
        float2 q = float2(p.z * 14.0, p.y * 14.0);
        float l = abs(sin(q.x * 3.14159) * sin(q.y * 3.14159));
        float l2 = abs(sin((q.x + q.y) * 2.2214) * sin((q.x - q.y) * 2.2214));
        float line = 1.0 - smoothstep(0.0, 0.08, min(l, l2));
        col = mix(A, B, line);
        col = mix(col, C, smoothstep(0.85, 1.0, vnoise(p * 40.0)) * (1.0 - line) * 0.5);
        emit = B * line * cp.w * 0.5;
        rough = mix(0.3, 0.15, line); metal = mix(0.4, 1.0, line); clear = 0.5;
    } else if (pattern == 7) {     // Sumerian clay with pressed wedge marks
        float2 q = float2(p.z * 22.0, p.y * 22.0);
        float2 f = fract(q);
        float v = hash31(float3(floor(q), 11.0));
        float wedge = (v > 0.4) ? step(f.y, 0.5 - abs(f.x - 0.5) * 0.8) * step(0.25, f.y) : 0.0;
        float n = fbm(p * 30.0);
        col = mix(A * (0.8 + 0.4 * n), B, wedge * 0.8);
        col = mix(col, C, smoothstep(0.75, 0.95, n) * 0.4);
        rough = 0.85; metal = 0.0;
    } else if (pattern == 8) {     // Tigris gradient with a soft water sheen
        float k = clamp(p.z + 0.5, 0.0, 1.0);
        col = mix(C, A, k);
        col = mix(col, B, (0.5 + 0.5 * sin(p.z * 40.0 + p.y * 18.0 + fbm(p * 8.0) * 4.0)) * 0.25);
        rough = 0.28; metal = 0.6; clear = 0.8;
    } else if (pattern == 9) {     // marsh reed camo (tall vertical strokes)
        float n = fbm(float3(p.z * 10.0, p.y * 2.5, p.x * 10.0));
        col = n < 0.42 ? C : (n < 0.58 ? A : B);
        rough = 0.8; metal = 0.05;
    } else if (pattern == 10) {    // palm-frond blotch camo
        float n = fbm(p * 7.0 + float3(0.0, fbm(p * 3.0) * 2.0, 0.0));
        col = n < 0.4 ? B : (n < 0.55 ? A : C);
        rough = 0.7; metal = 0.1;
    } else if (pattern == 11) {    // animated Euphrates flow lines (emissive)
        float w = fract(p.z * 9.0 - t * 0.55 + fbm(p * 5.0) * 1.5);
        float line = smoothstep(0.0, 0.05, w) * (1.0 - smoothstep(0.08, 0.16, w));
        col = mix(A, C, 0.25);
        emit = B * line * max(0.6, cp.w) * 2.2;
        rough = 0.3; metal = 0.6;
    } else if (pattern == 12) {    // carbon fibre weave under clear coat
        float2 q = float2(p.z + p.y, p.z - p.y) * 150.0;
        float2 c = floor(q);
        float dir = fmod(c.x + c.y, 2.0);
        float s = dir < 0.5 ? fract(q.x) : fract(q.y);
        float shade = 0.55 + 0.45 * sin(s * 3.14159);
        col = mix(C, B, shade);
        rough = 0.35; metal = 0.2; clear = 1.0;
    } else if (pattern == 13) {    // damascus folded-steel gold
        float band = 0.5 + 0.5 * sin(p.z * 70.0 + fbm(p * 7.0) * 9.0);
        col = mix(B, C, band);
        col = mix(col, A, 0.35);
        rough = 0.2 + 0.1 * band; metal = 1.0;
    } else if (pattern == 14) {    // PRO Comet: bright streaks racing along the gun
        float lane = floor(p.y * 40.0 + p.x * 40.0);
        float off = hash31(float3(lane, 1.0, 2.0));
        float w = fract(p.z * 3.0 - t * (0.6 + off * 0.8) + off * 7.0);
        float streak = smoothstep(0.0, 0.02, w) * (1.0 - smoothstep(0.02, 0.25, w));
        col = mix(A, C, 0.08);
        emit = mix(B, C, 1.0 - w) * streak * 2.4;
        rough = 0.2; metal = 0.8; clear = 1.0;
    } else if (pattern == 15) {    // PRO Cryo: frost cracks with a slow breathing glow
        float n = fbm(p * 22.0);
        float cracks = 1.0 - smoothstep(0.0, 0.04, abs(n - 0.5));
        float breathe = 0.6 + 0.4 * sin(t * 1.6);
        col = mix(A, C, n * 0.6);
        emit = B * cracks * breathe * 1.8;
        rough = 0.15; metal = 0.4; clear = 1.0;
    } else if (pattern == 16) {    // PRO Hive: honeycomb cells lighting up in a wave
        float2 q = float2(p.z * 26.0, p.y * 30.0);
        float2 g = hexCell(q);
        float2 cell = q - g;
        float border = smoothstep(0.38, 0.46, length(g));
        float wave = pow(0.5 + 0.5 * sin(cell.x * 0.35 + cell.y * 0.2 - t * 2.4 + hash31(float3(cell, 5.0)) * 6.28), 4.0);
        col = mix(A, C, border);
        emit = B * wave * (1.0 - border) * 1.6 + C * border * 0.3;
        rough = 0.3; metal = mix(0.2, 1.0, border);
    } else if (pattern == 17) {    // PRO Lance: energy lines with pulses running to the muzzle
        float l = abs(sin(p.z * 60.0 + sin(p.y * 20.0 + t * 2.0) * 2.0));
        float line = 1.0 - smoothstep(0.0, 0.08, l);
        float pulse = smoothstep(0.85, 1.0, sin(p.z * 8.0 - t * 5.0));
        col = A;
        emit = B * line * (0.5 + 1.5 * pulse) + C * pulse * 0.3;
        rough = 0.25; metal = 0.9; clear = 0.8;
    } else if (pattern == 18) {    // PRO Nova: rings bursting out from the centre
        float r = length(p.yz);
        float rings = 0.5 + 0.5 * sin(r * 60.0 - t * 4.0);
        col = A;
        emit = mix(B, C, rings) * pow(rings, 6.0) * 1.8 + B * 0.12;
        rough = 0.25; metal = 0.6; clear = 1.0;
    } else if (pattern == 19) {    // PRO Prism: iridescent colours drifting over polished metal
        float h = fract(p.z * 1.5 + p.y * 2.0 + t * 0.12);
        float3 rainbow = 0.5 + 0.5 * cos(6.28318 * (h + float3(0.0, 0.33, 0.67)));
        col = mix(A, rainbow, 0.65);
        emit = rainbow * 0.25 * (0.6 + 0.4 * sin(t * 2.0 + p.z * 10.0));
        rough = 0.12; metal = 1.0; clear = 1.0;
    } else if (pattern == 20) {    // PRO Riftbreaker: glowing lava cracks
        float n = fbm(p * 12.0 + float3(0.0, t * 0.05, 0.0));
        float crack = 1.0 - smoothstep(0.0, 0.05, abs(n - 0.48));
        float flow = 0.6 + 0.4 * sin(t * 2.0 + n * 12.0);
        col = A * (0.6 + 0.4 * fbm(p * 40.0));
        emit = mix(B, C, flow) * crack * 2.2;
        rough = 0.6; metal = 0.2;
    } else if (pattern == 21) {    // PRO Singularity: a slow violet swirl
        float2 q = p.zy * 6.0;
        float ang = atan2(q.y, q.x);
        float rad = length(q);
        float sw = 0.5 + 0.5 * sin(ang * 3.0 + rad * 8.0 - t * 1.5);
        col = mix(A, C, sw * 0.5);
        emit = B * pow(sw, 8.0) * 1.6;
        rough = 0.2; metal = 0.6; clear = 1.0;
    } else if (pattern == 22) {    // PRO Storm Weaver: woven threads sliding past each other
        float a = 0.5 + 0.5 * sin((p.z + p.y) * 90.0 + t * 3.0);
        float b = 0.5 + 0.5 * sin((p.z - p.y) * 90.0 - t * 3.0);
        float weave = max(a, b);
        col = mix(A, B * 0.5, weave * 0.5);
        emit = mix(B, C, step(a, b)) * pow(weave, 10.0) * 1.4;
        rough = 0.35; metal = 0.4;
    } else if (pattern == 23) {    // PRO Void Needle: pinstripes and a scanning light band
        float stripe = step(0.92, fract(p.y * 45.0));
        float scan = smoothstep(0.9, 1.0, 1.0 - abs(fract(p.z - t * 0.4) - 0.5) * 2.0);
        col = mix(A, C, stripe * 0.6);
        emit = B * (stripe * 0.6 + scan * 1.8);
        rough = 0.2; metal = 0.9; clear = 1.0;
    } else if (pattern == 24) {    // Assyrian zigzag bands
        float z = abs(fract(p.z * 12.0) - 0.5) * 2.0;
        float band = fract(p.y * 14.0 + z * 0.6);
        col = band < 0.33 ? A : (band < 0.66 ? B : C);
        rough = 0.5; metal = 0.15;
    } else if (pattern == 25) {    // Hamrin tiger stripes
        float n = fbm(float3(p.z * 3.0, p.y * 18.0 + sin(p.z * 20.0) * 0.4, p.x * 3.0));
        col = mix(C, A, smoothstep(0.35, 0.5, n));
        col = mix(col, B, smoothstep(0.55, 0.62, n));
        rough = 0.6; metal = 0.1;
    } else if (pattern == 26) {    // honeycomb (still)
        float2 g = hexCell(float2(p.z * 26.0, p.y * 30.0));
        float border = smoothstep(0.38, 0.46, length(g));
        col = mix(mix(A, C, 0.2), B, border);
        rough = mix(0.4, 0.2, border); metal = mix(0.3, 1.0, border);
    }

    params.surface().set_base_color(half3(col * detail));
    params.surface().set_roughness(half(clamp(rough, 0.05, 1.0)));
    params.surface().set_metallic(half(clamp(metal, 0.0, 1.0)));
    params.surface().set_emissive_color(half3(emit));
    params.surface().set_clearcoat(half(clear));
    params.surface().set_clearcoat_roughness(half(0.1));
    half3 n = params.textures().normal().sample(smp, uv).rgb * 2.0h - 1.0h;
    params.surface().set_normal(float3(n));
    params.surface().set_ambient_occlusion(params.textures().ambient_occlusion().sample(smp, uv).r);
}
