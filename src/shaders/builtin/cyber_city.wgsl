// Cyberpunk Megacity 3D — Raymarched nocturnal skyscraper canyon flyover with neon lights.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(127.1, 311.7));
    p = p + dot(p, p + 41.3);
    return fract(p.x * p.y);
}

fn sd_box(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Returns vec2<f32>(distance, material_id): 0 = street, 1 = skyscraper
fn map_city(p: vec3<f32>) -> vec2<f32> {
    let street_d = p.y;

    // Keep a clear central avenue along X = 0 so the camera never collides
    let abs_x = abs(p.x);
    let side_sign = select(-1.0, 1.0, p.x >= 0.0);
    let cell = 2.6;

    // Shift X outward so row 0 sits at |x| = 2.75 (avenue width ~3.3 units)
    let shifted_x = max(abs_x - 2.75, -1.25);
    let ix = max(floor(shifted_x / cell + 0.5), 0.0);
    let iz = floor(p.z / cell + 0.5);

    let local_x = abs_x - (2.75 + ix * cell);
    let local_z = p.z - iz * cell;

    let id = vec2<f32>(ix * side_sign, iz);
    let h_rnd = hash21(id);
    let w_rnd = hash21(id + vec2<f32>(19.3, 7.1));

    let b_width = 0.68 + w_rnd * 0.34;
    let b_height = 2.2 + h_rnd * 5.8;

    let b_pos = vec3<f32>(local_x, p.y - b_height * 0.5, local_z);
    var b_dist = sd_box(b_pos, vec3<f32>(b_width, b_height * 0.5, b_width));

    // Rooftop spire / antenna on taller towers
    if (h_rnd > 0.58) {
        let spire_p = vec3<f32>(local_x, p.y - b_height - 0.55, local_z);
        let spire_d = sd_box(spire_p, vec3<f32>(0.06, 0.55, 0.06));
        b_dist = min(b_dist, spire_d);
    }

    if (street_d < b_dist) {
        return vec2<f32>(street_d, 0.0);
    }
    return vec2<f32>(b_dist, 1.0);
}

fn calc_normal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.004, -0.004);
    let n = e.xyy * map_city(p + e.xyy).x
        + e.yyx * map_city(p + e.yyx).x
        + e.yxy * map_city(p + e.yxy).x
        + e.xxx * map_city(p + e.xxx).x;
    return normalize(n);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Smooth aerial flyover along the neon avenue
    let cam_z = t * 3.4;
    let sway = sin(t * 0.25) * 0.35;
    let steer = (mouse_n - vec2<f32>(0.5, 0.5));
    let cam_pos = vec3<f32>(sway + steer.x * 0.75, 2.75 + steer.y * 0.85, cam_z);
    let look_at = vec3<f32>(steer.x * 1.4, 2.15 + steer.y * 1.15, cam_z + 6.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    // Nocturnal cyberpunk horizon sky
    let sky_low = vec3<f32>(0.16, 0.05, 0.24);
    let sky_high = vec3<f32>(0.015, 0.020, 0.055);
    let sky_col = mix(sky_low, sky_high, smoothstep(0.0, 0.45, max(rd.y, 0.0)));

    var dist = 0.0;
    var hit = false;
    var mat_id = 0.0;

    for (var i = 0; i < 64; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_city(pos);
        if (res.x < 0.004) {
            hit = true;
            mat_id = res.y;
            break;
        }
        if (dist > 46.0) {
            break;
        }
        dist = dist + max(res.x * 0.85, 0.02);
    }

    let cyan = vec3<f32>(0.05, 0.90, 1.0);
    let pink = vec3<f32>(1.0, 0.14, 0.62);
    let amber = vec3<f32>(1.0, 0.68, 0.22);

    var col = sky_col;
    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        if (mat_id < 0.5) {
            // Wet asphalt street reflecting avenue neon
            let lane_center = exp(-abs(hit_p.x) * 1.8);
            let wet_ripple = sin(hit_p.z * 3.0 + t * 2.0) * 0.5 + 0.5;
            let refl_col = mix(pink, cyan, 0.5 + 0.5 * sin(hit_p.z * 0.25 - t * 0.8));
            col = vec3<f32>(0.018, 0.02, 0.035) + refl_col * (0.14 + 0.22 * lane_center) * (0.7 + 0.3 * wet_ripple);
        } else {
            // Skyscraper dark facade + procedural lit neon windows
            let wall_dark = vec3<f32>(0.028, 0.032, 0.058);
            let win_scale = vec2<f32>(5.5, 4.2);
            let u_coord = select(hit_p.x, hit_p.z, abs(n.x) > 0.5);
            let win_uv = vec2<f32>(u_coord * win_scale.x, hit_p.y * win_scale.y);
            let win_id = floor(win_uv);
            let win_f = fract(win_uv);

            let frame_x = smoothstep(0.18, 0.25, win_f.x) * (1.0 - smoothstep(0.75, 0.82, win_f.x));
            let frame_y = smoothstep(0.22, 0.30, win_f.y) * (1.0 - smoothstep(0.70, 0.78, win_f.y));
            let win_mask = frame_x * frame_y * (1.0 - step(0.65, abs(n.y)));

            let rnd = hash21(win_id + floor(hit_p.xz * 0.38));
            let lit = step(0.54, rnd);
            let win_tint = mix(cyan, mix(pink, amber, fract(rnd * 7.3)), fract(rnd * 13.1));

            // Glowing horizontal neon trim band near rooftops
            let trim = (1.0 - smoothstep(0.02, 0.14, abs(fract(hit_p.y * 0.32) - 0.5))) * 0.35;
            let trim_col = mix(pink, cyan, step(0.5, hash21(floor(hit_p.xz * 0.38))));

            col = wall_dark + win_tint * win_mask * lit * 1.15 + trim_col * trim + vec3<f32>(0.18, 0.28, 0.45) * fresnel * 0.45;
        }

        let fog = exp(-dist * 0.042);
        col = mix(sky_low * 0.9, col, fog);
    }

    // Flying neon traffic light trails zipping through the central canyon
    for (var k = 0; k < 4; k = k + 1) {
        let fk = f32(k);
        let lane_x = (fk - 1.5) * 0.62;
        let lane_y = 0.65 + fract(fk * 0.37) * 1.25;
        let speed = mix(7.0, 11.0, fk / 3.0) * select(-1.0, 1.0, (k % 2) == 0);
        let tz = cam_z + 6.0 + fract((t * speed + fk * 4.7) * 0.05) * 26.0 - 4.0;

        let t_ray = max((tz - cam_pos.z) / max(abs(rd.z), 0.05), 0.0);
        if (t_ray > 0.5 && t_ray < 36.0) {
            let rp = cam_pos + rd * t_ray;
            let d_lane = length(rp.xy - vec2<f32>(lane_x, lane_y));
            let trail_col = select(cyan, pink, (k % 2) == 0);
            col = col + trail_col * exp(-d_lane * 9.5) * 0.55;
        }
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.40);
    return vec4<f32>(col, 1.0);
}
