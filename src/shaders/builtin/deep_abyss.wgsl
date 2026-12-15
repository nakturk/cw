// Bioluminescent Jellyfish 3D — Translucent pulsing jellyfish in deep sapphire ocean waters.

fn hash31(p_in: vec3<f32>) -> f32 {
    var p = fract(p_in * vec3<f32>(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Evaluates one 3D jellyfish SDF: returns vec2<f32>(distance, part_id) (0 = bell, 1 = tentacles)
fn sd_jelly(p_in: vec3<f32>, t: f32, phase: f32) -> vec2<f32> {
    let pulse = sin(t * 2.1 + phase);
    // Gentle swimming bob
    var p = p_in - vec3<f32>(0.0, pulse * 0.12, 0.0);

    // Fluted hollow bell
    let r_xz = length(p.xz);
    let ang = atan2(p.z, p.x);
    let contract = 1.0 + 0.14 * sin(t * 2.1 + phase - p.y * 2.2);
    let bell_r = 0.62 * contract;

    let dome_p = vec3<f32>(p.x / contract, (p.y - 0.12) * 1.15, p.z / contract);
    let outer = length(dome_p) - 0.62;
    let inner = length(dome_p + vec3<f32>(0.0, 0.11, 0.0)) - 0.53;
    let ribs = 0.025 * cos(ang * 10.0) * (1.0 - smoothstep(-0.15, 0.35, p.y));
    let cutoff = -p.y - 0.10 + 0.04 * cos(ang * 10.0);
    let bell = max(max(outer + ribs, -inner), cutoff);

    // 6 undulating trailing tentacles inside and below the bell
    var tent = 10.0;
    for (var i = 0; i < 6; i = i + 1) {
        let fi = f32(i);
        let ta = fi * 1.0471975 + 0.3;
        let rad = 0.22 + 0.08 * step(0.5, fract(fi * 0.5));
        let sway_x = sin(p.y * 3.4 + t * 2.1 + phase + fi * 1.3) * 0.14 * clamp(-p.y, 0.0, 1.8);
        let sway_z = cos(p.y * 2.9 + t * 1.8 + phase + fi * 2.1) * 0.14 * clamp(-p.y, 0.0, 1.8);
        let tx = cos(ta) * rad + sway_x;
        let tz = sin(ta) * rad + sway_z;

        let d_line = length(vec2<f32>(p.x - tx, p.z - tz));
        let y_clamp = max(p.y - 0.05, max(-1.65 - p.y, 0.0));
        let thickness = mix(0.036, 0.010, clamp(-p.y / 1.65, 0.0, 1.0));
        let dt = sqrt(d_line * d_line + y_clamp * y_clamp) - thickness;
        tent = min(tent, dt);
    }

    if (bell < tent) {
        return vec2<f32>(bell, 0.0);
    }
    return vec2<f32>(tent, 1.0);
}

fn map_scene(p: vec3<f32>, t: f32) -> vec2<f32> {
    // Hero jellyfish tilted gracefully
    let r1 = rot2(p.xy, 0.18 * sin(t * 0.35));
    let p_hero = vec3<f32>(r1.x, r1.y, p.z);
    let j1 = sd_jelly(p_hero, t, 0.0);

    // Distant smaller companion jellyfish
    let p_c1 = (p - vec3<f32>(-2.1, 0.7, 2.8)) * 1.55;
    let j2 = sd_jelly(p_c1, t, 2.2);
    let j2_scaled = vec2<f32>(j2.x / 1.55, j2.y);

    let p_c2 = (p - vec3<f32>(2.3, -0.5, 3.6)) * 1.85;
    let j3 = sd_jelly(p_c2, t, 4.1);
    let j3_scaled = vec2<f32>(j3.x / 1.85, j3.y);

    var res = j1;
    if (j2_scaled.x < res.x) {
        res = j2_scaled;
    }
    if (j3_scaled.x < res.x) {
        res = j3_scaled;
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

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;
    let yaw = sin(t * 0.16) * 0.35 + (mouse_n.x - 0.5) * 1.1;
    let pitch = -0.10 + (mouse_n.y - 0.5) * 0.75;
    let cam_dist = 2.85;

    let cam_pos = vec3<f32>(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch) - 0.25,
        -cam_dist * cos(pitch) * cos(yaw)
    );
    let look_at = vec3<f32>(0.0, -0.25, 0.2);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    // Deep sapphire abyssal water + soft overhead god-ray gradient
    let abyss_low = vec3<f32>(0.006, 0.014, 0.042);
    let abyss_top = vec3<f32>(0.025, 0.085, 0.185);
    var col = mix(abyss_low, abyss_top, smoothstep(-0.35, 0.85, rd.y));
    let shaft = pow(max(0.5 + 0.5 * sin(uv.x * 12.0 + t * 0.4 + uv.y * 3.0), 0.0), 4.0);
    col = col + vec3<f32>(0.05, 0.22, 0.36) * shaft * smoothstep(0.1, 0.9, uv.y) * 0.35;

    var dist = 0.0;
    var hit = false;
    var hit_part = 0.0;
    var bio_glow = vec3<f32>(0.0);

    let cyan = vec3<f32>(0.10, 0.92, 1.0);
    let violet = vec3<f32>(0.65, 0.24, 1.0);
    let coral = vec3<f32>(1.0, 0.32, 0.62);

    for (var i = 0; i < 60; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_scene(pos, t);

        // Translucent volumetric bioluminescent glow accumulation
        let glow_tint = mix(cyan, mix(violet, coral, clamp(-pos.y * 0.6, 0.0, 1.0)), 0.45);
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
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 2.2);
        let top_light = max(n.y * 0.5 + 0.5, 0.0);

        let body_col = mix(violet, cyan, fresnel);
        let tent_col = mix(coral, cyan, 0.5 + 0.5 * sin(hit_p.y * 4.0 - t * 2.5));
        let surface_col = select(body_col, tent_col, hit_part > 0.5);

        let fog = exp(-dist * 0.16);
        col = mix(col, surface_col * (0.45 + 0.75 * fresnel + 0.35 * top_light), fog);
    }

    col = col + min(bio_glow, vec3<f32>(1.6)) * 0.34;

    // 3D drifting bioluminescent marine snow specks
    for (var k = 0; k < 3; k = k + 1) {
        let fk = f32(k);
        let d_plane = 1.6 + fk * 1.4;
        let sp = cam_pos + rd * d_plane + vec3<f32>(0.0, -t * (0.12 + fk * 0.04), fk * 3.7);
        let g = floor(sp * 5.0);
        let f = fract(sp * 5.0) - 0.5;
        let rnd = hash31(g);
        if (rnd > 0.90) {
            let speck = 1.0 - smoothstep(0.0, 0.16, length(f));
            col = col + mix(cyan, coral, fract(rnd * 7.1)) * speck * 0.45;
        }
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.36);
    return vec4<f32>(col, 1.0);
}
