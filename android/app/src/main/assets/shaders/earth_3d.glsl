// Planet Earth 3D — Orbital 3D Earth with procedural continents, clouds, city lights, atmosphere, and moon.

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
    return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float fbm3(vec3 p_in) {
    vec3 p = p_in;
    float val = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 5; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.04 + vec3(13.1, 7.7, 19.3);
        amp = amp * 0.5;
    }
    return val;
}

float fbm3_low(vec3 p_in) {
    vec3 p = p_in;
    float val = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 3; i = i + 1) {
        val = val + amp * noise3d(p);
        p = p * 2.07 + vec3(9.4, 15.2, 4.8);
        amp = amp * 0.5;
    }
    return val;
}

vec2 rot2(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Tilts Earth by 23.4 deg and rotates it smoothly around its polar axis
vec3 to_earth_local(vec3 v, float t) {
    vec2 r_tilt = rot2(v.xy, 0.408);
    vec2 r_spin = rot2(vec2(r_tilt.x, v.z), -t * 0.075);
    return vec3(r_spin.x, r_tilt.y, r_spin.y);
}

float intersect_sphere(vec3 ro, vec3 rd, vec3 center, float radius) {
    vec3 oc = ro - center;
    float b = dot(oc, rd);
    float c = dot(oc, oc) - radius * radius;
    float h = b * b - c;
    if (h < 0.0) {
        return -1.0;
    }
    float t_near = -b - sqrt(h);
    if (t_near > 0.0) {
        return t_near;
    }
    return -1.0;
}

float eval_cloud_density(vec3 sp, float t) {
    vec2 r_drift = rot2(sp.xz, -t * 0.032);
    vec3 cp = vec3(r_drift.x, sp.y, r_drift.y);
    float swirl = fbm3_low(cp * 2.3 + vec3(1.4, 2.8, 0.9));
    float w = fbm3(cp * 3.1 + vec3(swirl * 0.85, -swirl * 0.55, swirl * 0.65));
    return smoothstep(0.48, 0.78, w);
}

vec3 eval_space_bg(vec3 rd, float t) {
    vec3 col = vec3(0.004, 0.006, 0.015);

    // Subtle Milky Way galactic band
    vec3 band_axis = normalize(vec3(0.35, 0.82, 0.45));
    float band_d = abs(dot(rd, band_axis));
    float dust = fbm3_low(rd * 4.5 + vec3(2.1, 5.7, 1.3));
    float galactic = exp(-band_d * 5.2) * (0.4 + 0.6 * dust);
    col = col + vec3(0.035, 0.048, 0.095) * galactic;

    // Multi-scale crisp starfield
    vec3 s1 = floor(rd * 185.0);
    vec3 f1 = fract(rd * 185.0) - 0.5;
    float h1 = hash31(s1);
    if (h1 > 0.985) {
        float twinkle = 0.7 + 0.3 * sin(t * 2.4 + h1 * 80.0);
        float star = (1.0 - smoothstep(0.0, 0.32, length(f1))) * twinkle;
        vec3 tint = mix(vec3(0.75, 0.86, 1.0), vec3(1.0, 0.88, 0.74), fract(h1 * 37.3));
        col = col + tint * star * 1.1;
    }

    vec3 s2 = floor(rd * 95.0);
    vec3 f2 = fract(rd * 95.0) - 0.5;
    float h2 = hash31(s2 + vec3(17.3, 41.1, 9.7));
    if (h2 > 0.992) {
        float star2 = 1.0 - smoothstep(0.0, 0.24, length(f2));
        col = col + vec3(0.90, 0.95, 1.0) * star2 * 1.35;
    }
    return col;
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x;
    vec2 mouse_n = u_mouse.zw;

    vec2 p_ndc = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0;

    // Smooth orbital 3D camera steered by cursor (matching Mandelbulb feel)
    float yaw = t * 0.03 + (mouse_n.x - 0.5) * 2.2;
    float pitch = 0.22 + (mouse_n.y - 0.5) * 1.15;
    float cam_dist = 2.65;
    vec3 cam_pos = vec3(
        cam_dist * cos(pitch) * sin(yaw),
        cam_dist * sin(pitch),
        cam_dist * cos(pitch) * cos(yaw)
    );
    vec3 look_at = vec3(0.0, 0.0, 0.0);

    vec3 fwd = normalize(look_at - cam_pos);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(fwd * 1.65 + right * p_ndc.x + up * p_ndc.y);

    vec3 sun_dir = normalize(vec3(0.80, 0.26, 0.53));
    vec3 col = eval_space_bg(rd, t);

    // Subtle sun corona in background space
    float sun_align = max(dot(rd, sun_dir), 0.0);
    col = col + vec3(1.0, 0.92, 0.78) * smoothstep(0.9982, 0.9997, sun_align) * 1.8;
    col = col + vec3(0.85, 0.62, 0.38) * pow(sun_align, 28.0) * 0.28;

    // Orbiting 3D Moon position
    float moon_ang = t * 0.055 + 1.05;
    vec3 moon_center = vec3(cos(moon_ang) * 2.35, sin(moon_ang * 0.7) * 0.30, sin(moon_ang) * 2.35);
    float moon_radius = 0.22;

    float t_earth = intersect_sphere(cam_pos, rd, vec3(0.0), 1.0);
    float t_moon = intersect_sphere(cam_pos, rd, moon_center, moon_radius);

    bool hit_earth = t_earth > 0.0 && (t_moon < 0.0 || t_earth < t_moon);
    bool hit_moon = t_moon > 0.0 && (t_earth < 0.0 || t_moon < t_earth);

    if (hit_earth) {
        vec3 hit_p = cam_pos + rd * t_earth;
        vec3 sp = to_earth_local(normalize(hit_p), t);
        vec3 rd_local = to_earth_local(rd, t);
        vec3 sun_local = to_earth_local(sun_dir, t);

        // Domain-warped 3D continents & mountain heights (zero polar distortion)
        vec3 warp = vec3(
            fbm3_low(sp * 1.45),
            fbm3_low(sp * 1.45 + vec3(5.2, 1.3, 2.8)),
            fbm3_low(sp * 1.45 + vec3(2.1, 7.4, 4.3))
        );
        float cont = fbm3(sp * 2.15 + (warp - 0.5) * 1.15);
        float land = smoothstep(0.495, 0.508, cont);
        float elev = clamp((cont - 0.50) * 3.4, 0.0, 1.0);
        float lat = abs(sp.y);
        float moisture = fbm3_low(sp * 3.6 + vec3(11.0, 3.0, 7.0));

        // Ocean depth & coastal turquoise shelf
        float shallow = smoothstep(0.43, 0.50, cont);
        vec3 ocean_deep = vec3(0.012, 0.048, 0.145);
        vec3 ocean_shelf = vec3(0.025, 0.23, 0.35);
        vec3 ocean_col = mix(ocean_deep, ocean_shelf, shallow * 0.72);

        // Land biomes: tropical/temperate forest -> arid desert -> rocky peaks -> snow
        vec3 forest = mix(vec3(0.045, 0.145, 0.055), vec3(0.11, 0.21, 0.075), moisture);
        vec3 desert = vec3(0.42, 0.33, 0.18);
        float desert_band = smoothstep(0.10, 0.22, lat) * (1.0 - smoothstep(0.32, 0.48, lat)) * (1.0 - smoothstep(0.32, 0.56, moisture));
        vec3 land_col = mix(forest, desert, desert_band * 0.85);

        vec3 rock = vec3(0.24, 0.22, 0.21);
        land_col = mix(land_col, rock, smoothstep(0.36, 0.68, elev));
        land_col = mix(land_col, vec3(0.88, 0.91, 0.96), smoothstep(0.66, 0.86, elev));

        // Polar ice caps
        float ice = smoothstep(0.75, 0.89, lat + (cont - 0.5) * 0.14);
        vec3 surf_albedo = mix(ocean_col, land_col, land);
        surf_albedo = mix(surf_albedo, vec3(0.88, 0.93, 0.98), ice);

        // Tangent-space mountain relief bump normal on land
        float eps = 0.015;
        float gx = fbm3_low(sp * 4.5 + vec3(eps, 0.0, 0.0)) - fbm3_low(sp * 4.5 - vec3(eps, 0.0, 0.0));
        float gy = fbm3_low(sp * 4.5 + vec3(0.0, eps, 0.0)) - fbm3_low(sp * 4.5 - vec3(0.0, eps, 0.0));
        float gz = fbm3_low(sp * 4.5 + vec3(0.0, 0.0, eps)) - fbm3_low(sp * 4.5 - vec3(0.0, 0.0, eps));
        vec3 grad = vec3(gx, gy, gz);
        vec3 tangent_grad = grad - sp * dot(grad, sp);
        vec3 n_surf = normalize(sp - tangent_grad * (1.9 * land * (1.0 - ice * 0.7)));

        float ndotl_geom = dot(sp, sun_local);
        float ndotl = max(dot(n_surf, sun_local), 0.0);

        // Swirling cloud layer + shadow cast onto surface below
        float cloud_d = eval_cloud_density(sp, t);
        float cloud_shadow_d = eval_cloud_density(normalize(sp + sun_local * 0.055), t);
        float cloud_shadow = 1.0 - cloud_shadow_d * 0.55;

        // Ocean sun specular glint
        vec3 half_v = normalize(sun_local - rd_local);
        float spec_pow = mix(72.0, 14.0, land);
        float spec_strength = (1.0 - land) * (1.0 - ice) * (1.0 - cloud_d * 0.85) * 0.68;
        float spec = pow(max(dot(n_surf, half_v), 0.0), spec_pow) * spec_strength * smoothstep(0.0, 0.15, ndotl_geom);

        // Day illumination + warm twilight band at terminator
        vec3 day_light = vec3(1.05, 0.98, 0.92) * ndotl * cloud_shadow;
        float twilight = exp(-abs(ndotl_geom + 0.015) * 14.0) * smoothstep(-0.26, 0.18, ndotl_geom);
        vec3 twilight_col = vec3(0.96, 0.34, 0.12) * twilight * 0.34;

        // Night hemisphere city lights clustered along temperate lowlands
        float night_mask = 1.0 - smoothstep(-0.16, 0.08, ndotl_geom);
        float cluster = smoothstep(0.50, 0.74, fbm3_low(sp * 8.2));
        float city_spark = smoothstep(0.62, 0.86, noise3d(sp * 64.0));
        float habitable = land * (1.0 - ice) * (1.0 - smoothstep(0.28, 0.58, elev)) * (1.0 - smoothstep(0.62, 0.80, lat));
        vec3 city_lights = vec3(1.0, 0.74, 0.32) * cluster * city_spark * habitable * night_mask * (1.0 - cloud_d * 0.82) * 1.45;

        vec3 earth_col = surf_albedo * (vec3(0.014, 0.020, 0.038) + day_light) + twilight_col + vec3(1.0, 0.94, 0.84) * spec + city_lights;

        // Composite sunlit clouds over surface
        float cloud_day = max(ndotl_geom, 0.0);
        vec3 cloud_lit = vec3(0.96, 0.97, 1.0) * (0.025 + cloud_day * 1.05) + vec3(0.96, 0.42, 0.22) * twilight * 0.42;
        earth_col = mix(earth_col, cloud_lit, cloud_d * 0.88);

        // Rayleigh atmospheric Fresnel scattering on Earth limb
        float fresnel = pow(max(1.0 - max(dot(sp, -rd_local), 0.0), 0.0), 3.4);
        float atmo_sun = smoothstep(-0.28, 0.38, ndotl_geom);
        vec3 atmo_col = mix(vec3(0.22, 0.56, 1.0), vec3(0.85, 0.48, 0.35), twilight * 0.5);
        earth_col = earth_col + atmo_col * fresnel * (0.14 + 0.95 * atmo_sun);

        col = earth_col;
    } else if (hit_moon) {
        vec3 m_hit = cam_pos + rd * t_moon;
        vec3 mn = normalize(m_hit - moon_center);
        vec2 m_spin = rot2(mn.xz, -t * 0.04);
        vec3 mp = vec3(m_spin.x, mn.y, m_spin.y);

        // Cratered lunar regolith
        float mare = fbm3_low(mp * 2.8);
        float craters = fbm3_low(mp * 14.0);
        vec3 albedo = mix(vec3(0.24, 0.24, 0.26), vec3(0.56, 0.55, 0.54), smoothstep(0.35, 0.68, mare))
            * (0.82 + 0.32 * craters);

        // Check if Earth eclipses the Moon
        float eclipse_hit = intersect_sphere(m_hit, sun_dir, vec3(0.0), 1.02);
        float eclipse = ((eclipse_hit > 0.0) ? (0.12) : (1.0));
        float m_diff = max(dot(mn, sun_dir), 0.0) * eclipse;
        col = albedo * (0.018 + m_diff * 1.15);
    }

    // Luminous blue outer atmosphere halo around Earth's silhouette
    if (!hit_earth) {
        float proj = dot(-cam_pos, rd);
        if (proj > 0.0) {
            vec3 closest_p = cam_pos + rd * proj;
            float closest_r = length(closest_p);
            if (closest_r > 0.99 && closest_r < 1.38) {
                float edge_d = max(closest_r - 1.0, 0.0);
                float sun_weight = smoothstep(-0.32, 0.55, dot(normalize(closest_p), sun_dir));
                float halo = exp(-edge_d * 20.0) * (1.0 - smoothstep(1.18, 1.38, closest_r));
                col = col + vec3(0.22, 0.58, 1.0) * halo * (0.12 + 0.85 * sun_weight);
            }
        }
    }

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.38;
    col = col * vig;
    col = col / (vec3(1.0) + col * 0.32);
    return vec4(col, 1.0);
}
