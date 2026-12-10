// Liquid Silk Plasma — Ultra-lightweight, silky-smooth 4K iridescent waves.

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x * 0.45;
    let mouse_n = u.mouse.zw;

    var p = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.6;
    let mp = vec2<f32>((mouse_n.x - 0.5) * aspect, mouse_n.y - 0.5) * 2.6;

    // Gentle cursor ripple wave
    let d_mouse = length(p - mp);
    p = p + normalize(p - mp + vec2<f32>(0.0001, 0.0001)) * sin(d_mouse * 6.0 - t * 3.0) * exp(-d_mouse * 1.6) * 0.14;

    // Iterative sinusoidal silk fold (very fast on GPU even at native 4K 120fps)
    for (var i = 1; i <= 5; i = i + 1) {
        let fi = f32(i);
        p.x = p.x + 0.36 / fi * sin(fi * 1.9 * p.y + t * 0.8 + fi * 1.1);
        p.y = p.y + 0.36 / fi * cos(fi * 1.8 * p.x - t * 0.7 + fi * 2.3);
    }

    let wave = sin(p.x + p.y);
    let ridge = 0.5 + 0.5 * cos(p.x * 1.4 - p.y * 1.2 + t * 0.4);

    // Smooth iridescent cosine palette
    let a = vec3<f32>(0.10, 0.12, 0.22);
    let b = vec3<f32>(0.36, 0.30, 0.44);
    let c = vec3<f32>(1.0, 0.85, 0.95);
    let d = vec3<f32>(0.05, 0.28, 0.55);

    var col = a + b * cos(6.28318 * (c * (wave * 0.35 + ridge * 0.45) + d));
    // Subtle specular silk highlight
    let sheen = pow(clamp(0.5 + 0.5 * sin(p.x * 2.4 + p.y * 1.7), 0.0, 1.0), 5.0);
    col = col + vec3<f32>(0.30, 0.65, 0.95) * sheen * 0.35;

    // Soft vignette for desktop icon readability
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    return vec4<f32>(clamp(col * vig, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
