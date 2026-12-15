// Desert 4x4 Overland 3D — Expedition 4x4 climbing golden desert canyon dunes at sunset.

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn sd_box(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sd_torus_yz(p: vec3<f32>, radii: vec2<f32>) -> f32 {
    let q = vec2<f32>(length(p.yz) - radii.x, p.x);
    return length(q) - radii.y;
}

fn sd_cyl_x(p: vec3<f32>, r: f32, half_w: f32) -> f32 {
    let d = abs(vec2<f32>(length(p.yz), p.x)) - vec2<f32>(r, half_w);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

fn sd_torus_xy(p: vec3<f32>, radii: vec2<f32>) -> f32 {
    let q = vec2<f32>(length(p.xy) - radii.x, p.z);
    return length(q) - radii.y;
}

// Rolling desert trail down the center with dramatic canyon dunes along the flanks
fn terrain_h(x: f32, z: f32, t: f32) -> f32 {
    let wz = z + t * 5.8;
    let trail_wave = sin(wz * 0.24) * 0.22 + cos(wz * 0.55) * 0.06;
    let side_rise = smoothstep(1.3, 6.5, abs(x)) * (1.2 + 0.65 * sin(wz * 0.35 + x * 0.5));
    let ripple = sin(x * 3.5 + wz * 1.4) * 0.015;
    return trail_wave + side_rise + ripple;
}

// Material IDs:
// 0 = desert sand/rock, 1 = mud tire/bumper, 2 = expedition body paint,
// 3 = tinted glass, 4 = alloy rim/metal, 5 = LED lightbar/headlight, 6 = crimson taillight
fn map_scene(p: vec3<f32>, t: f32, y_ground: f32, pitch_ang: f32) -> vec2<f32> {
    let th = terrain_h(p.x, p.z, t);
    let terrain_d = (p.y - th) * 0.72;
    var res = vec2<f32>(terrain_d, 0.0);

    // Bounding-sphere early-out around the 4x4 truck
    let truck_center = vec3<f32>(0.0, y_ground + 0.85, 0.0);
    let bound_d = length(p - truck_center) - 2.05;
    if (bound_d > 0.2) {
        if (bound_d < res.x) {
            res = vec2<f32>(bound_d, 2.0);
        }
        return res;
    }

    // Transform into 4x4 vehicle local coordinates with suspension bounce & terrain pitch
    let bounce = sin(t * 7.2) * 0.018;
    var vp = p - vec3<f32>(0.0, y_ground + bounce, 0.0);
    let r_yz = rot2(vec2<f32>(vp.y, vp.z), -pitch_ang);
    vp = vec3<f32>(vp.x, r_yz.x, r_yz.y);
    let sym_vp = vec3<f32>(abs(vp.x), vp.y, vp.z);

    // 4 oversized knobby mud-terrain wheels (x = +-0.74, z = +-0.90)
    let w_pos = vec3<f32>(sym_vp.x - 0.74, sym_vp.y - 0.36, abs(sym_vp.z) - 0.90);
    let wheel_ang = atan2(w_pos.y, w_pos.z) - t * 14.0;
    let tread_knob = 0.014 * cos(wheel_ang * 14.0);
    let tire_d = sd_torus_yz(w_pos, vec2<f32>(0.255, 0.115 + tread_knob));
    let rim_d = sd_cyl_x(w_pos, 0.16, 0.085);

    // Rear tailgate-mounted full-size spare tire
    let spare_p = vp - vec3<f32>(0.0, 0.78, -1.39);
    let spare_tire = sd_torus_xy(spare_p, vec2<f32>(0.22, 0.095));
    let spare_rim = sd_box(spare_p, vec3<f32>(0.14, 0.14, 0.05)) - 0.02;

    let all_tires = min(tire_d, spare_tire);
    let all_rims = min(rim_d, spare_rim);

    // Rugged boxy 4x4 chassis, flat hood, flared fender arches, and upright cabin
    let lower_body = sd_box(vp - vec3<f32>(0.0, 0.68, -0.02), vec3<f32>(0.68, 0.25, 1.32)) - 0.04;
    let cabin_d = sd_box(vp - vec3<f32>(0.0, 1.12, -0.26), vec3<f32>(0.62, 0.24, 0.86)) - 0.04;
    let fender_d = sd_box(vec3<f32>(sym_vp.x - 0.74, sym_vp.y - 0.62, abs(sym_vp.z) - 0.90), vec3<f32>(0.15, 0.12, 0.32)) - 0.03;
    var body_d = smin(lower_body, cabin_d, 0.04);
    body_d = min(body_d, fender_d);

    // Dark tinted wraparound cabin glass
    let glass_d = sd_box(vp - vec3<f32>(0.0, 1.13, -0.22), vec3<f32>(0.635, 0.165, 0.78)) - 0.02;

    // Front steel bull-bar bumper + rear bumper + roof rack
    let front_bumper = sd_box(vp - vec3<f32>(0.0, 0.48, 1.37), vec3<f32>(0.72, 0.075, 0.09)) - 0.02;
    let bull_bar = sd_box(vp - vec3<f32>(0.0, 0.66, 1.40), vec3<f32>(0.38, 0.10, 0.03)) - 0.015;
    let roof_rack = sd_box(vp - vec3<f32>(0.0, 1.42, -0.28), vec3<f32>(0.54, 0.03, 0.74)) - 0.01;
    let hardware_d = min(min(front_bumper, bull_bar), roof_rack);

    // Glowing LED roof lightbar + dual round headlights + crimson taillights
    let lightbar = sd_box(vp - vec3<f32>(0.0, 1.45, 0.44), vec3<f32>(0.44, 0.032, 0.045));
    let headlights = sd_box(sym_vp - vec3<f32>(0.48, 0.72, 1.35), vec3<f32>(0.09, 0.055, 0.03));
    let lights_front = min(lightbar, headlights);
    let taillights = sd_box(sym_vp - vec3<f32>(0.54, 0.72, -1.35), vec3<f32>(0.06, 0.09, 0.03));

    if (all_tires < res.x) {
        res = vec2<f32>(all_tires, 1.0);
    }
    if (hardware_d < res.x) {
        res = vec2<f32>(hardware_d, 1.0);
    }
    if (body_d < res.x) {
        res = vec2<f32>(body_d, 2.0);
    }
    if (glass_d < res.x) {
        res = vec2<f32>(glass_d, 3.0);
    }
    if (all_rims < res.x) {
        res = vec2<f32>(all_rims, 4.0);
    }
    if (lights_front < res.x) {
        res = vec2<f32>(lights_front, 5.0);
    }
    if (taillights < res.x) {
        res = vec2<f32>(taillights, 6.0);
    }
    return res;
}

fn calc_normal(p: vec3<f32>, t: f32, y_ground: f32, pitch_ang: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0028, -0.0028);
    let n = e.xyy * map_scene(p + e.xyy, t, y_ground, pitch_ang).x
        + e.yyx * map_scene(p + e.yyx, t, y_ground, pitch_ang).x
        + e.yxy * map_scene(p + e.yxy, t, y_ground, pitch_ang).x
        + e.xxx * map_scene(p + e.xxx, t, y_ground, pitch_ang).x;
    return normalize(n);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    let y_ground = terrain_h(0.0, 0.0, t);
    let h_fwd = terrain_h(0.0, 0.9, t);
    let h_back = terrain_h(0.0, -0.9, t);
    let pitch_ang = atan2(h_fwd - h_back, 1.8);

    // Dramatic low 3/4 front-quarter orbital camera steered by cursor
    let yaw = 0.62 + sin(t * 0.18) * 0.16 + (mouse_n.x - 0.5) * 2.5;
    let cam_pitch = 0.20 + (mouse_n.y - 0.5) * 0.62;
    let cam_dist = 3.55;
    let cam_pos = vec3<f32>(
        cam_dist * cos(cam_pitch) * sin(yaw),
        max(cam_dist * sin(cam_pitch) + y_ground + 0.72, terrain_h(cam_dist * sin(yaw), cam_dist * cos(yaw), t) + 0.35),
        cam_dist * cos(cam_pitch) * cos(yaw)
    );
    let look_at = vec3<f32>(0.0, y_ground + 0.72, 0.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    // Golden-hour desert sunset sky
    let sun_dir = normalize(vec3<f32>(-0.48, 0.22, -0.85));
    let sun_dot = max(dot(rd, sun_dir), 0.0);
    let sky_low = vec3<f32>(0.96, 0.48, 0.26);
    let sky_mid = vec3<f32>(0.42, 0.22, 0.38);
    let sky_top = vec3<f32>(0.07, 0.11, 0.26);
    var sky = mix(sky_low, sky_mid, smoothstep(0.0, 0.24, max(rd.y, 0.0)));
    sky = mix(sky, sky_top, smoothstep(0.20, 0.65, max(rd.y, 0.0)));
    sky = sky + vec3<f32>(1.0, 0.72, 0.38) * pow(sun_dot, 8.0) * 0.45;
    sky = sky + vec3<f32>(1.0, 0.94, 0.80) * smoothstep(0.9965, 0.9992, sun_dot) * 1.6;

    var dist = 0.0;
    var hit = false;
    var mat_id = 0.0;
    var led_glow = vec3<f32>(0.0);

    let led_col = vec3<f32>(0.92, 0.97, 1.0);
    let tail_col = vec3<f32>(1.0, 0.16, 0.14);

    for (var i = 0; i < 68; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_scene(pos, t, y_ground, pitch_ang);
        if (res.y > 4.5 && res.y < 5.5) {
            led_glow = led_glow + led_col * (0.008 / (0.04 + abs(res.x) * 2.8));
        } else if (res.y > 5.5) {
            led_glow = led_glow + tail_col * (0.006 / (0.04 + abs(res.x) * 2.8));
        }
        if (res.x < 0.0025) {
            hit = true;
            mat_id = res.y;
            break;
        }
        if (dist > 34.0) {
            break;
        }
        dist = dist + max(res.x * 0.82, 0.015);
    }

    var col = sky;
    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t, y_ground, pitch_ang);
        let diff = max(dot(n, sun_dir), 0.0);
        let fill = max(n.y * 0.5 + 0.5, 0.0);
        let half_v = normalize(sun_dir - rd);
        let spec = pow(max(dot(n, half_v), 0.0), 40.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        let sun_light = vec3<f32>(1.0, 0.78, 0.52) * diff;
        let sky_amb = vec3<f32>(0.24, 0.22, 0.34) * fill;

        if (mat_id < 0.5) {
            // Golden-red desert sand & canyon rock ridges + tire tracks
            let sand_a = vec3<f32>(0.68, 0.42, 0.25);
            let sand_b = vec3<f32>(0.42, 0.20, 0.14);
            let rock_mix = smoothstep(1.3, 4.5, abs(hit_p.x));
            let tracks = (1.0 - smoothstep(0.05, 0.18, abs(abs(hit_p.x) - 0.74))) * 0.18;
            let sand_col = mix(sand_a, sand_b, rock_mix) * (1.0 - tracks);
            col = sand_col * (sky_amb * 0.7 + sun_light * 1.15);
        } else if (mat_id < 1.5) {
            // Matte mud-terrain rubber & black steel bumpers
            col = vec3<f32>(0.045, 0.045, 0.05) * (sky_amb + sun_light) + vec3<f32>(0.35, 0.28, 0.22) * fresnel * 0.25;
        } else if (mat_id < 2.5) {
            // Expedition metallic sand-olive / burnt-amber 4x4 body paint
            let paint = vec3<f32>(0.78, 0.46, 0.16);
            col = paint * (sky_amb * 0.65 + sun_light * 1.1) + vec3<f32>(1.0, 0.88, 0.72) * spec * 0.75 + vec3<f32>(0.95, 0.70, 0.48) * fresnel * 0.45;
        } else if (mat_id < 3.5) {
            // Glossy tinted cabin windows reflecting sunset sky
            let refl_y = reflect(rd, n).y;
            let glass_refl = mix(sky_low, sky_top, smoothstep(0.0, 0.5, max(refl_y, 0.0)));
            col = mix(vec3<f32>(0.03, 0.04, 0.06), glass_refl, 0.35 + 0.55 * fresnel) + vec3<f32>(1.0, 0.9, 0.78) * spec * 0.9;
        } else if (mat_id < 4.5) {
            // Brushed alloy rims
            col = vec3<f32>(0.48, 0.50, 0.54) * (sky_amb + sun_light) + vec3<f32>(1.0, 0.92, 0.82) * spec * 1.1;
        } else if (mat_id < 5.5) {
            col = led_col * 2.1;
        } else {
            col = tail_col * 1.9;
        }

        let fog = exp(-dist * 0.032);
        col = mix(sky_low * 0.88, col, fog);
    }

    // Sunlit desert dust cloud kicked up behind the rear tires
    let dust_origin = vec3<f32>(0.0, y_ground + 0.38, -1.65);
    let dust_proj = dot(dust_origin - cam_pos, rd);
    if (dust_proj > 0.2 && (!hit || dust_proj < dist + 0.8)) {
        let dp = cam_pos + rd * dust_proj;
        let d_off = dp - dust_origin;
        let d_swirl = sin(d_off.z * 3.5 + t * 5.0) * 0.25;
        let d_rad = length(vec2<f32>(d_off.x * 0.65, d_off.y * 1.1 - d_swirl * 0.2));
        let dust_mask = exp(-d_rad * 1.65) * exp(-max(-d_off.z, 0.0) * 0.35);
        col = col + vec3<f32>(0.88, 0.58, 0.38) * dust_mask * 0.32;
    }

    col = col + min(led_glow, vec3<f32>(1.4)) * 0.28;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.40;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.36);
    return vec4<f32>(col, 1.0);
}
