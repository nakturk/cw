// Event Horizon — 4K gravitational lensing black hole with swirling accretion disk.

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
    var val = 0.0;
    var amp = 0.5;
    for (var i = 0; i < 4; i = i + 1) {
        val = val + amp * noise2d(p);
        p = p * 2.05 + vec2<f32>(13.1, 7.4);
        amp = amp * 0.5;
    }
    return val;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    // Gentle camera tilt from cursor
    let shift = (mouse_n - vec2<f32>(0.5, 0.5)) * 0.14;
    let p = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) - shift;
    let r = length(p);
    let angle = atan2(p.y, p.x);

    // Subtle background starfield warped by gravity
    let lens_factor = 1.0 + 0.045 / max(r * r, 0.015);
    let warped_uv = p * lens_factor * 42.0;
    let s_cell = floor(warped_uv);
    let s_local = fract(warped_uv) - 0.5;
    let s_rnd = hash21(s_cell);
    var col = vec3<f32>(0.005, 0.006, 0.014);
    if (s_rnd > 0.962) {
        let twinkle = 0.65 + 0.35 * sin(t * 2.2 + s_rnd * 50.0);
        col = col + vec3<f32>(0.85, 0.90, 1.0) * smoothstep(0.12, 0.0, length(s_local)) * twinkle;
    }

    // Tilted accretion disk coordinates (foreshortened ellipse)
    let tilt = 0.26;
    let rot_a = -0.18 + (mouse_n.x - 0.5) * 0.15;
    let cs = cos(rot_a);
    let sn = sin(rot_a);
    let pr = mat2x2<f32>(cs, -sn, sn, cs) * p;
    let disk_p = vec2<f32>(pr.x, pr.y / tilt);
    let disk_r = length(disk_p);
    let disk_ang = atan2(disk_p.y, disk_p.x);

    // Swirling plasma filaments in the accretion disk
    let swirl = disk_ang + 3.8 / max(disk_r, 0.18) - t * 0.9;
    let bands = fbm(vec2<f32>(disk_r * 9.0, swirl * 1.4));
    let disk_mask = smoothstep(0.17, 0.24, disk_r) * exp(-max(disk_r - 0.22, 0.0) * 3.8);
    // Relativistic Doppler beaming (one side brighter than the other)
    let doppler = 0.72 + 0.38 * smoothstep(-0.5, 0.5, -pr.x);

    let hot_white = vec3<f32>(1.0, 0.95, 0.82);
    let gold = vec3<f32>(1.0, 0.58, 0.16);
    let crimson = vec3<f32>(0.72, 0.14, 0.28);

    let disk_col = mix(crimson, gold, clamp(bands * 1.35, 0.0, 1.0));
    let disk_final = mix(disk_col, hot_white, smoothstep(0.32, 0.19, disk_r) * bands) * disk_mask * doppler * 1.35;

    // Gravitationally lensed upper/lower photon halo around the event horizon
    let halo_r = abs(r - 0.215);
    let photon_ring = exp(-halo_r * 34.0) * (0.75 + 0.25 * fbm(vec2<f32>(angle * 3.0 - t * 0.7, r * 12.0)));
    let outer_halo = exp(-abs(r - 0.23) * 8.5) * 0.38;

    col = col + disk_final;
    col = col + mix(gold, hot_white, 0.55) * photon_ring * 1.1;
    col = col + vec3<f32>(0.85, 0.36, 0.18) * outer_halo * (0.5 + 0.5 * bands);

    // Pitch-black event horizon shadow (front disk crosses over the lower half)
    let shadow = smoothstep(0.175, 0.195, r);
    let front_disk_override = smoothstep(0.02, -0.04, pr.y) * disk_mask;
    col = col * max(shadow, front_disk_override * 0.9);
    // Keep crisp photon ring glowing right at the edge
    col = col + hot_white * exp(-abs(r - 0.185) * 70.0) * 0.7;

    col = col / (vec3<f32>(1.0) + col * 0.45);
    return vec4<f32>(col, 1.0);
}
