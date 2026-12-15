// Cyberpunk Megacity 3D — Raymarched nocturnal skyscraper canyon flyover with neon lights.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(127.1, 311.7));
    p = p + dot(p, p + 41.3);
    return fract(p.x * p.y);
}

float sd_box(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Returns vec2(distance, material_id): 0 = street, 1 = skyscraper
vec2 map_city(vec3 p) {
    float street_d = p.y;

    // Keep a clear central avenue along X = 0 so the camera never collides
    float abs_x = abs(p.x);
    float side_sign = ((p.x >= 0.0) ? (1.0) : (-1.0));
    float cell = 2.6;

    // Shift X outward so row 0 sits at |x| = 2.75 (avenue width ~3.3 units)
    float shifted_x = max(abs_x - 2.75, -1.25);
    float ix = max(floor(shifted_x / cell + 0.5), 0.0);
    float iz = floor(p.z / cell + 0.5);

    float local_x = abs_x - (2.75 + ix * cell);
    float local_z = p.z - iz * cell;

    vec2 id = vec2(ix * side_sign, iz);
    float h_rnd = hash21(id);
    float w_rnd = hash21(id + vec2(19.3, 7.1));

    float b_width = 0.68 + w_rnd * 0.34;
    float b_height = 2.2 + h_rnd * 5.8;

    vec3 b_pos = vec3(local_x, p.y - b_height * 0.5, local_z);
    float b_dist = sd_box(b_pos, vec3(b_width, b_height * 0.5, b_width));

    // Rooftop spire / antenna on taller towers
    if (h_rnd > 0.58) {
        vec3 spire_p = vec3(local_x, p.y - b_height - 0.55, local_z);
        float spire_d = sd_box(spire_p, vec3(0.06, 0.55, 0.06));
        b_dist = min(b_dist, spire_d);
    }

    if (street_d < b_dist) {
        return vec2(street_d, 0.0);
    }
    return vec2(b_dist, 1.0);
}

vec3 calc_normal(vec3 p) {
    vec2 e = vec2(0.004, -0.004);
    vec3 n = e.xyy * map_city(p + e.xyy).x
        + e.yyx * map_city(p + e.yyx).x
        + e.yxy * map_city(p + e.yxy).x
        + e.xxx * map_city(p + e.xxx).x;
    return normalize(n);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Smooth aerial flyover along the neon avenue
    float cam_z = t * 3.4;
    float sway = sin(t * 0.25) * 0.35;
    vec2 steer = (mouse_n - vec2(0.5, 0.5));
    vec3 cam_pos = vec3(sway + steer.x * 0.75, 2.75 + steer.y * 0.85, cam_z);
    vec3 look_at = vec3(steer.x * 1.4, 2.15 + steer.y * 1.15, cam_z + 6.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    // Nocturnal cyberpunk horizon sky
    vec3 sky_low = vec3(0.16, 0.05, 0.24);
    vec3 sky_high = vec3(0.015, 0.020, 0.055);
    vec3 sky_col = mix(sky_low, sky_high, smoothstep(0.0, 0.45, max(rd.y, 0.0)));

    float dist = 0.0;
    bool hit = false;
    float mat_id = 0.0;

    for (int i = 0; i < 64; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_city(pos);
        if (res.x < 0.004) {
            hit = true;
            mat_id = res.y;
            break;
        }
        if (dist > 46.0) {
            break;
        }
        dist = dist + max(res.x * 0.85, 0.02);
    }

    vec3 cyan = vec3(0.05, 0.90, 1.0);
    vec3 pink = vec3(1.0, 0.14, 0.62);
    vec3 amber = vec3(1.0, 0.68, 0.22);

    vec3 col = sky_col;
    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        if (mat_id < 0.5) {
            // Wet asphalt street reflecting avenue neon
            float lane_center = exp(-abs(hit_p.x) * 1.8);
            float wet_ripple = sin(hit_p.z * 3.0 + t * 2.0) * 0.5 + 0.5;
            vec3 refl_col = mix(pink, cyan, 0.5 + 0.5 * sin(hit_p.z * 0.25 - t * 0.8));
            col = vec3(0.018, 0.02, 0.035) + refl_col * (0.14 + 0.22 * lane_center) * (0.7 + 0.3 * wet_ripple);
        } else {
            // Skyscraper dark facade + procedural lit neon windows
            vec3 wall_dark = vec3(0.028, 0.032, 0.058);
            vec2 win_scale = vec2(5.5, 4.2);
            float u_coord = ((abs(n.x) > 0.5) ? (hit_p.z) : (hit_p.x));
            vec2 win_uv = vec2(u_coord * win_scale.x, hit_p.y * win_scale.y);
            vec2 win_id = floor(win_uv);
            vec2 win_f = fract(win_uv);

            float frame_x = smoothstep(0.18, 0.25, win_f.x) * (1.0 - smoothstep(0.75, 0.82, win_f.x));
            float frame_y = smoothstep(0.22, 0.30, win_f.y) * (1.0 - smoothstep(0.70, 0.78, win_f.y));
            float win_mask = frame_x * frame_y * (1.0 - step(0.65, abs(n.y)));

            float rnd = hash21(win_id + floor(hit_p.xz * 0.38));
            float lit = step(0.54, rnd);
            vec3 win_tint = mix(cyan, mix(pink, amber, fract(rnd * 7.3)), fract(rnd * 13.1));

            // Glowing horizontal neon trim band near rooftops
            float trim = (1.0 - smoothstep(0.02, 0.14, abs(fract(hit_p.y * 0.32) - 0.5))) * 0.35;
            vec3 trim_col = mix(pink, cyan, step(0.5, hash21(floor(hit_p.xz * 0.38))));

            col = wall_dark + win_tint * win_mask * lit * 1.15 + trim_col * trim + vec3(0.18, 0.28, 0.45) * fresnel * 0.45;
        }

        float fog = exp(-dist * 0.042);
        col = mix(sky_low * 0.9, col, fog);
    }

    // Flying neon traffic light trails zipping through the central canyon
    for (int k = 0; k < 4; k = k + 1) {
        float fk = float(k);
        float lane_x = (fk - 1.5) * 0.62;
        float lane_y = 0.65 + fract(fk * 0.37) * 1.25;
        float speed = mix(7.0, 11.0, fk / 3.0) * (((k % 2) == 0) ? (1.0) : (-1.0));
        float tz = cam_z + 6.0 + fract((t * speed + fk * 4.7) * 0.05) * 26.0 - 4.0;

        float t_ray = max((tz - cam_pos.z) / max(abs(rd.z), 0.05), 0.0);
        if (t_ray > 0.5 && t_ray < 36.0) {
            vec3 rp = cam_pos + rd * t_ray;
            float d_lane = length(rp.xy - vec2(lane_x, lane_y));
            vec3 trail_col = (((k % 2) == 0) ? (pink) : (cyan));
            col = col + trail_col * exp(-d_lane * 9.5) * 0.55;
        }
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.40);
    return vec4(col, 1.0);
}
