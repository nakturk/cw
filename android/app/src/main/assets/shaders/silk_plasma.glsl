// Liquid Silk Plasma — Ultra-lightweight, silky-smooth 4K iridescent waves.

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x * 0.45;
    vec2 mouse_n = u_mouse.zw;

    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.6;
    vec2 mp = vec2((mouse_n.x - 0.5) * aspect, mouse_n.y - 0.5) * 2.6;

    // Gentle cursor ripple wave
    float d_mouse = length(p - mp);
    p = p + normalize(p - mp + vec2(0.0001, 0.0001)) * sin(d_mouse * 6.0 - t * 3.0) * exp(-d_mouse * 1.6) * 0.14;

    // Iterative sinusoidal silk fold (very fast on GPU even at native 4K 120fps)
    for (int i = 1; i <= 5; i = i + 1) {
        float fi = float(i);
        p.x = p.x + 0.36 / fi * sin(fi * 1.9 * p.y + t * 0.8 + fi * 1.1);
        p.y = p.y + 0.36 / fi * cos(fi * 1.8 * p.x - t * 0.7 + fi * 2.3);
    }

    float wave = sin(p.x + p.y);
    float ridge = 0.5 + 0.5 * cos(p.x * 1.4 - p.y * 1.2 + t * 0.4);

    // Smooth iridescent cosine palette
    vec3 a = vec3(0.10, 0.12, 0.22);
    vec3 b = vec3(0.36, 0.30, 0.44);
    vec3 c = vec3(1.0, 0.85, 0.95);
    vec3 d = vec3(0.05, 0.28, 0.55);

    vec3 col = a + b * cos(6.28318 * (c * (wave * 0.35 + ridge * 0.45) + d));
    // Subtle specular silk highlight
    float sheen = pow(clamp(0.5 + 0.5 * sin(p.x * 2.4 + p.y * 1.7), 0.0, 1.0), 5.0);
    col = col + vec3(0.30, 0.65, 0.95) * sheen * 0.35;

    // Soft vignette for desktop icon readability
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    return vec4(clamp(col * vig, vec3(0.0), vec3(1.0)), 1.0);
}
