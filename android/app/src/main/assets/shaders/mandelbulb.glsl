// Mandelbulb Fractal 3D — Raymarched power-8 fractal with iridescent orbit-trap shading.

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Returns vec3(distance_estimate, min_radius_trap, axis_trap)
vec3 map_bulb(vec3 p_in, float t) {
    vec2 rxz = rot2(vec2(p_in.x, p_in.z), t * 0.14);
    vec3 p = vec3(rxz.x, p_in.y, rxz.y);

    vec3 z = p;
    float dr = 1.0;
    float r = 0.0;
    float trap_r = 100.0;
    float trap_y = 100.0;

    for (int i = 0; i < 7; i = i + 1) {
        r = length(z);
        if (r > 2.2) {
            break;
        }
        trap_r = min(trap_r, r);
        trap_y = min(trap_y, abs(z.y) + 0.15 * abs(z.x));

        float safe_r = max(r, 0.0001);
        float theta = acos(clamp(z.z / safe_r, -1.0, 1.0));
        float phi = atan(z.y, z.x);

        float r7 = pow(safe_r, 7.0);
        dr = r7 * 8.0 * dr + 1.0;

        float zr = r7 * safe_r;
        float n_theta = theta * 8.0;
        float n_phi = phi * 8.0;
        float sin_t = sin(n_theta);

        z = zr * vec3(sin_t * cos(n_phi), sin_t * sin(n_phi), cos(n_theta)) + p;
    }

    float safe_r = max(r, 0.0001);
    float de = 0.5 * log(safe_r) * safe_r / max(dr, 0.0001);
    return vec3(de, trap_r, trap_y);
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0014, -0.0014);
    vec3 n = e.xyy * map_bulb(p + e.xyy, t).x
        + e.yyx * map_bulb(p + e.yyx, t).x
        + e.yxy * map_bulb(p + e.yxy, t).x
        + e.xxx * map_bulb(p + e.xxx, t).x;
    return normalize(n);
}

float calc_ao(vec3 p, vec3 n, float t) {
    float occ = 0.0;
    float weight = 0.5;
    for (int i = 1; i <= 3; i = i + 1) {
        float h = 0.028 * float(i);
        float d = map_bulb(p + n * h, t).x;
        occ = occ + (h - d) * weight;
        weight = weight * 0.55;
    }
    return clamp(1.0 - 2.6 * occ, 0.08, 1.0);
}

vec3 palette(float x) {
    vec3 a = vec3(0.50, 0.50, 0.55);
    vec3 b = vec3(0.45, 0.42, 0.45);
    vec3 c = vec3(1.00, 1.00, 1.00);
    vec3 d = vec3(0.08, 0.26, 0.58);
    return a + b * cos(6.28318 * (c * x + d));
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Orbital 3D camera steered gently by cursor
    float yaw = t * 0.12 + (mouse_n.x - 0.5) * 1.4;
    float pitch = 0.35 + (mouse_n.y - 0.5) * 0.9;
    float cam_dist = 2.45;
    vec3 cam_pos = vec3(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch),
        cam_dist * cos(pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, 0.0, 0.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.65 + right * p_ndc.x + up * p_ndc.y);

    // Deep cosmic background gradient + subtle star specks
    vec3 col = mix(vec3(0.012, 0.016, 0.036), vec3(0.030, 0.018, 0.055), uv.y);
    vec3 star_dir = floor(rd * 160.0);
    float star_h = fract(sin(dot(star_dir, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    if (star_h > 0.992) {
        col = col + vec3(0.75, 0.85, 1.0) * (0.35 + 0.65 * fract(star_h * 91.7));
    }

    float dist = 0.0;
    float min_d = 10.0;
    bool hit = false;
    vec3 hit_res = vec3(0.0);

    for (int i = 0; i < 68; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec3 res = map_bulb(pos, t);
        min_d = min(min_d, res.x);
        if (res.x < 0.0012) {
            hit = true;
            hit_res = res;
            break;
        }
        if (dist > 6.5) {
            break;
        }
        dist = dist + res.x * 0.85;
    }

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        float ao = calc_ao(hit_p, n, t);

        vec3 key_dir = normalize(vec3(0.65, 0.82, 0.55));
        vec3 fill_dir = normalize(vec3(-0.7, -0.3, -0.5));
        float diff_key = max(dot(n, key_dir), 0.0);
        float diff_fill = max(dot(n, fill_dir), 0.0);
        vec3 half_v = normalize(key_dir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 36.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        vec3 trap_col = palette(hit_res.y * 1.45 + hit_res.z * 0.55 + t * 0.03);
        vec3 rim_col = vec3(0.35, 0.82, 1.0);
        vec3 warm_key = vec3(1.0, 0.90, 0.78);

        col = trap_col * (0.22 + 0.95 * diff_key * warm_key + 0.25 * diff_fill * vec3(0.45, 0.55, 0.95)) * ao;
        col = col + warm_key * spec * 0.65 * ao;
        col = col + rim_col * fresnel * 0.72;
    } else {
        // Soft atmospheric aura around fractal silhouette
        float aura = exp(-max(min_d, 0.0) * 14.0);
        col = col + vec3(0.18, 0.52, 0.92) * aura * 0.55;
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.35);
    return vec4(col, 1.0);
}
