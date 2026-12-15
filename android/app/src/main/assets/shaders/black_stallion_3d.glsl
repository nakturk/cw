// Black Stallion 3D — Glossy obsidian stallion galloping across a wet golden twilight beach.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(127.1, 311.7));
    p = p + dot(p, p + 34.5);
    return fract(p.x * p.y);
}

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float sd_round_cone(vec3 p, vec3 a, vec3 b, float r1, float r2) {
    vec3 ba = b - a;
    float l2 = max(dot(ba, ba), 0.0001);
    float rr = r1 - r2;
    float a2 = max(l2 - rr * rr, 0.0001);
    float il2 = 1.0 / l2;

    vec3 pa = p - a;
    float y = dot(pa, ba);
    float z = y - l2;
    vec3 x_vec = pa * l2 - ba * y;
    float x2 = dot(x_vec, x_vec);
    float y2 = y * y * l2;
    float z2 = z * z * l2;

    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) {
        return sqrt(max(x2 + z2, 0.0)) * il2 - r2;
    }
    if (sign(y) * a2 * y2 < k) {
        return sqrt(max(x2 + y2, 0.0)) * il2 - r1;
    }
    return (sqrt(max(x2 * a2 * il2, 0.0)) + y * rr) * il2 - r1;
}

vec3 seg_dir(float ang) {
    return vec3(0.0, -cos(ang), sin(ang));
}

// Articulated 3-segment equine foreleg returning vec2(limb_d, hoof_d)
vec2 eval_foreleg(vec3 p, vec3 shoulder, float phase) {
    float sweep = sin(phase);
    float lift = max(cos(phase - 0.55), 0.0);

    float a0 = -0.34 + 0.48 * sweep;
    float a1 = 0.08 + 0.68 * sweep + 0.42 * lift;
    float a2 = a1 - 1.32 * lift - 0.12;
    float a3 = a2 + 0.34;

    vec3 j0 = shoulder;
    vec3 j1 = j0 + seg_dir(a0) * 0.25;
    vec3 j2 = j1 + seg_dir(a1) * 0.32;
    vec3 j3 = j2 + seg_dir(a2) * 0.27;
    vec3 j4 = j3 + seg_dir(a3) * 0.11;

    float upper = sd_round_cone(p, j0, j1, 0.098, 0.068);
    float forearm = sd_round_cone(p, j1, j2, 0.066, 0.040);
    float cannon = sd_round_cone(p, j2, j3, 0.038, 0.028);
    float pastern = sd_round_cone(p, j3, j4, 0.028, 0.035);

    float limb = smin(upper, forearm, 0.035);
    limb = smin(limb, cannon, 0.020);
    limb = smin(limb, pastern, 0.015);

    vec3 hoof_top = j4 - seg_dir(a3) * 0.03;
    float hoof = sd_round_cone(p, hoof_top, j4 + vec3(0.0, -0.02, 0.015), 0.038, 0.048);
    return vec2(limb, hoof);
}

// Articulated 3-segment equine hindleg with angled hock returning vec2(limb_d, hoof_d)
vec2 eval_hindleg(vec3 p, vec3 hip, float phase) {
    float sweep = sin(phase);
    float lift = max(cos(phase - 0.42), 0.0);

    float a0 = 0.56 + 0.48 * sweep;
    float a1 = -0.52 + 0.44 * sweep - 0.34 * lift;
    float a2 = 0.18 + 0.56 * sweep + 0.52 * lift;
    float a3 = a2 + 0.32;

    vec3 j0 = hip;
    vec3 j1 = j0 + seg_dir(a0) * 0.29;
    vec3 j2 = j1 + seg_dir(a1) * 0.34;
    vec3 j3 = j2 + seg_dir(a2) * 0.29;
    vec3 j4 = j3 + seg_dir(a3) * 0.11;

    float thigh = sd_round_cone(p, j0, j1, 0.135, 0.090);
    float gaskin = sd_round_cone(p, j1, j2, 0.088, 0.046);
    float cannon = sd_round_cone(p, j2, j3, 0.044, 0.030);
    float pastern = sd_round_cone(p, j3, j4, 0.030, 0.036);

    float limb = smin(thigh, gaskin, 0.042);
    limb = smin(limb, cannon, 0.022);
    limb = smin(limb, pastern, 0.015);

    vec3 hoof_top = j4 - seg_dir(a3) * 0.03;
    float hoof = sd_round_cone(p, hoof_top, j4 + vec3(0.0, -0.02, 0.015), 0.039, 0.050);
    return vec2(limb, hoof);
}

// Material IDs:
// 0 = wet twilight beach ground, 1 = glossy black stallion coat,
// 2 = wind-swept silky mane & tail, 3 = polished dark hoof, 4 = dark glossy eye
vec2 map_scene(vec3 p, float t) {
    float ground_d = p.y;
    vec2 res = vec2(ground_d, 0.0);

    // Bounding-sphere early-out around the galloping stallion
    float bound_d = length(p - vec3(0.0, 0.88, 0.0)) - 2.15;
    if (bound_d > 0.18) {
        if (bound_d < res.x) {
            res = vec2(bound_d, 1.0);
        }
        return res;
    }

    float g = t * 6.0;
    float bounce = sin(g + 0.5) * 0.065;
    float spine_pitch = cos(g + 0.25) * 0.085;

    // Transform into galloping spine frame
    vec3 bp = p - vec3(0.0, 0.90 + bounce, 0.0);
    vec2 r_yz = rot2(vec2(bp.y, bp.z), spine_pitch);
    bp = vec3(bp.x, r_yz.x, r_yz.y);

    // Sculpted narrow-but-deep equine barrel, chest, withers, and muscular hindquarters
    float torso_core = sd_round_cone(
        vec3(bp.x * 1.18, bp.y, bp.z),
        vec3(0.0, 0.01, -0.52),
        vec3(0.0, 0.04, 0.48),
        0.245,
        0.255
    ) / 1.18;
    float chest_front = sd_round_cone(
        bp,
        vec3(0.0, 0.00, 0.34),
        vec3(0.0, -0.05, 0.58),
        0.225,
        0.165
    );
    float rump = sd_round_cone(
        bp,
        vec3(0.0, 0.04, -0.35),
        vec3(0.0, 0.02, -0.66),
        0.225,
        0.165
    );

    // Paired pectoral, shoulder, and glute muscle definition
    vec3 sym_bp = vec3(abs(bp.x), bp.y, bp.z);
    float shoulder_m = sd_round_cone(
        sym_bp,
        vec3(0.10, 0.11, 0.36),
        vec3(0.13, -0.04, 0.48),
        0.115,
        0.105
    );
    float glute_m = sd_round_cone(
        sym_bp,
        vec3(0.10, 0.08, -0.44),
        vec3(0.13, -0.02, -0.60),
        0.125,
        0.115
    );

    float coat_d = smin(torso_core, chest_front, 0.11);
    coat_d = smin(coat_d, rump, 0.11);
    coat_d = smin(coat_d, shoulder_m, 0.08);
    coat_d = smin(coat_d, glute_m, 0.08);

    // Arched Friesian crest neck nodding rhythmically with gallop
    float nod = sin(g - 0.65) * 0.06;
    vec3 neck_p0 = vec3(0.0, 0.06, 0.44);
    vec3 neck_p1 = vec3(0.0, 0.34 + nod * 0.5, 0.68);
    vec3 neck_p2 = vec3(0.0, 0.56 + nod, 0.80);
    float neck_low = sd_round_cone(bp, neck_p0, neck_p1, 0.205, 0.148);
    float neck_high = sd_round_cone(bp, neck_p1, neck_p2, 0.148, 0.108);
    coat_d = smin(coat_d, neck_low, 0.08);
    coat_d = smin(coat_d, neck_high, 0.06);

    // Sculpted noble equine head, cheekbone jowl, tapered muzzle & pointed ears
    vec3 head_poll = neck_p2;
    vec3 head_brow = vec3(0.0, 0.50 + nod, 0.94);
    vec3 head_muzzle = vec3(0.0, 0.32 + nod, 1.12);
    float cranium = sd_round_cone(bp, head_poll, head_brow, 0.108, 0.092);
    float snout = sd_round_cone(bp, head_brow, head_muzzle, 0.088, 0.048);
    float jowl = sd_round_cone(sym_bp, vec3(0.045, 0.46 + nod, 0.86), vec3(0.032, 0.42 + nod, 0.96), 0.056, 0.042);
    float ear = sd_round_cone(sym_bp, vec3(0.054, 0.61 + nod, 0.82), vec3(0.062, 0.72 + nod, 0.86), 0.028, 0.008);

    float head_d = smin(cranium, snout, 0.035);
    head_d = smin(head_d, jowl, 0.03);
    head_d = smin(head_d, ear, 0.015);
    coat_d = smin(coat_d, head_d, 0.04);

    // Glossy dark equine eyes
    float eye_d = length(sym_bp - vec3(0.072, 0.51 + nod, 0.92)) - 0.019;

    // 4-beat gallop articulated legs in world/horse space (relative to bounce)
    vec3 lp = p - vec3(0.0, bounce, 0.0);
    vec2 fl = eval_foreleg(lp, vec3(-0.15, 0.86 + sin(spine_pitch) * 0.25, 0.46), g + 2.65);
    vec2 fr = eval_foreleg(lp, vec3(0.15, 0.86 + sin(spine_pitch) * 0.25, 0.46), g + 3.50);
    vec2 hl = eval_hindleg(lp, vec3(-0.15, 0.92 - sin(spine_pitch) * 0.25, -0.54), g);
    vec2 hr = eval_hindleg(lp, vec3(0.15, 0.92 - sin(spine_pitch) * 0.25, -0.54), g + 0.85);

    coat_d = smin(coat_d, fl.x, 0.055);
    coat_d = smin(coat_d, fr.x, 0.055);
    coat_d = smin(coat_d, hl.x, 0.065);
    coat_d = smin(coat_d, hr.x, 0.065);

    float hooves_d = min(min(fl.y, fr.y), min(hl.y, hr.y));

    // Wind-swept flowing mane along the neck crest
    float mane_wave = sin(bp.z * 16.0 + t * 14.0) * 0.042 + sin(bp.y * 12.0 + t * 9.0) * 0.025;
    vec3 mane_p = bp - vec3(-0.045 + mane_wave, 0.0, 0.0);
    float mane_a = sd_round_cone(mane_p, vec3(0.0, 0.22, 0.42), vec3(0.0, 0.46 + nod * 0.5, 0.64), 0.065, 0.050);
    float mane_b = sd_round_cone(mane_p, vec3(0.0, 0.46 + nod * 0.5, 0.64), vec3(0.0, 0.63 + nod, 0.78), 0.050, 0.032);
    float mane_rip = 0.010 * sin(bp.z * 34.0 + bp.y * 22.0 + t * 18.0);
    float mane_d = min(mane_a, mane_b) + mane_rip;

    // Dramatic streaming tail billowing behind the stallion
    float t_wave_x = sin(bp.z * 7.5 + t * 11.0) * 0.08 * clamp(-bp.z - 0.65, 0.0, 1.0);
    float t_wave_y = cos(bp.z * 6.5 + t * 10.0) * 0.05 * clamp(-bp.z - 0.65, 0.0, 1.0);
    vec3 tail_root = vec3(0.0, 0.11, -0.66);
    vec3 tail_mid = vec3(t_wave_x * 0.5, 0.08 + t_wave_y * 0.5, -1.04);
    vec3 tail_tip = vec3(t_wave_x, -0.14 + t_wave_y, -1.48);
    float tail_1 = sd_round_cone(bp, tail_root, tail_mid, 0.062, 0.088);
    float tail_2 = sd_round_cone(bp, tail_mid, tail_tip, 0.088, 0.020);
    float tail_strands = 0.011 * sin(bp.y * 38.0 + bp.x * 26.0 + t * 16.0);
    float tail_d = smin(tail_1, tail_2, 0.04) + tail_strands;

    float hair_d = min(mane_d, tail_d);

    if (coat_d < res.x) {
        res = vec2(coat_d, 1.0);
    }
    if (hair_d < res.x) {
        res = vec2(hair_d, 2.0);
    }
    if (hooves_d < res.x) {
        res = vec2(hooves_d, 3.0);
    }
    if (eye_d < res.x) {
        res = vec2(eye_d, 4.0);
    }
    return res;
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0022, -0.0022);
    vec3 n = e.xyy * map_scene(p + e.xyy, t).x
        + e.yyx * map_scene(p + e.yyx, t).x
        + e.yxy * map_scene(p + e.yxy, t).x
        + e.xxx * map_scene(p + e.xxx, t).x;
    return normalize(n);
}

vec3 eval_sky(vec3 rd) {
    vec3 sun_dir = normalize(vec3(-0.55, 0.19, -0.81));
    float sun_dot = max(dot(rd, sun_dir), 0.0);

    vec3 sky_low = vec3(0.92, 0.45, 0.24);
    vec3 sky_mid = vec3(0.34, 0.22, 0.36);
    vec3 sky_top = vec3(0.06, 0.10, 0.22);

    vec3 sky = mix(sky_low, sky_mid, smoothstep(0.0, 0.24, max(rd.y, 0.0)));
    sky = mix(sky, sky_top, smoothstep(0.20, 0.65, max(rd.y, 0.0)));
    sky = sky + vec3(1.0, 0.70, 0.35) * pow(sun_dot, 8.0) * 0.48;
    sky = sky + vec3(1.0, 0.94, 0.80) * smoothstep(0.9965, 0.9992, sun_dot) * 1.5;
    return sky;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Dramatic low 3/4 side-front tracking camera; cursor smoothly orbits 360 deg
    float yaw = 1.25 + sin(t * 0.15) * 0.14 + (mouse_n.x - 0.5) * 3.14;
    float pitch = 0.16 + (mouse_n.y - 0.5) * 0.62;
    float cam_dist = 3.15;
    vec3 cam_pos = vec3(
        cam_dist * cos(pitch) * sin(yaw),
        max(cam_dist * sin(pitch) + 0.78, 0.25),
        cam_dist * cos(pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, 0.78, 0.12);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.60 + right * p_ndc.x + up * p_ndc.y);

    vec3 sun_dir = normalize(vec3(-0.55, 0.19, -0.81));
    vec3 key_dir = normalize(vec3(0.55, 0.78, 0.35));

    float dist = 0.0;
    bool hit = false;
    float mat_id = 0.0;

    for (int i = 0; i < 72; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_scene(pos, t);
        if (res.x < 0.002) {
            hit = true;
            mat_id = res.y;
            break;
        }
        if (dist > 36.0) {
            break;
        }
        dist = dist + max(res.x * 0.78, 0.01);
    }

    vec3 col = eval_sky(rd);
    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);
        float rim_sun = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.4) * smoothstep(-0.3, 0.6, dot(-rd, sun_dir));

        if (mat_id < 0.5) {
            // Wet reflective twilight beach / shallow water scrolling at gallop speed
            float wz = hit_p.z + t * 9.5;
            float ripple = sin(hit_p.x * 9.0 + wz * 4.5) * 0.012 + cos(wz * 7.0 - hit_p.x * 5.0) * 0.010;
            vec3 wn = normalize(vec3(ripple, 1.0, ripple * 0.8));
            vec3 refl = reflect(rd, wn);
            vec3 sky_refl = eval_sky(refl);
            float water_fres = 0.08 + 0.85 * pow(max(1.0 - max(dot(wn, -rd), 0.0), 0.0), 3.6);

            // Soft grounded gallop contact shadow beneath the stallion
            float shadow_ell = length(vec2(hit_p.x * 1.6, hit_p.z * 0.75));
            float contact_shadow = 1.0 - (1.0 - smoothstep(0.25, 1.35, shadow_ell)) * 0.72;

            vec3 sand_base = vec3(0.045, 0.036, 0.038);
            col = mix(sand_base, sky_refl * 0.62, water_fres) * contact_shadow;
        } else if (mat_id < 1.5) {
            // Glossy obsidian-black equine coat with dual-lobe satin + clearcoat sheen
            float diff_sun = max(dot(n, sun_dir), 0.0);
            float diff_key = max(dot(n, key_dir), 0.0);
            float sky_fill = max(n.y * 0.5 + 0.5, 0.0);

            vec3 half_sun = normalize(sun_dir - rd);
            vec3 half_key = normalize(key_dir - rd);
            float satin_sheen = pow(max(dot(n, half_key), 0.0), 20.0);
            float glossy_coat = pow(max(dot(n, half_key), 0.0), 110.0) + pow(max(dot(n, half_sun), 0.0), 95.0) * 1.4;

            vec3 refl = reflect(rd, n);
            vec3 env_refl = eval_sky(refl);

            vec3 ebony = vec3(0.012, 0.013, 0.018);
            vec3 warm_rim = vec3(1.0, 0.64, 0.30);
            vec3 cool_rim = vec3(0.42, 0.56, 0.82);

            col = ebony * (0.6 + diff_key * 1.4 + diff_sun * vec3(1.4, 0.9, 0.6))
                + vec3(0.10, 0.12, 0.16) * satin_sheen * 0.55
                + env_refl * (0.04 + 0.32 * fresnel)
                + vec3(1.0, 0.92, 0.82) * glossy_coat * 0.65
                + warm_rim * rim_sun * 0.68
                + cool_rim * fresnel * sky_fill * 0.28;
        } else if (mat_id < 2.5) {
            // Silky wind-swept black mane & tail with anisotropic rim shimmer
            float diff_key = max(dot(n, key_dir), 0.0);
            vec3 half_key = normalize(key_dir - rd);
            float silk_spec = pow(max(dot(n, half_key), 0.0), 36.0);
            vec3 hair_base = vec3(0.010, 0.011, 0.016);
            col = hair_base * (0.7 + diff_key * 1.2)
                + vec3(0.45, 0.52, 0.68) * silk_spec * 0.35
                + vec3(1.0, 0.68, 0.36) * rim_sun * 0.58;
        } else if (mat_id < 3.5) {
            // Polished dark keratin hooves
            float diff_key = max(dot(n, key_dir), 0.0);
            vec3 half_key = normalize(key_dir - rd);
            float spec = pow(max(dot(n, half_key), 0.0), 55.0);
            col = vec3(0.025, 0.024, 0.028) * (0.5 + diff_key) + vec3(0.9, 0.85, 0.8) * spec * 0.5;
        } else {
            // Glossy dark horse eye with bright catchlight
            vec3 half_key = normalize(key_dir - rd);
            float catchlight = pow(max(dot(n, half_key), 0.0), 180.0);
            col = vec3(0.008, 0.006, 0.005) + vec3(1.0, 0.98, 0.95) * catchlight * 2.2;
        }

        float fog = exp(-dist * 0.028);
        col = mix(eval_sky(rd), col, fog);
    }

    // Golden twilight mist / kicked-up water spray around the galloping hooves
    vec3 spray_center = vec3(0.0, 0.16, -0.35);
    float spray_proj = dot(spray_center - cam_pos, rd);
    if (spray_proj > 0.2 && (!hit || spray_proj < dist + 0.6)) {
        vec3 sp = cam_pos + rd * spray_proj;
        vec3 s_off = sp - spray_center;
        float swirl = sin(s_off.z * 5.0 + t * 8.0) * 0.15;
        float s_rad = length(vec2(s_off.x * 0.75, (s_off.y - swirl * 0.2) * 1.4));
        float spray_mask = exp(-s_rad * 2.1) * exp(-abs(s_off.z) * 0.65);
        col = col + vec3(0.92, 0.62, 0.42) * spray_mask * 0.24;
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.38;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.34);
    return vec4(col, 1.0);
}
