// Thunderstorm Rain — 4K heavy rain, moody storm clouds, and branching lightning bolts.

fn hash11(p_in: f32) -> f32 {
    var p = fract(p_in * 0.1031);
    p = p * (p + 33.33);
    p = p * (p + p);
    return fract(p);
}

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

fn fbm(p_in: vec2<f32>) -> f32 {
    var p = p_in;
    var v = 0.0;
    var a = 0.5;
    for (var i = 0; i < 4; i = i + 1) {
        v = v + a * noise2d(p);
        p = p * 2.04 + vec2<f32>(11.3, 5.7);
        a = a * 0.5;
    }
    return v;
}

// Evaluates a jagged lightning bolt distance from top clouds down toward the horizon
fn lightning_bolt(p: vec2<f32>, strike_x: f32, seed: f32, intensity: f32) -> f32 {
    if (intensity <= 0.001) {
        return 0.0;
    }

    // Jagged horizontal displacement built from layered 1D noise
    let y = p.y;
    let jag1 = (noise2d(vec2<f32>(y * 7.5 + seed * 19.0, seed * 3.1)) - 0.5) * 0.24;
    let jag2 = (noise2d(vec2<f32>(y * 22.0 + seed * 41.0, seed * 7.3)) - 0.5) * 0.075;
    let jag3 = (noise2d(vec2<f32>(y * 55.0 + seed * 83.0, seed * 11.7)) - 0.5) * 0.022;
    let main_x = strike_x + jag1 + jag2 + jag3;

    // Fade bolt softly inside upper storm clouds and above ground
    let vert_mask = smoothstep(0.06, 0.14, y) * smoothstep(0.98, 0.72, y);
    let dist_main = abs(p.x - main_x);
    let core = exp(-dist_main * 190.0) * 1.4 + exp(-dist_main * 28.0) * 0.45;

    // Secondary forked branch splitting off midway down the main bolt
    let branch_start = 0.48 + (hash11(seed * 9.7) - 0.5) * 0.22;
    let branch_dir = select(-1.0, 1.0, hash11(seed * 15.3) > 0.5);
    let by = max(branch_start - y, 0.0);
    let branch_x = main_x + branch_dir * by * 0.48
        + (noise2d(vec2<f32>(y * 28.0 + seed * 61.0, seed * 5.9)) - 0.5) * 0.06;
    let branch_mask = smoothstep(branch_start, branch_start - 0.03, y)
        * smoothstep(branch_start - 0.34, branch_start - 0.16, y);
    let dist_branch = abs(p.x - branch_x);
    let branch = (exp(-dist_branch * 240.0) * 0.85 + exp(-dist_branch * 36.0) * 0.25) * branch_mask;

    return (core * vert_mask + branch) * intensity;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p = vec2<f32>(uv.x * aspect, uv.y);

    // Periodic realistic double-flicker lightning envelope (every ~5.5 seconds)
    let cycle_len = 5.5;
    let strike_id = floor(t / cycle_len);
    let cycle_t = fract(t / cycle_len) * cycle_len;
    let trigger_time = 0.6 + hash11(strike_id * 7.13) * 2.2;
    let dt_strike = cycle_t - trigger_time;

    var flash = 0.0;
    var bolt_strength = 0.0;
    if (dt_strike >= 0.0 && dt_strike < 0.75) {
        // Primary flash + rapid secondary re-strike flicker
        let f1 = exp(-dt_strike * 14.0);
        let f2 = exp(-abs(dt_strike - 0.14) * 28.0) * 0.92;
        let f3 = exp(-abs(dt_strike - 0.27) * 35.0) * 0.45;
        flash = clamp(f1 + f2 + f3, 0.0, 1.35);
        bolt_strength = clamp(f1 * 1.1 + f2 * 0.95, 0.0, 1.2);
    }

    let strike_x = (0.18 + hash11(strike_id * 13.37) * 0.64) * aspect;

    // Moody midnight storm sky + rolling animated storm clouds
    let sky_base = mix(vec3<f32>(0.025, 0.036, 0.058), vec3<f32>(0.010, 0.014, 0.028), uv.y);
    let cloud_uv = vec2<f32>(p.x * 1.6 - t * 0.08, p.y * 2.6);
    let clouds = fbm(cloud_uv);
    let cloud_mask = smoothstep(0.28, 0.92, uv.y);

    // Clouds glow dramatically from within near the lightning strike
    let cloud_flash_dist = length(vec2<f32>((p.x - strike_x) * 0.8, (uv.y - 0.82) * 1.5));
    let cloud_illumination = exp(-cloud_flash_dist * 2.2) * flash;

    var col = sky_base + vec3<f32>(0.04, 0.055, 0.085) * clouds * cloud_mask;
    col = col + vec3<f32>(0.42, 0.58, 0.88) * (clouds * 0.85 + 0.25) * cloud_illumination * 0.95;
    // Ambient sky sheet flash across the whole horizon
    col = col + vec3<f32>(0.16, 0.24, 0.38) * flash * 0.35;

    // Render branching lightning bolt behind rain layers
    let bolt = lightning_bolt(p, strike_x, strike_id, bolt_strength);
    col = col + vec3<f32>(0.78, 0.90, 1.0) * bolt;

    // Distant dark city/hill silhouette along bottom edge
    let skyline = 0.065 + 0.03 * noise2d(vec2<f32>(p.x * 2.8 + 3.0, 1.0))
        + 0.015 * noise2d(vec2<f32>(p.x * 9.0, 2.0));
    let horizon_mask = smoothstep(skyline - 0.003, skyline + 0.003, uv.y);
    let ground_col = vec3<f32>(0.008, 0.012, 0.020) + vec3<f32>(0.05, 0.08, 0.14) * flash * 0.35;
    col = mix(ground_col, col, horizon_mask);

    // Rain slant influenced gently by cursor X position
    let wind_slant = -0.18 + (mouse_n.x - 0.5) * 0.26;

    // 4 parallax layers of crisp slanted rain streaks
    var rain_accum = 0.0;
    for (var layer = 0; layer < 4; layer = layer + 1) {
        let fl = f32(layer);
        let cols = mix(52.0, 125.0, fl / 3.0);
        let rows = mix(10.0, 24.0, fl / 3.0);
        let speed = mix(24.0, 13.0, fl / 3.0);

        let slanted_x = p.x + p.y * wind_slant;
        let r_uv = vec2<f32>(slanted_x * cols, p.y * rows + t * speed + fl * 17.0);
        let cell = floor(r_uv);
        let local = fract(r_uv);

        let rnd = hash21(cell + fl * 31.7);
        if (rnd > 0.62) {
            let x_off = 0.2 + fract(rnd * 19.3) * 0.6;
            let dx = abs(local.x - x_off);
            let streak_w = mix(0.055, 0.032, fl / 3.0);
            let streak = smoothstep(streak_w, 0.0, dx);
            // Taper drop tail smoothly
            let tail = smoothstep(0.0, 0.18, local.y) * smoothstep(1.0, 0.35, local.y);
            let alpha = mix(0.38, 0.14, fl / 3.0);
            rain_accum = rain_accum + streak * tail * alpha;
        }
    }

    // Lightning flashes illuminate the falling rain streaks brightly
    let rain_col = mix(vec3<f32>(0.55, 0.68, 0.85), vec3<f32>(0.88, 0.95, 1.0), clamp(flash, 0.0, 1.0));
    col = col + rain_col * rain_accum * (0.72 + flash * 1.15);

    // Subtle rain mist near the bottom edge
    let mist = smoothstep(0.22, 0.0, uv.y) * (0.08 + flash * 0.06);
    col = col + vec3<f32>(0.25, 0.35, 0.50) * mist;

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.45;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.35);
    return vec4<f32>(col, 1.0);
}
