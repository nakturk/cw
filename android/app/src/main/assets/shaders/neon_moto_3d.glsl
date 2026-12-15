// Neon Superbike 3D — Cyber sportbike leaning down a wet neon night highway.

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

float sd_capsule(vec3 p, vec3 a, vec3 b, float r) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sd_torus_yz(vec3 p, vec2 radii) {
    vec2 q = vec2(length(p.yz) - radii.x, p.x);
    return length(q) - radii.y;
}

float sd_cyl_x(vec3 p, float r, float half_w) {
    vec2 d = abs(vec2(length(p.yz), p.x)) - vec2(r, half_w);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0)));
}

// Material IDs:
// 0 = wet asphalt road, 1 = carbon/dark tire, 2 = painted metallic fairing,
// 3 = cyan neon rim/gantry, 4 = crimson taillight, 5 = xenon headlight, 6 = windscreen glass
vec2 map_scene(vec3 p, float t, float lean) {
    float road_d = p.y;

    // Overhead neon highway gantry arches zooming past along Z
    float arch_period = 10.0;
    float az = p.z + t * 20.0;
    float rz = az - arch_period * floor(az / arch_period + 0.5);
    float pillar_x = abs(p.x) - 2.9;
    float leg_d = sd_box(vec3(pillar_x, p.y - 1.35, rz), vec3(0.07, 1.35, 0.07));
    float beam_d = sd_box(vec3(p.x, p.y - 2.65, rz), vec3(2.95, 0.07, 0.07));
    float gantry_d = min(leg_d, beam_d);

    vec2 res = vec2(road_d, 0.0);
    if (gantry_d < res.x) {
        res = vec2(gantry_d, 3.0);
    }

    // Bounding-sphere early-out around the superbike
    vec3 bike_center = vec3(0.0, 0.58, 0.0);
    float bound_d = length(p - bike_center) - 1.55;
    if (bound_d > 0.15) {
        if (bound_d < res.x) {
            res = vec2(bound_d, 2.0);
        }
        return res;
    }

    // Transform into leaning superbike coordinates (pivot at tire contact patch y = 0.04)
    vec2 pivot = vec2(p.x, p.y - 0.04);
    vec2 l_xy = rot2(pivot, lean);
    vec3 bp = vec3(l_xy.x, l_xy.y + 0.04, p.z);
    vec3 sym_bp = vec3(abs(bp.x), bp.y, bp.z);

    // Front and rear wide sportbike tires
    vec3 wf_p = bp - vec3(0.0, 0.30, 0.72);
    vec3 wr_p = bp - vec3(0.0, 0.31, -0.72);
    float tire_f = sd_torus_yz(wf_p, vec2(0.23, 0.075));
    float tire_r = sd_torus_yz(wr_p, vec2(0.24, 0.092));
    float hub_f = sd_cyl_x(wf_p, 0.16, 0.055);
    float hub_r = sd_cyl_x(wr_p, 0.17, 0.068);
    float tires = min(min(tire_f, tire_r), min(hub_f, hub_r));

    // Glowing cyan neon rim rings on both wheels
    float rim_f = sd_torus_yz(vec3(abs(wf_p.x) - 0.068, wf_p.y, wf_p.z), vec2(0.185, 0.015));
    float rim_r = sd_torus_yz(vec3(abs(wr_p.x) - 0.082, wr_p.y, wr_p.z), vec2(0.195, 0.016));
    float neon_rims = min(rim_f, rim_r);

    // Sculpted aerodynamic fairing, tank, engine block, and sharp raised tail cowl
    float engine_d = sd_box(bp - vec3(0.0, 0.39, 0.02), vec3(0.15, 0.16, 0.32)) - 0.04;
    float nose_d = sd_capsule(bp, vec3(0.0, 0.56, 0.25), vec3(0.0, 0.64, 0.86), 0.145);
    float side_fairing = sd_capsule(sym_bp, vec3(0.12, 0.44, 0.08), vec3(0.13, 0.58, 0.72), 0.085);
    float tank_d = sd_capsule(bp, vec3(0.0, 0.66, -0.05), vec3(0.0, 0.73, 0.34), 0.145);
    float seat_d = sd_capsule(bp, vec3(0.0, 0.61, -0.45), vec3(0.0, 0.59, -0.10), 0.105);
    float tail_d = sd_capsule(bp, vec3(0.0, 0.63, -0.48), vec3(0.0, 0.74, -0.96), 0.085);

    float body_d = smin(engine_d, nose_d, 0.08);
    body_d = smin(body_d, side_fairing, 0.06);
    body_d = smin(body_d, tank_d, 0.07);
    body_d = smin(body_d, seat_d, 0.05);
    body_d = smin(body_d, tail_d, 0.06);

    // Front forks + handlebars
    float fork_d = sd_capsule(sym_bp, vec3(0.10, 0.30, 0.72), vec3(0.10, 0.76, 0.44), 0.028);
    float bar_d = sd_capsule(sym_bp, vec3(0.08, 0.74, 0.43), vec3(0.29, 0.72, 0.34), 0.020);
    float swingarm = sd_capsule(sym_bp, vec3(0.11, 0.31, -0.72), vec3(0.11, 0.35, -0.22), 0.032);
    float metal_parts = min(min(fork_d, bar_d), swingarm);

    // Dark tinted aerodynamic windscreen
    float screen_d = sd_capsule(bp, vec3(0.0, 0.75, 0.44), vec3(0.0, 0.67, 0.78), 0.115);

    // Glowing crimson LED taillight & dual xenon headlights
    float tail_light = sd_box(bp - vec3(0.0, 0.74, -1.03), vec3(0.065, 0.022, 0.03));
    float head_light = sd_box(sym_bp - vec3(0.08, 0.62, 0.96), vec3(0.042, 0.022, 0.035));

    if (tires < res.x) {
        res = vec2(tires, 1.0);
    }
    if (metal_parts < res.x) {
        res = vec2(metal_parts, 1.0);
    }
    if (body_d < res.x) {
        res = vec2(body_d, 2.0);
    }
    if (screen_d < res.x) {
        res = vec2(screen_d, 6.0);
    }
    if (neon_rims < res.x) {
        res = vec2(neon_rims, 3.0);
    }
    if (tail_light < res.x) {
        res = vec2(tail_light, 4.0);
    }
    if (head_light < res.x) {
        res = vec2(head_light, 5.0);
    }
    return res;
}

vec3 calc_normal(vec3 p, float t, float lean) {
    vec2 e = vec2(0.0022, -0.0022);
    vec3 n = e.xyy * map_scene(p + e.xyy, t, lean).x
        + e.yyx * map_scene(p + e.yyx, t, lean).x
        + e.yxy * map_scene(p + e.yxy, t, lean).x
        + e.xxx * map_scene(p + e.xxx, t, lean).x;
    return normalize(n);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    float lean = sin(t * 0.65) * 0.16 + (mouse_n.x - 0.5) * 0.22;

    // Dramatic low 3/4 rear-side orbital chase camera steered by cursor
    float yaw = -2.35 + sin(t * 0.22) * 0.18 + (mouse_n.x - 0.5) * 2.4;
    float pitch = 0.22 + (mouse_n.y - 0.5) * 0.65;
    float cam_dist = 2.65;
    vec3 cam_pos = vec3(
        cam_dist * cos(pitch) * sin(yaw),
        max(cam_dist * sin(pitch) + 0.52, 0.22),
        cam_dist * cos(pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, 0.48, 0.05);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.55 + right * p_ndc.x + up * p_ndc.y);

    // Night cyberpunk horizon sky
    vec3 sky_low = vec3(0.12, 0.04, 0.20);
    vec3 sky_high = vec3(0.012, 0.016, 0.048);
    vec3 sky_col = mix(sky_low, sky_high, smoothstep(0.0, 0.42, max(rd.y, 0.0)));

    float dist = 0.0;
    bool hit = false;
    float mat_id = 0.0;
    vec3 neon_glow = vec3(0.0);

    vec3 cyan = vec3(0.08, 0.92, 1.0);
    vec3 crimson = vec3(1.0, 0.14, 0.30);
    vec3 xenon = vec3(0.92, 0.96, 1.0);

    for (int i = 0; i < 68; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_scene(pos, t, lean);
        if (res.y > 2.5 && res.y < 3.5) {
            neon_glow = neon_glow + cyan * (0.006 / (0.05 + abs(res.x) * 3.0));
        } else if (res.y > 3.5 && res.y < 4.5) {
            neon_glow = neon_glow + crimson * (0.010 / (0.04 + abs(res.x) * 2.5));
        } else if (res.y > 4.5 && res.y < 5.5) {
            neon_glow = neon_glow + xenon * (0.008 / (0.04 + abs(res.x) * 2.5));
        }
        if (res.x < 0.002) {
            hit = true;
            mat_id = res.y;
            break;
        }
        if (dist > 38.0) {
            break;
        }
        dist = dist + max(res.x * 0.80, 0.01);
    }

    vec3 col = sky_col;
    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t, lean);
        vec3 l_dir = normalize(vec3(0.4, 0.85, 0.3));
        float diff = max(dot(n, l_dir), 0.0);
        vec3 half_v = normalize(l_dir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 48.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.2);

        if (mat_id < 0.5) {
            // Wet reflective highway asphalt with scrolling lane stripes & bike glow
            float road_z = hit_p.z + t * 20.0;
            float center_dash = (1.0 - smoothstep(0.02, 0.06, abs(hit_p.x))) * step(0.45, fract(road_z * 0.22));
            float side_line = 1.0 - smoothstep(0.02, 0.08, abs(abs(hit_p.x) - 2.35));
            vec3 stripe_col = vec3(0.85, 0.90, 1.0) * center_dash + cyan * side_line * 0.65;

            // Headlight pool ahead (+Z) and crimson taillight reflection behind (-Z)
            float head_pool = exp(-length(hit_p.xz - vec2(0.0, 2.8)) * 0.45) * smoothstep(0.4, 1.5, hit_p.z);
            float tail_pool = exp(-length(hit_p.xz - vec2(0.0, -1.6)) * 0.75) * (1.0 - smoothstep(-0.6, 0.0, hit_p.z));
            float underglow = exp(-length(hit_p.xz) * 1.45);
            float arch_refl = exp(-abs(fract(road_z * 0.1) - 0.5) * 6.0) * 0.22;

            col = vec3(0.018, 0.022, 0.036)
                + stripe_col * 0.42
                + xenon * head_pool * 0.42
                + crimson * tail_pool * 0.55
                + cyan * (underglow * 0.35 + arch_refl);
        } else if (mat_id < 1.5) {
            // Carbon fiber / matte tire rubber
            float tread = 0.85 + 0.15 * sin(hit_p.z * 32.0 + t * 40.0);
            col = vec3(0.04, 0.045, 0.055) * (0.35 + diff * 0.75) * tread + vec3(0.25, 0.45, 0.65) * fresnel * 0.35;
        } else if (mat_id < 2.5) {
            // Glossy cyber titanium/crimson metallic fairing
            vec3 paint = mix(vec3(0.06, 0.09, 0.16), vec3(0.75, 0.10, 0.24), smoothstep(0.48, 0.72, hit_p.y));
            col = paint * (0.30 + diff * 0.9) + xenon * spec * 1.1 + cyan * fresnel * 0.75;
        } else if (mat_id < 3.5) {
            col = cyan * 1.55 + xenon * fresnel * 0.7;
        } else if (mat_id < 4.5) {
            col = crimson * 2.0;
        } else if (mat_id < 5.5) {
            col = xenon * 2.2;
        } else {
            // Tinted windscreen glass
            col = vec3(0.03, 0.06, 0.12) + cyan * fresnel * 0.9 + xenon * spec * 1.2;
        }

        float fog = exp(-dist * 0.042);
        col = mix(sky_low * 0.85, col, fog);
    }

    // Glowing rear tire light-ribbon trail zooming behind the superbike
    if (abs(rd.x) > 0.001) {
        float t_trail = -cam_pos.x / rd.x;
        if (t_trail > 0.1 && (!hit || t_trail < dist)) {
            vec3 tp = cam_pos + rd * t_trail;
            if (tp.z < -0.75 && tp.z > -9.5 && tp.y > 0.02 && tp.y < 0.32) {
                float z_fade = exp((tp.z + 0.75) * 0.38);
                float y_band = 1.0 - smoothstep(0.02, 0.14, abs(tp.y - 0.15));
                col = col + mix(crimson, cyan, 0.35) * y_band * z_fade * 0.65;
            }
        }
    }

    col = col + min(neon_glow, vec3(1.5)) * 0.30;

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.38);
    return vec4(col, 1.0);
}
