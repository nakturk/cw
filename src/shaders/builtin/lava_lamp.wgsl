// Bioluminescent Metaballs — Smooth 4K liquid lava orbs with cursor-following orb.

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x * 0.42;
    let mouse_n = u.mouse.zw;

    let p = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5);
    let mp = vec2<f32>((mouse_n.x - 0.5) * aspect, mouse_n.y - 0.5);

    var field = 0.0;
    var weighted_col = vec3<f32>(0.0);

    // 7 floating organic metaballs
    for (var i = 0; i < 7; i = i + 1) {
        let fi = f32(i);
        let cx = sin(t * (0.55 + fi * 0.13) + fi * 1.9) * (0.48 * aspect * 0.65);
        let cy = cos(t * (0.48 + fi * 0.11) + fi * 2.7) * 0.34;
        let radius = 0.11 + 0.045 * sin(fi * 3.1 + t * 0.6);

        let d2 = dot(p - vec2<f32>(cx, cy), p - vec2<f32>(cx, cy));
        let contrib = (radius * radius) / max(d2, 0.0005);
        field = field + contrib;

        let hue = 0.5 + 0.5 * cos(6.28318 * (fi * 0.14 + t * 0.05 + vec3<f32>(0.0, 0.33, 0.67)));
        let orb_col = mix(vec3<f32>(0.98, 0.25, 0.45), vec3<f32>(0.15, 0.72, 1.0), hue.x);
        weighted_col = weighted_col + orb_col * contrib;
    }

    // 8th interactive orb gently tracking the cursor
    let d2_m = dot(p - mp, p - mp);
    let m_contrib = (0.095 * 0.095) / max(d2_m, 0.0006);
    field = field + m_contrib;
    weighted_col = weighted_col + vec3<f32>(1.0, 0.75, 0.28) * m_contrib;

    let avg_col = weighted_col / max(field, 0.001);

    // Deep obsidian background
    let bg = mix(vec3<f32>(0.015, 0.014, 0.030), vec3<f32>(0.038, 0.022, 0.058), uv.y);

    // Smooth glossy threshold + inner rim highlight
    let body = smoothstep(0.92, 1.08, field);
    let rim = smoothstep(0.72, 1.02, field) * (1.0 - smoothstep(1.02, 1.45, field));
    let core_glow = smoothstep(1.35, 3.2, field);
    let ambient_halo = smoothstep(0.25, 0.95, field) * 0.24;

    var col = bg + avg_col * ambient_halo;
    let orb_shaded = avg_col * (0.65 + 0.55 * core_glow) + vec3<f32>(1.0, 0.95, 0.92) * rim * 0.45;
    col = mix(col, orb_shaded, body);

    // Subtle vignette
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.3);
    return vec4<f32>(col, 1.0);
}
