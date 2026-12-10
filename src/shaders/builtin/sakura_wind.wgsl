// Midnight Sakura Wind — Serene 4K moonlit twilight with drifting cherry blossom petals.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(234.34, 435.345));
    p = p + dot(p, p + 34.23);
    return fract(p.x * p.y);
}

// Crisp SDF for a soft cherry blossom petal
fn petal_sdf(p_in: vec2<f32>, angle: f32, size: f32) -> f32 {
    let cs = cos(angle);
    let sn = sin(angle);
    var p = mat2x2<f32>(cs, -sn, sn, cs) * p_in / size;
    // Slight tapered oval with subtle notch at tip
    p.x = p.x * 1.45;
    let notch = smoothstep(0.3, 1.0, p.y) * 0.18 * exp(-p.x * p.x * 16.0);
    return length(p) - (0.55 - notch);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    // Moonlit indigo-plum twilight sky
    let sky_low = vec3<f32>(0.11, 0.06, 0.18);
    let sky_mid = vec3<f32>(0.035, 0.032, 0.11);
    let sky_high = vec3<f32>(0.010, 0.012, 0.045);
    var col = mix(sky_low, sky_mid, smoothstep(0.0, 0.45, uv.y));
    col = mix(col, sky_high, smoothstep(0.40, 1.0, uv.y));

    // Soft glowing full moon in upper right
    let p_aspect = vec2<f32>(uv.x * aspect, uv.y);
    let moon_pos = vec2<f32>(0.78 * aspect, 0.76);
    let moon_d = length(p_aspect - moon_pos);
    let moon_disc = smoothstep(0.088, 0.082, moon_d);
    let moon_halo = exp(-moon_d * 4.2) * 0.45;
    col = col + vec3<f32>(0.85, 0.72, 0.92) * moon_halo;
    col = mix(col, vec3<f32>(1.0, 0.96, 0.92), moon_disc);

    // Subtle stars
    let s_grid = p_aspect * 85.0;
    let s_cell = floor(s_grid);
    let s_local = fract(s_grid) - 0.5;
    let s_rnd = hash21(s_cell);
    if (s_rnd > 0.972) {
        let twinkle = 0.6 + 0.4 * sin(t * 2.0 + s_rnd * 50.0);
        col = col + vec3<f32>(0.9, 0.92, 1.0) * smoothstep(0.1, 0.0, length(s_local)) * twinkle * (1.0 - moon_disc);
    }

    // Wind direction gently influenced by cursor X position
    let wind_x = 0.35 + (mouse_n.x - 0.5) * 0.45;

    // 4 depth-sorted layers of drifting cherry blossom petals
    for (var layer = 0; layer < 4; layer = layer + 1) {
        let fl = f32(layer);
        let scale = 6.5 + fl * 3.8;
        let speed = 0.24 - fl * 0.035;

        let drift = vec2<f32>(-t * wind_x * speed, t * (0.28 - fl * 0.03));
        let grid = p_aspect * scale + drift + vec2<f32>(fl * 13.7, fl * 7.3);
        let cell = floor(grid);
        let local = fract(grid) - 0.5;

        let rnd = hash21(cell + fl * 19.1);
        if (rnd > 0.64) {
            let sway = vec2<f32>(
                sin(t * (1.1 + rnd * 1.4) + rnd * 30.0) * 0.22,
                cos(t * (0.9 + rnd * 1.2) + rnd * 21.0) * 0.16
            );
            let rot = t * (0.8 + rnd * 1.5) * (select(-1.0, 1.0, rnd > 0.82)) + rnd * 6.28;
            let size = 0.14 + fract(rnd * 17.3) * 0.12;

            let d = petal_sdf(local - sway, rot, size);
            let alpha = smoothstep(0.04, -0.02, d) * (1.0 - fl * 0.18);

            let petal_pink = mix(
                vec3<f32>(0.98, 0.68, 0.82),
                vec3<f32>(1.0, 0.88, 0.94),
                fract(rnd * 31.7)
            );
            col = mix(col, petal_pink, alpha * 0.92);
        }
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    return vec4<f32>(clamp(col * vig, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
