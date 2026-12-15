// Crystal Cavern 3D — Raymarched subterranean cave with glowing amethyst & aquamarine crystals.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(123.34, 456.21));
    p = p + dot(p, p + 34.45);
    return fract(p.x * p.y);
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn cave_center(z: f32) -> vec2<f32> {
    return vec2<f32>(sin(z * 0.22) * 0.9, cos(z * 0.17) * 0.32);
}

// Sharp hexagonal 3D crystal prism SDF
fn sd_hex_prism(p: vec3<f32>, h: vec2<f32>) -> f32 {
    let k = vec3<f32>(-0.8660254, 0.5, 0.57735027);
    var ap = abs(p);
    let d_xy = ap.xy - 2.0 * min(dot(k.xy, ap.xy), 0.0) * k.xy;
    let d = vec2<f32>(
        length(d_xy - vec2<f32>(clamp(d_xy.x, -k.z * h.x, k.z * h.x), h.x)) * sign(d_xy.y - h.x),
        ap.z - h.y
    );
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

// Returns vec3<f32>(distance, material_id, color_seed): 0 = rock, 1 = crystal
fn map_cavern(p: vec3<f32>) -> vec3<f32> {
    let cxy = cave_center(p.z);
    let q = vec3<f32>(p.x - cxy.x, p.y - cxy.y, p.z);

    // Sculpted bumpy cavern walls
    let rock_noise = sin(p.x * 1.9 + sin(p.z * 0.7)) * 0.16
        + cos(p.y * 2.3 + p.z * 0.9) * 0.14
        + sin((p.x + p.y + p.z) * 4.2) * 0.05;
    let tunnel_r = length(vec2<f32>(q.x * 0.85, q.y * 1.15));
    let rock_d = 1.75 - tunnel_r + rock_noise;

    // Domain-repeated crystal clusters on floor and ceiling
    let cell_z = 1.75;
    let iz = floor(p.z / cell_z + 0.5);
    let rz = p.z - iz * cell_z;
    let side = select(-1.0, 1.0, q.x >= 0.0);
    let floor_sign = select(-1.0, 1.0, q.y >= 0.0);

    let seed = hash21(vec2<f32>(iz, side * 3.1 + floor_sign * 7.7));
    let cx = side * (0.72 + seed * 0.42);
    let cy = floor_sign * (1.28 + fract(seed * 5.3) * 0.22);

    var cp = vec3<f32>(q.x - cx, q.y - cy, rz);
    let tilt_z = (seed - 0.5) * 0.7 + side * floor_sign * -0.45;
    let r_xy = rot2(cp.xy, tilt_z);
    cp = vec3<f32>(r_xy.x, r_xy.y, cp.z);
    let r_yz = rot2(vec2<f32>(cp.y, cp.z), (fract(seed * 11.7) - 0.5) * 0.55);
    cp = vec3<f32>(cp.x, r_yz.x, r_yz.y);

    // Point crystal upward along Y -> swap Y/Z for hex prism
    let crystal_h = 0.42 + fract(seed * 17.3) * 0.42;
    let crystal_r = 0.09 + fract(seed * 23.1) * 0.06;
    // Taper tip slightly by shrinking radius near tip
    let tip_taper = clamp(abs(cp.y) / crystal_h, 0.0, 1.0);
    let prism = sd_hex_prism(vec3<f32>(cp.x, cp.z, cp.y), vec2<f32>(crystal_r * (1.0 - tip_taper * 0.35), crystal_h));

    if (prism < rock_d) {
        return vec3<f32>(prism, 1.0, seed);
    }
    return vec3<f32>(rock_d, 0.0, seed);
}

fn calc_normal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.0028, -0.0028);
    let n = e.xyy * map_cavern(p + e.xyy).x
        + e.yyx * map_cavern(p + e.yyx).x
        + e.yxy * map_cavern(p + e.yxy).x
        + e.xxx * map_cavern(p + e.xxx).x;
    return normalize(n);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    let cam_z = t * 1.45;
    let cxy = cave_center(cam_z);
    let steer = (mouse_n - vec2<f32>(0.5, 0.5)) * 0.55;
    let cam_pos = vec3<f32>(cxy.x + steer.x * 0.25, cxy.y + steer.y * 0.20, cam_z);

    let look_z = cam_z + 2.4;
    let lxy = cave_center(look_z);
    let look_at = vec3<f32>(lxy.x + steer.x * 0.85, lxy.y + steer.y * 0.65, look_z);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.5 + right * p_ndc.x + up * p_ndc.y);

    var dist = 0.0;
    var hit = false;
    var hit_res = vec3<f32>(0.0);
    var crystal_glow = vec3<f32>(0.0);

    let amethyst = vec3<f32>(0.68, 0.24, 1.0);
    let aqua = vec3<f32>(0.12, 0.90, 0.95);

    for (var i = 0; i < 64; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_cavern(pos);
        if (res.y > 0.5) {
            let tint = mix(amethyst, aqua, fract(res.z * 3.7));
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

    let fog_col = vec3<f32>(0.025, 0.022, 0.055);
    var col = fog_col;

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p);

        // Cursor-steered warm explorer lantern light ahead of camera
        let lantern_pos = cam_pos + fwd * 2.8 + right * steer.x * 1.4 + up * steer.y * 1.1;
        let l_vec = lantern_pos - hit_p;
        let l_dist = length(l_vec);
        let l_dir = l_vec / max(l_dist, 0.001);
        let atten = 1.0 / (1.0 + 0.14 * l_dist * l_dist);

        let diff = max(dot(n, l_dir), 0.0);
        let half_v = normalize(l_dir - rd);
        let spec = pow(max(dot(n, half_v), 0.0), 42.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        if (hit_res.y > 0.5) {
            // Faceted glowing bioluminescent crystal
            let c_tint = mix(amethyst, aqua, fract(hit_res.z * 3.7));
            let inner = 0.45 + 0.35 * sin(t * 1.6 + hit_res.z * 20.0);
            col = c_tint * (0.35 + inner * 0.65 + diff * 0.75 * atten)
                + vec3<f32>(0.90, 0.96, 1.0) * (spec * 1.1 + fresnel * 0.65);
        } else {
            // Wet mineral cave rock catching crystal & lantern light
            let rock_tint = vec3<f32>(0.08, 0.085, 0.11);
            let bounce = mix(amethyst, aqua, 0.5 + 0.5 * sin(hit_p.z * 0.8)) * 0.24;
            col = rock_tint * (0.25 + diff * atten * 2.2 * vec3<f32>(1.0, 0.82, 0.62))
                + bounce * (0.4 + 0.6 * fresnel)
                + vec3<f32>(0.5, 0.6, 0.8) * spec * 0.25 * atten;
        }

        let fog = exp(-dist * 0.11);
        col = mix(fog_col, col, fog);
    }

    col = col + min(crystal_glow, vec3<f32>(1.4)) * 0.28;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.44;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.42);
    return vec4<f32>(col, 1.0);
}
