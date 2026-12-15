// Liquid Chrome Knot 3D — Twisted iridescent liquid-chrome torus sculpture with studio reflections.

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float map_chrome(vec3 p_in, float t) {
    // Rotate sculpture slowly in 3D
    vec2 rxz = rot2(p_in.xz, t * 0.24);
    vec2 ryz = rot2(vec2(p_in.y, rxz.y), sin(t * 0.32) * 0.35);
    vec3 p = vec3(rxz.x, ryz.x, ryz.y);

    // Twisted ribbed torus knot-like profile
    float major_r = 0.86;
    float ang = atan(p.z, p.x);
    vec2 q_xy = vec2(length(p.xz) - major_r, p.y);
    vec2 twist_q = rot2(q_xy, ang * 2.5 + t * 0.8);

    // Braided 3-lobe cross-section
    float lobe_ang = atan(twist_q.y, twist_q.x);
    float ripple = 0.065 * cos(lobe_ang * 3.0) + 0.025 * sin(ang * 6.0 - t * 1.5);
    float torus_d = length(twist_q) - (0.24 + ripple);

    // 3 orbiting liquid-chrome droplets blending smoothly near the ring
    float d = torus_d;
    for (int i = 0; i < 3; i = i + 1) {
        float fi = float(i);
        float oa = t * 0.75 + fi * 2.0943951;
        vec3 orb_pos = vec3(cos(oa) * 1.18, sin(oa * 2.0) * 0.32, sin(oa) * 1.18);
        float orb_d = length(p - orb_pos) - 0.14;
        d = smin(d, orb_d, 0.18);
    }

    return d * 0.78;
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0018, -0.0018);
    vec3 n = e.xyy * map_chrome(p + e.xyy, t)
        + e.yyx * map_chrome(p + e.yyx, t)
        + e.yxy * map_chrome(p + e.yxy, t)
        + e.xxx * map_chrome(p + e.xxx, t);
    return normalize(n);
}

// Rich procedural 3D studio environment for sharp metallic reflections
vec3 sample_studio(vec3 dir, float t, vec2 mouse_n) {
    vec2 shift = (mouse_n - vec2(0.5, 0.5)) * 1.2;
    vec3 d = normalize(dir + vec3(shift.x * 0.25, shift.y * 0.25, 0.0));

    vec3 base = mix(vec3(0.018, 0.022, 0.045), vec3(0.065, 0.075, 0.135), smoothstep(-0.4, 0.8, d.y));

    // Studio softbox light strips
    float strip1 = smoothstep(0.86, 0.97, sin(d.x * 3.5 + d.y * 2.2 + t * 0.3));
    float strip2 = smoothstep(0.88, 0.98, cos(d.z * 4.0 - d.y * 2.5 - t * 0.25));
    float horizon_band = exp(-abs(d.y) * 9.0);

    vec3 cyan = vec3(0.18, 0.88, 1.0);
    vec3 magenta = vec3(1.0, 0.24, 0.68);
    vec3 gold = vec3(1.0, 0.78, 0.42);

    vec3 env = base;
    env = env + cyan * strip1 * 1.45;
    env = env + magenta * strip2 * 1.35;
    env = env + gold * horizon_band * 0.65;
    return env;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    float yaw = (mouse_n.x - 0.5) * 1.4;
    float pitch = 0.34 + (mouse_n.y - 0.5) * 0.85;
    float cam_dist = 2.65;
    vec3 cam_pos = vec3(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch),
        -cam_dist * cos(pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, 0.0, 0.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.6 + right * p_ndc.x + up * p_ndc.y);

    // Subtle dark studio backdrop with soft radial spotlight
    float bg_glow = exp(-length(p_ndc) * 1.15);
    vec3 col = vec3(0.015, 0.018, 0.036) + vec3(0.04, 0.06, 0.12) * bg_glow;

    float dist = 0.0;
    float min_d = 10.0;
    bool hit = false;

    for (int i = 0; i < 64; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        float d = map_chrome(pos, t);
        min_d = min(min_d, d);
        if (d < 0.0015) {
            hit = true;
            break;
        }
        if (dist > 6.5) {
            break;
        }
        dist = dist + d;
    }

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        vec3 refl = reflect(rd, n);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.8);

        vec3 studio_refl = sample_studio(refl, t, mouse_n);
        // Thin-film iridescent shift on grazing angles
        vec3 irid = 0.55 + 0.45 * cos(6.28318 * (fresnel * 1.2 + hit_p.y * 0.4 + vec3(0.0, 0.28, 0.58)));

        vec3 key_dir = normalize(vec3(0.6, 0.8, -0.5));
        float spec = pow(max(dot(refl, key_dir), 0.0), 42.0);

        col = studio_refl * mix(vec3(0.88, 0.92, 0.98), irid, 0.35 + 0.5 * fresnel);
        col = col + vec3(1.0, 0.96, 0.92) * spec * 0.95;
    } else {
        // Soft studio rim halo around chrome sculpture
        float halo = exp(-max(min_d, 0.0) * 11.0);
        col = col + vec3(0.18, 0.45, 0.72) * halo * 0.35;
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.36);
    return vec4(col, 1.0);
}
