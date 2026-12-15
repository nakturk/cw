// Neon Cyber Tunnel 3D — Raymarched twisting sci-fi corridor with glowing energy rings.

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn tunnel_path(z: f32) -> vec2<f32> {
    return vec2<f32>(sin(z * 0.18) * 1.45, cos(z * 0.13) * 0.95);
}

fn sd_torus(p: vec3<f32>, radii: vec2<f32>) -> f32 {
    let q = vec2<f32>(length(p.xy) - radii.x, p.z);
    return length(q) - radii.y;
}

// Returns vec2<f32>(distance, material_id): 0 = wall, 1 = cyan neon, 2 = magenta ring
fn map_scene(p: vec3<f32>, t: f32) -> vec2<f32> {
    let path_xy = tunnel_path(p.z);
    let q_xy = p.xy - path_xy;
    let twist = p.z * 0.16 + t * 0.25;
    let rq = rot2(q_xy, twist);

    // Octagonal ribbed sci-fi tunnel shell
    let oct_r = max(
        max(abs(rq.x), abs(rq.y)),
        (abs(rq.x) + abs(rq.y)) * 0.70710678
    );
    let cyl_r = length(rq);
    let wall_profile = mix(cyl_r, oct_r, 0.55);

    // Repeating structural ribs along Z
    let rib_period = 1.6;
    let rz = p.z - rib_period * floor(p.z / rib_period + 0.5);
    let rib_bump = 0.11 * (1.0 - smoothstep(0.05, 0.28, abs(rz)));
    let wall_d = 1.65 - wall_profile - rib_bump;

    // Recessed cyan neon strip rails running along tunnel walls (4-fold symmetry)
    let ang = atan2(rq.y, rq.x);
    let sector = 1.5707963;
    let ang_mod = ang - sector * floor(ang / sector + 0.5);
    let strip_p = vec2<f32>(abs(ang_mod) * 1.55, abs(cyl_r - 1.52));
    let strip_d = length(strip_p) - 0.042;

    // Periodic glowing magenta energy rings tilted along Z
    let ring_period = 4.8;
    let ring_id = floor(p.z / ring_period + 0.5);
    let ring_z = p.z - ring_period * ring_id;
    let ring_tilt = sin(t * 0.7 + ring_id * 1.3) * 0.25;
    let ring_xy = rot2(q_xy, ring_id * 0.8 + t * 0.5);
    let ring_p_yz = rot2(vec2<f32>(ring_xy.y, ring_z), ring_tilt);
    let ring_p = vec3<f32>(ring_xy.x, ring_p_yz.x, ring_p_yz.y);
    let ring_d = sd_torus(ring_p, vec2<f32>(1.12, 0.055));

    var res = vec2<f32>(wall_d, 0.0);
    if (strip_d < res.x) {
        res = vec2<f32>(strip_d, 1.0);
    }
    if (ring_d < res.x) {
        res = vec2<f32>(ring_d, 2.0);
    }
    return res;
}

fn calc_normal(p: vec3<f32>, t: f32) -> vec3<f32> {
    let e = vec2<f32>(0.0025, -0.0025);
    let n = e.xyy * map_scene(p + e.xyy, t).x
        + e.yyx * map_scene(p + e.yyx, t).x
        + e.yxy * map_scene(p + e.yxy, t).x
        + e.xxx * map_scene(p + e.xxx, t).x;
    return normalize(n);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Camera flies smoothly along the curving tunnel centerline
    let cam_z = t * 4.2;
    let cam_xy = tunnel_path(cam_z);
    let steer = (mouse_n - vec2<f32>(0.5, 0.5)) * 0.48;
    let cam_pos = vec3<f32>(cam_xy.x + steer.x * 0.55, cam_xy.y + steer.y * 0.45, cam_z);

    let look_z = cam_z + 2.4;
    let look_xy = tunnel_path(look_z);
    let look_at = vec3<f32>(look_xy.x + steer.x * 0.9, look_xy.y + steer.y * 0.75, look_z);

    let fwd = normalize(look_at - cam_pos);
    let world_up = vec3<f32>(sin(t * 0.25) * 0.15 + steer.x * 0.25, 1.0, 0.0);
    let right = normalize(cross(fwd, world_up));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    var dist = 0.0;
    var mat_id = 0.0;
    var hit = false;
    var glow_cyan = 0.0;
    var glow_mag = 0.0;

    for (var i = 0; i < 64; i = i + 1) {
        let pos = cam_pos + rd * dist;
        let res = map_scene(pos, t);
        let d = res.x;

        // Accumulate soft volumetric neon aura along the ray
        if (res.y > 1.5) {
            glow_mag = glow_mag + 0.014 / (0.04 + abs(d) * 1.8);
        } else if (res.y > 0.5) {
            glow_cyan = glow_cyan + 0.008 / (0.05 + abs(d) * 2.4);
        }

        if (d < 0.002) {
            hit = true;
            mat_id = res.y;
            break;
        }
        if (dist > 34.0) {
            break;
        }
        dist = dist + max(d * 0.82, 0.01);
    }

    let cyan = vec3<f32>(0.08, 0.88, 1.0);
    let magenta = vec3<f32>(1.0, 0.16, 0.68);
    let fog_col = vec3<f32>(0.025, 0.015, 0.065);
    var col = fog_col;

    if (hit) {
        let hit_p = cam_pos + rd * dist;
        let n = calc_normal(hit_p, t);
        let light_pos = vec3<f32>(tunnel_path(hit_p.z + 1.8), hit_p.z + 1.8);
        let ldir = normalize(light_pos - hit_p);
        let diff = max(dot(n, ldir), 0.0);
        let half_v = normalize(ldir - rd);
        let spec = pow(max(dot(n, half_v), 0.0), 28.0);
        let fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        if (mat_id > 1.5) {
            col = magenta * 1.65 + vec3<f32>(1.0, 0.8, 0.95) * fresnel;
        } else if (mat_id > 0.5) {
            col = cyan * 1.45 + vec3<f32>(0.85, 0.98, 1.0) * fresnel;
        } else {
            // Brushed dark metallic panels with colored neon bounce
            let panel = 0.5 + 0.5 * sin(hit_p.z * 6.28318);
            let base_wall = mix(vec3<f32>(0.03, 0.035, 0.06), vec3<f32>(0.05, 0.055, 0.095), panel);
            let pulse = 0.5 + 0.5 * sin(hit_p.z * 0.65 - t * 2.5);
            let neon_bounce = mix(cyan, magenta, pulse) * (0.25 + 0.65 * fresnel);
            col = base_wall * (0.35 + 0.9 * diff) + neon_bounce * 0.45 + vec3<f32>(0.7, 0.85, 1.0) * spec * 0.55;
        }

        let fog = exp(-dist * 0.075);
        col = mix(fog_col, col, fog);
    }

    // Add volumetric bloom around rails and energy rings
    col = col + cyan * min(glow_cyan, 2.2) * 0.22 + magenta * min(glow_mag, 2.5) * 0.26;

    // Subtle vignette + filmic tone mapping
    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.42);
    return vec4<f32>(col, 1.0);
}
