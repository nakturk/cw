// Event Horizon — 4K gravitational lensing black hole with swirling accretion disk.

float hash21(vec2 p_in) {
    vec2 p = fract(p_in * vec2(127.1, 311.7));
    p = p + dot(p, p + 34.5);
    return fract(p.x * p.y);
}

float noise2d(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
        mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float fbm(vec2 p_in) {
    vec2 p = p_in;
    float val = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i = i + 1) {
        val = val + amp * noise2d(p);
        p = p * 2.05 + vec2(13.1, 7.4);
        amp = amp * 0.5;
    }
    return val;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    // Gentle camera tilt from cursor
    vec2 shift = (mouse_n - vec2(0.5, 0.5)) * 0.14;
    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) - shift;
    float r = length(p);
    float angle = atan(p.y, p.x);

    // Subtle background starfield warped by gravity
    float lens_factor = 1.0 + 0.045 / max(r * r, 0.015);
    vec2 warped_uv = p * lens_factor * 42.0;
    vec2 s_cell = floor(warped_uv);
    vec2 s_local = fract(warped_uv) - 0.5;
    float s_rnd = hash21(s_cell);
    vec3 col = vec3(0.005, 0.006, 0.014);
    if (s_rnd > 0.962) {
        float twinkle = 0.65 + 0.35 * sin(t * 2.2 + s_rnd * 50.0);
        col = col + vec3(0.85, 0.90, 1.0) * smoothstep(0.12, 0.0, length(s_local)) * twinkle;
    }

    // Tilted accretion disk coordinates (foreshortened ellipse)
    float tilt = 0.26;
    float rot_a = -0.18 + (mouse_n.x - 0.5) * 0.15;
    float cs = cos(rot_a);
    float sn = sin(rot_a);
    vec2 pr = mat2(cs, -sn, sn, cs) * p;
    vec2 disk_p = vec2(pr.x, pr.y / tilt);
    float disk_r = length(disk_p);
    float disk_ang = atan(disk_p.y, disk_p.x);

    // Swirling plasma filaments in the accretion disk
    float swirl = disk_ang + 3.8 / max(disk_r, 0.18) - t * 0.9;
    float bands = fbm(vec2(disk_r * 9.0, swirl * 1.4));
    float disk_mask = smoothstep(0.17, 0.24, disk_r) * exp(-max(disk_r - 0.22, 0.0) * 3.8);
    // Relativistic Doppler beaming (one side brighter than the other)
    float doppler = 0.72 + 0.38 * smoothstep(-0.5, 0.5, -pr.x);

    vec3 hot_white = vec3(1.0, 0.95, 0.82);
    vec3 gold = vec3(1.0, 0.58, 0.16);
    vec3 crimson = vec3(0.72, 0.14, 0.28);

    vec3 disk_col = mix(crimson, gold, clamp(bands * 1.35, 0.0, 1.0));
    vec3 disk_final = mix(disk_col, hot_white, smoothstep(0.32, 0.19, disk_r) * bands) * disk_mask * doppler * 1.35;

    // Gravitationally lensed upper/lower photon halo around the event horizon
    float halo_r = abs(r - 0.215);
    float photon_ring = exp(-halo_r * 34.0) * (0.75 + 0.25 * fbm(vec2(angle * 3.0 - t * 0.7, r * 12.0)));
    float outer_halo = exp(-abs(r - 0.23) * 8.5) * 0.38;

    col = col + disk_final;
    col = col + mix(gold, hot_white, 0.55) * photon_ring * 1.1;
    col = col + vec3(0.85, 0.36, 0.18) * outer_halo * (0.5 + 0.5 * bands);

    // Pitch-black event horizon shadow (front disk crosses over the lower half)
    float shadow = smoothstep(0.175, 0.195, r);
    float front_disk_override = smoothstep(0.02, -0.04, pr.y) * disk_mask;
    col = col * max(shadow, front_disk_override * 0.9);
    // Keep crisp photon ring glowing right at the edge
    col = col + hot_white * exp(-abs(r - 0.185) * 70.0) * 0.7;

    col = col / (vec3(1.0) + col * 0.45);
    return vec4(col, 1.0);
}
