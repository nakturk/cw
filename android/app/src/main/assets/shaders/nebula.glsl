// Deep Cosmic Nebula — 4K domain-warped FBM nebula with interactive gravity drift.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(234.34, 435.345));
    p = p + dot(p, p + 34.23);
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

float fbm(vec2 p_in) {
    vec2 p = p_in;
    float val = 0.0;
    float amp = 0.5;
    mat2 m = mat2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < 6; i = i + 1) {
        val = val + amp * noise2d(p);
        p = m * p * 2.04 + vec2(5.2, 1.3);
        amp = amp * 0.5;
    }
    return val;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x * 0.14;
    vec2 mouse_n = u_mouse.zw;

    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.2;
    vec2 mouse_p = vec2((mouse_n.x - 0.5) * aspect, mouse_n.y - 0.5) * 2.2;

    // Subtle swirl around cursor position
    vec2 to_mouse = p - mouse_p;
    float dist_m = length(to_mouse);
    float swirl = exp(-dist_m * 2.0) * 0.35;
    float cs = cos(swirl);
    float sn = sin(swirl);
    p = mouse_p + mat2(cs, -sn, sn, cs) * to_mouse;

    // Two-stage domain warping for rich cosmic dust filaments
    vec2 q = vec2(
        fbm(p + vec2(t * 0.4, -t * 0.2)),
        fbm(p + vec2(5.2, 1.3) + vec2(-t * 0.3, t * 0.25))
    );
    vec2 r = vec2(
        fbm(p + 3.2 * q + vec2(1.7, 9.2) + t * 0.2),
        fbm(p + 3.2 * q + vec2(8.3, 2.8) - t * 0.18)
    );
    float density = fbm(p + 2.6 * r);

    // Rich deep-space color palette
    vec3 void_col = vec3(0.012, 0.010, 0.032);
    vec3 indigo = vec3(0.10, 0.14, 0.45);
    vec3 magenta = vec3(0.68, 0.12, 0.52);
    vec3 cyan = vec3(0.08, 0.72, 0.85);
    vec3 gold = vec3(0.98, 0.72, 0.35);

    vec3 col = mix(void_col, indigo, smoothstep(0.18, 0.65, density));
    col = mix(col, magenta, smoothstep(0.35, 0.82, length(q) * 0.75));
    col = mix(col, cyan, smoothstep(0.45, 0.90, r.x));
    col = col + gold * pow(max(density * r.y, 0.0), 3.2) * 0.9;

    // Crisp layered stars
    vec2 star_uv = vec2(uv.x * aspect, uv.y) * 110.0;
    vec2 s_cell = floor(star_uv);
    vec2 s_local = fract(star_uv) - 0.5;
    float s_rnd = hash21(s_cell);
    if (s_rnd > 0.968) {
        float d = length(s_local);
        float twinkle = 0.6 + 0.4 * sin(u_time.x * 2.5 + s_rnd * 50.0);
        float star = smoothstep(0.12, 0.0, d) * twinkle;
        col = col + vec3(0.9, 0.94, 1.0) * star;
    }

    // Soft radial vignette
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.55;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.4);
    return vec4(col, 1.0);
}
