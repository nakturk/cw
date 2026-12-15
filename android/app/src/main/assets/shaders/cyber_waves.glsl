// Holographic Topo Waves — Minimalist ultra-low-GPU 4K contour ribbons with cursor lift.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(123.34, 456.21));
    p = p + dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise2d(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
        mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float height_field(vec2 p, float t) {
    float h = 0.0;
    h = h + 0.55 * noise2d(p * 1.35 + vec2(t * 0.14, -t * 0.09));
    h = h + 0.30 * noise2d(p * 2.85 + vec2(-t * 0.11, t * 0.16) + vec2(4.2, 1.7));
    h = h + 0.15 * noise2d(p * 5.6 + vec2(t * 0.08, t * 0.06));
    return h;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p = vec2(uv.x * aspect, uv.y) * 1.4;
    vec2 mp = vec2(mouse_n.x * aspect, mouse_n.y) * 1.4;

    // Gentle elevation dome lifted by the cursor
    float cursor_lift = exp(-length(p - mp) * 2.4) * 0.22;
    float h = height_field(p, t) + cursor_lift;

    // Anti-aliased 4K topographic contour lines via screen-space derivatives
    float bands = h * 18.0;
    float dist_to_line = abs(fract(bands - 0.5) - 0.5) / max(fwidth(bands), 0.001);
    float line = 1.0 - smoothstep(0.0, 1.35, dist_to_line);

    // Every 4th contour line is a brighter major index line
    float major_bands = h * 4.5;
    float dist_major = abs(fract(major_bands - 0.5) - 0.5) / max(fwidth(major_bands), 0.001);
    float major_line = 1.0 - smoothstep(0.0, 1.8, dist_major);

    // Sleek dark slate canvas (ideal for crisp desktop icon readability)
    vec3 bg = mix(vec3(0.018, 0.022, 0.036), vec3(0.032, 0.038, 0.062), uv.y);

    // Holographic teal-to-violet contour tint
    vec3 tint = mix(
        vec3(0.06, 0.78, 0.88),
        vec3(0.68, 0.30, 0.98),
        clamp(h * 1.15 - 0.15, 0.0, 1.0)
    );

    vec3 col = bg + tint * line * 0.38;
    col = col + mix(tint, vec3(0.90, 0.96, 1.0), 0.45) * major_line * 0.65;
    col = col + tint * cursor_lift * 0.55;

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    return vec4(clamp(col * vig, vec3(0.0), vec3(1.0)), 1.0);
}
