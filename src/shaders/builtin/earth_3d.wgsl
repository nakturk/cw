// Planet Earth 3D — Orbital 3D Earth with procedural continents, clouds, city lights, atmosphere, and moon.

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
    return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

fn fbm3(p_in: vec3<f32>) -> f32 {
    var p = p_in;
    var val = 0.0;
    var amp = 0.5;
    for (var i = 0; i < 5; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.04 + vec3<f32>(13.1, 7.7, 19.3);
        amp = amp * 0.5;
    }
    return val;
}

fn fbm3_low(p_in: vec3<f32>) -> f32 {
    var p = p_in;
    var val = 0.0;
    var amp = 0.5;
    for (var i = 0; i < 3; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.07 + vec3<f32>(9.4, 15.2, 4.8);
        amp = amp * 0.5;
    }
    return val;
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Tilts Earth by 23.4 deg and rotates it smoothly around its polar axis
fn to_earth_local(v: vec3<f32>, t: f32) -> vec3<f32> {
    let r_tilt = rot2(v.xy, 0.408);
    let r_spin = rot2(vec2<f32>(r_tilt.x, v.z), -t * 0.075);
    return vec3<f32>(r_spin.x, r_tilt.y, r_spin.y);
}

fn intersect_sphere(ro: vec3<f32>, rd: vec3<f32>, center: vec3<f32>, radius: f32) -> f32 {
    let oc = ro - center;
    let b = dot(oc, rd);
    let c = dot(oc, oc) - radius * radius;
    let h = b * b - c;
    if (h < 0.0) {
        return -1.0;
    }
    let t_near = -b - sqrt(h);
    if (t_near > 0.0) {
        return t_near;
    }
    return -1.0;
}

fn eval_cloud_density(sp: vec3<f32>, t: f32) -> f32 {
    let r_drift = rot2(sp.xz, -t * 0.032);
    let cp = vec3<f32>(r_drift.x, sp.y, r_drift.y);
    let swirl = fbm3_low(cp * 2.3 + vec3<f32>(1.4, 2.8, 0.9));
    let w = fbm3(cp * 3.1 + vec3<f32>(swirl * 0.85, -swirl * 0.55, swirl * 0.65));
    return smoothstep(0.48, 0.78, w);
}

fn eval_space_bg(rd: vec3<f32>, t: f32) -> vec3<f32> {
    var col = vec3<f32>(0.004, 0.006, 0.015);

    // Subtle Milky Way galactic band
    let band_axis = normalize(vec3<f32>(0.35, 0.82, 0.45));
    let band_d = abs(dot(rd, band_axis));
    let dust = fbm3_low(rd * 4.5 + vec3<f32>(2.1, 5.7, 1.3));
    let galactic = exp(-band_d * 5.2) * (0.4 + 0.6 * dust);
    col = col + vec3<f32>(0.035, 0.048, 0.095) * galactic;

    // Multi-scale crisp starfield
    let s1 = floor(rd * 185.0);
    let f1 = fract(rd * 185.0) - 0.5;
    let h1 = hash31(s1);
    if (h1 > 0.985) {
        let twinkle = 0.7 + 0.3 * sin(t * 2.4 + h1 * 80.0);
        let star = (1.0 - smoothstep(0.0, 0.32, length(f1))) * twinkle;
        let tint = mix(vec3<f32>(0.75, 0.86, 1.0), vec3<f32>(1.0, 0.88, 0.74), fract(h1 * 37.3));
        col = col + tint * star * 1.1;
    }

    let s2 = floor(rd * 95.0);
    let f2 = fract(rd * 95.0) - 0.5;
    let h2 = hash31(s2 + vec3<f32>(17.3, 41.1, 9.7));
    if (h2 > 0.992) {
        let star2 = 1.0 - smoothstep(0.0, 0.24, length(f2));
        col = col + vec3<f32>(0.90, 0.95, 1.0) * star2 * 1.35;
    }
    return col;
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    let p_ndc = vec2<f32>((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Smooth orbital 3D camera steered by cursor (matching Mandelbulb feel)
    let yaw = t * 0.03 + (mouse_n.x - 0.5) * 2.2;
    let pitch = 0.22 + (mouse_n.y - 0.5) * 1.15;
    let cam_dist = 2.65;
    let cam_pos = vec3<f32>(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch),
        cam_dist * cos(pitch) * cos(yaw)
    );
    let look_at = vec3<f32>(0.0, 0.0, 0.0);

    let fwd = normalize(look_at - cam_pos);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let rd = normalize(fwd * 1.65 + right * p_ndc.x + up * p_ndc.y);

    let sun_dir = normalize(vec3<f32>(0.80, 0.26, 0.53));
    var col = eval_space_bg(rd, t);

    // Subtle sun corona in background space
    let sun_align = max(dot(rd, sun_dir), 0.0);
    col = col + vec3<f32>(1.0, 0.92, 0.78) * smoothstep(0.9982, 0.9997, sun_align) * 1.8;
    col = col + vec3<f32>(0.85, 0.62, 0.38) * pow(sun_align, 28.0) * 0.28;

    // Orbiting 3D Moon position
    let moon_ang = t * 0.055 + 1.05;
    let moon_center = vec3<f32>(cos(moon_ang) * 2.35, sin(moon_ang * 0.7) * 0.30, sin(moon_ang) * 2.35);
    let moon_radius = 0.22;

    let t_earth = intersect_sphere(cam_pos, rd, vec3<f32>(0.0), 1.0);
    let t_moon = intersect_sphere(cam_pos, rd, moon_center, moon_radius);

    let hit_earth = t_earth > 0.0 && (t_moon < 0.0 || t_earth < t_moon);
    let hit_moon = t_moon > 0.0 && (t_earth < 0.0 || t_moon < t_earth);

    if (hit_earth) {
        let hit_p = cam_pos + rd * t_earth;
        let sp = to_earth_local(normalize(hit_p), t);
        let rd_local = to_earth_local(rd, t);
        let sun_local = to_earth_local(sun_dir, t);

        // Domain-warped 3D continents & mountain heights (zero polar distortion)
        let warp = vec3<f32>(
            fbm3_low(sp * 1.45),
            fbm3_low(sp * 1.45 + vec3<f32>(5.2, 1.3, 2.8)),
            fbm3_low(sp * 1.45 + vec3<f32>(2.1, 7.4, 4.3))
        );
        let cont = fbm3(sp * 2.15 + (warp - 0.5) * 1.15);
        let land = smoothstep(0.495, 0.508, cont);
        let elev = clamp((cont - 0.50) * 3.4, 0.0, 1.0);
        let lat = abs(sp.y);
        let moisture = fbm3_low(sp * 3.6 + vec3<f32>(11.0, 3.0, 7.0));

        // Ocean depth & coastal turquoise shelf
        let shallow = smoothstep(0.43, 0.50, cont);
        let ocean_deep = vec3<f32>(0.012, 0.048, 0.145);
        let ocean_shelf = vec3<f32>(0.025, 0.23, 0.35);
        let ocean_col = mix(ocean_deep, ocean_shelf, shallow * 0.72);

        // Land biomes: tropical/temperate forest -> arid desert -> rocky peaks -> snow
        let forest = mix(vec3<f32>(0.045, 0.145, 0.055), vec3<f32>(0.11, 0.21, 0.075), moisture);
        let desert = vec3<f32>(0.42, 0.33, 0.18);
        let desert_band = smoothstep(0.10, 0.22, lat) * (1.0 - smoothstep(0.32, 0.48, lat)) * (1.0 - smoothstep(0.32, 0.56, moisture));
        var land_col = mix(forest, desert, desert_band * 0.85);

        let rock = vec3<f32>(0.24, 0.22, 0.21);
        land_col = mix(land_col, rock, smoothstep(0.36, 0.68, elev));
        land_col = mix(land_col, vec3<f32>(0.88, 0.91, 0.96), smoothstep(0.66, 0.86, elev));

        // Polar ice caps
        let ice = smoothstep(0.75, 0.89, lat + (cont - 0.5) * 0.14);
        var surf_albedo = mix(ocean_col, land_col, land);
        surf_albedo = mix(surf_albedo, vec3<f32>(0.88, 0.93, 0.98), ice);

        // Tangent-space mountain relief bump normal on land
        let eps = 0.015;
        let gx = fbm3_low(sp * 4.5 + vec3<f32>(eps, 0.0, 0.0)) - fbm3_low(sp * 4.5 - vec3<f32>(eps, 0.0, 0.0));
        let gy = fbm3_low(sp * 4.5 + vec3<f32>(0.0, eps, 0.0)) - fbm3_low(sp * 4.5 - vec3<f32>(0.0, eps, 0.0));
        let gz = fbm3_low(sp * 4.5 + vec3<f32>(0.0, 0.0, eps)) - fbm3_low(sp * 4.5 - vec3<f32>(0.0, 0.0, eps));
        let grad = vec3<f32>(gx, gy, gz);
        let tangent_grad = grad - sp * dot(grad, sp);
        let n_surf = normalize(sp - tangent_grad * (1.9 * land * (1.0 - ice * 0.7)));

        let ndotl_geom = dot(sp, sun_local);
        let ndotl = max(dot(n_surf, sun_local), 0.0);

        // Swirling cloud layer + shadow cast onto surface below
        let cloud_d = eval_cloud_density(sp, t);
        let cloud_shadow_d = eval_cloud_density(normalize(sp + sun_local * 0.055), t);
        let cloud_shadow = 1.0 - cloud_shadow_d * 0.55;

        // Ocean sun specular glint
        let half_v = normalize(sun_local - rd_local);
        let spec_pow = mix(72.0, 14.0, land);
        let spec_strength = (1.0 - land) * (1.0 - ice) * (1.0 - cloud_d * 0.85) * 0.68;
        let spec = pow(max(dot(n_surf, half_v), 0.0), spec_pow) * spec_strength * smoothstep(0.0, 0.15, ndotl_geom);

        // Day illumination + warm twilight band at terminator
        let day_light = vec3<f32>(1.05, 0.98, 0.92) * ndotl * cloud_shadow;
        let twilight = exp(-abs(ndotl_geom + 0.015) * 14.0) * smoothstep(-0.26, 0.18, ndotl_geom);
        let twilight_col = vec3<f32>(0.96, 0.34, 0.12) * twilight * 0.34;

        // Night hemisphere city lights clustered along temperate lowlands
        let night_mask = 1.0 - smoothstep(-0.16, 0.08, ndotl_geom);
        let cluster = smoothstep(0.50, 0.74, fbm3_low(sp * 8.2));
        let city_spark = smoothstep(0.62, 0.86, noise3d(sp * 64.0));
        let habitable = land * (1.0 - ice) * (1.0 - smoothstep(0.28, 0.58, elev)) * (1.0 - smoothstep(0.62, 0.80, lat));
        let city_lights = vec3<f32>(1.0, 0.74, 0.32) * cluster * city_spark * habitable * night_mask * (1.0 - cloud_d * 0.82) * 1.45;

        var earth_col = surf_albedo * (vec3<f32>(0.014, 0.020, 0.038) + day_light) + twilight_col + vec3<f32>(1.0, 0.94, 0.84) * spec + city_lights;

        // Composite sunlit clouds over surface
        let cloud_day = max(ndotl_geom, 0.0);
        let cloud_lit = vec3<f32>(0.96, 0.97, 1.0) * (0.025 + cloud_day * 1.05) + vec3<f32>(0.96, 0.42, 0.22) * twilight * 0.42;
        earth_col = mix(earth_col, cloud_lit, cloud_d * 0.88);

        // Rayleigh atmospheric Fresnel scattering on Earth limb
        let fresnel = pow(max(1.0 - max(dot(sp, -rd_local), 0.0), 0.0), 3.4);
        let atmo_sun = smoothstep(-0.28, 0.38, ndotl_geom);
        let atmo_col = mix(vec3<f32>(0.22, 0.56, 1.0), vec3<f32>(0.85, 0.48, 0.35), twilight * 0.5);
        earth_col = earth_col + atmo_col * fresnel * (0.14 + 0.95 * atmo_sun);

        col = earth_col;
    } else if (hit_moon) {
        let m_hit = cam_pos + rd * t_moon;
        let mn = normalize(m_hit - moon_center);
        let m_spin = rot2(mn.xz, -t * 0.04);
        let mp = vec3<f32>(m_spin.x, mn.y, m_spin.y);

        // Cratered lunar regolith
        let mare = fbm3_low(mp * 2.8);
        let craters = fbm3_low(mp * 14.0);
        let albedo = mix(vec3<f32>(0.24, 0.24, 0.26), vec3<f32>(0.56, 0.55, 0.54), smoothstep(0.35, 0.68, mare))
            * (0.82 + 0.32 * craters);

        // Check if Earth eclipses the Moon
        let eclipse_hit = intersect_sphere(m_hit, sun_dir, vec3<f32>(0.0), 1.02);
        let eclipse = select(1.0, 0.12, eclipse_hit > 0.0);
        let m_diff = max(dot(mn, sun_dir), 0.0) * eclipse;
        col = albedo * (0.018 + m_diff * 1.15);
    }

    // Luminous blue outer atmosphere halo around Earth's silhouette
    if (!hit_earth) {
        let proj = dot(-cam_pos, rd);
        if (proj > 0.0) {
            let closest_p = cam_pos + rd * proj;
            let closest_r = length(closest_p);
            if (closest_r > 0.99 && closest_r < 1.38) {
                let edge_d = max(closest_r - 1.0, 0.0);
                let sun_weight = smoothstep(-0.32, 0.55, dot(normalize(closest_p), sun_dir));
                let halo = exp(-edge_d * 20.0) * (1.0 - smoothstep(1.18, 1.38, closest_r));
                col = col + vec3<f32>(0.22, 0.58, 1.0) * halo * (0.12 + 0.85 * sun_weight);
            }
        }
    }

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.38;
    col = col * vig;
    col = col / (vec3<f32>(1.0) + col * 0.32);
    return vec4<f32>(col, 1.0);
}
