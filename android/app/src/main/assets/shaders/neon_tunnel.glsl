// Neon Cyber Tunnel 3D — Raymarched twisting sci-fi corridor with glowing energy rings.

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec2 tunnel_path(float z) {
    return vec2(sin(z * 0.18) * 1.45, cos(z * 0.13) * 0.95);
}

float sd_torus(vec3 p, vec2 radii) {
    vec2 q = vec2(length(p.xy) - radii.x, p.z);
    return length(q) - radii.y;
}

// Returns vec2(distance, material_id): 0 = wall, 1 = cyan neon, 2 = magenta ring
vec2 map_scene(vec3 p, float t) {
    vec2 path_xy = tunnel_path(p.z);
    vec2 q_xy = p.xy - path_xy;
    float twist = p.z * 0.16 + t * 0.25;
    vec2 rq = rot2(q_xy, twist);

    // Octagonal ribbed sci-fi tunnel shell
    float oct_r = max(
        max(abs(rq.x), abs(rq.y)),
        (abs(rq.x) + abs(rq.y)) * 0.70710678
    );
    float cyl_r = length(rq);
    float wall_profile = mix(cyl_r, oct_r, 0.55);

    // Repeating structural ribs along Z
    float rib_period = 1.6;
    float rz = p.z - rib_period * floor(p.z / rib_period + 0.5);
    float rib_bump = 0.11 * (1.0 - smoothstep(0.05, 0.28, abs(rz)));
    float wall_d = 1.65 - wall_profile - rib_bump;

    // Recessed cyan neon strip rails running along tunnel walls (4-fold symmetry)
    float ang = atan(rq.y, rq.x);
    float sector = 1.5707963;
    float ang_mod = ang - sector * floor(ang / sector + 0.5);
    vec2 strip_p = vec2(abs(ang_mod) * 1.55, abs(cyl_r - 1.52));
    float strip_d = length(strip_p) - 0.042;

    // Periodic glowing magenta energy rings tilted along Z
    float ring_period = 4.8;
    float ring_id = floor(p.z / ring_period + 0.5);
    float ring_z = p.z - ring_period * ring_id;
    float ring_tilt = sin(t * 0.7 + ring_id * 1.3) * 0.25;
    vec2 ring_xy = rot2(q_xy, ring_id * 0.8 + t * 0.5);
    vec2 ring_p_yz = rot2(vec2(ring_xy.y, ring_z), ring_tilt);
    vec3 ring_p = vec3(ring_xy.x, ring_p_yz.x, ring_p_yz.y);
    float ring_d = sd_torus(ring_p, vec2(1.12, 0.055));

    vec2 res = vec2(wall_d, 0.0);
    if (strip_d < res.x) {
        res = vec2(strip_d, 1.0);
    }
    if (ring_d < res.x) {
        res = vec2(ring_d, 2.0);
    }
    return res;
}

vec3 calc_normal(vec3 p, float t) {
    vec2 e = vec2(0.0025, -0.0025);
    vec3 n = e.xyy * map_scene(p + e.xyy, t).x
        + e.yyx * map_scene(p + e.yyx, t).x
        + e.yxy * map_scene(p + e.yxy, t).x
        + e.xxx * map_scene(p + e.xxx, t).x;
    return normalize(n);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Camera flies smoothly along the curving tunnel centerline
    float cam_z = t * 4.2;
    vec2 cam_xy = tunnel_path(cam_z);
    vec2 steer = (mouse_n - vec2(0.5, 0.5)) * 0.48;
    vec3 cam_pos = vec3(cam_xy.x + steer.x * 0.55, cam_xy.y + steer.y * 0.45, cam_z);

    float look_z = cam_z + 2.4;
    vec2 look_xy = tunnel_path(look_z);
    vec3 look_at = vec3(look_xy.x + steer.x * 0.9, look_xy.y + steer.y * 0.75, look_z);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 world_up = vec3(sin(t * 0.25) * 0.15 + steer.x * 0.25, 1.0, 0.0);
    vec3 right = normalize(cross(fwd, world_up));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.45 + right * p_ndc.x + up * p_ndc.y);

    float dist = 0.0;
    float mat_id = 0.0;
    bool hit = false;
    float glow_cyan = 0.0;
    float glow_mag = 0.0;

    for (int i = 0; i < 64; i = i + 1) {
        vec3 pos = cam_pos + rd * dist;
        vec2 res = map_scene(pos, t);
        float d = res.x;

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

    vec3 cyan = vec3(0.08, 0.88, 1.0);
    vec3 magenta = vec3(1.0, 0.16, 0.68);
    vec3 fog_col = vec3(0.025, 0.015, 0.065);
    vec3 col = fog_col;

    if (hit) {
        vec3 hit_p = cam_pos + rd * dist;
        vec3 n = calc_normal(hit_p, t);
        vec3 light_pos = vec3(tunnel_path(hit_p.z + 1.8), hit_p.z + 1.8);
        vec3 ldir = normalize(light_pos - hit_p);
        float diff = max(dot(n, ldir), 0.0);
        vec3 half_v = normalize(ldir - rd);
        float spec = pow(max(dot(n, half_v), 0.0), 28.0);
        float fresnel = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);

        if (mat_id > 1.5) {
            col = magenta * 1.65 + vec3(1.0, 0.8, 0.95) * fresnel;
        } else if (mat_id > 0.5) {
            col = cyan * 1.45 + vec3(0.85, 0.98, 1.0) * fresnel;
        } else {
            // Brushed dark metallic panels with colored neon bounce
            float panel = 0.5 + 0.5 * sin(hit_p.z * 6.28318);
            vec3 base_wall = mix(vec3(0.03, 0.035, 0.06), vec3(0.05, 0.055, 0.095), panel);
            float pulse = 0.5 + 0.5 * sin(hit_p.z * 0.65 - t * 2.5);
            vec3 neon_bounce = mix(cyan, magenta, pulse) * (0.25 + 0.65 * fresnel);
            col = base_wall * (0.35 + 0.9 * diff) + neon_bounce * 0.45 + vec3(0.7, 0.85, 1.0) * spec * 0.55;
        }

        float fog = exp(-dist * 0.075);
        col = mix(fog_col, col, fog);
    }

    // Add volumetric bloom around rails and energy rings
    col = col + cyan * min(glow_cyan, 2.2) * 0.22 + magenta * min(glow_mag, 2.5) * 0.26;

    // Subtle vignette + filmic tone mapping
    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.42);
    return vec4(col, 1.0);
}
