// Molten Planet Core 3D — Fractured volcanic planetoid with glowing magma fissures and ember ring.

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

float ridged_fbm(vec3 p_in) {
    vec3 p = p_in;
    float sum = 0.0;
    float amp = 0.55;
    for (int i = 0; i < 4; i = i + 1) {
        float n = 1.0 - abs(noise3d(p) * 2.0 - 1.0);
        sum = sum + n * n * amp;
        p = p * 2.05 + vec3(7.3, 13.1, 5.9);
        amp = amp * 0.5;
    }
    return sum;
}

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Returns vec2(distance, crust_height)
vec2 map_planet(vec3 p_in, float t) {
    vec2 rxz = rot2(p_in.xz, t * 0.14);
    vec3 p = vec3(rxz.x, p_in.y, rxz.y);

    float r = length(p);
    vec3 dir = p / max(r, 0.0001);
    float crust = ridged_fbm(dir * 2.8 + vec3(0.0, t * 0.03, 0.0));
    // Invert ridged pattern slightly so tectonic plates have deep glowing fissures
    float plate = smoothstep(0.32, 0.72, crust);
    float d = r - (0.92 + plate * 0.09);
    return vec2(d * 0.75, plate);
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0022, -0.0022);
    vec3 n = e.xyy * map_planet(p + e.xyy, t).x
        + e.yyx * map_planet(p + e.yyx, t).x
        + e.yxy * map_planet(p + e.yxy, t).x
        + e.xxx * map_planet(p + e.xxx, t).x;
    return normalize(n);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    float yaw = (mouse_n.x - 0.5) * 1.4;
    float pitch = 0.26 + (mouse_n.y - 0.5) * 0.8;
    float cam_dist = 2.85;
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

    // Deep space background with stars
    vec3 col = mix(vec3(0.010, 0.006, 0.014), vec3(0.024, 0.010, 0.020), uv.y);
    vec3 s_cell = floor(rd * 165.0);
    float sh = fract(sin(dot(s_cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    if (sh > 0.992) {
        col = col + vec3(1.0, 0.88, 0.78) * (0.35 + 0.65 * fract(sh * 53.1));
    }

    float dist = 0.0;
    float min_d = 10.0;
    bool hit = false;
    float hit_plate = 0.0;

    for (int i = 0; i < 64; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_planet(pos, t);
        min_d = min(min_d, res.x);
        if (res.x < 0.0018) {
            hit = true;
            hit_plate = res.y;
            break;
        }
        if (dist > 6.5) {
            break;
        }
        dist = dist + res.x;
    }

    vec3 magma_hot = vec3(1.0, 0.88, 0.42);
    vec3 magma_mid = vec3(1.0, 0.30, 0.05);
    vec3 magma_deep = vec3(0.55, 0.05, 0.02);

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        vec3 l_dir = normalize(vec3(0.7, 0.5, -0.5));
        float diff = max(dot(n, l_dir), 0.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.4);

        // Dark basalt crust vs incandescent magma fissures
        float pulse = 0.85 + 0.25 * sin(t * 1.4 + hit_p.y * 3.5);
        float fissure = 1.0 - smoothstep(0.04, 0.48, hit_plate);
        vec3 magma_col = mix(magma_deep, mix(magma_mid, magma_hot, fissure), fissure) * pulse * 1.65;

        vec3 rock_col = vec3(0.045, 0.038, 0.042) * (0.25 + 0.9 * diff)
            + vec3(0.9, 0.28, 0.06) * fresnel * 0.45;
        col = mix(rock_col, magma_col, fissure);
    } else {
        // Fiery corona halo around the volcanic planetoid
        float corona = exp(-max(min_d, 0.0) * 9.5);
        col = col + vec3(1.0, 0.32, 0.08) * corona * 0.58;
    }

    // Tilted translucent glowing ember ring around the planet
    vec3 ring_n = normalize(vec3(0.18, 0.92, -0.34));
    float denom = dot(rd, ring_n);
    if (abs(denom) > 0.001) {
        float t_ring = -dot(cam_pos, ring_n) / denom;
        if (t_ring > 0.2 && (!hit || t_ring < dist)) {
            vec3 rp = cam_pos + rd * t_ring;
            float rr = length(rp);
            float ring_band = smoothstep(1.25, 1.38, rr) * (1.0 - smoothstep(1.75, 1.98, rr));
            if (ring_band > 0.001) {
                float ang = atan(rp.z, rp.x) - t * 0.25;
                float streaks = 0.55 + 0.45 * sin(rr * 26.0 + sin(ang * 3.0) * 2.0);
                float embers = smoothstep(0.75, 0.98, noise3d(rp * 7.5 + vec3(t * 0.4)));
                vec3 ring_col = mix(magma_mid, magma_hot, embers) * ring_band * streaks * 0.52;
                col = col + ring_col;
            }
        }
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.38);
    return vec4(col, 1.0);
}
