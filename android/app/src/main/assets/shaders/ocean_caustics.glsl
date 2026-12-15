// Deep Ocean Caustics — 4K shimmering underwater sunlight caustics with mouse ripples.

float caustic_pattern(vec2 uv_in, float t) {
    vec2 p = mod(uv_in, vec2(6.2831853, 6.2831853)) - vec2(250.0, 250.0);
    vec2 i = p;
    float c = 1.0;
    float inten = 0.005;

    for (int n = 0; n < 5; n = n + 1) {
        float tn = t * (1.0 - (3.5 / float(n + 1)));
        i = p + vec2(
            cos(tn - i.x) + sin(tn + i.y),
            sin(tn - i.y) + cos(tn + i.x)
        );
        vec2 denom = vec2(
            p.x / (sin(i.x + tn) / inten),
            p.y / (cos(i.y + tn) / inten)
        );
        c = c + 1.0 / max(length(denom), 0.001);
    }

    c = c / 5.0;
    c = 1.17 - pow(c, 1.4);
    return pow(abs(c), 8.0);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x * 0.45 + 23.0;
    vec2 mouse_n = u_mouse.zw;

    vec2 p = vec2(uv.x * aspect, uv.y);
    vec2 mp = vec2(mouse_n.x * aspect, mouse_n.y);

    // Subtle concentric water ripple around cursor
    float d_mouse = length(p - mp);
    float ripple = sin(d_mouse * 18.0 - u_time.x * 4.5) * exp(-d_mouse * 3.5) * 0.02;
    p = p + normalize(p - mp + vec2(0.0001, 0.0001)) * ripple;

    // Two overlapping caustic layers for depth
    float c1 = caustic_pattern(p * 3.2 + vec2(t * 0.05, 0.0), t);
    float c2 = caustic_pattern(p * 4.7 - vec2(0.0, t * 0.04) + vec2(2.1, 1.7), t * 0.85);
    float caustics = clamp(c1 * 0.7 + c2 * 0.45, 0.0, 1.4);

    // Deep abyss to sunlit turquoise gradient
    vec3 deep = vec3(0.008, 0.045, 0.11);
    vec3 mid = vec3(0.015, 0.16, 0.28);
    vec3 shallow = vec3(0.04, 0.34, 0.48);

    vec3 col = mix(deep, mid, smoothstep(0.0, 0.65, uv.y));
    col = mix(col, shallow, smoothstep(0.55, 1.0, uv.y));

    // Sun rays filtering down from surface
    float ray_angle = (uv.x - 0.5) * aspect - (1.0 - uv.y) * 0.35;
    float rays = pow(0.5 + 0.5 * sin(ray_angle * 9.0 + u_time.x * 0.4), 4.0) * smoothstep(0.1, 1.0, uv.y);
    col = col + vec3(0.08, 0.32, 0.42) * rays * 0.35;

    // Add shimmering caustic highlights
    col = col + vec3(0.32, 0.86, 0.96) * caustics * (0.45 + 0.55 * uv.y);

    // Soft vignette
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.35);
    return vec4(col, 1.0);
}
