// Molten Planet Core 3D — Fractured volcanic planetoid with glowing magma fissures and ember ring.

fn hash31(p_in: vec3<f32>) -> f32 {
    var p = fract(p_in * vec3<f32>(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

fn noise3d(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);

    let n000 = hash31(i + vec3<f32>(0.0, 0.0, 0.0));
    let n100 = hash31(i + vec3<f32>(1.0, 0.0, 0.0));
    let n010 = hash31(i + vec3<f32>(0.0, 1.0, 0.0));
    let n110 = hash31(i + vec3<f32>(1.0, 1.0, 0.0));
    let n001 = hash31(i + vec3<f32>(0.0, 0.0, 1.0));
    let n101 = hash31(i + vec3<f32>(1.0, 0.0, 1.0));
    let n011 = hash31(i + vec3<f32>(0.0, 1.0, 1.0));
    let n111 = hash31(i + vec3<f32>(1.0, 1.0, 1.0));

    let nx00 = mix(n000, n100, u.x);
    let nx10 = mix(n010, n110, u.x);
    let nx01 = mix(n001, n101, u.x);
    let nx11 = mix(n011, n111, u.x);
    return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

fn ridged_fbm(p_in: vec3<f32>) -> f32 {
    var p = p_in;
    var sum = 0.0;
    var amp = 0.55;
    for (var i = 0; i < 4; i = i + 1) {
        let n = 1.0 - abs(noise3d(p) * 2.0 - 1.0);
        sum = sum + n * n * amp;
        p = p * 2.05 + vec3<f32>(7.3, 13.1, 5.9);
        amp = amp * 0.5;
    }
    return sum;
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Returns vec2<f32>(distance, crust_height)
fn map_planet(p_in: vec3<f32>, t: f32) -> vec2<f32> {
    let rxz = rot2(p_in.xz, t * 0.14);
    let p = vec3<f32>(rxz.x, p_in.y, rxz.y);

    let r = length(p);
    let dir = p / max(r, 0.0001);
    let crust = ridged_fbm(dir * 2.8 + vec3<f32>(0.0, t * 0.03, 0.0));
    // Invert ridged pattern slightly so tectonic plates have deep glowing fissures
    let plate = smoothstep(0.32, 0.72, crust);
    let d = r - (0.92 + plate * 0.09);
    return vec2<f32>(d * 0.75, plate);
}

fn calc_normal(p: vec3<f32>, t: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0022, -0.0022);
    let n = e.xyy * map_planet(p + e.xyy, t).x
        + e.yyx * map_planet(p + e.yyx, t).x
        + e.yxy * map_planet(p + e.yxy, t).x
        + e.xxx * map_planet(p + e.xxx, t).x;
    return normalize(n);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    let yaw = (mouse_n.x - 0.5) * 1.4;
    let pitch = 0.26 + (mouse_n.y - 0.5) * 0.8;
    let cam_dist = 2.85;
    let cam_pos = vec3<f32>(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch),
        -cam_dist * cos(pitch) * cos(yaw)
    );
    let look_at = vec3<f32>(0.0, 0.0, 0.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.6 + right * p_ndc.x + up * p_ndc.y);

    // Deep space background with stars
    var col = mix(vec3<f32>(0.010, 0.006, 0.014), vec3<f32>(0.024, 0.010, 0.020), uv.y);
    let s_cell = floor(rd * 165.0);
    let sh = fract(sin(dot(s_cell, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
    if (sh > 0.992) {
        col = col + vec3<f32>(1.0, 0.88, 0.78) * (0.35 + 0.65 * fract(sh * 53.1));
    }

    var dist = 0.0;
    var min_d = 10.0;
    var hit = false;
    var hit_plate = 0.0;

    for (var i = 0; i < 64; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_planet(pos, t);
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

    let magma_hot = vec3<f32>(1.0, 0.88, 0.42);
    let magma_mid = vec3<f32>(1.0, 0.30, 0.05);
    let magma_deep = vec3<f32>(0.55, 0.05, 0.02);

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let l_dir = normalize(vec3<f32>(0.7, 0.5, -0.5));
        let diff = max(dot(n, l_dir), 0.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.4);

        // Dark basalt crust vs incandescent magma fissures
        let pulse = 0.85 + 0.25 * sin(t * 1.4 + hit_p.y * 3.5);
        let fissure = 1.0 - smoothstep(0.04, 0.48, hit_plate);
        let magma_col = mix(magma_deep, mix(magma_mid, magma_hot, fissure), fissure) * pulse * 1.65;

        let rock_col = vec3<f32>(0.045, 0.038, 0.042) * (0.25 + 0.9 * diff)
            + vec3<f32>(0.9, 0.28, 0.06) * fresnel * 0.45;
        col = mix(rock_col, magma_col, fissure);
    } else {
        // Fiery corona halo around the volcanic planetoid
        let corona = exp(-max(min_d, 0.0) * 9.5);
        col = col + vec3<f32>(1.0, 0.32, 0.08) * corona * 0.58;
    }

    // Tilted translucent glowing ember ring around the planet
    let ring_n = normalize(vec3<f32>(0.18, 0.92, -0.34));
    let denom = dot(rd, ring_n);
    if (abs(denom) > 0.001) {
        let t_ring = -dot(cam_pos, ring_n) / denom;
        if (t_ring > 0.2 && (!hit || t_ring < dist)) {
            let rp = cam_pos + rd * t_ring;
            let rr = length(rp);
            let ring_band = smoothstep(1.25, 1.38, rr) * (1.0 - smoothstep(1.75, 1.98, rr));
            if (ring_band > 0.001) {
                let ang = atan2(rp.z, rp.x) - t * 0.25;
                let streaks = 0.55 + 0.45 * sin(rr * 26.0 + sin(ang * 3.0) * 2.0);
                let embers = smoothstep(0.75, 0.98, noise3d(rp * 7.5 + vec3<f32>(t * 0.4)));
                let ring_col = mix(magma_mid, magma_hot, embers) * ring_band * streaks * 0.52;
                col = col + ring_col;
            }
        }
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.38);
    return vec4<f32>(col, 1.0);
}
