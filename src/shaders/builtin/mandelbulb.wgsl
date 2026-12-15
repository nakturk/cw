// Mandelbulb Fractal 3D — Raymarched power-8 fractal with iridescent orbit-trap shading.

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Returns vec3<f32>(distance_estimate, min_radius_trap, axis_trap)
fn map_bulb(p_in: vec3<f32>, t: f32) -> vec3<f32> {
    let rxz = rot2(vec2<f32>(p_in.x, p_in.z), t * 0.14);
    let p = vec3<f32>(rxz.x, p_in.y, rxz.y);

    var z = p;
    var dr = 1.0;
    var r = 0.0;
    var trap_r = 100.0;
    var trap_y = 100.0;

    for (var i = 0; i < 7; i = i + 1) {
        r = length(z);
        if (r > 2.2) {
            break;
        }
        trap_r = min(trap_r, r);
        trap_y = min(trap_y, abs(z.y) + 0.15 * abs(z.x));

        let safe_r = max(r, 0.0001);
        let theta = acos(clamp(z.z / safe_r, -1.0, 1.0));
        let phi = atan2(z.y, z.x);

        let r7 = pow(safe_r, 7.0);
        dr = r7 * 8.0 * dr + 1.0;

        let zr = r7 * safe_r;
        let n_theta = theta * 8.0;
        let n_phi = phi * 8.0;
        let sin_t = sin(n_theta);

        z = zr * vec3<f32>(sin_t * cos(n_phi), sin_t * sin(n_phi), cos(n_theta)) + p;
    }

    let safe_r = max(r, 0.0001);
    let de = 0.5 * log(safe_r) * safe_r / max(dr, 0.0001);
    return vec3<f32>(de, trap_r, trap_y);
}

fn calc_normal(p: vec3<f32>, t: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0014, -0.0014);
    let n = e.xyy * map_bulb(p + e.xyy, t).x
        + e.yyx * map_bulb(p + e.yyx, t).x
        + e.yxy * map_bulb(p + e.yxy, t).x
        + e.xxx * map_bulb(p + e.xxx, t).x;
    return normalize(n);
}

fn calc_ao(p: vec3<f32>, n: vec3<f32>, t: f32) -> f32 {
    var occ = 0.0;
    var weight = 0.5;
    for (var i = 1; i <= 3; i = i + 1) {
        let h = 0.028 * f32(i);
        let d = map_bulb(p + n * h, t).x;
        occ = occ + (h - d) * weight;
        weight = weight * 0.55;
    }
    return clamp(1.0 - 2.6 * occ, 0.08, 1.0);
}

fn palette(x: f32) -> vec3<f32> {
    let a = vec3<f32>(0.50, 0.50, 0.55);
    let b = vec3<f32>(0.45, 0.42, 0.45);
    let c = vec3<f32>(1.00, 1.00, 1.00);
    let d = vec3<f32>(0.08, 0.26, 0.58);
    return a + b * cos(6.28318 * (c * x + d));
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Orbital 3D camera steered gently by cursor
    let yaw = t * 0.12 + (mouse_n.x - 0.5) * 1.4;
    let pitch = 0.35 + (mouse_n.y - 0.5) * 0.9;
    let cam_dist = 2.45;
    let cam_pos = vec3<f32>(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch),
        cam_dist * cos(pitch) * cos(yaw)
    );
    let look_at = vec3<f32>(0.0, 0.0, 0.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.65 + right * p_ndc.x + up * p_ndc.y);

    // Deep cosmic background gradient + subtle star specks
    var col = mix(vec3<f32>(0.012, 0.016, 0.036), vec3<f32>(0.030, 0.018, 0.055), uv.y);
    let star_dir = floor(rd * 160.0);
    let star_h = fract(sin(dot(star_dir, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
    if (star_h > 0.992) {
        col = col + vec3<f32>(0.75, 0.85, 1.0) * (0.35 + 0.65 * fract(star_h * 91.7));
    }

    var dist = 0.0;
    var min_d = 10.0;
    var hit = false;
    var hit_res = vec3<f32>(0.0);

    for (var i = 0; i < 68; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_bulb(pos, t);
        min_d = min(min_d, res.x);
        if (res.x < 0.0012) {
            hit = true;
            hit_res = res;
            break;
        }
        if (dist > 6.5) {
            break;
        }
        dist = dist + res.x * 0.85;
    }

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let ao = calc_ao(hit_p, n, t);

        let key_dir = normalize(vec3<f32>(0.65, 0.82, 0.55));
        let fill_dir = normalize(vec3<f32>(-0.7, -0.3, -0.5));
        let diff_key = max(dot(n, key_dir), 0.0);
        let diff_fill = max(dot(n, fill_dir), 0.0);
        let half_v = normalize(key_dir - rd);
        let spec = pow(max(dot(n, half_v), 0.0), 36.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        let trap_col = palette(hit_res.y * 1.45 + hit_res.z * 0.55 + t * 0.03);
        let rim_col = vec3<f32>(0.35, 0.82, 1.0);
        let warm_key = vec3<f32>(1.0, 0.90, 0.78);

        col = trap_col * (0.22 + 0.95 * diff_key * warm_key + 0.25 * diff_fill * vec3<f32>(0.45, 0.55, 0.95)) * ao;
        col = col + warm_key * spec * 0.65 * ao;
        col = col + rim_col * fresnel * 0.72;
    } else {
        // Soft atmospheric aura around fractal silhouette
        let aura = exp(-max(min_d, 0.0) * 14.0);
        col = col + vec3<f32>(0.18, 0.52, 0.92) * aura * 0.55;
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.35);
    return vec4<f32>(col, 1.0);
}
