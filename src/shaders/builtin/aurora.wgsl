// Aurora Borealis — 4K procedural northern lights with parallax starfield and mouse shimmer.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(123.34, 456.21));
    p = p + dot(p, p + 45.32);
    return fract(p.x * p.y);
}

fn noise2d(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let a = hash21(i);
    let b = hash21(i + vec2<f32>(1.0, 0.0));
    let c = hash21(i + vec2<f32>(0.0, 1.0));
    let d = hash21(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn fbm(p_in: vec2<f32>) -> f32 {
    var p = p_in;
    var value = 0.0;
    var amp = 0.5;
    let rot = mat2x2<f32>(0.80, -0.60, 0.60, 0.80);
    for (var i = 0; i < 5; i = i + 1) {
        value = value + amp * noise2d(p);
        p = rot * p * 2.02 + vec2<f32>(17.1, 31.7);
        amp = amp * 0.5;
    }
    return value;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;
    let mouse_offset = (mouse_n - vec2<f32>(0.5, 0.5)) * 0.12;

    // Deep arctic night sky gradient
    let sky_bottom = vec3<f32>(0.015, 0.035, 0.075);
    let sky_top = vec3<f32>(0.005, 0.010, 0.028);
    var col = mix(sky_bottom, sky_top, smoothstep(0.0, 1.0, uv.y));

    // Crisp 4K starfield
    let star_grid = (uv + mouse_offset * 0.15) * vec2<f32>(aspect * 95.0, 95.0);
    let cell = floor(star_grid);
    let local = fract(star_grid) - 0.5;
    let rnd = hash21(cell);
    if (rnd > 0.965) {
        let star_pos = vec2<f32>(hash21(cell + 11.3) - 0.5, hash21(cell + 27.9) - 0.5) * 0.6;
        let dist = length(local - star_pos);
        let twinkle = 0.65 + 0.35 * sin(t * (2.0 + rnd * 4.0) + rnd * 62.0);
        let brightness = smoothstep(0.09, 0.0, dist) * twinkle * smoothstep(0.15, 0.55, uv.y);
        col = col + vec3<f32>(0.78, 0.88, 1.0) * brightness;
    }

    // Layered aurora curtains
    let p = vec2<f32>((uv.x - 0.5) * aspect, uv.y) + mouse_offset;
    var aurora_accum = vec3<f32>(0.0);

    for (var i = 0; i < 4; i = i + 1) {
        let fi = f32(i);
        let wave_x = p.x * (1.25 + fi * 0.35) + t * (0.07 + fi * 0.025);
        let ribbon = sin(wave_x * 2.1 + fbm(vec2<f32>(wave_x * 1.4, t * 0.12 + fi * 2.3)) * 3.8);
        let band_y = 0.42 + fi * 0.09 + ribbon * 0.11;
        let dy = p.y - band_y;

        // Vertical curtain rays stretching upward
        let vertical_fade = exp(-max(dy, 0.0) * 5.2) * smoothstep(-0.08, 0.02, dy);
        let rays = 0.55 + 0.45 * fbm(vec2<f32>(p.x * 7.5 + t * 0.18 + fi * 3.1, p.y * 1.4 - t * 0.08));
        let intensity = vertical_fade * rays * (0.55 - fi * 0.08);

        let green = vec3<f32>(0.08, 0.95, 0.55);
        let teal = vec3<f32>(0.05, 0.65, 0.95);
        let violet = vec3<f32>(0.55, 0.18, 0.88);

        let height_mix = clamp(dy * 3.5, 0.0, 1.0);
        let band_col = mix(mix(green, teal, fi * 0.25), violet, height_mix);
        aurora_accum = aurora_accum + band_col * intensity;
    }

    // Subtle mouse proximity glow
    let cursor_dist = length(vec2<f32>((uv.x - mouse_n.x) * aspect, uv.y - mouse_n.y));
    let cursor_glow = exp(-cursor_dist * 3.8) * 0.12;
    aurora_accum = aurora_accum + vec3<f32>(0.10, 0.75, 0.65) * cursor_glow;

    // Distant mountain silhouette along the bottom edge
    let ridge_h = 0.075
        + 0.045 * noise2d(vec2<f32>(p.x * 2.4 + 4.0, 1.0))
        + 0.020 * noise2d(vec2<f32>(p.x * 7.2 + 9.0, 2.0));
    let mountain_mask = smoothstep(ridge_h - 0.004, ridge_h + 0.004, uv.y);

    col = col + aurora_accum * 0.85;
    let ground_col = vec3<f32>(0.006, 0.012, 0.022) + aurora_accum * 0.08;
    col = mix(ground_col, col, mountain_mask);

    // Gentle filmic tone mapping
    col = col / (vec3<f32>(1.0) + col * 0.55);
    col = pow(clamp(col, vec3<f32>(0.0), vec3<f32>(1.0)), vec3<f32>(0.95));
    return vec4<f32>(col, 1.0);
}
