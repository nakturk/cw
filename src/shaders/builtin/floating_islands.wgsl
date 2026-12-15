// Floating Monoliths 3D — Levitating obsidian monoliths and glowing rune rings over a twilight sea.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(127.1, 311.7));
    p = p + dot(p, p + 31.7);
    return fract(p.x * p.y);
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn sd_box(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sd_torus(p: vec3<f32>, radii: vec2<f32>) -> f32 {
    let q = vec2<f32>(length(p.xz) - radii.x, p.y);
    return length(q) - radii.y;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Returns vec2<f32>(distance, material_id): 0 = obsidian monolith, 1 = cyan ring, 2 = gold ring
fn map_scene(p: vec3<f32>, t: f32) -> vec2<f32> {
    // Central levitating monolith slowly rotating and bobbing
    let bob = sin(t * 0.85) * 0.14;
    let m_xz = rot2(p.xz, t * 0.22);
    let mp = vec3<f32>(m_xz.x, p.y - 0.35 - bob, m_xz.y);

    // Tapered faceted obelisk
    let taper = 1.0 - clamp((mp.y + 1.1) * 0.22, 0.0, 0.45);
    let monolith = sd_box(mp, vec3<f32>(0.44 * taper, 1.25, 0.44 * taper)) - 0.03;

    // Two flanking smaller floating monoliths
    let bob2 = sin(t * 0.95 + 2.1) * 0.12;
    let f1_p = vec3<f32>(p.x + 2.1, p.y - 0.15 - bob2, p.z - 1.2);
    let f1_xz = rot2(f1_p.xz, -t * 0.3);
    let flank1 = sd_box(vec3<f32>(f1_xz.x, f1_p.y, f1_xz.y), vec3<f32>(0.24, 0.72, 0.24)) - 0.02;

    let bob3 = sin(t * 0.78 + 4.2) * 0.12;
    let f2_p = vec3<f32>(p.x - 2.2, p.y + 0.05 - bob3, p.z - 1.4);
    let f2_xz = rot2(f2_p.xz, t * 0.28);
    let flank2 = sd_box(vec3<f32>(f2_xz.x, f2_p.y, f2_xz.y), vec3<f32>(0.22, 0.65, 0.22)) - 0.02;

    let rock_d = min(monolith, min(flank1, flank2));

    // Tilted glowing cyan energy ring around main monolith
    var rp1 = p - vec3<f32>(0.0, 0.35 + bob, 0.0);
    let r1_xy = rot2(rp1.xy, 0.42 + sin(t * 0.4) * 0.15);
    rp1 = vec3<f32>(r1_xy.x, r1_xy.y, rp1.z);
    let r1_yz = rot2(vec2<f32>(rp1.y, rp1.z), t * 0.35);
    rp1 = vec3<f32>(rp1.x, r1_yz.x, r1_yz.y);
    let ring1 = sd_torus(rp1, vec2<f32>(1.12, 0.032));

    // Counter-tilted golden rune ring
    var rp2 = p - vec3<f32>(0.0, 0.35 + bob, 0.0);
    let r2_xy = rot2(rp2.xy, -0.55);
    rp2 = vec3<f32>(r2_xy.x, r2_xy.y, rp2.z);
    let r2_yz = rot2(vec2<f32>(rp2.y, rp2.z), -t * 0.28);
    rp2 = vec3<f32>(rp2.x, r2_yz.x, r2_yz.y);
    let ring2 = sd_torus(rp2, vec2<f32>(1.42, 0.024));

    var res = vec2<f32>(rock_d, 0.0);
    if (ring1 < res.x) {
        res = vec2<f32>(ring1, 1.0);
    }
    if (ring2 < res.x) {
        res = vec2<f32>(ring2, 2.0);
    }
    return res;
}

fn calc_normal(p: vec3<f32>, t: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0025, -0.0025);
    let n = e.xyy * map_scene(p + e.xyy, t).x
        + e.yyx * map_scene(p + e.yyx, t).x
        + e.yxy * map_scene(p + e.yxy, t).x
        + e.xxx * map_scene(p + e.xxx, t).x;
    return normalize(n);
}

fn eval_sky(rd: vec3<f32>, t: f32) -> vec3<f32> {
    let sky_low = vec3<f32>(0.24, 0.14, 0.32);
    let sky_mid = vec3<f32>(0.06, 0.10, 0.24);
    let sky_top = vec3<f32>(0.015, 0.022, 0.065);
    var col = mix(sky_low, sky_mid, smoothstep(-0.02, 0.25, rd.y));
    col = mix(col, sky_top, smoothstep(0.22, 0.72, rd.y));

    // Twin twilight moons
    let moon1_dir = normalize(vec3<f32>(-0.42, 0.32, 0.85));
    let m1 = max(dot(rd, moon1_dir), 0.0);
    col = col + vec3<f32>(0.65, 0.85, 1.0) * smoothstep(0.996, 0.9985, m1) * 1.1;
    col = col + vec3<f32>(0.25, 0.48, 0.78) * pow(m1, 24.0) * 0.35;

    // Subtle stars
    let s_cell = floor(rd * 170.0);
    let sh = fract(sin(dot(s_cell, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
    if (sh > 0.993 && rd.y > 0.05) {
        let twinkle = 0.6 + 0.4 * sin(t * 2.5 + sh * 40.0);
        col = col + vec3<f32>(0.85, 0.92, 1.0) * twinkle * 0.65;
    }
    return col;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Orbital camera above the twilight sea
    let yaw = sin(t * 0.14) * 0.38 + (mouse_n.x - 0.5) * 1.15;
    let cam_y = 0.55 + (mouse_n.y - 0.5) * 0.85;
    let cam_dist = 4.6;
    let cam_pos = vec3<f32>(sin(yaw) * cam_dist, cam_y, -cos(yaw) * cam_dist);
    let look_at = vec3<f32>(0.0, 0.2, 0.2);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    let water_y = -1.55;
    let cyan = vec3<f32>(0.10, 0.92, 0.98);
    let gold = vec3<f32>(1.0, 0.72, 0.25);

    var dist = 0.0;
    var hit_solid = false;
    var mat_id = 0.0;
    var ring_glow = vec3<f32>(0.0);

    for (var i = 0; i < 64; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_scene(pos, t);
        if (res.y > 0.5) {
            let gcol = select(cyan, gold, res.y > 1.5);
            ring_glow = ring_glow + gcol * (0.010 / (0.045 + abs(res.x) * 2.8));
        }
        if (res.x < 0.002) {
            hit_solid = true;
            mat_id = res.y;
            break;
        }
        if (pos.y < water_y && rd.y < 0.0) {
            break;
        }
        if (dist > 26.0) {
            break;
        }
        dist = dist + max(res.x * 0.82, 0.015);
    }

    var col = eval_sky(rd, t);

    if (hit_solid) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let l_dir = normalize(vec3<f32>(-0.4, 0.55, 0.7));
        let diff = max(dot(n, l_dir), 0.0);
        let half_v = normalize(l_dir - rd);
        let spec = pow(max(dot(n, half_v), 0.0), 48.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        if (mat_id > 1.5) {
            col = gold * 1.6 + vec3<f32>(1.0, 0.94, 0.8) * fresnel;
        } else if (mat_id > 0.5) {
            col = cyan * 1.5 + vec3<f32>(0.85, 0.98, 1.0) * fresnel;
        } else {
            // Glossy obsidian with carved glowing vertical rune channels
            let rune_band = (1.0 - smoothstep(0.008, 0.035, abs(hit_p.x))) * smoothstep(-0.6, 0.9, hit_p.y);
            let obsidian = vec3<f32>(0.025, 0.030, 0.052);
            let rim = mix(cyan, gold, 0.35) * fresnel * 0.7;
            col = obsidian * (0.35 + diff * 0.8) + vec3<f32>(0.55, 0.72, 0.95) * spec * 0.75 + rim + cyan * rune_band * 0.85;
        }
        col = mix(eval_sky(rd, t), col, exp(-dist * 0.035));
    } else if (rd.y < -0.002) {
        // Analytical twilight ocean plane with ripples and sky/monolith reflection
        let t_water = (water_y - cam_pos.y) / rd.y;
        if (t_water > 0.0 && t_water < 60.0) {
            let wp = cam_pos + rd * t_water;
            let wave_x = sin(wp.x * 4.5 + t * 1.6) * cos(wp.z * 3.8 - t * 1.2) * 0.025;
            let wave_z = cos(wp.z * 5.2 + t * 1.4) * sin(wp.x * 3.1 + t * 1.1) * 0.025;
            let wn = normalize(vec3<f32>(wave_x, 1.0, wave_z));
            let refl = reflect(rd, wn);
            let sky_refl = eval_sky(refl, t);
            let fres = 0.06 + 0.94 * pow(max(1.0 - max(dot(wn, -rd), 0.0), 0.0), 4.0);

            // Reflected glowing aura beneath the monolith
            let center_glow = exp(-length(wp.xz) * 0.42);
            let sea_base = vec3<f32>(0.015, 0.028, 0.065);
            col = mix(sea_base, sky_refl, fres) + mix(cyan, gold, 0.3) * center_glow * 0.42;
            col = mix(eval_sky(rd, t), col, exp(-t_water * 0.03));
        }
    }

    col = col + min(ring_glow, vec3<f32>(1.6)) * 0.30;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.40;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.35);
    return vec4<f32>(col, 1.0);
}
