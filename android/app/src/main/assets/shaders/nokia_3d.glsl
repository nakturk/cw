// Nokia 3D — Slowly floating 3D extruded 2023 Nokia wordmark in deep cosmic space.

float hash31(vec3 p_in) {
    vec3 p = fract(p_in * vec3(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3d(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);

    float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
    float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
    float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
    float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
    float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
    float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
    float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
    float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

    float nx00 = mix(n000, n100, u.x);
    float nx10 = mix(n010, n110, u.x);
    float nx01 = mix(n001, n101, u.x);
    float nx11 = mix(n011, n111, u.x);
    return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float fbm3_low(vec3 p_in) {
    vec3 p = p_in;
    float val = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 3; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.05 + vec3(11.3, 7.1, 17.7);
        amp = amp * 0.5;
    }
    return val;
}

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float sd_box2(vec2 p, vec2 b) {
    vec2 d = abs(p) - b;
    return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

float sd_box3(vec3 p, vec3 b) {
    vec3 d = abs(p) - b;
    return length(max(d, vec3(0.0))) + min(max(d.x, max(d.y, d.z)), 0.0);
}

float sd_quad2(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
    vec2 e0 = b - a;
    vec2 w0 = p - a;
    vec2 e1 = c - b;
    vec2 w1 = p - b;
    vec2 e2 = d - c;
    vec2 w2 = p - c;
    vec2 e3 = a - d;
    vec2 w3 = p - d;

    vec2 pq0 = w0 - e0 * clamp(dot(w0, e0) / max(dot(e0, e0), 0.00001), 0.0, 1.0);
    vec2 pq1 = w1 - e1 * clamp(dot(w1, e1) / max(dot(e1, e1), 0.00001), 0.0, 1.0);
    vec2 pq2 = w2 - e2 * clamp(dot(w2, e2) / max(dot(e2, e2), 0.00001), 0.0, 1.0);
    vec2 pq3 = w3 - e3 * clamp(dot(w3, e3) / max(dot(e3, e3), 0.00001), 0.0, 1.0);

    float dist2 = min(dot(pq0, pq0), dot(pq1, pq1));
    dist2 = min(dist2, min(dot(pq2, pq2), dot(pq3, pq3)));

    float c0 = e0.x * w0.y - e0.y * w0.x;
    float c1 = e1.x * w1.y - e1.y * w1.x;
    float c2 = e2.x * w2.y - e2.y * w2.x;
    float c3 = e3.x * w3.y - e3.y * w3.x;

    bool all_pos = (c0 > 0.0) && (c1 > 0.0) && (c2 > 0.0) && (c3 > 0.0);
    bool all_neg = (c0 < 0.0) && (c1 < 0.0) && (c2 < 0.0) && (c3 < 0.0);
    float sgn = ((all_pos || all_neg) ? (-1.0) : (1.0));
    return sgn * sqrt(dist2);
}

// Exact 2023 Nokia deconstructed wordmark SDF in SVG [0..24]x[0..24] coordinates
float nokia_2d(vec2 p_world) {
    float scale = 0.145;
    vec2 q = vec2(p_world.x / scale + 12.0, 12.0 - p_world.y / scale);

    // N: vertical left stem + open diagonal
    float n_stem = sd_box2(q - vec2(0.406, 11.914), vec2(0.406, 2.738));
    float n_diag = sd_quad2(
        q,
        vec2(0.0, 9.176),
        vec2(5.030, 13.688),
        vec2(5.030, 14.823),
        vec2(0.0, 10.305)
    );
    float d_n = min(n_stem, n_diag);

    // O: geometric circular ring
    float d_o = abs(length(q - vec2(8.093, 12.0)) - 2.360) - 0.388;

    // K: symmetric open chevron
    float ky = abs(q.y - 12.0);
    float d_k = sd_quad2(
        vec2(q.x, ky),
        vec2(11.442, 0.0),
        vec2(12.622, 0.0),
        vec2(15.578, 2.652),
        vec2(14.394, 2.652)
    );

    // I: clean vertical pillar
    float d_i = sd_box2(q - vec2(16.988, 12.0), vec2(0.398, 2.652));

    // A: open-top-left angular apex + crossbar + lower-left stub
    float a_right = sd_quad2(
        q,
        vec2(21.036, 9.176),
        vec2(24.000, 14.652),
        vec2(23.125, 14.652),
        vec2(20.604, 9.974)
    );
    float a_stub = sd_quad2(
        q,
        vec2(19.132, 12.694),
        vec2(20.007, 12.694),
        vec2(18.947, 14.652),
        vec2(18.072, 14.652)
    );
    float a_bar = sd_quad2(
        q,
        vec2(19.132, 12.694),
        vec2(22.650, 12.694),
        vec2(22.650, 13.477),
        vec2(19.132, 13.477)
    );
    float d_a = min(a_right, min(a_stub, a_bar));

    float d2d = min(d_n, min(d_o, min(d_k, min(d_i, d_a))));
    return d2d * scale;
}

// Slowly floating zero-gravity transform into logo-local coordinates
vec3 to_logo_local(vec3 p_in, float t) {
    float bob_y = sin(t * 0.42) * 0.075;
    float drift_x = cos(t * 0.27) * 0.055;
    vec3 p = p_in - vec3(drift_x, bob_y, 0.0);

    float yaw = sin(t * 0.32) * 0.36;
    float pitch = sin(t * 0.22 + 1.0) * 0.14;
    float roll = cos(t * 0.19) * 0.055;

    vec2 rxz = rot2(p.xz, -yaw);
    p = vec3(rxz.x, p.y, rxz.y);
    vec2 ryz = rot2(vec2(p.y, p.z), -pitch);
    p = vec3(p.x, ryz.x, ryz.y);
    vec2 rxy = rot2(p.xy, -roll);
    return vec3(rxy.x, rxy.y, p.z);
}

vec3 rotate_dir_only(vec3 v_in, float t) {
    float yaw = sin(t * 0.32) * 0.36;
    float pitch = sin(t * 0.22 + 1.0) * 0.14;
    float roll = cos(t * 0.19) * 0.055;

    vec2 rxz = rot2(v_in.xz, -yaw);
    vec3 v = vec3(rxz.x, v_in.y, rxz.y);
    vec2 ryz = rot2(vec2(v.y, v.z), -pitch);
    v = vec3(v.x, ryz.x, ryz.y);
    vec2 rxy = rot2(v.xy, -roll);
    return vec3(rxy.x, rxy.y, v.z);
}

float map_nokia(vec3 p, float t) {
    vec3 lp = to_logo_local(p, t);
    float bound = sd_box3(lp, vec3(1.95, 0.56, 0.26));
    if (bound > 0.18) {
        return bound;
    }

    float d2 = nokia_2d(lp.xy);
    float half_depth = 0.115;
    float bevel = 0.016;
    vec2 w = vec2(d2, abs(lp.z) - half_depth);
    return min(max(w.x, w.y), 0.0) + length(max(w, vec2(0.0))) - bevel;
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0020, -0.0020);
    vec3 n = e.xyy * map_nokia(p + e.xyy, t)
        + e.yyx * map_nokia(p + e.yyx, t)
        + e.yxy * map_nokia(p + e.yxy, t)
        + e.xxx * map_nokia(p + e.xxx, t);
    return normalize(n);
}

vec3 eval_space_bg(vec3 rd, float t) {
    vec3 col = vec3(0.006, 0.008, 0.022);

    // Subtle Nokia 2023 kaleidoscopic nebula aura drifting slowly in deep space
    vec3 neb_p = rd * 2.4 + vec3(t * 0.018, -t * 0.012, t * 0.015);
    float n1 = fbm3_low(neb_p);
    float n2 = fbm3_low(neb_p * 1.6 + vec3(4.2, 1.9, 6.3));
    vec3 nokia_blue = vec3(0.0, 0.35, 1.0);
    vec3 nokia_cyan = vec3(0.08, 0.78, 0.98);
    vec3 nokia_violet = vec3(0.48, 0.18, 0.88);
    vec3 neb_col = mix(nokia_blue, mix(nokia_cyan, nokia_violet, n2), n1);
    col = col + neb_col * smoothstep(0.32, 0.85, n1) * 0.16;

    // Drifting multi-depth cosmic stars
    for (int layer = 0; layer < 2; layer = layer + 1) {
        float fl = float(layer);
        float scale = mix(110.0, 195.0, fl);
        vec3 drift_dir = normalize(rd + vec3(t * 0.004 * (fl + 1.0), 0.0, t * 0.003));
        vec3 cell = floor(drift_dir * scale);
        vec3 local = fract(drift_dir * scale) - 0.5;
        float h = hash31(cell + vec3(fl * 31.7));
        if (h > 0.987) {
            float twinkle = 0.65 + 0.35 * sin(t * (1.8 + h * 2.0) + h * 60.0);
            float star = (1.0 - smoothstep(0.0, 0.28, length(local))) * twinkle;
            vec3 tint = mix(vec3(0.72, 0.88, 1.0), vec3(0.95, 0.96, 1.0), fract(h * 19.3));
            col = col + tint * star * (1.2 - fl * 0.35);
        }
    }
    return col;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Camera starts on +Z looking at origin so NOKIA reads cleanly left-to-right; cursor orbits smoothly
    float cam_yaw = (mouse_n.x - 0.5) * 1.45;
    float cam_pitch = 0.06 + (mouse_n.y - 0.5) * 0.95;
    float cam_dist = 3.95;
    vec3 cam_pos = vec3(
        cam_dist * cos(cam_pitch) * sin(cam_yaw),
        cam_dist * sin(cam_pitch),
        cam_dist * cos(cam_pitch) * cos(cam_yaw)
    );
    vec3 look_at = vec3(0.0, 0.0, 0.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    vec3 col = eval_space_bg(rd, t);

    float dist = 0.0;
    float min_d = 10.0;
    bool hit = false;

    for (int i = 0; i < 68; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        float d = map_nokia(pos, t);
        min_d = min(min_d, d);
        if (d < 0.0015) {
            hit = true;
            break;
        }
        if (dist > 8.5) {
            break;
        }
        dist = dist + max(d * 0.85, 0.004);
    }

    vec3 nokia_blue = vec3(0.02, 0.42, 1.0);
    vec3 nokia_cyan = vec3(0.15, 0.88, 1.0);
    vec3 nokia_violet = vec3(0.62, 0.26, 1.0);

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        vec3 n_local = normalize(rotate_dir_only(n, t));
        vec3 hit_local = to_logo_local(hit_p, t);

        vec3 key_dir = normalize(vec3(0.55, 0.72, 0.80));
        vec3 fill_dir = normalize(vec3(-0.70, -0.35, 0.45));
        float diff_key = max(dot(n, key_dir), 0.0);
        float diff_fill = max(dot(n, fill_dir), 0.0);

        vec3 half_key = normalize(key_dir - rd);
        float spec = pow(max(dot(n, half_key), 0.0), 64.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.8);

        vec3 refl = reflect(rd, n);
        vec3 env_refl = eval_space_bg(refl, t) * 2.2;

        // Separate crisp pearlescent white/chrome front faces from glowing electric-blue bevel sides
        float face_mask = smoothstep(0.60, 0.92, abs(n_local.z));
        float wave_x = clamp((hit_local.x + 1.8) / 3.6, 0.0, 1.0);
        vec3 accent = mix(nokia_blue, mix(nokia_cyan, nokia_violet, sin(wave_x * 3.14159 + t * 0.5) * 0.5 + 0.5), 0.45);

        vec3 front_albedo = vec3(0.88, 0.93, 1.0);
        vec3 front_col = front_albedo * (0.28 + 0.78 * diff_key + 0.24 * diff_fill * accent)
            + env_refl * 0.35
            + vec3(1.0, 0.98, 1.0) * spec * 0.95;

        vec3 side_col = accent * (0.55 + 0.75 * diff_key + 0.4 * diff_fill)
            + nokia_cyan * fresnel * 1.1
            + vec3(0.85, 0.94, 1.0) * spec * 0.85;

        col = mix(side_col, front_col, face_mask) + accent * fresnel * 0.48;
    } else {
        // Soft electric-blue cosmic aura hugging the floating 3D letters
        float aura = exp(-max(min_d, 0.0) * 14.0);
        col = col + mix(nokia_blue, nokia_cyan, 0.35) * aura * 0.42;
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.38;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.34);
    return vec4(col, 1.0);
}
