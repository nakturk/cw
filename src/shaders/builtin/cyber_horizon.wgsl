// Synthwave Horizon — Crisp 4K retro-futuristic neon perspective grid & glowing sun.

fn hash21(p_in: vec2<f32>) -> f32 {
    var p = fract(p_in * vec2<f32>(127.1, 311.7));
    p = p + dot(p, p + 19.19);
    return fract(p.x * p.y);
}

@fragment
fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
    let aspect = u.resolution.z;
    let t = u.time.x;
    let mouse_n = u.mouse.zw;

    // Subtle camera pan with cursor
    let cam_x = (mouse_n.x - 0.5) * 0.22;
    let horizon = 0.44 + (mouse_n.y - 0.5) * 0.04;

    let p = vec2<f32>((uv.x - 0.5) * aspect - cam_x, uv.y - horizon);
    var col = vec3<f32>(0.0);

    if (p.y >= 0.0) {
        // Sky gradient
        let sky_low = vec3<f32>(0.35, 0.06, 0.34);
        let sky_mid = vec3<f32>(0.09, 0.03, 0.22);
        let sky_high = vec3<f32>(0.015, 0.012, 0.065);
        col = mix(sky_low, sky_mid, smoothstep(0.0, 0.22, p.y));
        col = mix(col, sky_high, smoothstep(0.18, 0.55, p.y));

        // Crisp sky stars
        let s_grid = vec2<f32>(p.x, p.y) * 90.0;
        let s_cell = floor(s_grid);
        let s_local = fract(s_grid) - 0.5;
        let rnd = hash21(s_cell);
        if (rnd > 0.96) {
            let twinkle = 0.65 + 0.35 * sin(t * 3.0 + rnd * 40.0);
            col = col + vec3<f32>(0.85, 0.9, 1.0) * smoothstep(0.1, 0.0, length(s_local)) * twinkle * smoothstep(0.05, 0.25, p.y);
        }

        // Retro sliced sun disc
        let sun_center = vec2<f32>(0.0, 0.16);
        let sun_dist = length(p - sun_center);
        let sun_radius = 0.21;
        let sun_mask = smoothstep(sun_radius + 0.004, sun_radius - 0.004, sun_dist);
        let sun_grad = mix(vec3<f32>(1.0, 0.18, 0.45), vec3<f32>(1.0, 0.86, 0.25), clamp((p.y - 0.02) / 0.34, 0.0, 1.0));

        // Horizontal synthwave scanline cutouts on lower half of sun
        var slice = 1.0;
        if (p.y < 0.20) {
            let stripe = fract((0.20 - p.y) * 28.0);
            let cut_width = clamp((0.20 - p.y) * 2.6, 0.08, 0.68);
            slice = smoothstep(cut_width - 0.04, cut_width + 0.04, stripe);
        }

        // Atmospheric sun halo
        let sun_halo = exp(-sun_dist * 4.8) * 0.55;
        col = col + vec3<f32>(1.0, 0.22, 0.55) * sun_halo;
        col = mix(col, sun_grad, sun_mask * slice);
    } else {
        // Perspective neon floor grid
        let depth = 0.28 / max(-p.y, 0.002);
        let gx = p.x * depth * 1.5;
        let gz = depth + t * 1.8;

        // Anti-aliased grid lines
        let fx = abs(fract(gx - 0.5) - 0.5) / max(fwidth(gx), 0.001);
        let fz = abs(fract(gz - 0.5) - 0.5) / max(fwidth(gz), 0.001);
        let line = 1.0 - min(min(fx, fz), 1.0);

        let fade = exp(-depth * 0.065);
        let floor_base = vec3<f32>(0.02, 0.01, 0.055);
        let grid_cyan = vec3<f32>(0.05, 0.85, 1.0);
        let grid_pink = vec3<f32>(0.98, 0.14, 0.68);
        let grid_col = mix(grid_cyan, grid_pink, smoothstep(0.0, 1.2, abs(p.x)));

        col = floor_base + grid_col * line * fade * 1.15;
        // Reflection glow of the sun along the center aisle
        let refl = exp(-abs(p.x) * 6.5) * exp(-abs(p.y) * 6.0) * 0.45;
        col = col + vec3<f32>(1.0, 0.25, 0.55) * refl;
    }

    // Glowing horizon seam
    let horizon_glow = exp(-abs(p.y) * 32.0);
    col = col + vec3<f32>(1.0, 0.28, 0.72) * horizon_glow * 0.65;

    col = col / (vec3<f32>(1.0) + col * 0.35);
    return vec4<f32>(col, 1.0);
}
