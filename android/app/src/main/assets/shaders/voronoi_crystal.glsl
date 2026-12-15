// Prismatic Voronoi Crystal — 4K faceted crystalline light refraction with cursor specular.

vec2 hash22(vec2 p_in) {
    vec3 p = vec3(p_in.x, p_in.y, p_in.x) * vec3(0.1031, 0.1030, 0.0973);
    p = p + dot(p, p.yzx + 33.33);
    return fract((p.xx + p.yz) * p.zy);
}

vec4 fs_main(vec2 uv) {
    float aspect = u_resolution.z;
    float t = u_time.x * 0.35;
    vec2 mouse_n = u_mouse.zw;

    float scale = 6.5;
    vec2 p = vec2(uv.x * aspect, uv.y) * scale;
    vec2 mp = vec2(mouse_n.x * aspect, mouse_n.y) * scale;

    vec2 n = floor(p);
    vec2 f = fract(p);

    float d1 = 8.0;
    float d2 = 8.0;
    vec2 best_id = vec2(0.0);
    vec2 best_vec = vec2(0.0);

    for (int j = -1; j <= 1; j = j + 1) {
        for (int i = -1; i <= 1; i = i + 1) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = hash22(n + g);
            vec2 anim = 0.5 + 0.42 * sin(t + 6.28318 * o);
            vec2 r = g + anim - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
                best_id = n + g;
                best_vec = r;
            } else if (d < d2) {
                d2 = d;
            }
        }
    }

    float edge_dist = sqrt(d2) - sqrt(d1);
    float edge_glow = smoothstep(0.11, 0.0, edge_dist);

    // Per-facet prismatic tint + pseudo-normal lighting from cursor position
    vec2 cell_rnd = hash22(best_id);
    vec3 facet_normal = normalize(vec3(best_vec.x * 1.4, best_vec.y * 1.4, 0.85));
    vec3 light_dir = normalize(vec3((mp - p) * 0.35, 1.2));
    float diff = max(dot(facet_normal, light_dir), 0.0);
    float spec = pow(max(dot(reflect(-light_dir, facet_normal), vec3(0.0, 0.0, 1.0)), 0.0), 18.0);

    float phase = cell_rnd.x * 0.85 + cell_rnd.y * 0.4 + t * 0.08;
    vec3 crystal_base = vec3(0.10, 0.14, 0.24)
        + vec3(0.24, 0.26, 0.36) * cos(6.28318 * (vec3(0.8, 0.9, 1.0) * phase + vec3(0.05, 0.22, 0.48)));

    // Cursor proximity illuminates facets like light hitting cut glass
    float cursor_light = exp(-length(p - mp) * 0.45);
    vec3 col = crystal_base * (0.55 + 0.65 * diff + 0.45 * cursor_light);
    col = col + vec3(0.75, 0.92, 1.0) * spec * (0.45 + 0.75 * cursor_light);
    col = col + vec3(0.42, 0.80, 1.0) * edge_glow * (0.35 + 0.5 * cursor_light);

    float vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    return vec4(clamp(col * vig, vec3(0.0), vec3(1.0)), 1.0);
}
