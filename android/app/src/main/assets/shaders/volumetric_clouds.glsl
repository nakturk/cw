// Sunset Cloudscape 3D — Volumetric raymarched cumulus clouds glowing in a golden sunset sky.

float hash31(vec3 p_in) {
    vec3 p = fract(p_in * vec3(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3d(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);

    float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
    float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
    float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
    float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
    float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
    float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
    float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
    float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

    float nx00 = mix(n000, n100, u.x);
    float nx10 = mix(n010, n110, u.x);
    float nx01 = mix(n001, n101, u.x);
    float nx11 = mix(n011, n111, u.x);

    float nxy0 = mix(nx00, nx10, u.y);
    float nxy1 = mix(nx01, nx11, u.y);
    return mix(nxy0, nxy1, u.z);
}

float fbm3(vec3 p_in) {
    vec3 p = p_in;
    float val = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.03 + vec3(13.7, 7.1, 19.3);
        amp = amp * 0.5;
    }
    return val;
}

float cloud_density(vec3 p, float t) {
    // Cloud deck slab centered around y = -0.3
    float h = clamp((p.y + 1.35) / 2.2, 0.0, 1.0);
    float height_profile = smoothstep(0.0, 0.28, h) * (1.0 - smoothstep(0.55, 1.0, h));
    if (height_profile <= 0.001) {
        return 0.0;
    }
    vec3 wind = vec3(t * 0.18, 0.0, t * 0.55);
    float n = fbm3(p * 0.42 + wind);
    float d = (n * height_profile - 0.24) * 2.4;
    return max(d, 0.0);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;
    vec2 steer = (mouse_n - vec2(0.5, 0.5));

    // Soaring camera gliding just above the cloud sea
    vec3 cam_pos = vec3(steer.x * 1.2, 1.35 + steer.y * 0.55, t * 1.4);
    vec3 look_at = cam_pos + vec3(steer.x * 0.8, -0.18 + steer.y * 0.45, 3.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    // Sun direction gently responsive to cursor
    vec3 sun_dir = normalize(vec3(0.35 + steer.x * 0.35, 0.20 + steer.y * 0.15, 0.90));
    float sun_dot = max(dot(rd, sun_dir), 0.0);

    // Rich sunset sky gradient
    vec3 sky_zenith = vec3(0.08, 0.12, 0.32);
    vec3 sky_mid = vec3(0.42, 0.22, 0.44);
    vec3 sky_horizon = vec3(0.96, 0.46, 0.28);
    vec3 sky = mix(sky_horizon, sky_mid, smoothstep(-0.05, 0.22, rd.y));
    sky = mix(sky, sky_zenith, smoothstep(0.18, 0.65, rd.y));
    sky = sky + vec3(1.0, 0.65, 0.35) * pow(sun_dot, 10.0) * 0.55;
    sky = sky + vec3(1.0, 0.92, 0.78) * smoothstep(0.9965, 0.9992, sun_dot) * 1.4;

    // Intersect ray with horizontal cloud slab [y_min, y_max]
    float y_min = -1.45;
    float y_max = 0.95;
    float t_start = 0.5;
    float t_end = 26.0;
    if (abs(rd.y) > 0.001) {
        float t1 = (y_min - cam_pos.y) / rd.y;
        float t2 = (y_max - cam_pos.y) / rd.y;
        t_start = max(0.5, min(t1, t2));
        t_end = min(28.0, max(t1, t2));
    }

    vec3 accum = vec3(0.0);
    float trans = 1.0;

    if (t_end > t_start) {
        int steps = 32;
        float step_len = (t_end - t_start) / float(steps);
        float jitter = hash31(vec3(uv * 400.0, fract(t) * 10.0));
        float ray_t = t_start + jitter * step_len * 0.75;

        // Henyey-Greenstein forward scattering phase
        float g = 0.58;
        float hg = (1.0 - g * g) / (4.0 * 3.14159 * pow(max(1.0 + g * g - 2.0 * g * sun_dot, 0.05), 1.5));
        float phase = 0.55 + hg * 1.9;

        for (int i = 0; i < 32; i = i + 1) {
            if (trans < 0.03) {
                break;
            }
            vec3 pos = cam_pos + rd * ray_t;
            float dens = cloud_density(pos, t);
            if (dens > 0.005) {
                // Two-tap directional light shadow toward the sun
                float s1 = cloud_density(pos + sun_dir * 0.55, t);
                float s2 = cloud_density(pos + sun_dir * 1.45, t);
                float light_trans = exp(-(s1 * 0.8 + s2 * 1.1) * 1.35);

                vec3 sun_lit = vec3(1.0, 0.72, 0.44) * light_trans * phase * 1.35;
                vec3 ambient = mix(vec3(0.24, 0.18, 0.38), vec3(0.68, 0.48, 0.62), clamp((pos.y + 1.0) * 0.5, 0.0, 1.0));
                vec3 sample_col = sun_lit + ambient * 0.65;

                float step_alpha = 1.0 - exp(-dens * step_len * 1.15);
                float dist_fade = exp(-ray_t * 0.045);
                accum = accum + trans * sample_col * step_alpha * dist_fade;
                trans = trans * (1.0 - step_alpha);
            }
            ray_t = ray_t + step_len;
        }
    }

    vec3 col = sky * trans + accum;
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.35;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.32);
    return vec4(col, 1.0);
}
