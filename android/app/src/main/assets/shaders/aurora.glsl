// Aurora Borealis — 4K procedural northern lights with parallax starfield and mouse shimmer.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(123.34, 456.21));
    p = p + dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise2d(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p_in) {
    vec2 p = p_in;
    float value = 0.0;
    float amp = 0.5;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 5; i = i + 1) {
        value = value + amp * noise2d(p);
        p = rot * p * 2.02 + vec2(17.1, 31.7);
        amp = amp * 0.5;
    }
    return value;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;
    vec2 mouse_offset = (mouse_n - vec2(0.5, 0.5)) * 0.12;

    // Deep arctic night sky gradient
    vec3 sky_bottom = vec3(0.015, 0.035, 0.075);
    vec3 sky_top = vec3(0.005, 0.010, 0.028);
    vec3 col = mix(sky_bottom, sky_top, smoothstep(0.0, 1.0, uv.y));

    // Crisp 4K starfield
    vec2 star_grid = (uv + mouse_offset * 0.15) * vec2(aspect * 95.0, 95.0);
    vec2 cell = floor(star_grid);
    vec2 local = fract(star_grid) - 0.5;
    float rnd = hash21(cell);
    if (rnd > 0.965) {
        vec2 star_pos = vec2(hash21(cell + 11.3) - 0.5, hash21(cell + 27.9) - 0.5) * 0.6;
        float dist = length(local - star_pos);
        float twinkle = 0.65 + 0.35 * sin(t * (2.0 + rnd * 4.0) + rnd * 62.0);
        float brightness = smoothstep(0.09, 0.0, dist) * twinkle * smoothstep(0.15, 0.55, uv.y);
        col = col + vec3(0.78, 0.88, 1.0) * brightness;
    }

    // Layered aurora curtains
    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y) + mouse_offset;
    vec3 aurora_accum = vec3(0.0);

    for (int i = 0; i < 4; i = i + 1) {
        float fi = float(i);
        float wave_x = p.x * (1.25 + fi * 0.35) + t * (0.07 + fi * 0.025);
        float ribbon = sin(wave_x * 2.1 + fbm(vec2(wave_x * 1.4, t * 0.12 + fi * 2.3)) * 3.8);
        float band_y = 0.42 + fi * 0.09 + ribbon * 0.11;
        float dy = p.y - band_y;

        // Vertical curtain rays stretching upward
        float vertical_fade = exp(-max(dy, 0.0) * 5.2) * smoothstep(-0.08, 0.02, dy);
        float rays = 0.55 + 0.45 * fbm(vec2(p.x * 7.5 + t * 0.18 + fi * 3.1, p.y * 1.4 - t * 0.08));
        float intensity = vertical_fade * rays * (0.55 - fi * 0.08);

        vec3 green = vec3(0.08, 0.95, 0.55);
        vec3 teal = vec3(0.05, 0.65, 0.95);
        vec3 violet = vec3(0.55, 0.18, 0.88);

        float height_mix = clamp(dy * 3.5, 0.0, 1.0);
        vec3 band_col = mix(mix(green, teal, fi * 0.25), violet, height_mix);
        aurora_accum = aurora_accum + band_col * intensity;
    }

    // Subtle mouse proximity glow
    float cursor_dist = length(vec2((uv.x - mouse_n.x) * aspect, uv.y - mouse_n.y));
    float cursor_glow = exp(-cursor_dist * 3.8) * 0.12;
    aurora_accum = aurora_accum + vec3(0.10, 0.75, 0.65) * cursor_glow;

    // Distant mountain silhouette along the bottom edge
    float ridge_h = 0.075
        + 0.045 * noise2d(vec2(p.x * 2.4 + 4.0, 1.0))
        + 0.020 * noise2d(vec2(p.x * 7.2 + 9.0, 2.0));
    float mountain_mask = smoothstep(ridge_h - 0.004, ridge_h + 0.004, uv.y);

    col = col + aurora_accum * 0.85;
    vec3 ground_col = vec3(0.006, 0.012, 0.022) + aurora_accum * 0.08;
    col = mix(ground_col, col, mountain_mask);

    // Gentle filmic tone mapping
    col = col / (vec3(1.0) + col * 0.55);
    col = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(0.95));
    return vec4(col, 1.0);
}
