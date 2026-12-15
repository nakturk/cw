// Bioluminescent Jellyfish 3D — Translucent pulsing jellyfish in deep sapphire ocean waters.

float hash31(vec3 p_in) {
    vec3 p = fract(p_in * vec3(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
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

// Evaluates one 3D jellyfish SDF: returns vec2(distance, part_id) (0 = bell, 1 = tentacles)
vec2 sd_jelly(vec3 p_in, float t, float phase) {
    float pulse = sin(t * 2.1 + phase);
    // Gentle swimming bob
    vec3 p = p_in - vec3(0.0, pulse * 0.12, 0.0);

    // Fluted hollow bell
    float r_xz = length(p.xz);
    float ang = atan(p.z, p.x);
    float contract = 1.0 + 0.14 * sin(t * 2.1 + phase - p.y * 2.2);
    float bell_r = 0.62 * contract;

    vec3 dome_p = vec3(p.x / contract, (p.y - 0.12) * 1.15, p.z / contract);
    float outer = length(dome_p) - 0.62;
    float inner = length(dome_p + vec3(0.0, 0.11, 0.0)) - 0.53;
    float ribs = 0.025 * cos(ang * 10.0) * (1.0 - smoothstep(-0.15, 0.35, p.y));
    float cutoff = -p.y - 0.10 + 0.04 * cos(ang * 10.0);
    float bell = max(max(outer + ribs, -inner), cutoff);

    // 6 undulating trailing tentacles inside and below the bell
    float tent = 10.0;
    for (int i = 0; i < 6; i = i + 1) {
        float fi = float(i);
        float ta = fi * 1.0471975 + 0.3;
        float rad = 0.22 + 0.08 * step(0.5, fract(fi * 0.5));
        float sway_x = sin(p.y * 3.4 + t * 2.1 + phase + fi * 1.3) * 0.14 * clamp(-p.y, 0.0, 1.8);
        float sway_z = cos(p.y * 2.9 + t * 1.8 + phase + fi * 2.1) * 0.14 * clamp(-p.y, 0.0, 1.8);
        float tx = cos(ta) * rad + sway_x;
        float tz = sin(ta) * rad + sway_z;

        float d_line = length(vec2(p.x - tx, p.z - tz));
        float y_clamp = max(p.y - 0.05, max(-1.65 - p.y, 0.0));
        float thickness = mix(0.036, 0.010, clamp(-p.y / 1.65, 0.0, 1.0));
        float dt = sqrt(d_line * d_line + y_clamp * y_clamp) - thickness;
        tent = min(tent, dt);
    }

    if (bell < tent) {
        return vec2(bell, 0.0);
    }
    return vec2(tent, 1.0);
}

vec2 map_scene(vec3 p, float t) {
    // Hero jellyfish tilted gracefully
    vec2 r1 = rot2(p.xy, 0.18 * sin(t * 0.35));
    vec3 p_hero = vec3(r1.x, r1.y, p.z);
    vec2 j1 = sd_jelly(p_hero, t, 0.0);

    // Distant smaller companion jellyfish
    vec3 p_c1 = (p - vec3(-2.1, 0.7, 2.8)) * 1.55;
    vec2 j2 = sd_jelly(p_c1, t, 2.2);
    vec2 j2_scaled = vec2(j2.x / 1.55, j2.y);

    vec3 p_c2 = (p - vec3(2.3, -0.5, 3.6)) * 1.85;
    vec2 j3 = sd_jelly(p_c2, t, 4.1);
    vec2 j3_scaled = vec2(j3.x / 1.85, j3.y);

    vec2 res = j1;
    if (j2_scaled.x < res.x) {
        res = j2_scaled;
    }
    if (j3_scaled.x < res.x) {
        res = j3_scaled;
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

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;
    float yaw = sin(t * 0.16) * 0.35 + (mouse_n.x - 0.5) * 1.1;
    float pitch = -0.10 + (mouse_n.y - 0.5) * 0.75;
    float cam_dist = 2.85;

    vec3 cam_pos = vec3(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch) - 0.25,
        -cam_dist * cos(pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, -0.25, 0.2);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    // Deep sapphire abyssal water + soft overhead god-ray gradient
    vec3 abyss_low = vec3(0.006, 0.014, 0.042);
    vec3 abyss_top = vec3(0.025, 0.085, 0.185);
    vec3 col = mix(abyss_low, abyss_top, smoothstep(-0.35, 0.85, rd.y));
    float shaft = pow(max(0.5 + 0.5 * sin(uv.x * 12.0 + t * 0.4 + uv.y * 3.0), 0.0), 4.0);
    col = col + vec3(0.05, 0.22, 0.36) * shaft * smoothstep(0.1, 0.9, uv.y) * 0.35;

    float dist = 0.0;
    bool hit = false;
    float hit_part = 0.0;
    vec3 bio_glow = vec3(0.0);

    vec3 cyan = vec3(0.10, 0.92, 1.0);
    vec3 violet = vec3(0.65, 0.24, 1.0);
    vec3 coral = vec3(1.0, 0.32, 0.62);

    for (int i = 0; i < 60; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_scene(pos, t);

        // Translucent volumetric bioluminescent glow accumulation
        vec3 glow_tint = mix(cyan, mix(violet, coral, clamp(-pos.y * 0.6, 0.0, 1.0)), 0.45);
        bio_glow = bio_glow + glow_tint * (0.011 / (0.045 + abs(res.x) * 3.2));

        if (res.x < 0.0025) {
            hit = true;
            hit_part = res.y;
            break;
        }
        if (dist > 12.0) {
            break;
        }
        dist = dist + max(res.x * 0.78, 0.015);
    }

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.2);
        float top_light = max(n.y * 0.5 + 0.5, 0.0);

        vec3 body_col = mix(violet, cyan, fresnel);
        vec3 tent_col = mix(coral, cyan, 0.5 + 0.5 * sin(hit_p.y * 4.0 - t * 2.5));
        vec3 surface_col = ((hit_part > 0.5) ? (tent_col) : (body_col));

        float fog = exp(-dist * 0.16);
        col = mix(col, surface_col * (0.45 + 0.75 * fresnel + 0.35 * top_light), fog);
    }

    col = col + min(bio_glow, vec3(1.6)) * 0.34;

    // 3D drifting bioluminescent marine snow specks
    for (int k = 0; k < 3; k = k + 1) {
        float fk = float(k);
        float d_plane = 1.6 + fk * 1.4;
        vec3 sp = cam_pos + rd * d_plane + vec3(0.0, -t * (0.12 + fk * 0.04), fk * 3.7);
        vec3 g = floor(sp * 5.0);
        vec3 f = fract(sp * 5.0) - 0.5;
        float rnd = hash31(g);
        if (rnd > 0.90) {
            float speck = 1.0 - smoothstep(0.0, 0.16, length(f));
            col = col + mix(cyan, coral, fract(rnd * 7.1)) * speck * 0.45;
        }
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.36);
    return vec4(col, 1.0);
}
