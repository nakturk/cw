// Bioluminescent Metaballs — Smooth 4K liquid lava orbs with cursor-following orb.

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x * 0.42;
    vec2 mouse_n = u_mouse.zw;

    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);
    vec2 mp = vec2((mouse_n.x - 0.5) * aspect, mouse_n.y - 0.5);

    float field = 0.0;
    vec3 weighted_col = vec3(0.0);

    // 7 floating organic metaballs
    for (int i = 0; i < 7; i = i + 1) {
        float fi = float(i);
        float cx = sin(t * (0.55 + fi * 0.13) + fi * 1.9) * (0.48 * aspect * 0.65);
        float cy = cos(t * (0.48 + fi * 0.11) + fi * 2.7) * 0.34;
        float radius = 0.11 + 0.045 * sin(fi * 3.1 + t * 0.6);

        float d2 = dot(p - vec2(cx, cy), p - vec2(cx, cy));
        float contrib = (radius * radius) / max(d2, 0.0005);
        field = field + contrib;

        vec3 hue = 0.5 + 0.5 * cos(6.28318 * (fi * 0.14 + t * 0.05 + vec3(0.0, 0.33, 0.67)));
        vec3 orb_col = mix(vec3(0.98, 0.25, 0.45), vec3(0.15, 0.72, 1.0), hue.x);
        weighted_col = weighted_col + orb_col * contrib;
    }

    // 8th interactive orb gently tracking the cursor
    float d2_m = dot(p - mp, p - mp);
    float m_contrib = (0.095 * 0.095) / max(d2_m, 0.0006);
    field = field + m_contrib;
    weighted_col = weighted_col + vec3(1.0, 0.75, 0.28) * m_contrib;

    vec3 avg_col = weighted_col / max(field, 0.001);

    // Deep obsidian background
    vec3 bg = mix(vec3(0.015, 0.014, 0.030), vec3(0.038, 0.022, 0.058), uv.y);

    // Smooth glossy threshold + inner rim highlight
    float body = smoothstep(0.92, 1.08, field);
    float rim = smoothstep(0.72, 1.02, field) * (1.0 - smoothstep(1.02, 1.45, field));
    float core_glow = smoothstep(1.35, 3.2, field);
    float ambient_halo = smoothstep(0.25, 0.95, field) * 0.24;

    vec3 col = bg + avg_col * ambient_halo;
    vec3 orb_shaded = avg_col * (0.65 + 0.55 * core_glow) + vec3(1.0, 0.95, 0.92) * rim * 0.45;
    col = mix(col, orb_shaded, body);

    // Subtle vignette
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.3);
    return vec4(col, 1.0);
}
