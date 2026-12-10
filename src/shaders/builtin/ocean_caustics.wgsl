// Deep Ocean Caustics — 4K shimmering underwater sunlight caustics with mouse ripples.

fn caustic_pattern(uv_in: vec2<f32>, t: f32) -> f32 {
    var p = (uv_in % vec2<f32>(6.2831853, 6.2831853)) - vec2<f32>(250.0, 250.0);
    var i = p;
    var c = 1.0;
    let inten = 0.005;

    for (var n = 0; n < 5; n = n + 1) {
        let tn = t * (1.0 - (3.5 / f32(n + 1)));
        i = p + vec2<f32>(
            cos(tn - i.x) + sin(tn + i.y),
            sin(tn - i.y) + cos(tn + i.x)
        );
        let denom = vec2<f32>(
            p.x / (sin(i.x + tn) / inten),
            p.y / (cos(i.y + tn) / inten)
        );
        c = c + 1.0 / max(length(denom), 0.001);
    }

    c = c / 5.0;
    c = 1.17 - pow(c, 1.4);
    return pow(abs(c), 8.0);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x * 0.45 + 23.0;
    let mouse_n = u.mouse.zw;

    var p = vec2<f32>(uv.x * aspect, uv.y);
    let mp = vec2<f32>(mouse_n.x * aspect, mouse_n.y);

    // Subtle concentric water ripple around cursor
    let d_mouse = length(p - mp);
    let ripple = sin(d_mouse * 18.0 - u.time.x * 4.5) * exp(-d_mouse * 3.5) * 0.02;
    p = p + normalize(p - mp + vec2<f32>(0.0001, 0.0001)) * ripple;

    // Two overlapping caustic layers for depth
    let c1 = caustic_pattern(p * 3.2 + vec2<f32>(t * 0.05, 0.0), t);
    let c2 = caustic_pattern(p * 4.7 - vec2<f32>(0.0, t * 0.04) + vec2<f32>(2.1, 1.7), t * 0.85);
    let caustics = clamp(c1 * 0.7 + c2 * 0.45, 0.0, 1.4);

    // Deep abyss to sunlit turquoise gradient
    let deep = vec3<f32>(0.008, 0.045, 0.11);
    let mid = vec3<f32>(0.015, 0.16, 0.28);
    let shallow = vec3<f32>(0.04, 0.34, 0.48);

    var col = mix(deep, mid, smoothstep(0.0, 0.65, uv.y));
    col = mix(col, shallow, smoothstep(0.55, 1.0, uv.y));

    // Sun rays filtering down from surface
    let ray_angle = (uv.x - 0.5) * aspect - (1.0 - uv.y) * 0.35;
    let rays = pow(0.5 + 0.5 * sin(ray_angle * 9.0 + u.time.x * 0.4), 4.0) * smoothstep(0.1, 1.0, uv.y);
    col = col + vec3<f32>(0.08, 0.32, 0.42) * rays * 0.35;

    // Add shimmering caustic highlights
    col = col + vec3<f32>(0.32, 0.86, 0.96) * caustics * (0.45 + 0.55 * uv.y);

    // Soft vignette
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.35);
    return vec4<f32>(col, 1.0);
}
