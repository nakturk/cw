// Sunset Cloudscape 3D — Volumetric raymarched cumulus clouds glowing in a golden sunset sky.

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

    let nxy0 = mix(nx00, nx10, u.y);
    let nxy1 = mix(nx01, nx11, u.y);
    return mix(nxy0, nxy1, u.z);
}

fn fbm3(p_in: vec3<f32>) -> f32 {
    var p = p_in;
    var val = 0.0;
    var amp = 0.5;
    for (var i = 0; i < 4; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.03 + vec3<f32>(13.7, 7.1, 19.3);
        amp = amp * 0.5;
    }
    return val;
}

fn cloud_density(p: vec3<f32>, t: f32) -> f32 {
    // Cloud deck slab centered around y = -0.3
    let h = clamp((p.y + 1.35) / 2.2, 0.0, 1.0);
    let height_profile = smoothstep(0.0, 0.28, h) * (1.0 - smoothstep(0.55, 1.0, h));
    if (height_profile <= 0.001) {
        return 0.0;
    }
    let wind = vec3<f32>(t * 0.18, 0.0, t * 0.55);
    let n = fbm3(p * 0.42 + wind);
    let d = (n * height_profile - 0.24) * 2.4;
    return max(d, 0.0);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;
    let steer = (mouse_n - vec2<f32>(0.5, 0.5));

    // Soaring camera gliding just above the cloud sea
    let cam_pos = vec3<f32>(steer.x * 1.2, 1.35 + steer.y * 0.55, t * 1.4);
    let look_at = cam_pos + vec3<f32>(steer.x * 0.8, -0.18 + steer.y * 0.45, 3.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    // Sun direction gently responsive to cursor
    let sun_dir = normalize(vec3<f32>(0.35 + steer.x * 0.35, 0.20 + steer.y * 0.15, 0.90));
    let sun_dot = max(dot(rd, sun_dir), 0.0);

    // Rich sunset sky gradient
    let sky_zenith = vec3<f32>(0.08, 0.12, 0.32);
    let sky_mid = vec3<f32>(0.42, 0.22, 0.44);
    let sky_horizon = vec3<f32>(0.96, 0.46, 0.28);
    var sky = mix(sky_horizon, sky_mid, smoothstep(-0.05, 0.22, rd.y));
    sky = mix(sky, sky_zenith, smoothstep(0.18, 0.65, rd.y));
    sky = sky + vec3<f32>(1.0, 0.65, 0.35) * pow(sun_dot, 10.0) * 0.55;
    sky = sky + vec3<f32>(1.0, 0.92, 0.78) * smoothstep(0.9965, 0.9992, sun_dot) * 1.4;

    // Intersect ray with horizontal cloud slab [y_min, y_max]
    let y_min = -1.45;
    let y_max = 0.95;
    var t_start = 0.5;
    var t_end = 26.0;
    if (abs(rd.y) > 0.001) {
        let t1 = (y_min - cam_pos.y) / rd.y;
        let t2 = (y_max - cam_pos.y) / rd.y;
        t_start = max(0.5, min(t1, t2));
        t_end = min(28.0, max(t1, t2));
    }

    var accum = vec3<f32>(0.0);
    var trans = 1.0;

    if (t_end > t_start) {
        let steps = 32;
        let step_len = (t_end - t_start) / f32(steps);
        let jitter = hash31(vec3<f32>(uv * 400.0, fract(t) * 10.0));
        var ray_t = t_start + jitter * step_len * 0.75;

        // Henyey-Greenstein forward scattering phase
        let g = 0.58;
        let hg = (1.0 - g * g) / (4.0 * 3.14159 * pow(max(1.0 + g * g - 2.0 * g * sun_dot, 0.05), 1.5));
        let phase = 0.55 + hg * 1.9;

        for (var i = 0; i < 32; i = i + 1) {
            if (trans < 0.03) {
                break;
            }
            let pos = cam_pos + rd * ray_t;
            let dens = cloud_density(pos, t);
            if (dens > 0.005) {
                // Two-tap directional light shadow toward the sun
                let s1 = cloud_density(pos + sun_dir * 0.55, t);
                let s2 = cloud_density(pos + sun_dir * 1.45, t);
                let light_trans = exp(-(s1 * 0.8 + s2 * 1.1) * 1.35);

                let sun_lit = vec3<f32>(1.0, 0.72, 0.44) * light_trans * phase * 1.35;
                let ambient = mix(vec3<f32>(0.24, 0.18, 0.38), vec3<f32>(0.68, 0.48, 0.62), clamp((pos.y + 1.0) * 0.5, 0.0, 1.0));
                let sample_col = sun_lit + ambient * 0.65;

                let step_alpha = 1.0 - exp(-dens * step_len * 1.15);
                let dist_fade = exp(-ray_t * 0.045);
                accum = accum + trans * sample_col * step_alpha * dist_fade;
                trans = trans * (1.0 - step_alpha);
            }
            ray_t = ray_t + step_len;
        }
    }

    var col = sky * trans + accum;
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.35;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.32);
    return vec4<f32>(col, 1.0);
}
