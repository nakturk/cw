// Holographic Topo Waves — Minimalist ultra-low-GPU 4K contour ribbons with cursor lift.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(123.34, 456.21));
    p = p + dot(p, p + 45.32);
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

fn height_field(p: vec2<f32>, t: f32) -> f32 {
    var h = 0.0;
    h = h + 0.55 * noise2d(p * 1.35 + vec2<f32>(t * 0.14, -t * 0.09));
    h = h + 0.30 * noise2d(p * 2.85 + vec2<f32>(-t * 0.11, t * 0.16) + vec2<f32>(4.2, 1.7));
    h = h + 0.15 * noise2d(p * 5.6 + vec2<f32>(t * 0.08, t * 0.06));
    return h;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p = vec2<f32>(uv.x * aspect, uv.y) * 1.4;
    let mp = vec2<f32>(mouse_n.x * aspect, mouse_n.y) * 1.4;

    // Gentle elevation dome lifted by the cursor
    let cursor_lift = exp(-length(p - mp) * 2.4) * 0.22;
    let h = height_field(p, t) + cursor_lift;

    // Anti-aliased 4K topographic contour lines via screen-space derivatives
    let bands = h * 18.0;
    let dist_to_line = abs(fract(bands - 0.5) - 0.5) / max(fwidth(bands), 0.001);
    let line = 1.0 - smoothstep(0.0, 1.35, dist_to_line);

    // Every 4th contour line is a brighter major index line
    let major_bands = h * 4.5;
    let dist_major = abs(fract(major_bands - 0.5) - 0.5) / max(fwidth(major_bands), 0.001);
    let major_line = 1.0 - smoothstep(0.0, 1.8, dist_major);

    // Sleek dark slate canvas (ideal for crisp desktop icon readability)
    let bg = mix(vec3<f32>(0.018, 0.022, 0.036), vec3<f32>(0.032, 0.038, 0.062), uv.y);

    // Holographic teal-to-violet contour tint
    let tint = mix(
        vec3<f32>(0.06, 0.78, 0.88),
        vec3<f32>(0.68, 0.30, 0.98),
        clamp(h * 1.15 - 0.15, 0.0, 1.0)
    );

    var col = bg + tint * line * 0.38;
    col = col + mix(tint, vec3<f32>(0.90, 0.96, 1.0), 0.45) * major_line * 0.65;
    col = col + tint * cursor_lift * 0.55;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    return vec4<f32>(clamp(col * vig, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
