// Crystal Cavern 3D — Raymarched subterranean cave with glowing amethyst & aquamarine crystals.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(123.34, 456.21));
    p = p + dot(p, p + 34.45);
    return fract(p.x * p.y);
}

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec2 cave_center(float z) {
    return vec2(sin(z * 0.22) * 0.9, cos(z * 0.17) * 0.32);
}

// Sharp hexagonal 3D crystal prism SDF
float sd_hex_prism(vec3 p, vec2 h) {
    vec3 k = vec3(-0.8660254, 0.5, 0.57735027);
    vec3 ap = abs(p);
    vec2 d_xy = ap.xy - 2.0 * min(dot(k.xy, ap.xy), 0.0) * k.xy;
    vec2 d = vec2(
        length(d_xy - vec2(clamp(d_xy.x, -k.z * h.x, k.z * h.x), h.x)) * sign(d_xy.y - h.x),
        ap.z - h.y
    );
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0)));
}

// Returns vec3(distance, material_id, color_seed): 0 = rock, 1 = crystal
vec3 map_cavern(vec3 p) {
    vec2 cxy = cave_center(p.z);
    vec3 q = vec3(p.x - cxy.x, p.y - cxy.y, p.z);

    // Sculpted bumpy cavern walls
    float rock_noise = sin(p.x * 1.9 + sin(p.z * 0.7)) * 0.16
        + cos(p.y * 2.3 + p.z * 0.9) * 0.14
        + sin((p.x + p.y + p.z) * 4.2) * 0.05;
    float tunnel_r = length(vec2(q.x * 0.85, q.y * 1.15));
    float rock_d = 1.75 - tunnel_r + rock_noise;

    // Domain-repeated crystal clusters on floor and ceiling
    float cell_z = 1.75;
    float iz = floor(p.z / cell_z + 0.5);
    float rz = p.z - iz * cell_z;
    float side = ((q.x >= 0.0) ? (1.0) : (-1.0));
    float floor_sign = ((q.y >= 0.0) ? (1.0) : (-1.0));

    float seed = hash21(vec2(iz, side * 3.1 + floor_sign * 7.7));
    float cx = side * (0.72 + seed * 0.42);
    float cy = floor_sign * (1.28 + fract(seed * 5.3) * 0.22);

    vec3 cp = vec3(q.x - cx, q.y - cy, rz);
    float tilt_z = (seed - 0.5) * 0.7 + side * floor_sign * -0.45;
    vec2 r_xy = rot2(cp.xy, tilt_z);
    cp = vec3(r_xy.x, r_xy.y, cp.z);
    vec2 r_yz = rot2(vec2(cp.y, cp.z), (fract(seed * 11.7) - 0.5) * 0.55);
    cp = vec3(cp.x, r_yz.x, r_yz.y);

    // Point crystal upward along Y -> swap Y/Z for hex prism
    float crystal_h = 0.42 + fract(seed * 17.3) * 0.42;
    float crystal_r = 0.09 + fract(seed * 23.1) * 0.06;
    // Taper tip slightly by shrinking radius near tip
    float tip_taper = clamp(abs(cp.y) / crystal_h, 0.0, 1.0);
    float prism = sd_hex_prism(vec3(cp.x, cp.z, cp.y), vec2(crystal_r * (1.0 - tip_taper * 0.35), crystal_h));

    if (prism < rock_d) {
        return vec3(prism, 1.0, seed);
    }
    return vec3(rock_d, 0.0, seed);
}

vec3 calc_normal(vec3 p) {
    vec2 e = vec2(0.0028, -0.0028);
    vec3 n = e.xyy * map_cavern(p + e.xyy).x
        + e.yyx * map_cavern(p + e.yyx).x
        + e.yxy * map_cavern(p + e.yxy).x
        + e.xxx * map_cavern(p + e.xxx).x;
    return normalize(n);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    float cam_z = t * 1.45;
    vec2 cxy = cave_center(cam_z);
    vec2 steer = (mouse_n - vec2(0.5, 0.5)) * 0.55;
    vec3 cam_pos = vec3(cxy.x + steer.x * 0.25, cxy.y + steer.y * 0.20, cam_z);

    float look_z = cam_z + 2.4;
    vec2 lxy = cave_center(look_z);
    vec3 look_at = vec3(lxy.x + steer.x * 0.85, lxy.y + steer.y * 0.65, look_z);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.5 + right * p_ndc.x + up * p_ndc.y);

    float dist = 0.0;
    bool hit = false;
    vec3 hit_res = vec3(0.0);
    vec3 crystal_glow = vec3(0.0);

    vec3 amethyst = vec3(0.68, 0.24, 1.0);
    vec3 aqua = vec3(0.12, 0.90, 0.95);

    for (int i = 0; i < 64; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec3 res = map_cavern(pos);
        if (res.y > 0.5) {
            vec3 tint = mix(amethyst, aqua, fract(res.z * 3.7));
            crystal_glow = crystal_glow + tint * (0.012 / (0.06 + abs(res.x) * 2.5));
        }
        if (res.x < 0.0025) {
            hit = true;
            hit_res = res;
            break;
        }
        if (dist > 22.0) {
            break;
        }
        dist = dist + max(res.x * 0.78, 0.012);
    }

    vec3 fog_col = vec3(0.025, 0.022, 0.055);
    vec3 col = fog_col;

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p);

        // Cursor-steered warm explorer lantern light ahead of camera
        vec3 lantern_pos = cam_pos + fwd * 2.8 + right * steer.x * 1.4 + up * steer.y * 1.1;
        vec3 l_vec = lantern_pos - hit_p;
        float l_dist = length(l_vec);
        vec3 l_dir = l_vec / max(l_dist, 0.001);
        float atten = 1.0 / (1.0 + 0.14 * l_dist * l_dist);

        float diff = max(dot(n, l_dir), 0.0);
        vec3 half_v = normalize(l_dir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 42.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        if (hit_res.y > 0.5) {
            // Faceted glowing bioluminescent crystal
            vec3 c_tint = mix(amethyst, aqua, fract(hit_res.z * 3.7));
            float inner = 0.45 + 0.35 * sin(t * 1.6 + hit_res.z * 20.0);
            col = c_tint * (0.35 + inner * 0.65 + diff * 0.75 * atten)
                + vec3(0.90, 0.96, 1.0) * (spec * 1.1 + fresnel * 0.65);
        } else {
            // Wet mineral cave rock catching crystal & lantern light
            vec3 rock_tint = vec3(0.08, 0.085, 0.11);
            vec3 bounce = mix(amethyst, aqua, 0.5 + 0.5 * sin(hit_p.z * 0.8)) * 0.24;
            col = rock_tint * (0.25 + diff * atten * 2.2 * vec3(1.0, 0.82, 0.62))
                + bounce * (0.4 + 0.6 * fresnel)
                + vec3(0.5, 0.6, 0.8) * spec * 0.25 * atten;
        }

        float fog = exp(-dist * 0.11);
        col = mix(fog_col, col, fog);
    }

    col = col + min(crystal_glow, vec3(1.4)) * 0.28;

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.44;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.42);
    return vec4(col, 1.0);
}
