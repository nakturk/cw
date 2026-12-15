// Desert 4x4 Overland 3D — Expedition 4x4 climbing golden desert canyon dunes at sunset.

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float sd_box(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sd_torus_yz(vec3 p, vec2 radii) {
    vec2 q = vec2(length(p.yz) - radii.x, p.x);
    return length(q) - radii.y;
}

float sd_cyl_x(vec3 p, float r, float half_w) {
    vec2 d = abs(vec2(length(p.yz), p.x)) - vec2(r, half_w);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0)));
}

float sd_torus_xy(vec3 p, vec2 radii) {
    vec2 q = vec2(length(p.xy) - radii.x, p.z);
    return length(q) - radii.y;
}

// Rolling desert trail down the center with dramatic canyon dunes along the flanks
float terrain_h(float x, float z, float t) {
    float wz = z + t * 5.8;
    float trail_wave = sin(wz * 0.24) * 0.22 + cos(wz * 0.55) * 0.06;
    float side_rise = smoothstep(1.3, 6.5, abs(x)) * (1.2 + 0.65 * sin(wz * 0.35 + x * 0.5));
    float ripple = sin(x * 3.5 + wz * 1.4) * 0.015;
    return trail_wave + side_rise + ripple;
}

// Material IDs:
// 0 = desert sand/rock, 1 = mud tire/bumper, 2 = expedition body paint,
// 3 = tinted glass, 4 = alloy rim/metal, 5 = LED lightbar/headlight, 6 = crimson taillight
vec2 map_scene(vec3 p, float t, float y_ground, float pitch_ang) {
    float th = terrain_h(p.x, p.z, t);
    float terrain_d = (p.y - th) * 0.72;
    vec2 res = vec2(terrain_d, 0.0);

    // Bounding-sphere early-out around the 4x4 truck
    vec3 truck_center = vec3(0.0, y_ground + 0.85, 0.0);
    float bound_d = length(p - truck_center) - 2.05;
    if (bound_d > 0.2) {
        if (bound_d < res.x) {
            res = vec2(bound_d, 2.0);
        }
        return res;
    }

    // Transform into 4x4 vehicle local coordinates with suspension bounce & terrain pitch
    float bounce = sin(t * 7.2) * 0.018;
    vec3 vp = p - vec3(0.0, y_ground + bounce, 0.0);
    vec2 r_yz = rot2(vec2(vp.y, vp.z), -pitch_ang);
    vp = vec3(vp.x, r_yz.x, r_yz.y);
    vec3 sym_vp = vec3(abs(vp.x), vp.y, vp.z);

    // 4 oversized knobby mud-terrain wheels (x = +-0.74, z = +-0.90)
    vec3 w_pos = vec3(sym_vp.x - 0.74, sym_vp.y - 0.36, abs(sym_vp.z) - 0.90);
    float wheel_ang = atan(w_pos.y, w_pos.z) - t * 14.0;
    float tread_knob = 0.014 * cos(wheel_ang * 14.0);
    float tire_d = sd_torus_yz(w_pos, vec2(0.255, 0.115 + tread_knob));
    float rim_d = sd_cyl_x(w_pos, 0.16, 0.085);

    // Rear tailgate-mounted full-size spare tire
    vec3 spare_p = vp - vec3(0.0, 0.78, -1.39);
    float spare_tire = sd_torus_xy(spare_p, vec2(0.22, 0.095));
    float spare_rim = sd_box(spare_p, vec3(0.14, 0.14, 0.05)) - 0.02;

    float all_tires = min(tire_d, spare_tire);
    float all_rims = min(rim_d, spare_rim);

    // Rugged boxy 4x4 chassis, flat hood, flared fender arches, and upright cabin
    float lower_body = sd_box(vp - vec3(0.0, 0.68, -0.02), vec3(0.68, 0.25, 1.32)) - 0.04;
    float cabin_d = sd_box(vp - vec3(0.0, 1.12, -0.26), vec3(0.62, 0.24, 0.86)) - 0.04;
    float fender_d = sd_box(vec3(sym_vp.x - 0.74, sym_vp.y - 0.62, abs(sym_vp.z) - 0.90), vec3(0.15, 0.12, 0.32)) - 0.03;
    float body_d = smin(lower_body, cabin_d, 0.04);
    body_d = min(body_d, fender_d);

    // Dark tinted wraparound cabin glass
    float glass_d = sd_box(vp - vec3(0.0, 1.13, -0.22), vec3(0.635, 0.165, 0.78)) - 0.02;

    // Front steel bull-bar bumper + rear bumper + roof rack
    float front_bumper = sd_box(vp - vec3(0.0, 0.48, 1.37), vec3(0.72, 0.075, 0.09)) - 0.02;
    float bull_bar = sd_box(vp - vec3(0.0, 0.66, 1.40), vec3(0.38, 0.10, 0.03)) - 0.015;
    float roof_rack = sd_box(vp - vec3(0.0, 1.42, -0.28), vec3(0.54, 0.03, 0.74)) - 0.01;
    float hardware_d = min(min(front_bumper, bull_bar), roof_rack);

    // Glowing LED roof lightbar + dual round headlights + crimson taillights
    float lightbar = sd_box(vp - vec3(0.0, 1.45, 0.44), vec3(0.44, 0.032, 0.045));
    float headlights = sd_box(sym_vp - vec3(0.48, 0.72, 1.35), vec3(0.09, 0.055, 0.03));
    float lights_front = min(lightbar, headlights);
    float taillights = sd_box(sym_vp - vec3(0.54, 0.72, -1.35), vec3(0.06, 0.09, 0.03));

    if (all_tires < res.x) {
        res = vec2(all_tires, 1.0);
    }
    if (hardware_d < res.x) {
        res = vec2(hardware_d, 1.0);
    }
    if (body_d < res.x) {
        res = vec2(body_d, 2.0);
    }
    if (glass_d < res.x) {
        res = vec2(glass_d, 3.0);
    }
    if (all_rims < res.x) {
        res = vec2(all_rims, 4.0);
    }
    if (lights_front < res.x) {
        res = vec2(lights_front, 5.0);
    }
    if (taillights < res.x) {
        res = vec2(taillights, 6.0);
    }
    return res;
}

vec3 calc_normal(vec3 p, float t, float y_ground, float pitch_ang) {
    vec2 e = vec2(0.0028, -0.0028);
    vec3 n = e.xyy * map_scene(p + e.xyy, t, y_ground, pitch_ang).x
        + e.yyx * map_scene(p + e.yyx, t, y_ground, pitch_ang).x
        + e.yxy * map_scene(p + e.yxy, t, y_ground, pitch_ang).x
        + e.xxx * map_scene(p + e.xxx, t, y_ground, pitch_ang).x;
    return normalize(n);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    float y_ground = terrain_h(0.0, 0.0, t);
    float h_fwd = terrain_h(0.0, 0.9, t);
    float h_back = terrain_h(0.0, -0.9, t);
    float pitch_ang = atan(h_fwd - h_back, 1.8);

    // Dramatic low 3/4 front-quarter orbital camera steered by cursor
    float yaw = 0.62 + sin(t * 0.18) * 0.16 + (mouse_n.x - 0.5) * 2.5;
    float cam_pitch = 0.20 + (mouse_n.y - 0.5) * 0.62;
    float cam_dist = 3.55;
    vec3 cam_pos = vec3(
        cam_dist * cos(cam_pitch) * sin(yaw),
        max(cam_dist * sin(cam_pitch) + y_ground + 0.72, terrain_h(cam_dist * sin(yaw), cam_dist * cos(yaw), t) + 0.35),
        cam_dist * cos(cam_pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, y_ground + 0.72, 0.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    // Golden-hour desert sunset sky
    vec3 sun_dir = normalize(vec3(-0.48, 0.22, -0.85));
    float sun_dot = max(dot(rd, sun_dir), 0.0);
    vec3 sky_low = vec3(0.96, 0.48, 0.26);
    vec3 sky_mid = vec3(0.42, 0.22, 0.38);
    vec3 sky_top = vec3(0.07, 0.11, 0.26);
    vec3 sky = mix(sky_low, sky_mid, smoothstep(0.0, 0.24, max(rd.y, 0.0)));
    sky = mix(sky, sky_top, smoothstep(0.20, 0.65, max(rd.y, 0.0)));
    sky = sky + vec3(1.0, 0.72, 0.38) * pow(sun_dot, 8.0) * 0.45;
    sky = sky + vec3(1.0, 0.94, 0.80) * smoothstep(0.9965, 0.9992, sun_dot) * 1.6;

    float dist = 0.0;
    bool hit = false;
    float mat_id = 0.0;
    vec3 led_glow = vec3(0.0);

    vec3 led_col = vec3(0.92, 0.97, 1.0);
    vec3 tail_col = vec3(1.0, 0.16, 0.14);

    for (int i = 0; i < 68; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_scene(pos, t, y_ground, pitch_ang);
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

    vec3 col = sky;
    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t, y_ground, pitch_ang);
        float diff = max(dot(n, sun_dir), 0.0);
        float fill = max(n.y * 0.5 + 0.5, 0.0);
        vec3 half_v = normalize(sun_dir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 40.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        vec3 sun_light = vec3(1.0, 0.78, 0.52) * diff;
        vec3 sky_amb = vec3(0.24, 0.22, 0.34) * fill;

        if (mat_id < 0.5) {
            // Golden-red desert sand & canyon rock ridges + tire tracks
            vec3 sand_a = vec3(0.68, 0.42, 0.25);
            vec3 sand_b = vec3(0.42, 0.20, 0.14);
            float rock_mix = smoothstep(1.3, 4.5, abs(hit_p.x));
            float tracks = (1.0 - smoothstep(0.05, 0.18, abs(abs(hit_p.x) - 0.74))) * 0.18;
            vec3 sand_col = mix(sand_a, sand_b, rock_mix) * (1.0 - tracks);
            col = sand_col * (sky_amb * 0.7 + sun_light * 1.15);
        } else if (mat_id < 1.5) {
            // Matte mud-terrain rubber & black steel bumpers
            col = vec3(0.045, 0.045, 0.05) * (sky_amb + sun_light) + vec3(0.35, 0.28, 0.22) * fresnel * 0.25;
        } else if (mat_id < 2.5) {
            // Expedition metallic sand-olive / burnt-amber 4x4 body paint
            vec3 paint = vec3(0.78, 0.46, 0.16);
            col = paint * (sky_amb * 0.65 + sun_light * 1.1) + vec3(1.0, 0.88, 0.72) * spec * 0.75 + vec3(0.95, 0.70, 0.48) * fresnel * 0.45;
        } else if (mat_id < 3.5) {
            // Glossy tinted cabin windows reflecting sunset sky
            float refl_y = reflect(rd, n).y;
            vec3 glass_refl = mix(sky_low, sky_top, smoothstep(0.0, 0.5, max(refl_y, 0.0)));
            col = mix(vec3(0.03, 0.04, 0.06), glass_refl, 0.35 + 0.55 * fresnel) + vec3(1.0, 0.9, 0.78) * spec * 0.9;
        } else if (mat_id < 4.5) {
            // Brushed alloy rims
            col = vec3(0.48, 0.50, 0.54) * (sky_amb + sun_light) + vec3(1.0, 0.92, 0.82) * spec * 1.1;
        } else if (mat_id < 5.5) {
            col = led_col * 2.1;
        } else {
            col = tail_col * 1.9;
        }

        float fog = exp(-dist * 0.032);
        col = mix(sky_low * 0.88, col, fog);
    }

    // Sunlit desert dust cloud kicked up behind the rear tires
    vec3 dust_origin = vec3(0.0, y_ground + 0.38, -1.65);
    float dust_proj = dot(dust_origin - cam_pos, rd);
    if (dust_proj > 0.2 && (!hit || dust_proj < dist + 0.8)) {
        vec3 dp = cam_pos + rd * dust_proj;
        vec3 d_off = dp - dust_origin;
        float d_swirl = sin(d_off.z * 3.5 + t * 5.0) * 0.25;
        float d_rad = length(vec2(d_off.x * 0.65, d_off.y * 1.1 - d_swirl * 0.2));
        float dust_mask = exp(-d_rad * 1.65) * exp(-max(-d_off.z, 0.0) * 0.35);
        col = col + vec3(0.88, 0.58, 0.38) * dust_mask * 0.32;
    }

    col = col + min(led_glow, vec3(1.4)) * 0.28;

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.40;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.36);
    return vec4(col, 1.0);
}
