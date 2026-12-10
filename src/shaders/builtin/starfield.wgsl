// Starfield Drift — Deep 4K multi-layer parallax starfield with cursor steering.

fn hash22(p_in: vec2<f32>) -> vec2<f32> {
    var p = vec3<f32>(p_in.x, p_in.y, p_in.x) * vec3<f32>(0.1031, 0.1030, 0.0973);
    p = p + dot(p, p.yzx + 33.33);
    return fract((p.xx + p.yz) * p.zy);
}

fn star_layer(uv: vec2<f32>, t: f32) -> vec3<f32> {
    let gv = fract(uv) - 0.5;
    let id = floor(uv);
    var col = vec3<f32>(0.0);

    for (var y = -1; y <= 1; y = y + 1) {
        for (var x = -1; x <= 1; x = x + 1) {
            let offs = vec2<f32>(f32(x), f32(y));
            let rnd = hash22(id + offs);
            let size = fract(rnd.x * 345.32);
            let pos = offs + rnd - 0.5;
            let d = length(gv - pos);

            let twinkle = 0.7 + 0.3 * sin(t * (1.8 + rnd.y * 3.0) + rnd.x * 62.83);
            let core = 0.008 * size / max(d * d, 0.0006);
            let star = core * smoothstep(0.65, 0.05, d) * twinkle;

            let tint = mix(
                vec3<f32>(0.65, 0.80, 1.0),
                vec3<f32>(1.0, 0.85, 0.68),
                rnd.y
            );
            col = col + tint * star * 0.35;
        }
    }
    return col;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x * 0.25;
    let mouse_n = u.mouse.zw;

    let steer = (mouse_n - vec2<f32>(0.5, 0.5)) * 0.55;
    let p = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5);

    // Subtle deep-space background gradient
    var col = mix(vec3<f32>(0.006, 0.008, 0.022), vec3<f32>(0.018, 0.014, 0.042), uv.y);

    // 5 depth-sorted starfield layers flying forward
    for (var i = 0; i < 5; i = i + 1) {
        let fi = f32(i) / 5.0;
        let depth = fract(fi + t * 0.35);
        let scale = mix(14.0, 1.4, depth);
        let fade = depth * smoothstep(1.0, 0.82, depth);
        let layer_uv = (p - steer * (1.0 - depth)) * scale + vec2<f32>(fi * 17.3, fi * 29.1);
        col = col + star_layer(layer_uv, u.time.x) * fade;
    }

    col = col / (vec3<f32>(1.0) + col * 0.5);
    return vec4<f32>(col, 1.0);
}
