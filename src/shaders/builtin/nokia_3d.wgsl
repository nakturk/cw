// Nokia 3D — Slowly floating 3D extruded 2023 Nokia wordmark in deep cosmic space.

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

fn fbm3_low(p_in: vec3<f32>) -> f32 {
    var p = p_in;
    var val = 0.0;
    var amp = 0.5;
    for (var i = 0; i < 3; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.05 + vec3<f32>(11.3, 7.1, 17.7);
        amp = amp * 0.5;
    }
    return val;
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn sd_box2(p: vec2<f32>, b: vec2<f32>) -> f32 {
    let d = abs(p) - b;
    return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}

fn sd_box3(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let d = abs(p) - b;
    return length(max(d, vec3<f32>(0.0))) + min(max(d.x, max(d.y, d.z)), 0.0);
}

fn sd_quad2(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>, d: vec2<f32>) -> f32 {
    let e0 = b - a;
    let w0 = p - a;
    let e1 = c - b;
    let w1 = p - b;
    let e2 = d - c;
    let w2 = p - c;
    let e3 = a - d;
    let w3 = p - d;

    let pq0 = w0 - e0 * clamp(dot(w0, e0) / max(dot(e0, e0), 0.00001), 0.0, 1.0);
    let pq1 = w1 - e1 * clamp(dot(w1, e1) / max(dot(e1, e1), 0.00001), 0.0, 1.0);
    let pq2 = w2 - e2 * clamp(dot(w2, e2) / max(dot(e2, e2), 0.00001), 0.0, 1.0);
    let pq3 = w3 - e3 * clamp(dot(w3, e3) / max(dot(e3, e3), 0.00001), 0.0, 1.0);

    var dist2 = min(dot(pq0, pq0), dot(pq1, pq1));
    dist2 = min(dist2, min(dot(pq2, pq2), dot(pq3, pq3)));

    let c0 = e0.x * w0.y - e0.y * w0.x;
    let c1 = e1.x * w1.y - e1.y * w1.x;
    let c2 = e2.x * w2.y - e2.y * w2.x;
    let c3 = e3.x * w3.y - e3.y * w3.x;

    let all_pos = (c0 > 0.0) && (c1 > 0.0) && (c2 > 0.0) && (c3 > 0.0);
    let all_neg = (c0 < 0.0) && (c1 < 0.0) && (c2 < 0.0) && (c3 < 0.0);
    let sgn = select(1.0, -1.0, all_pos || all_neg);
    return sgn * sqrt(dist2);
}

// Exact 2023 Nokia deconstructed wordmark SDF in SVG [0..24]x[0..24] coordinates
fn nokia_2d(p_world: vec2<f32>) -> f32 {
    let scale = 0.145;
    let q = vec2<f32>(p_world.x / scale + 12.0, 12.0 - p_world.y / scale);

    // N: vertical left stem + open diagonal
    let n_stem = sd_box2(q - vec2<f32>(0.406, 11.914), vec2<f32>(0.406, 2.738));
    let n_diag = sd_quad2(
        q,
        vec2<f32>(0.0, 9.176),
        vec2<f32>(5.030, 13.688),
        vec2<f32>(5.030, 14.823),
        vec2<f32>(0.0, 10.305)
    );
    let d_n = min(n_stem, n_diag);

    // O: geometric circular ring
    let d_o = abs(length(q - vec2<f32>(8.093, 12.0)) - 2.360) - 0.388;

    // K: symmetric open chevron
    let ky = abs(q.y - 12.0);
    let d_k = sd_quad2(
        vec2<f32>(q.x, ky),
        vec2<f32>(11.442, 0.0),
        vec2<f32>(12.622, 0.0),
        vec2<f32>(15.578, 2.652),
        vec2<f32>(14.394, 2.652)
    );

    // I: clean vertical pillar
    let d_i = sd_box2(q - vec2<f32>(16.988, 12.0), vec2<f32>(0.398, 2.652));

    // A: open-top-left angular apex + crossbar + lower-left stub
    let a_right = sd_quad2(
        q,
        vec2<f32>(21.036, 9.176),
        vec2<f32>(24.000, 14.652),
        vec2<f32>(23.125, 14.652),
        vec2<f32>(20.604, 9.974)
    );
    let a_stub = sd_quad2(
        q,
        vec2<f32>(19.132, 12.694),
        vec2<f32>(20.007, 12.694),
        vec2<f32>(18.947, 14.652),
        vec2<f32>(18.072, 14.652)
    );
    let a_bar = sd_quad2(
        q,
        vec2<f32>(19.132, 12.694),
        vec2<f32>(22.650, 12.694),
        vec2<f32>(22.650, 13.477),
        vec2<f32>(19.132, 13.477)
    );
    let d_a = min(a_right, min(a_stub, a_bar));

    let d2d = min(d_n, min(d_o, min(d_k, min(d_i, d_a))));
    return d2d * scale;
}

// Slowly floating zero-gravity transform into logo-local coordinates
fn to_logo_local(p_in: vec3<f32>, t: f32) -> vec3<f32> {
    let bob_y = sin(t * 0.42) * 0.075;
    let drift_x = cos(t * 0.27) * 0.055;
    var p = p_in - vec3<f32>(drift_x, bob_y, 0.0);

    let yaw = sin(t * 0.32) * 0.36;
    let pitch = sin(t * 0.22 + 1.0) * 0.14;
    let roll = cos(t * 0.19) * 0.055;

    let rxz = rot2(p.xz, -yaw);
    p = vec3<f32>(rxz.x, p.y, rxz.y);
    let ryz = rot2(vec2<f32>(p.y, p.z), -pitch);
    p = vec3<f32>(p.x, ryz.x, ryz.y);
    let rxy = rot2(p.xy, -roll);
    return vec3<f32>(rxy.x, rxy.y, p.z);
}

fn rotate_dir_only(v_in: vec3<f32>, t: f32) -> vec3<f32> {
    let yaw = sin(t * 0.32) * 0.36;
    let pitch = sin(t * 0.22 + 1.0) * 0.14;
    let roll = cos(t * 0.19) * 0.055;

    let rxz = rot2(v_in.xz, -yaw);
    var v = vec3<f32>(rxz.x, v_in.y, rxz.y);
    let ryz = rot2(vec2<f32>(v.y, v.z), -pitch);
    v = vec3<f32>(v.x, ryz.x, ryz.y);
    let rxy = rot2(v.xy, -roll);
    return vec3<f32>(rxy.x, rxy.y, v.z);
}

fn map_nokia(p: vec3<f32>, t: f32) -> f32 {
    let lp = to_logo_local(p, t);
    let bound = sd_box3(lp, vec3<f32>(1.95, 0.56, 0.26));
    if (bound > 0.18) {
        return bound;
    }

    let d2 = nokia_2d(lp.xy);
    let half_depth = 0.115;
    let bevel = 0.016;
    let w = vec2<f32>(d2, abs(lp.z) - half_depth);
    return min(max(w.x, w.y), 0.0) + length(max(w, vec2<f32>(0.0))) - bevel;
}

fn calc_normal(p: vec3<f32>, t: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0020, -0.0020);
    let n = e.xyy * map_nokia(p + e.xyy, t)
        + e.yyx * map_nokia(p + e.yyx, t)
        + e.yxy * map_nokia(p + e.yxy, t)
        + e.xxx * map_nokia(p + e.xxx, t);
    return normalize(n);
}

fn eval_space_bg(rd: vec3<f32>, t: f32) -> vec3<f32> {
    var col = vec3<f32>(0.006, 0.008, 0.022);

    // Subtle Nokia 2023 kaleidoscopic nebula aura drifting slowly in deep space
    let neb_p = rd * 2.4 + vec3<f32>(t * 0.018, -t * 0.012, t * 0.015);
    let n1 = fbm3_low(neb_p);
    let n2 = fbm3_low(neb_p * 1.6 + vec3<f32>(4.2, 1.9, 6.3));
    let nokia_blue = vec3<f32>(0.0, 0.35, 1.0);
    let nokia_cyan = vec3<f32>(0.08, 0.78, 0.98);
    let nokia_violet = vec3<f32>(0.48, 0.18, 0.88);
    let neb_col = mix(nokia_blue, mix(nokia_cyan, nokia_violet, n2), n1);
    col = col + neb_col * smoothstep(0.32, 0.85, n1) * 0.16;

    // Drifting multi-depth cosmic stars
    for (var layer = 0; layer < 2; layer = layer + 1) {
        let fl = f32(layer);
        let scale = mix(110.0, 195.0, fl);
        let drift_dir = normalize(rd + vec3<f32>(t * 0.004 * (fl + 1.0), 0.0, t * 0.003));
        let cell = floor(drift_dir * scale);
        let local = fract(drift_dir * scale) - 0.5;
        let h = hash31(cell + vec3<f32>(fl * 31.7));
        if (h > 0.987) {
            let twinkle = 0.65 + 0.35 * sin(t * (1.8 + h * 2.0) + h * 60.0);
            let star = (1.0 - smoothstep(0.0, 0.28, length(local))) * twinkle;
            let tint = mix(vec3<f32>(0.72, 0.88, 1.0), vec3<f32>(0.95, 0.96, 1.0), fract(h * 19.3));
            col = col + tint * star * (1.2 - fl * 0.35);
        }
    }
    return col;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Camera starts on +Z looking at origin so NOKIA reads cleanly left-to-right; cursor orbits smoothly
    let cam_yaw = (mouse_n.x - 0.5) * 1.45;
    let cam_pitch = 0.06 + (mouse_n.y - 0.5) * 0.95;
    let cam_dist = 3.95;
    let cam_pos = vec3<f32>(
        cam_dist * cos(cam_pitch) * sin(cam_yaw),
        cam_dist * sin(cam_pitch),
        cam_dist * cos(cam_pitch) * cos(cam_yaw)
    );
    let look_at = vec3<f32>(0.0, 0.0, 0.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    var col = eval_space_bg(rd, t);

    var dist = 0.0;
    var min_d = 10.0;
    var hit = false;

    for (var i = 0; i < 68; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let d = map_nokia(pos, t);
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

    let nokia_blue = vec3<f32>(0.02, 0.42, 1.0);
    let nokia_cyan = vec3<f32>(0.15, 0.88, 1.0);
    let nokia_violet = vec3<f32>(0.62, 0.26, 1.0);

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let n_local = normalize(rotate_dir_only(n, t));
        let hit_local = to_logo_local(hit_p, t);

        let key_dir = normalize(vec3<f32>(0.55, 0.72, 0.80));
        let fill_dir = normalize(vec3<f32>(-0.70, -0.35, 0.45));
        let diff_key = max(dot(n, key_dir), 0.0);
        let diff_fill = max(dot(n, fill_dir), 0.0);

        let half_key = normalize(key_dir - rd);
        let spec = pow(max(dot(n, half_key), 0.0), 64.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.8);

        let refl = reflect(rd, n);
        let env_refl = eval_space_bg(refl, t) * 2.2;

        // Separate crisp pearlescent white/chrome front faces from glowing electric-blue bevel sides
        let face_mask = smoothstep(0.60, 0.92, abs(n_local.z));
        let wave_x = clamp((hit_local.x + 1.8) / 3.6, 0.0, 1.0);
        let accent = mix(nokia_blue, mix(nokia_cyan, nokia_violet, sin(wave_x * 3.14159 + t * 0.5) * 0.5 + 0.5), 0.45);

        let front_albedo = vec3<f32>(0.88, 0.93, 1.0);
        let front_col = front_albedo * (0.28 + 0.78 * diff_key + 0.24 * diff_fill * accent)
            + env_refl * 0.35
            + vec3<f32>(1.0, 0.98, 1.0) * spec * 0.95;

        let side_col = accent * (0.55 + 0.75 * diff_key + 0.4 * diff_fill)
            + nokia_cyan * fresnel * 1.1
            + vec3<f32>(0.85, 0.94, 1.0) * spec * 0.85;

        col = mix(side_col, front_col, face_mask) + accent * fresnel * 0.48;
    } else {
        // Soft electric-blue cosmic aura hugging the floating 3D letters
        let aura = exp(-max(min_d, 0.0) * 14.0);
        col = col + mix(nokia_blue, nokia_cyan, 0.35) * aura * 0.42;
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.38;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.34);
    return vec4<f32>(col, 1.0);
}
