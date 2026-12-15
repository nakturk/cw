// Infinite Fractal Temple 3D — Recursive Menger-sponge cathedral with golden volumetric haze.

fn sd_cross(p: vec3<f32>) -> f32 {
    let ap = abs(p);
    let da = max(ap.x, ap.y);
    let db = max(ap.y, ap.z);
    let dc = max(ap.z, ap.x);
    return min(da, min(db, dc)) - 1.0;
}

// Returns vec2<f32>(distance, trap_detail)
fn map_temple(p_in: vec3<f32>) -> vec2<f32> {
    // Periodic 3D architectural bay repetition (period = 4.0)
    let period = 4.0;
    let q = p_in - period * floor(p_in / period + 0.5);

    var d = -1.0;
    var s = 0.5;
    var trap = 1.0;

    // 4-iteration recursive Menger cross-carving leaves central cross corridor open
    for (var i = 0; i < 4; i = i + 1) {
        let a = fract(q * s * 0.5 + 0.5) * 2.0 - 1.0;
        s = s * 3.0;
        let r = a * 3.0;
        let c = -sd_cross(r) / s;
        if (c > d) {
            d = c;
        }
        trap = min(trap, length(a));
    }

    return vec2<f32>(d, trap);
}

fn calc_normal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.0020, -0.0020);
    let n = e.xyy * map_temple(p + e.xyy).x
        + e.yyx * map_temple(p + e.yyx).x
        + e.yxy * map_temple(p + e.yxy).x
        + e.xxx * map_temple(p + e.xxx).x;
    return normalize(n);
}

fn calc_ao(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var w = 0.5;
    for (var i = 1; i <= 3; i = i + 1) {
        let h = 0.045 * f32(i);
        let d = map_temple(p + n * h).x;
        occ = occ + (h - d) * w;
        w = w * 0.55;
    }
    return clamp(1.0 - 2.4 * occ, 0.08, 1.0);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;
    let steer = (mouse_n - vec2<f32>(0.5, 0.5)) * 0.42;

    // Camera glides smoothly down the central vaulted nave
    let cam_pos = vec3<f32>(steer.x * 0.28 + sin(t * 0.25) * 0.08, steer.y * 0.26, t * 0.72);
    let look_at = cam_pos + vec3<f32>(steer.x * 0.9, steer.y * 0.75, 2.2);

    let fwd = normalize(look_at - cam_pos);
    let world_up = vec3<f32>(sin(t * 0.12) * 0.08, 1.0, 0.0);
    let right = normalize(cross(fwd, world_up));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    var dist = 0.0;
    var hit = false;
    var hit_trap = 0.0;
    var steps_taken = 0;

    for (var i = 0; i < 72; i = i + 1) {
        steps_taken = i;
        let pos = cam_pos + rd * dist;
        let res = map_temple(pos);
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

    let haze_col = vec3<f32>(0.09, 0.06, 0.04);
    let gold = vec3<f32>(1.0, 0.74, 0.34);
    var col = haze_col;

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p);
        let ao = calc_ao(hit_p, n);

        // Moving golden sanctuary light ahead in the corridor
        let light_pos = vec3<f32>(0.0, 0.15 * sin(t * 0.6), cam_pos.z + 2.8);
        let l_vec = light_pos - hit_p;
        let l_dist = length(l_vec);
        let l_dir = l_vec / max(l_dist, 0.001);
        let atten = 1.0 / (1.0 + 0.11 * l_dist * l_dist);

        let diff = max(dot(n, l_dir), 0.0);
        let half_v = normalize(l_dir - rd);
        let spec = pow(max(dot(n, half_v), 0.0), 32.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        // Carved obsidian-bronze stone with subtle gold filigree highlights
        let stone = mix(vec3<f32>(0.10, 0.085, 0.08), vec3<f32>(0.24, 0.18, 0.12), smoothstep(0.15, 0.65, hit_trap));
        let filigree = (1.0 - smoothstep(0.04, 0.18, hit_trap)) * 0.45;

        col = stone * (0.20 + diff * atten * 2.2 * gold) * ao
            + gold * spec * atten * 0.7 * ao
            + gold * filigree * ao
            + vec3<f32>(0.45, 0.65, 0.85) * fresnel * 0.18;

        let fog = exp(-dist * 0.13);
        col = mix(haze_col, col, fog);
    }

    // Volumetric golden dust haze proportional to ray depth & grazing steps
    let shaft = f32(steps_taken) / 72.0;
    col = col + gold * shaft * 0.24;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.40);
    return vec4<f32>(col, 1.0);
}
