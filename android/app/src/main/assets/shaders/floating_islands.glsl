// Floating Monoliths 3D — Levitating obsidian monoliths and glowing rune rings over a twilight sea.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(127.1, 311.7));
    p = p + dot(p, p + 31.7);
    return fract(p.x * p.y);
}

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float sd_box(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sd_torus(vec3 p, vec2 radii) {
    vec2 q = vec2(length(p.xz) - radii.x, p.y);
    return length(q) - radii.y;
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Returns vec2(distance, material_id): 0 = obsidian monolith, 1 = cyan ring, 2 = gold ring
vec2 map_scene(vec3 p, float t) {
    // Central levitating monolith slowly rotating and bobbing
    float bob = sin(t * 0.85) * 0.14;
    vec2 m_xz = rot2(p.xz, t * 0.22);
    vec3 mp = vec3(m_xz.x, p.y - 0.35 - bob, m_xz.y);

    // Tapered faceted obelisk
    float taper = 1.0 - clamp((mp.y + 1.1) * 0.22, 0.0, 0.45);
    float monolith = sd_box(mp, vec3(0.44 * taper, 1.25, 0.44 * taper)) - 0.03;

    // Two flanking smaller floating monoliths
    float bob2 = sin(t * 0.95 + 2.1) * 0.12;
    vec3 f1_p = vec3(p.x + 2.1, p.y - 0.15 - bob2, p.z - 1.2);
    vec2 f1_xz = rot2(f1_p.xz, -t * 0.3);
    float flank1 = sd_box(vec3(f1_xz.x, f1_p.y, f1_xz.y), vec3(0.24, 0.72, 0.24)) - 0.02;

    float bob3 = sin(t * 0.78 + 4.2) * 0.12;
    vec3 f2_p = vec3(p.x - 2.2, p.y + 0.05 - bob3, p.z - 1.4);
    vec2 f2_xz = rot2(f2_p.xz, t * 0.28);
    float flank2 = sd_box(vec3(f2_xz.x, f2_p.y, f2_xz.y), vec3(0.22, 0.65, 0.22)) - 0.02;

    float rock_d = min(monolith, min(flank1, flank2));

    // Tilted glowing cyan energy ring around main monolith
    vec3 rp1 = p - vec3(0.0, 0.35 + bob, 0.0);
    vec2 r1_xy = rot2(rp1.xy, 0.42 + sin(t * 0.4) * 0.15);
    rp1 = vec3(r1_xy.x, r1_xy.y, rp1.z);
    vec2 r1_yz = rot2(vec2(rp1.y, rp1.z), t * 0.35);
    rp1 = vec3(rp1.x, r1_yz.x, r1_yz.y);
    float ring1 = sd_torus(rp1, vec2(1.12, 0.032));

    // Counter-tilted golden rune ring
    vec3 rp2 = p - vec3(0.0, 0.35 + bob, 0.0);
    vec2 r2_xy = rot2(rp2.xy, -0.55);
    rp2 = vec3(r2_xy.x, r2_xy.y, rp2.z);
    vec2 r2_yz = rot2(vec2(rp2.y, rp2.z), -t * 0.28);
    rp2 = vec3(rp2.x, r2_yz.x, r2_yz.y);
    float ring2 = sd_torus(rp2, vec2(1.42, 0.024));

    vec2 res = vec2(rock_d, 0.0);
    if (ring1 < res.x) {
        res = vec2(ring1, 1.0);
    }
    if (ring2 < res.x) {
        res = vec2(ring2, 2.0);
    }
    return res;
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0025, -0.0025);
    vec3 n = e.xyy * map_scene(p + e.xyy, t).x
        + e.yyx * map_scene(p + e.yyx, t).x
        + e.yxy * map_scene(p + e.yxy, t).x
        + e.xxx * map_scene(p + e.xxx, t).x;
    return normalize(n);
}

vec3 eval_sky(vec3 rd, float t) {
    vec3 sky_low = vec3(0.24, 0.14, 0.32);
    vec3 sky_mid = vec3(0.06, 0.10, 0.24);
    vec3 sky_top = vec3(0.015, 0.022, 0.065);
    vec3 col = mix(sky_low, sky_mid, smoothstep(-0.02, 0.25, rd.y));
    col = mix(col, sky_top, smoothstep(0.22, 0.72, rd.y));

    // Twin twilight moons
    vec3 moon1_dir = normalize(vec3(-0.42, 0.32, 0.85));
    float m1 = max(dot(rd, moon1_dir), 0.0);
    col = col + vec3(0.65, 0.85, 1.0) * smoothstep(0.996, 0.9985, m1) * 1.1;
    col = col + vec3(0.25, 0.48, 0.78) * pow(m1, 24.0) * 0.35;

    // Subtle stars
    vec3 s_cell = floor(rd * 170.0);
    float sh = fract(sin(dot(s_cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    if (sh > 0.993 && rd.y > 0.05) {
        float twinkle = 0.6 + 0.4 * sin(t * 2.5 + sh * 40.0);
        col = col + vec3(0.85, 0.92, 1.0) * twinkle * 0.65;
    }
    return col;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Orbital camera above the twilight sea
    float yaw = sin(t * 0.14) * 0.38 + (mouse_n.x - 0.5) * 1.15;
    float cam_y = 0.55 + (mouse_n.y - 0.5) * 0.85;
    float cam_dist = 4.6;
    vec3 cam_pos = vec3(sin(yaw) * cam_dist, cam_y, -cos(yaw) * cam_dist);
    vec3 look_at = vec3(0.0, 0.2, 0.2);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    float water_y = -1.55;
    vec3 cyan = vec3(0.10, 0.92, 0.98);
    vec3 gold = vec3(1.0, 0.72, 0.25);

    float dist = 0.0;
    bool hit_solid = false;
    float mat_id = 0.0;
    vec3 ring_glow = vec3(0.0);

    for (int i = 0; i < 64; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_scene(pos, t);
        if (res.y > 0.5) {
            vec3 gcol = ((res.y > 1.5) ? (gold) : (cyan));
            ring_glow = ring_glow + gcol * (0.010 / (0.045 + abs(res.x) * 2.8));
        }
        if (res.x < 0.002) {
            hit_solid = true;
            mat_id = res.y;
            break;
        }
        if (pos.y < water_y && rd.y < 0.0) {
            break;
        }
        if (dist > 26.0) {
            break;
        }
        dist = dist + max(res.x * 0.82, 0.015);
    }

    vec3 col = eval_sky(rd, t);

    if (hit_solid) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        vec3 l_dir = normalize(vec3(-0.4, 0.55, 0.7));
        float diff = max(dot(n, l_dir), 0.0);
        vec3 half_v = normalize(l_dir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 48.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        if (mat_id > 1.5) {
            col = gold * 1.6 + vec3(1.0, 0.94, 0.8) * fresnel;
        } else if (mat_id > 0.5) {
            col = cyan * 1.5 + vec3(0.85, 0.98, 1.0) * fresnel;
        } else {
            // Glossy obsidian with carved glowing vertical rune channels
            float rune_band = (1.0 - smoothstep(0.008, 0.035, abs(hit_p.x))) * smoothstep(-0.6, 0.9, hit_p.y);
            vec3 obsidian = vec3(0.025, 0.030, 0.052);
            vec3 rim = mix(cyan, gold, 0.35) * fresnel * 0.7;
            col = obsidian * (0.35 + diff * 0.8) + vec3(0.55, 0.72, 0.95) * spec * 0.75 + rim + cyan * rune_band * 0.85;
        }
        col = mix(eval_sky(rd, t), col, exp(-dist * 0.035));
    } else if (rd.y < -0.002) {
        // Analytical twilight ocean plane with ripples and sky/monolith reflection
        float t_water = (water_y - cam_pos.y) / rd.y;
        if (t_water > 0.0 && t_water < 60.0) {
            vec3 wp = cam_pos + rd * t_water;
            float wave_x = sin(wp.x * 4.5 + t * 1.6) * cos(wp.z * 3.8 - t * 1.2) * 0.025;
            float wave_z = cos(wp.z * 5.2 + t * 1.4) * sin(wp.x * 3.1 + t * 1.1) * 0.025;
            vec3 wn = normalize(vec3(wave_x, 1.0, wave_z));
            vec3 refl = reflect(rd, wn);
            vec3 sky_refl = eval_sky(refl, t);
            float fres = 0.06 + 0.94 * pow(max(1.0 - max(dot(wn, -rd), 0.0), 0.0), 4.0);

            // Reflected glowing aura beneath the monolith
            float center_glow = exp(-length(wp.xz) * 0.42);
            vec3 sea_base = vec3(0.015, 0.028, 0.065);
            col = mix(sea_base, sky_refl, fres) + mix(cyan, gold, 0.3) * center_glow * 0.42;
            col = mix(eval_sky(rd, t), col, exp(-t_water * 0.03));
        }
    }

    col = col + min(ring_glow, vec3(1.6)) * 0.30;

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.40;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.35);
    return vec4(col, 1.0);
}
