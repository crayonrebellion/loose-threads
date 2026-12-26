// The cloth, the threads, the buttons, and the needles.

struct Uniforms {
    viewport: vec2f, origin: vec2f,
    scale: f32, time: f32, wrap: f32, dark: f32,
    world: vec2f, pad: vec2f,
    lights: array<vec4f, 6>,
};

@group(0) @binding(0) var<uniform> u: Uniforms;
@group(0) @binding(1) var icons: texture_2d<f32>;
@group(0) @binding(2) var smooth_sampler: sampler;

fn hash(point: vec2f) -> f32 {
    var p = fract(point * vec2f(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

fn noise(p: vec2f) -> f32 {
    let i = floor(p);
    var f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2f(1.0, 0.0)), f.x), mix(hash(i + vec2f(0.0, 1.0)), hash(i + vec2f(1.0, 1.0)), f.x), f.y);
}

@vertex fn full_vertex(@builtin(vertex_index) id: u32) -> @builtin(position) vec4f {
    let p = vec2f(f32((id << 1u) & 2u), f32(id & 2u));
    return vec4f(p * 2.0 - 1.0, 0.0, 1.0);
}

@fragment fn cloth_fragment(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let w = (position.xy - u.origin) / u.scale;
    let c = clamp(w, vec2f(0.0), u.world);
    let outside = length(w - c);
    let in_hem = outside > 0.0;

    // The twill weave: pale weft flecks on a dark warp, in diagonal rows.
    let px = 1.0 / u.scale;
    let detail = saturate(1.6 - px * 0.9);
    let q = w / 3.1;
    let row = floor(q.y);
    let fleck = fract((q.x + row) / 3.0);
    var weave = smoothstep(0.0, 0.18, fleck) * (1.0 - smoothstep(0.30, 0.48, fleck));
    weave *= 0.55 + 0.45 * sin(fract(q.y) * 3.14159);
    let slub = noise(vec2f(w.x * 0.02, w.y * 0.55)) * 0.6 + noise(vec2f(w.x * 0.5, w.y * 0.018)) * 0.4;
    let cloud = noise(w * 0.004) * 0.6 + noise(w * 0.011 + 9.0) * 0.4;

    let warp = vec3f(0.052, 0.082, 0.155);
    let weft = vec3f(0.155, 0.215, 0.335);
    var col = mix(warp, weft, weave * detail * (0.32 + 0.4 * slub) + 0.09 * slub);
    col *= 0.82 + 0.36 * cloud;

    let centered = (w / u.world - 0.5) * vec2f(1.0, 0.85);
    col *= 1.12 - 0.75 * dot(centered, centered);

    // The hem: a folded band around the arena with one line of topstitch.
    let hem = 20.0;
    if in_hem {
        let band = col * 1.55 + vec3f(0.012, 0.016, 0.03);
        col = mix(band, vec3f(0.030, 0.034, 0.055) * (0.8 + 0.5 * cloud), smoothstep(hem, hem + px * 1.5, outside));
        col *= 1.0 - 0.55 * exp(-max(outside - hem, 0.0) / 10.0) * step(hem, outside);
    } else {
        let e = min(w, u.world - w);
        col *= 1.0 - 0.6 * exp(-min(e.x, e.y) / 7.0);
    }
    let away = abs(w - c);
    let is_corner = away.x > 0.0 && away.y > 0.0;
    if in_hem && !is_corner {
        let middle = abs(outside - hem * 0.5);
        let along = select(w.x, w.y, away.x > away.y);
        let dash = abs(fract((along + u.wrap * u.time * 46.0) / 19.0) - 0.5) * 19.0;
        let stitch = max(middle - 1.5, dash - 6.2);
        let ochre = mix(vec3f(0.86, 0.60, 0.26), vec3f(0.45, 0.90, 0.82), u.wrap);
        col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 2.6, stitch));
        col = mix(col, ochre * (0.86 + 0.25 * cos(middle * 1.6)), 1.0 - smoothstep(-px * 0.5, px * 0.8, stitch));
    }
    return vec4f(col, 1.0);
}

// The lamp goes out, and each needle keeps a small light.
@fragment fn lamp_fragment(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let w = (position.xy - u.origin) / u.scale;
    var light = 0.0;
    for (var i = 0; i < 6; i++) {
        let lamp = u.lights[i];
        light = max(light, (1.0 - smoothstep(60.0, 185.0, distance(w, lamp.xy))) * lamp.z);
    }
    return vec4f(0.008, 0.010, 0.022, 1.0) * (u.dark * 0.975 * (1.0 - light));
}

struct Sprite {
    @location(0) a: vec2f, @location(1) b: vec2f, @location(2) color: vec4f,
    @location(3) radius: f32, @location(4) kind: f32, @location(5) p0: f32, @location(6) p1: f32,
};

struct SpriteOut {
    @builtin(position) position: vec4f,
    @location(0) local: vec2f,
    @location(1) @interpolate(flat, either) color: vec4f,
    // The length, the radius, the kind, and the first extra value.
    @location(2) @interpolate(flat, either) shape: vec4f,
    @location(3) @interpolate(flat, either) p1: f32,
};

@vertex fn sprite_vertex(@builtin(vertex_index) id: u32, s: Sprite) -> SpriteOut {
    let d = s.b - s.a;
    let len = length(d);
    let dir = select(vec2f(1.0, 0.0), d / max(len, 1e-4), len > 1e-4);
    let n = vec2f(-dir.y, dir.x);
    var pad = 1.5 / u.scale;
    if s.kind == 2.0 { pad += s.radius * 0.45; }
    let corner = vec2f(f32(id & 1u), f32(id >> 1u));
    let x = mix(-s.radius - pad, len + s.radius + pad, corner.x);
    let y = mix(-s.radius - pad, s.radius + pad, corner.y);
    let screen = (s.a + dir * x + n * y) * u.scale + u.origin;
    let ndc = screen / u.viewport * 2.0 - 1.0;
    var o: SpriteOut;
    o.position = vec4f(ndc.x, -ndc.y, 0.0, 1.0);
    o.local = vec2f(x, y);
    o.color = s.color;
    o.shape = vec4f(len, s.radius, s.kind, s.p0);
    o.p1 = s.p1;
    return o;
}

fn cover(d: f32, px: f32) -> f32 { return 1.0 - smoothstep(-px * 0.6, px * 0.6, d); }

// The three button outlines. The outline tells who feels the effect.
fn button_shape(p: vec2f, r: f32, audience: f32) -> f32 {
    if audience < 0.5 { return length(p) - r; }
    if audience < 1.5 { return length(p) - r * (0.95 + 0.075 * cos(atan2(p.y, p.x) * 10.0)); }
    let q = abs(p) - r * 0.52;
    return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r * 0.42;
}

@fragment fn sprite_fragment(in: SpriteOut) -> @location(0) vec4f {
    let len = in.shape.x;
    let r = in.shape.y;
    let kind = i32(in.shape.z + 0.5);
    let p0 = in.shape.w;
    let px = 1.0 / u.scale;
    let p = in.local;
    let q = vec2f(p.x - clamp(p.x, 0.0, len), p.y);
    let d = length(q) - r;
    let c = in.color;
    var rgb = c.rgb;
    var a = 0.0;

    if kind == 0 {
        // Thread: a round profile with a visible twist of the plies.
        a = cover(d, px);
        let side = clamp(p.y / r, -1.0, 1.0);
        let profile = sqrt(max(0.0, 1.0 - side * side));
        let twist = fract((p0 + p.x) / (r * 1.9) + side * 0.42);
        let ply = smoothstep(0.0, 0.30, twist) * (1.0 - smoothstep(0.62, 1.0, twist));
        let fine = saturate(r / px * 0.4 - 0.5);
        rgb *= 0.50 + 0.52 * profile + mix(0.12, 0.30 * ply - 0.08, fine);
        rgb += 0.10 * pow(profile, 6.0) * mix(0.5, ply, fine);
    } else if kind == 1 {
        a = cover(d, px);
    } else if kind == 2 {
        let s = button_shape(p, r, in.p1);
        let shadow = 1.0 - smoothstep(-r * 0.12, r * 0.34, button_shape(p - vec2f(r * 0.08, r * 0.16), r, in.p1));
        let body = cover(s, px);
        let rim = smoothstep(-r * 0.30, -r * 0.16, s);
        let lit = dot(normalize(p + 1e-4), normalize(vec2f(-0.6, -0.8)));
        rgb *= mix(0.80, 1.0 + 0.24 * lit, rim);
        rgb *= 1.0 - 0.35 * exp(-abs(s + r * 0.23) / (r * 0.05)) * saturate(0.4 + lit);
        let uv = p / (r * 1.30) + 0.5;
        if all(uv > vec2f(0.0)) && all(uv < vec2f(1.0)) {
            let number = i32(p0 + 0.5);
            let cell = vec2f(f32(number % 4), f32(number / 4));
            // One cell has 256 pixels. The level gives about one pixel of the icon for each pixel of the screen.
            let level = log2(max(256.0 / (r * 1.30) * px, 1.0));
            let icon = textureSampleLevel(icons, smooth_sampler, (cell + clamp(uv, vec2f(0.02), vec2f(0.98))) / 4.0, level).r;
            rgb = mix(rgb, c.rgb * 0.13, icon * 0.94);
        }
        a = body + (1.0 - body) * shadow * 0.55;
        rgb *= body / max(a, 1e-4);
    } else if kind == 3 {
        // Needle: a steel shaft that ends in a point at b, with a collar of thread at the eye.
        let t = saturate(p.x / max(len, 0.01));
        let taper = r * mix(1.0, 0.18, smoothstep(0.25, 1.0, t));
        a = cover(length(q) - taper, px);
        let side = p.y / max(taper, 0.01);
        let steel = mix(vec3f(0.52, 0.56, 0.63), vec3f(1.0, 1.0, 0.98), saturate(0.55 - side * 0.55));
        rgb = select(steel, c.rgb * (1.05 - 0.35 * abs(side)), t < 0.24);
    } else if kind == 5 {
        a = cover(abs(length(p) - (r - p0)) - p0, px);
    } else if kind == 6 {
        // Tear: a ragged hole in the cloth with frayed pale edges.
        let angle = atan2(p.y, p.x);
        let edge = r * (0.52 + 0.30 * noise(vec2f(angle * 2.2 + p0 * 17.0, p0 * 31.0)) + 0.12 * sin(angle * 3.0 + p0 * 6.0));
        let l = length(p);
        let fray = step(0.52, noise(vec2f(angle * 13.0 + p0 * 5.0, 3.0)));
        let hole = cover(l - edge * 0.72, px * 1.5);
        let ring = cover(l - edge * (0.86 + 0.42 * fray), px * 1.5);
        rgb = mix(vec3f(0.42, 0.50, 0.64), vec3f(0.012, 0.014, 0.026), hole);
        a = max(hole, ring * 0.8);
    } else if kind == 7 {
        let g = saturate(1.0 - length(p) / r);
        a = g * g;
    }
    a *= c.a;
    return vec4f(rgb * a, a);
}
