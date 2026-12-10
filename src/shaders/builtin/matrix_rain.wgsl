// Digital Rain — Crisp 4K procedural neon glyph matrix streams with mouse illumination.

fn hash11(p_in: f32) -> f32 {
    var p = fract(p_in * 0.1031);
    p = p * (p + 33.33);
    p = p * (p + p);
    return fract(p);
}

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(123.34, 456.21));
    p = p + dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Procedural 5x5 pixel glyph generator (crisp at 4K without any font texture)
fn glyph_mask(local_uv: vec2<f32>, seed: f32) -> f32 {
    let margin = step(0.14, local_uv.x) * step(local_uv.x, 0.86)
        * step(0.10, local_uv.y) * step(local_uv.y, 0.90);
    let sub = floor((local_uv - vec2<f32>(0.14, 0.10)) / vec2<f32>(0.72, 0.80) * 5.0);
    let sub_f = fract((local_uv - vec2<f32>(0.14, 0.10)) / vec2<f32>(0.72, 0.80) * 5.0);

    // Mirror horizontally occasionally for pleasing geometric rune symmetry
    let sym_x = min(sub.x, 4.0 - sub.x);
    let bit = step(0.46, hash21(vec2<f32>(sym_x + seed * 13.7, sub.y + seed * 29.3)));
    let px = smoothstep(0.08, 0.18, sub_f.x) * smoothstep(0.08, 0.18, 1.0 - sub_f.x)
        * smoothstep(0.08, 0.18, sub_f.y) * smoothstep(0.08, 0.18, 1.0 - sub_f.y);
    return margin * bit * px;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    // 4K-friendly column & row density
    let cols = floor(68.0 * aspect);
    let rows = 58.0;

    let grid_uv = vec2<f32>(uv.x * cols, (1.0 - uv.y) * rows);
    let cell = floor(grid_uv);
    let local = fract(grid_uv);

    let col_rnd = hash11(cell.x * 1.37 + 7.1);
    let speed = 5.5 + col_rnd * 9.5;
    let phase = hash11(cell.x * 3.19 + 19.4) * 40.0;
    let stream_len = 14.0 + hash11(cell.x * 5.71) * 26.0;

    // Head position cycles smoothly down the column
    let cycle = rows + stream_len;
    let head = (t * speed + phase) % cycle;
    let dist_from_head = head - cell.y;

    var trail = 0.0;
    var is_head = 0.0;
    if (dist_from_head >= 0.0 && dist_from_head < stream_len) {
        trail = pow(1.0 - dist_from_head / stream_len, 2.2);
        is_head = smoothstep(1.3, 0.0, dist_from_head);
    }

    // Characters subtly mutate over time
    let char_tick = floor(t * (2.0 + col_rnd * 5.0) + hash21(cell) * 17.0);
    let char_seed = hash21(cell + vec2<f32>(char_tick * 0.13, char_tick * 0.29));
    let glyph = glyph_mask(local, char_seed);

    // Subtle cursor spotlight wakes nearby glyphs
    let cursor_dist = length(vec2<f32>((uv.x - mouse_n.x) * aspect, uv.y - mouse_n.y));
    let cursor_boost = exp(-cursor_dist * 5.0) * 0.45;

    let bg = vec3<f32>(0.004, 0.012, 0.008);
    let emerald = vec3<f32>(0.06, 0.92, 0.36);
    let cyan_accent = vec3<f32>(0.08, 0.85, 0.78);
    let head_white = vec3<f32>(0.85, 1.0, 0.92);

    let stream_col = mix(emerald, cyan_accent, cursor_boost * 1.4);
    var col = bg + stream_col * glyph * (trail * 0.95 + cursor_boost * 0.55);
    col = col + head_white * glyph * is_head * 1.15;

    // Subtle ambient glow along bright streams
    col = col + emerald * trail * 0.055;

    // Soft vignette
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.4;
    return vec4<f32>(clamp(col * vig, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
