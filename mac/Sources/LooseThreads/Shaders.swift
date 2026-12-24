/// The Metal source. The app compiles it at launch, so the build needs no Metal toolchain.
let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float2 viewport; float2 origin;
    float scale; float time; float wrap; float dark;
    float2 world; float2 pad;
    float4 lights[6];
};
struct Sprite { float2 a; float2 b; float4 color; float radius; float kind; float p0; float p1; };

static float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}

struct Full { float4 position [[position]]; };
vertex Full fullVertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    Full o; o.position = float4(p * 2 - 1, 0, 1);
    return o;
}

fragment float4 clothFragment(Full in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 w = (in.position.xy - u.origin) / u.scale;
    float2 c = clamp(w, float2(0), u.world);
    float outside = length(w - c);
    bool inHem = outside > 0;

    // The twill weave: pale weft flecks on a dark warp, in diagonal rows.
    float px = 1 / u.scale;
    float detail = saturate(1.6 - px * 0.9);
    float2 q = w / 3.1;
    float row = floor(q.y);
    float fleck = fract((q.x + row) / 3.0);
    float weave = smoothstep(0.0, 0.18, fleck) * (1 - smoothstep(0.30, 0.48, fleck));
    weave *= 0.55 + 0.45 * sin(fract(q.y) * 3.14159);
    float slub = noise(float2(w.x * 0.02, w.y * 0.55)) * 0.6 + noise(float2(w.x * 0.5, w.y * 0.018)) * 0.4;
    float cloud = noise(w * 0.004) * 0.6 + noise(w * 0.011 + 9) * 0.4;

    float3 warp = float3(0.052, 0.082, 0.155);
    float3 weft = float3(0.155, 0.215, 0.335);
    float3 col = mix(warp, weft, weave * detail * (0.32 + 0.4 * slub) + 0.09 * slub);
    col *= 0.82 + 0.36 * cloud;

    float2 centered = (w / u.world - 0.5) * float2(1.0, 0.85);
    col *= 1.12 - 0.75 * dot(centered, centered);

    // The hem: a folded band around the arena with one line of topstitch.
    const float hem = 20;
    if (inHem) {
        float3 band = col * 1.55 + float3(0.012, 0.016, 0.03);
        col = mix(band, float3(0.030, 0.034, 0.055) * (0.8 + 0.5 * cloud), smoothstep(hem, hem + px * 1.5, outside));
        col *= 1 - 0.55 * exp(-max(outside - hem, 0.0) / 10) * step(hem, outside);
    } else {
        float2 e = min(w, u.world - w);
        float inner = min(e.x, e.y);
        col *= 1 - 0.6 * exp(-inner / 7);
    }
    float mid = abs(outside - hem * 0.5);
    float along = (abs(w.x - c.x) > abs(w.y - c.y)) ? w.y : w.x;
    float dash = abs(fract((along + u.wrap * u.time * 46) / 19) - 0.5) * 19;
    float stitch = max(mid - 1.5, dash - 6.2);
    float3 ochre = mix(float3(0.86, 0.60, 0.26), float3(0.45, 0.90, 0.82), u.wrap);
    bool corner = abs(w.x - c.x) > 0 && abs(w.y - c.y) > 0;
    if (inHem && !corner) {
        col *= 1 - 0.45 * (1 - smoothstep(0.0, 2.6, max(mid - 1.5, dash - 6.2)));
        col = mix(col, ochre * (0.86 + 0.25 * cos(mid * 1.6)), 1 - smoothstep(-px * 0.5, px * 0.8, stitch));
    }
    return float4(col, 1);
}

fragment float4 lampFragment(Full in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 w = (in.position.xy - u.origin) / u.scale;
    float light = 0;
    for (int i = 0; i < 6; i++) {
        if (u.lights[i].z <= 0) continue;
        float d = distance(w, u.lights[i].xy);
        light = max(light, (1 - smoothstep(60.0, 185.0, d)) * u.lights[i].z);
    }
    return float4(0.008, 0.010, 0.022, 1) * (u.dark * 0.975 * (1 - light));
}

struct SpriteOut {
    float4 position [[position]];
    float2 local;
    float4 color [[flat]];
    float4 shape [[flat]];   // length, radius, kind, p0
    float p1 [[flat]];
    float px [[flat]];
};

vertex SpriteOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                              const device Sprite *sprites [[buffer(0)]],
                              constant Uniforms &u [[buffer(1)]]) {
    Sprite s = sprites[iid];
    float2 d = s.b - s.a;
    float len = length(d);
    float2 dir = len > 1e-4 ? d / len : float2(1, 0);
    float2 n = float2(-dir.y, dir.x);
    float pad = 1.5 / u.scale;
    if (s.kind == 2) pad += s.radius * 0.45;
    float2 corner = float2(vid & 1, vid >> 1);
    float x = mix(-s.radius - pad, len + s.radius + pad, corner.x);
    float y = mix(-s.radius - pad, s.radius + pad, corner.y);
    float2 screen = (s.a + dir * x + n * y) * u.scale + u.origin;
    SpriteOut o;
    float2 ndc = screen / u.viewport * 2 - 1;
    o.position = float4(ndc.x, -ndc.y, 0, 1);
    o.local = float2(x, y);
    o.color = s.color;
    o.shape = float4(len, s.radius, s.kind, s.p0);
    o.p1 = s.p1;
    o.px = 1 / u.scale;
    return o;
}

static float cover(float d, float px) { return 1 - smoothstep(-px * 0.6, px * 0.6, d); }

/// The three button outlines. The outline tells who feels the effect.
static float buttonShape(float2 p, float r, float audience) {
    if (audience < 0.5) return length(p) - r;
    if (audience < 1.5) return length(p) - r * (0.95 + 0.075 * cos(atan2(p.y, p.x) * 10));
    float2 q = abs(p) - r * 0.52;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r * 0.42;
}

fragment float4 spriteFragment(SpriteOut in [[stage_in]], constant Uniforms &u [[buffer(0)]],
                               texture2d<float> icons [[texture(0)]]) {
    constexpr sampler smp(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float len = in.shape.x, r = in.shape.y, p0 = in.shape.w, px = in.px;
    int kind = int(in.shape.z + 0.5);
    float2 p = in.local;
    float2 q = float2(p.x - clamp(p.x, 0.0, len), p.y);
    float d = length(q) - r;
    float4 c = in.color;
    float3 rgb = c.rgb;
    float a = 0;

    if (kind == 0) {
        // Thread: a round profile with a visible twist of the plies.
        a = cover(d, px);
        float side = clamp(p.y / r, -1.0, 1.0);
        float profile = sqrt(max(0.0, 1 - side * side));
        float twist = fract((p0 + p.x) / (r * 1.9) + side * 0.42);
        float ply = smoothstep(0.0, 0.30, twist) * (1 - smoothstep(0.62, 1.0, twist));
        float fine = saturate(r / px * 0.4 - 0.5);
        rgb *= 0.50 + 0.52 * profile + mix(0.12, 0.30 * ply - 0.08, fine);
        rgb += 0.10 * pow(profile, 6.0) * mix(0.5, ply, fine);
    } else if (kind == 1) {
        a = cover(d, px);
    } else if (kind == 2) {
        float s = buttonShape(p, r, in.p1);
        float shadow = 1 - smoothstep(-r * 0.12, r * 0.34, buttonShape(p - float2(r * 0.08, r * 0.16), r, in.p1));
        float body = cover(s, px);
        float rim = smoothstep(-r * 0.30, -r * 0.16, s);
        float lit = dot(normalize(p + 1e-4), normalize(float2(-0.6, -0.8)));
        rgb *= mix(0.80, 1.0 + 0.24 * lit, rim);
        rgb *= 1 - 0.35 * exp(-abs(s + r * 0.23) / (r * 0.05)) * saturate(0.4 + lit);
        float2 uv = p / (r * 1.30) + 0.5;
        if (all(uv > 0.0) && all(uv < 1.0)) {
            float2 cell = float2(fmod(p0, 4.0), floor(p0 / 4.0));
            float icon = icons.sample(smp, (cell + clamp(uv, 0.02, 0.98)) / 4.0).a;
            rgb = mix(rgb, c.rgb * 0.13, icon * 0.94);
        }
        a = body + (1 - body) * shadow * 0.55;
        rgb *= body / max(a, 1e-4);
    } else if (kind == 3) {
        // Needle: a steel shaft that ends in a point at b, with a collar of thread at the eye.
        float t = saturate(p.x / max(len, 0.01));
        float taper = r * mix(1.0, 0.18, smoothstep(0.25, 1.0, t));
        float nd = length(q) - taper;
        a = cover(nd, px);
        float side = p.y / max(taper, 0.01);
        float3 steel = mix(float3(0.52, 0.56, 0.63), float3(1.0, 1.0, 0.98), saturate(0.55 - side * 0.55));
        rgb = t < 0.24 ? c.rgb * (1.05 - 0.35 * abs(side)) : steel;
    } else if (kind == 5) {
        a = cover(abs(length(p) - (r - p0)) - p0, px);
    } else if (kind == 6) {
        // Tear: a ragged hole in the cloth with frayed pale edges.
        float ang = atan2(p.y, p.x);
        float edge = r * (0.52 + 0.30 * noise(float2(ang * 2.2 + p0 * 17, p0 * 31)) + 0.12 * sin(ang * 3 + p0 * 6));
        float l = length(p);
        float fray = step(0.52, noise(float2(ang * 13 + p0 * 5, 3.0)));
        float hole = cover(l - edge * 0.72, px * 1.5);
        float ring = cover(l - edge * (0.86 + 0.42 * fray), px * 1.5);
        rgb = mix(float3(0.42, 0.50, 0.64), float3(0.012, 0.014, 0.026), hole);
        a = max(hole, ring * 0.8);
    } else if (kind == 7) {
        float g = saturate(1 - length(p) / r);
        a = g * g;
    }
    a *= c.a;
    return float4(rgb * a, a);
}
"""
