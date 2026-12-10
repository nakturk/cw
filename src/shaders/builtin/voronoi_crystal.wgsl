// Prismatic Voronoi Crystal — 4K faceted crystalline light refraction with cursor specular.

fn hash22(p_in: vec2<f32>) -> vec2<f32> {
    var p = vec3<f32>(p_in.x, p_in.y, p_in.x) * vec3<f32>(0.1031, 0.1030, 0.0973);
    p = p + dot(p, p.yzx + 33.33);
    return fract((p.xx + p.yz) * p.zy);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x * 0.35;
    let mouse_n = u.mouse.zw;

    let scale = 6.5;
    let p = vec2<f32>(uv.x * aspect, uv.y) * scale;
    let mp = vec2<f32>(mouse_n.x * aspect, mouse_n.y) * scale;

    let n = floor(p);
    let f = fract(p);

    var d1 = 8.0;
    var d2 = 8.0;
    var best_id = vec2<f32>(0.0);
    var best_vec = vec2<f32>(0.0);

    for (var j = -1; j <= 1; j = j + 1) {
        for (var i = -1; i <= 1; i = i + 1) {
            let g = vec2<f32>(f32(i), f32(j));
            let o = hash22(n + g);
            let anim = 0.5 + 0.42 * sin(t + 6.28318 * o);
            let r = g + anim - f;
            let d = dot(r, r);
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

    let edge_dist = sqrt(d2) - sqrt(d1);
    let edge_glow = smoothstep(0.11, 0.0, edge_dist);

    // Per-facet prismatic tint + pseudo-normal lighting from cursor position
    let cell_rnd = hash22(best_id);
    let facet_normal = normalize(vec3<f32>(best_vec.x * 1.4, best_vec.y * 1.4, 0.85));
    let light_dir = normalize(vec3<f32>((mp - p) * 0.35, 1.2));
    let diff = max(dot(facet_normal, light_dir), 0.0);
    let spec = pow(max(dot(reflect(-light_dir, facet_normal), vec3<f32>(0.0, 0.0, 1.0)), 0.0), 18.0);

    let phase = cell_rnd.x * 0.85 + cell_rnd.y * 0.4 + t * 0.08;
    let crystal_base = vec3<f32>(0.10, 0.14, 0.24)
        + vec3<f32>(0.24, 0.26, 0.36) * cos(6.28318 * (vec3<f32>(0.8, 0.9, 1.0) * phase + vec3<f32>(0.05, 0.22, 0.48)));

    // Cursor proximity illuminates facets like light hitting cut glass
    let cursor_light = exp(-length(p - mp) * 0.45);
    var col = crystal_base * (0.55 + 0.65 * diff + 0.45 * cursor_light);
    col = col + vec3<f32>(0.75, 0.92, 1.0) * spec * (0.45 + 0.75 * cursor_light);
    col = col + vec3<f32>(0.42, 0.80, 1.0) * edge_glow * (0.35 + 0.5 * cursor_light);

    let vig = 1.0 - dot(uv - 0.5, uv - 0.5) * 0.42;
    return vec4<f32>(clamp(col * vig, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
