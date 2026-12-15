// Digital Rain — Crisp 4K procedural neon glyph matrix streams with mouse illumination.

float hash11(float p_in) {
    float p = fract(p_in * 0.1031);
    p = p * (p + 33.33);
    p = p * (p + p);
    return fract(p);
}

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(123.34, 456.21));
    p = p + dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Procedural 5x5 pixel glyph generator (crisp at 4K without any font texture)
float glyph_mask(vec2 local_uv, float seed) {
    float margin = step(0.14, local_uv.x) * step(local_uv.x, 0.86)
        * step(0.10, local_uv.y) * step(local_uv.y, 0.90);
    vec2 sub = floor((local_uv - vec2(0.14, 0.10)) / vec2(0.72, 0.80) * 5.0);
    vec2 sub_f = fract((local_uv - vec2(0.14, 0.10)) / vec2(0.72, 0.80) * 5.0);

    // Mirror horizontally occasionally for pleasing geometric rune symmetry
    float sym_x = min(sub.x, 4.0 - sub.x);
    float bit = step(0.46, hash21(vec2(sym_x + seed * 13.7, sub.y + seed * 29.3)));
    float px = smoothstep(0.08, 0.18, sub_f.x) * smoothstep(0.08, 0.18, 1.0 - sub_f.x)
        * smoothstep(0.08, 0.18, sub_f.y) * smoothstep(0.08, 0.18, 1.0 - sub_f.y);
    return margin * bit * px;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    // 4K-friendly column & row density
    float cols = floor(68.0 * aspect);
    float rows = 58.0;

    vec2 grid_uv = vec2(uv.x * cols, (1.0 - uv.y) * rows);
    vec2 cell = floor(grid_uv);
    vec2 local = fract(grid_uv);

    float col_rnd = hash11(cell.x * 1.37 + 7.1);
    float speed = 5.5 + col_rnd * 9.5;
    float phase = hash11(cell.x * 3.19 + 19.4) * 40.0;
    float stream_len = 14.0 + hash11(cell.x * 5.71) * 26.0;

    // Head position cycles smoothly down the column
    float cycle = rows + stream_len;
    float head = mod(t * speed + phase, cycle);
    float dist_from_head = head - cell.y;

    float trail = 0.0;
    float is_head = 0.0;
    if (dist_from_head >= 0.0 && dist_from_head < stream_len) {
        trail = pow(1.0 - dist_from_head / stream_len, 2.2);
        is_head = smoothstep(1.3, 0.0, dist_from_head);
    }

    // Characters subtly mutate over time
    float char_tick = floor(t * (2.0 + col_rnd * 5.0) + hash21(cell) * 17.0);
    float char_seed = hash21(cell + vec2(char_tick * 0.13, char_tick * 0.29));
    float glyph = glyph_mask(local, char_seed);

    // Subtle cursor spotlight wakes nearby glyphs
    float cursor_dist = length(vec2((uv.x - mouse_n.x) * aspect, uv.y - mouse_n.y));
    float cursor_boost = exp(-cursor_dist * 5.0) * 0.45;

    vec3 bg = vec3(0.004, 0.012, 0.008);
    vec3 emerald = vec3(0.06, 0.92, 0.36);
    vec3 cyan_accent = vec3(0.08, 0.85, 0.78);
    vec3 head_white = vec3(0.85, 1.0, 0.92);

    vec3 stream_col = mix(emerald, cyan_accent, cursor_boost * 1.4);
    vec3 col = bg + stream_col * glyph * (trail * 0.95 + cursor_boost * 0.55);
    col = col + head_white * glyph * is_head * 1.15;

    // Subtle ambient glow along bright streams
    col = col + emerald * trail * 0.055;

    // Soft vignette
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.4;
    return vec4(clamp(col * vig, vec3(0.0), vec3(1.0)), 1.0);
}
