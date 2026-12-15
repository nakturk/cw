// Infinite Fractal Temple 3D — Recursive Menger-sponge cathedral with golden volumetric haze.

float sd_cross(vec3 p) {
    vec3 ap = abs(p);
    float da = max(ap.x, ap.y);
    float db = max(ap.y, ap.z);
    float dc = max(ap.z, ap.x);
    return min(da, min(db, dc)) - 1.0;
}

// Returns vec2(distance, trap_detail)
vec2 map_temple(vec3 p_in) {
    // Periodic 3D architectural bay repetition (period = 4.0)
    float period = 4.0;
    vec3 q = p_in - period * floor(p_in / period + 0.5);

    float d = -1.0;
    float s = 0.5;
    float trap = 1.0;

    // 4-iteration recursive Menger cross-carving leaves central cross corridor open
    for (int i = 0; i < 4; i = i + 1) {
        vec3 a = fract(q * s * 0.5 + 0.5) * 2.0 - 1.0;
        s = s * 3.0;
        vec3 r = a * 3.0;
        float c = -sd_cross(r) / s;
        if (c > d) {
            d = c;
        }
        trap = min(trap, length(a));
    }

    return vec2(d, trap);
}

vec3 calc_normal(vec3 p) {
    vec2 e = vec2(0.0020, -0.0020);
    vec3 n = e.xyy * map_temple(p + e.xyy).x
        + e.yyx * map_temple(p + e.yyx).x
        + e.yxy * map_temple(p + e.yxy).x
        + e.xxx * map_temple(p + e.xxx).x;
    return normalize(n);
}

float calc_ao(vec3 p, vec3 n) {
    float occ = 0.0;
    float w = 0.5;
    for (int i = 1; i <= 3; i = i + 1) {
        float h = 0.045 * float(i);
        float d = map_temple(p + n * h).x;
        occ = occ + (h - d) * w;
        w = w * 0.55;
    }
    return clamp(1.0 - 2.4 * occ, 0.08, 1.0);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;
    vec2 steer = (mouse_n - vec2(0.5, 0.5)) * 0.42;

    // Camera glides smoothly down the central vaulted nave
    vec3 cam_pos = vec3(steer.x * 0.28 + sin(t * 0.25) * 0.08, steer.y * 0.26, t * 0.72);
    vec3 look_at = cam_pos + vec3(steer.x * 0.9, steer.y * 0.75, 2.2);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 world_up = vec3(sin(t * 0.12) * 0.08, 1.0, 0.0);
    vec3 right = normalize(cross(fwd, world_up));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    float dist = 0.0;
    bool hit = false;
    float hit_trap = 0.0;
    int steps_taken = 0;

    for (int i = 0; i < 72; i = i + 1) {
        steps_taken = i;
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_temple(pos);
        if (res.x < 0.0018) {
            hit = true;
            hit_trap = res.y;
            break;
        }
        if (dist > 22.0) {
            break;
        }
        dist = dist + max(res.x * 0.85, 0.008);
    }

    vec3 haze_col = vec3(0.09, 0.06, 0.04);
    vec3 gold = vec3(1.0, 0.74, 0.34);
    vec3 col = haze_col;

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p);
        float ao = calc_ao(hit_p, n);

        // Moving golden sanctuary light ahead in the corridor
        vec3 light_pos = vec3(0.0, 0.15 * sin(t * 0.6), cam_pos.z + 2.8);
        vec3 l_vec = light_pos - hit_p;
        float l_dist = length(l_vec);
        vec3 l_dir = l_vec / max(l_dist, 0.001);
        float atten = 1.0 / (1.0 + 0.11 * l_dist * l_dist);

        float diff = max(dot(n, l_dir), 0.0);
        vec3 half_v = normalize(l_dir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 32.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        // Carved obsidian-bronze stone with subtle gold filigree highlights
        vec3 stone = mix(vec3(0.10, 0.085, 0.08), vec3(0.24, 0.18, 0.12), smoothstep(0.15, 0.65, hit_trap));
        float filigree = (1.0 - smoothstep(0.04, 0.18, hit_trap)) * 0.45;

        col = stone * (0.20 + diff * atten * 2.2 * gold) * ao
            + gold * spec * atten * 0.7 * ao
            + gold * filigree * ao
            + vec3(0.45, 0.65, 0.85) * fresnel * 0.18;

        float fog = exp(-dist * 0.13);
        col = mix(haze_col, col, fog);
    }

    // Volumetric golden dust haze proportional to ray depth & grazing steps
    float shaft = float(steps_taken) / 72.0;
    col = col + gold * shaft * 0.24;

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.40);
    return vec4(col, 1.0);
}
