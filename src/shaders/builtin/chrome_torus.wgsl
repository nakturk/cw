// Liquid Chrome Knot 3D — Twisted iridescent liquid-chrome torus sculpture with studio reflections.

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn map_chrome(p_in: vec3<f32>, t: f32) -> f32 {
    // Rotate sculpture slowly in 3D
    let rxz = rot2(p_in.xz, t * 0.24);
    let ryz = rot2(vec2<f32>(p_in.y, rxz.y), sin(t * 0.32) * 0.35);
    let p = vec3<f32>(rxz.x, ryz.x, ryz.y);

    // Twisted ribbed torus knot-like profile
    let major_r = 0.86;
    let ang = atan2(p.z, p.x);
    let q_xy = vec2<f32>(length(p.xz) - major_r, p.y);
    let twist_q = rot2(q_xy, ang * 2.5 + t * 0.8);

    // Braided 3-lobe cross-section
    let lobe_ang = atan2(twist_q.y, twist_q.x);
    let ripple = 0.065 * cos(lobe_ang * 3.0) + 0.025 * sin(ang * 6.0 - t * 1.5);
    let torus_d = length(twist_q) - (0.24 + ripple);

    // 3 orbiting liquid-chrome droplets blending smoothly near the ring
    var d = torus_d;
    for (var i = 0; i < 3; i = i + 1) {
        let fi = f32(i);
        let oa = t * 0.75 + fi * 2.0943951;
        let orb_pos = vec3<f32>(cos(oa) * 1.18, sin(oa * 2.0) * 0.32, sin(oa) * 1.18);
        let orb_d = length(p - orb_pos) - 0.14;
        d = smin(d, orb_d, 0.18);
    }

    return d * 0.78;
}

fn calc_normal(p: vec3<f32>, t: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0018, -0.0018);
    let n = e.xyy * map_chrome(p + e.xyy, t)
        + e.yyx * map_chrome(p + e.yyx, t)
        + e.yxy * map_chrome(p + e.yxy, t)
        + e.xxx * map_chrome(p + e.xxx, t);
    return normalize(n);
}

// Rich procedural 3D studio environment for sharp metallic reflections
fn sample_studio(dir: vec3<f32>, t: f32, mouse_n: vec2<f32>) -> vec3<f32> {
    let shift = (mouse_n - vec2<f32>(0.5, 0.5)) * 1.2;
    let d = normalize(dir + vec3<f32>(shift.x * 0.25, shift.y * 0.25, 0.0));

    let base = mix(vec3<f32>(0.018, 0.022, 0.045), vec3<f32>(0.065, 0.075, 0.135), smoothstep(-0.4, 0.8, d.y));

    // Studio softbox light strips
    let strip1 = smoothstep(0.86, 0.97, sin(d.x * 3.5 + d.y * 2.2 + t * 0.3));
    let strip2 = smoothstep(0.88, 0.98, cos(d.z * 4.0 - d.y * 2.5 - t * 0.25));
    let horizon_band = exp(-abs(d.y) * 9.0);

    let cyan = vec3<f32>(0.18, 0.88, 1.0);
    let magenta = vec3<f32>(1.0, 0.24, 0.68);
    let gold = vec3<f32>(1.0, 0.78, 0.42);

    var env = base;
    env = env + cyan * strip1 * 1.45;
    env = env + magenta * strip2 * 1.35;
    env = env + gold * horizon_band * 0.65;
    return env;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    let yaw = (mouse_n.x - 0.5) * 1.4;
    let pitch = 0.34 + (mouse_n.y - 0.5) * 0.85;
    let cam_dist = 2.65;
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

    // Subtle dark studio backdrop with soft radial spotlight
    let bg_glow = exp(-length(p_ndc) * 1.15);
    var col = vec3<f32>(0.015, 0.018, 0.036) + vec3<f32>(0.04, 0.06, 0.12) * bg_glow;

    var dist = 0.0;
    var min_d = 10.0;
    var hit = false;

    for (var i = 0; i < 64; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let d = map_chrome(pos, t);
        min_d = min(min_d, d);
        if (d < 0.0015) {
            hit = true;
            break;
        }
        if (dist > 6.5) {
            break;
        }
        dist = dist + d;
    }

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let refl = reflect(rd, n);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.8);

        let studio_refl = sample_studio(refl, t, mouse_n);
        // Thin-film iridescent shift on grazing angles
        let irid = 0.55 + 0.45 * cos(6.28318 * (fresnel * 1.2 + hit_p.y * 0.4 + vec3<f32>(0.0, 0.28, 0.58)));

        let key_dir = normalize(vec3<f32>(0.6, 0.8, -0.5));
        let spec = pow(max(dot(refl, key_dir), 0.0), 42.0);

        col = studio_refl * mix(vec3<f32>(0.88, 0.92, 0.98), irid, 0.35 + 0.5 * fresnel);
        col = col + vec3<f32>(1.0, 0.96, 0.92) * spec * 0.95;
    } else {
        // Soft studio rim halo around chrome sculpture
        let halo = exp(-max(min_d, 0.0) * 11.0);
        col = col + vec3<f32>(0.18, 0.45, 0.72) * halo * 0.35;
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.36);
    return vec4<f32>(col, 1.0);
}
