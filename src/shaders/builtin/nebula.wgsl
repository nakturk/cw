// Deep Cosmic Nebula — 4K domain-warped FBM nebula with interactive gravity drift.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(234.34, 435.345));
    p = p + dot(p, p + 34.23);
    return fract(p.x * p.y);
}

fn noise2d(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
        u.y
    );
}

fn fbm(p_in: vec2<f32>) -> f32 {
    var p = p_in;
    var val = 0.0;
    var amp = 0.5;
    let m = mat2x2<f32>(0.8, 0.6, -0.6, 0.8);
    for (var i = 0; i < 6; i = i + 1) {
        val = val + amp * noise2d(p);
        p = m * p * 2.04 + vec2<f32>(5.2, 1.3);
        amp = amp * 0.5;
    }
    return val;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x * 0.14;
    let mouse_n = u.mouse.zw;

    var p = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.2;
    let mouse_p = vec2<f32>((mouse_n.x - 0.5) * aspect, mouse_n.y - 0.5) * 2.2;

    // Subtle swirl around cursor position
    let to_mouse = p - mouse_p;
    let dist_m = length(to_mouse);
    let swirl = exp(-dist_m * 2.0) * 0.35;
    let cs = cos(swirl);
    let sn = sin(swirl);
    p = mouse_p + mat2x2<f32>(cs, -sn, sn, cs) * to_mouse;

    // Two-stage domain warping for rich cosmic dust filaments
    let q = vec2<f32>(
        fbm(p + vec2<f32>(t * 0.4, -t * 0.2)),
        fbm(p + vec2<f32>(5.2, 1.3) + vec2<f32>(-t * 0.3, t * 0.25))
    );
    let r = vec2<f32>(
        fbm(p + 3.2 * q + vec2<f32>(1.7, 9.2) + t * 0.2),
        fbm(p + 3.2 * q + vec2<f32>(8.3, 2.8) - t * 0.18)
    );
    let density = fbm(p + 2.6 * r);

    // Rich deep-space color palette
    let void_col = vec3<f32>(0.012, 0.010, 0.032);
    let indigo = vec3<f32>(0.10, 0.14, 0.45);
    let magenta = vec3<f32>(0.68, 0.12, 0.52);
    let cyan = vec3<f32>(0.08, 0.72, 0.85);
    let gold = vec3<f32>(0.98, 0.72, 0.35);

    var col = mix(void_col, indigo, smoothstep(0.18, 0.65, density));
    col = mix(col, magenta, smoothstep(0.35, 0.82, length(q) * 0.75));
    col = mix(col, cyan, smoothstep(0.45, 0.90, r.x));
    col = col + gold * pow(max(density * r.y, 0.0), 3.2) * 0.9;

    // Crisp layered stars
    let star_uv = vec2<f32>(uv.x * aspect, uv.y) * 110.0;
    let s_cell = floor(star_uv);
    let s_local = fract(star_uv) - 0.5;
    let s_rnd = hash21(s_cell);
    if (s_rnd > 0.968) {
        let d = length(s_local);
        let twinkle = 0.6 + 0.4 * sin(u.time.x * 2.5 + s_rnd * 50.0);
        let star = smoothstep(0.12, 0.0, d) * twinkle;
        col = col + vec3<f32>(0.9, 0.94, 1.0) * star;
    }

    // Soft radial vignette
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.55;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.4);
    return vec4<f32>(col, 1.0);
}
