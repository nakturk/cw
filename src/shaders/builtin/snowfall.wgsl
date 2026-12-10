// Winter Snowfall — 4K multi-layer bokeh snowfall over a moonlit pine valley with cursor wind.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(127.1, 311.7));
    p = p + dot(p, p + 34.5);
    return fract(p.x * p.y);
}

fn noise2d(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
        u.y
    );
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p = vec2<f32>(uv.x * aspect, uv.y);

    // Cold winter midnight sky gradient
    let sky_low = vec3<f32>(0.055, 0.095, 0.165);
    let sky_mid = vec3<f32>(0.022, 0.042, 0.095);
    let sky_high = vec3<f32>(0.008, 0.014, 0.038);
    var col = mix(sky_low, sky_mid, smoothstep(0.0, 0.45, uv.y));
    col = mix(col, sky_high, smoothstep(0.40, 1.0, uv.y));

    // Soft diffused winter moon behind mist
    let moon_pos = vec2<f32>(0.74 * aspect, 0.78);
    let moon_d = length(p - moon_pos);
    let moon_halo = exp(-moon_d * 3.4) * 0.38;
    let moon_core = smoothstep(0.095, 0.045, moon_d) * 0.72;
    col = col + vec3<f32>(0.68, 0.80, 0.96) * moon_halo + vec3<f32>(0.92, 0.96, 1.0) * moon_core;

    // Subtle drifting high winter clouds
    let mist = noise2d(vec2<f32>(p.x * 1.8 - t * 0.04, p.y * 3.2)) * smoothstep(0.15, 0.85, uv.y);
    col = col + vec3<f32>(0.08, 0.12, 0.20) * mist * 0.35;

    // Distant snowy ridge & pine treeline silhouettes
    let far_ridge = 0.14 + 0.065 * noise2d(vec2<f32>(p.x * 1.9 + 2.5, 1.0))
        + 0.022 * noise2d(vec2<f32>(p.x * 6.0, 3.0));
    let near_ridge = 0.075 + 0.032 * noise2d(vec2<f32>(p.x * 3.1 + 8.0, 2.0))
        + 0.014 * sin(p.x * 38.0) * noise2d(vec2<f32>(p.x * 14.0, 5.0));

    let far_mask = smoothstep(far_ridge - 0.004, far_ridge + 0.004, uv.y);
    let near_mask = smoothstep(near_ridge - 0.003, near_ridge + 0.003, uv.y);
    col = mix(vec3<f32>(0.028, 0.048, 0.085), col, far_mask);
    col = mix(vec3<f32>(0.010, 0.018, 0.034), col, near_mask);

    // Wind breeze steered gently by cursor X position
    let wind = (mouse_n.x - 0.5) * 0.9 + 0.12 * sin(t * 0.25);

    // 6 parallax layers of falling snowflakes (from distant fine snow to near soft bokeh)
    var snow_accum = 0.0;
    for (var layer = 0; layer < 6; layer = layer + 1) {
        let fl = f32(layer);
        let depth = 1.0 - fl / 6.0; // 1.0 = closest, 0.16 = farthest
        let scale = mix(11.0, 36.0, fl / 5.0);
        let fall_speed = mix(0.68, 0.22, fl / 5.0);

        let drift = vec2<f32>(
            -t * wind * (0.35 + depth * 0.45) + sin(t * 0.7 + fl * 2.1) * 0.18,
            t * fall_speed
        );
        let grid = p * scale + drift + vec2<f32>(fl * 17.3, fl * 9.7);
        let cell = floor(grid);
        let local = fract(grid) - 0.5;

        let rnd = hash21(cell + fl * 23.1);
        if (rnd > 0.46) {
            let sway_x = sin(t * (1.2 + rnd * 1.8) + rnd * 62.83) * 0.24;
            let sway_y = cos(t * (0.9 + rnd * 1.3) + rnd * 41.2) * 0.12;
            let flake_pos = vec2<f32>(sway_x, sway_y) + (vec2<f32>(fract(rnd * 13.7), fract(rnd * 29.3)) - 0.5) * 0.35;

            let dist = length(local - flake_pos);
            let radius = mix(0.11, 0.055, fl / 5.0) * (0.7 + 0.6 * fract(rnd * 19.1));
            // Closer flakes have softer bokeh blur; distant flakes are crisper
            let softness = mix(0.085, 0.025, fl / 5.0);
            let flake = smoothstep(radius + softness, max(radius - softness * 0.4, 0.0), dist);
            let brightness = mix(0.88, 0.32, fl / 5.0);
            snow_accum = snow_accum + flake * brightness;
        }
    }

    // Warm lantern-like cursor glow illuminating nearby snowflakes
    let cursor_d = length(p - vec2<f32>(mouse_n.x * aspect, mouse_n.y));
    let cursor_warmth = exp(-cursor_d * 3.6) * 0.35;
    let snow_tint = mix(vec3<f32>(0.88, 0.94, 1.0), vec3<f32>(1.0, 0.92, 0.78), cursor_warmth * 1.8);

    col = col + snow_tint * snow_accum * (0.85 + cursor_warmth * 0.6);
    col = col + vec3<f32>(0.18, 0.14, 0.10) * cursor_warmth * 0.25;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    return vec4<f32>(clamp(col * vig, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
