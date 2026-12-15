// Midnight Sakura Wind — Serene 4K moonlit twilight with drifting cherry blossom petals.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(234.34, 435.345));
    p = p + dot(p, p + 34.23);
    return fract(p.x * p.y);
}

// Crisp SDF for a soft cherry blossom petal
float petal_sdf(vec2 p_in, float angle, float size) {
    float cs = cos(angle);
    float sn = sin(angle);
    vec2 p = mat2(cs, -sn, sn, cs) * p_in / size;
    // Slight tapered oval with subtle notch at tip
    p.x = p.x * 1.45;
    float notch = smoothstep(0.3, 1.0, p.y) * 0.18 * exp(-p.x * p.x * 16.0);
    return length(p) - (0.55 - notch);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    // Moonlit indigo-plum twilight sky
    vec3 sky_low = vec3(0.11, 0.06, 0.18);
    vec3 sky_mid = vec3(0.035, 0.032, 0.11);
    vec3 sky_high = vec3(0.010, 0.012, 0.045);
    vec3 col = mix(sky_low, sky_mid, smoothstep(0.0, 0.45, uv.y));
    col = mix(col, sky_high, smoothstep(0.40, 1.0, uv.y));

    // Soft glowing full moon in upper right
    vec2 p_aspect = vec2(uv.x * aspect, uv.y);
    vec2 moon_pos = vec2(0.78 * aspect, 0.76);
    float moon_d = length(p_aspect - moon_pos);
    float moon_disc = smoothstep(0.088, 0.082, moon_d);
    float moon_halo = exp(-moon_d * 4.2) * 0.45;
    col = col + vec3(0.85, 0.72, 0.92) * moon_halo;
    col = mix(col, vec3(1.0, 0.96, 0.92), moon_disc);

    // Subtle stars
    vec2 s_grid = p_aspect * 85.0;
    vec2 s_cell = floor(s_grid);
    vec2 s_local = fract(s_grid) - 0.5;
    float s_rnd = hash21(s_cell);
    if (s_rnd > 0.972) {
        float twinkle = 0.6 + 0.4 * sin(t * 2.0 + s_rnd * 50.0);
        col = col + vec3(0.9, 0.92, 1.0) * smoothstep(0.1, 0.0, length(s_local)) * twinkle * (1.0 - moon_disc);
    }

    // Wind direction gently influenced by cursor X position
    float wind_x = 0.35 + (mouse_n.x - 0.5) * 0.45;

    // 4 depth-sorted layers of drifting cherry blossom petals
    for (int layer = 0; layer < 4; layer = layer + 1) {
        float fl = float(layer);
        float scale = 6.5 + fl * 3.8;
        float speed = 0.24 - fl * 0.035;

        vec2 drift = vec2(-t * wind_x * speed, t * (0.28 - fl * 0.03));
        vec2 grid = p_aspect * scale + drift + vec2(fl * 13.7, fl * 7.3);
        vec2 cell = floor(grid);
        vec2 local = fract(grid) - 0.5;

        float rnd = hash21(cell + fl * 19.1);
        if (rnd > 0.64) {
            vec2 sway = vec2(
                sin(t * (1.1 + rnd * 1.4) + rnd * 30.0) * 0.22,
                cos(t * (0.9 + rnd * 1.2) + rnd * 21.0) * 0.16
            );
            float rot = t * (0.8 + rnd * 1.5) * (((rnd > 0.82) ? (1.0) : (-1.0))) + rnd * 6.28;
            float size = 0.14 + fract(rnd * 17.3) * 0.12;

            float d = petal_sdf(local - sway, rot, size);
            float alpha = smoothstep(0.04, -0.02, d) * (1.0 - fl * 0.18);

            vec3 petal_pink = mix(
                vec3(0.98, 0.68, 0.82),
                vec3(1.0, 0.88, 0.94),
                fract(rnd * 31.7)
            );
            col = mix(col, petal_pink, alpha * 0.92);
        }
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    return vec4(clamp(col * vig, vec3(0.0), vec3(1.0)), 1.0);
}
