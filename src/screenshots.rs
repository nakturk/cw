//! Headless GPU screenshot generator for README documentation.
//!
//! Run with:
//! `cargo test capture_readme_screenshots -- --ignored --nocapture`

use crate::config::AppConfig;
use crate::platform::PauseReason;
use crate::renderer::shader::{compile_shader, ShaderUniforms};
use crate::renderer::{
    encode_fps_overlay_chars, FpsOverlayData, FpsOverlayUniforms, FPS_OVERLAY_WGSL,
};
use crate::shaders::builtin_shaders;
use crate::ui::settings::{SettingsStatus, SettingsUiActions, SettingsWindow};
use std::fs;
use std::path::Path;

const OUT_DIR: &str = "/tmp/chromawall_shots";

fn readback_texture_rgba(
    device: &wgpu::Device,
    queue: &wgpu::Queue,
    texture: &wgpu::Texture,
    width: u32,
    height: u32,
) -> Vec<u8> {
    let unpadded_bytes_per_row = width * 4;
    let align = wgpu::COPY_BYTES_PER_ROW_ALIGNMENT;
    let padded_bytes_per_row = unpadded_bytes_per_row.div_ceil(align) * align;
    let buffer_size = (padded_bytes_per_row as u64) * (height as u64);

    let staging = device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("Screenshot Readback Buffer"),
        size: buffer_size,
        usage: wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ,
        mapped_at_creation: false,
    });

    let mut encoder = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
        label: Some("Screenshot Copy Encoder"),
    });
    encoder.copy_texture_to_buffer(
        wgpu::TexelCopyTextureInfo {
            texture,
            mip_level: 0,
            origin: wgpu::Origin3d::ZERO,
            aspect: wgpu::TextureAspect::All,
        },
        wgpu::TexelCopyBufferInfo {
            buffer: &staging,
            layout: wgpu::TexelCopyBufferLayout {
                offset: 0,
                bytes_per_row: Some(padded_bytes_per_row),
                rows_per_image: Some(height),
            },
        },
        wgpu::Extent3d {
            width,
            height,
            depth_or_array_layers: 1,
        },
    );
    queue.submit(std::iter::once(encoder.finish()));

    let slice = staging.slice(..);
    let (tx, rx) = std::sync::mpsc::channel();
    slice.map_async(wgpu::MapMode::Read, move |res| {
        let _ = tx.send(res);
    });
    device.poll(wgpu::Maintain::Wait);
    rx.recv()
        .expect("readback channel failed")
        .expect("buffer map failed");

    let mapped = slice.get_mapped_range();
    let mut out = Vec::with_capacity((unpadded_bytes_per_row * height) as usize);
    for row in 0..height as usize {
        let start = row * padded_bytes_per_row as usize;
        let end = start + unpadded_bytes_per_row as usize;
        out.extend_from_slice(&mapped[start..end]);
    }
    drop(mapped);
    staging.unmap();
    out
}

fn render_shader_shot(
    device: &wgpu::Device,
    queue: &wgpu::Queue,
    shader_id: &str,
    elapsed_secs: f32,
    width: u32,
    height: u32,
    overlay: Option<FpsOverlayData>,
    out_path: &Path,
) {
    let shaders = builtin_shaders();
    let entry = shaders
        .iter()
        .find(|s| s.id == shader_id)
        .unwrap_or_else(|| panic!("Missing shader {shader_id}"));
    let (source, lang) = entry.load_source().expect("load builtin shader");
    let compiled = compile_shader(&source, lang).expect("compile shader");

    let format = wgpu::TextureFormat::Rgba8Unorm;
    let texture = device.create_texture(&wgpu::TextureDescriptor {
        label: Some("Offscreen Shader Target"),
        size: wgpu::Extent3d {
            width,
            height,
            depth_or_array_layers: 1,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format,
        usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::COPY_SRC,
        view_formats: &[],
    });
    let view = texture.create_view(&wgpu::TextureViewDescriptor::default());

    let uniforms = ShaderUniforms {
        resolution: [width as f32, height as f32, width as f32 / height as f32, 1.0],
        time: [elapsed_secs, 1.0 / 60.0, (elapsed_secs * 60.0).round(), 1.0],
        mouse: [width as f32 * 0.5, height as f32 * 0.5, 0.5, 0.5],
    };
    let uniform_buffer = device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("Shot Uniform Buffer"),
        size: std::mem::size_of::<ShaderUniforms>() as u64,
        usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    });
    queue.write_buffer(&uniform_buffer, 0, bytemuck::bytes_of(&uniforms));

    let bgl = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
        label: Some("Shot Uniform BGL"),
        entries: &[wgpu::BindGroupLayoutEntry {
            binding: 0,
            visibility: wgpu::ShaderStages::FRAGMENT,
            ty: wgpu::BindingType::Buffer {
                ty: wgpu::BufferBindingType::Uniform,
                has_dynamic_offset: false,
                min_binding_size: None,
            },
            count: None,
        }],
    });
    let bg = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("Shot Uniform BG"),
        layout: &bgl,
        entries: &[wgpu::BindGroupEntry {
            binding: 0,
            resource: uniform_buffer.as_entire_binding(),
        }],
    });

    let vs_module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("Shot VS"),
        source: wgpu::ShaderSource::Wgsl(compiled.vertex_wgsl.into()),
    });
    let fs_module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("Shot FS"),
        source: wgpu::ShaderSource::Wgsl(compiled.fragment_wgsl.into()),
    });
    let pl = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("Shot PL"),
        bind_group_layouts: &[&bgl],
        push_constant_ranges: &[],
    });
    let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("Shot Pipeline"),
        layout: Some(&pl),
        vertex: wgpu::VertexState {
            module: &vs_module,
            entry_point: Some(compiled.vertex_entry),
            buffers: &[],
            compilation_options: wgpu::PipelineCompilationOptions::default(),
        },
        fragment: Some(wgpu::FragmentState {
            module: &fs_module,
            entry_point: Some(compiled.fragment_entry),
            targets: &[Some(wgpu::ColorTargetState {
                format,
                blend: None,
                write_mask: wgpu::ColorWrites::ALL,
            })],
            compilation_options: wgpu::PipelineCompilationOptions::default(),
        }),
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        multiview: None,
        cache: None,
    });

    let mut encoder = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
        label: Some("Shot Command Encoder"),
    });
    {
        let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
            label: Some("Shot Shader Pass"),
            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                view: &view,
                resolve_target: None,
                ops: wgpu::Operations {
                    load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                    store: wgpu::StoreOp::Store,
                },
            })],
            depth_stencil_attachment: None,
            timestamp_writes: None,
            occlusion_query_set: None,
        });
        pass.set_pipeline(&pipeline);
        pass.set_bind_group(0, &bg, &[]);
        pass.draw(0..3, 0..1);
    }

    if let Some(ov) = overlay {
        let scale = ((height as f32) / 540.0).round().clamp(2.0, 4.0);
        let (char_count, chars) = encode_fps_overlay_chars(ov);
        let hud_uniforms = FpsOverlayUniforms {
            layout: [width as f32, height as f32, scale, char_count as f32],
            chars,
        };
        let hud_buffer = device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("Shot HUD Uniform Buffer"),
            size: std::mem::size_of::<FpsOverlayUniforms>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        queue.write_buffer(&hud_buffer, 0, bytemuck::bytes_of(&hud_uniforms));

        let hud_bgl = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("Shot HUD BGL"),
            entries: &[wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::VERTEX_FRAGMENT,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Uniform,
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            }],
        });
        let hud_bg = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("Shot HUD BG"),
            layout: &hud_bgl,
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: hud_buffer.as_entire_binding(),
            }],
        });
        let hud_module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("Shot HUD Shader"),
            source: wgpu::ShaderSource::Wgsl(FPS_OVERLAY_WGSL.into()),
        });
        let hud_pl = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("Shot HUD PL"),
            bind_group_layouts: &[&hud_bgl],
            push_constant_ranges: &[],
        });
        let hud_pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("Shot HUD Pipeline"),
            layout: Some(&hud_pl),
            vertex: wgpu::VertexState {
                module: &hud_module,
                entry_point: Some("vs_hud"),
                buffers: &[],
                compilation_options: wgpu::PipelineCompilationOptions::default(),
            },
            fragment: Some(wgpu::FragmentState {
                module: &hud_module,
                entry_point: Some("fs_hud"),
                targets: &[Some(wgpu::ColorTargetState {
                    format,
                    blend: Some(wgpu::BlendState::ALPHA_BLENDING),
                    write_mask: wgpu::ColorWrites::ALL,
                })],
                compilation_options: wgpu::PipelineCompilationOptions::default(),
            }),
            primitive: wgpu::PrimitiveState::default(),
            depth_stencil: None,
            multisample: wgpu::MultisampleState::default(),
            multiview: None,
            cache: None,
        });

        let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
            label: Some("Shot HUD Pass"),
            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                view: &view,
                resolve_target: None,
                ops: wgpu::Operations {
                    load: wgpu::LoadOp::Load,
                    store: wgpu::StoreOp::Store,
                },
            })],
            depth_stencil_attachment: None,
            timestamp_writes: None,
            occlusion_query_set: None,
        });
        pass.set_pipeline(&hud_pipeline);
        pass.set_bind_group(0, &hud_bg, &[]);
        pass.draw(0..6, 0..1);
    }

    queue.submit(std::iter::once(encoder.finish()));
    let rgba = readback_texture_rgba(device, queue, &texture, width, height);
    fs::write(out_path, rgba).expect("write shader rgba");
}

fn render_settings_shot(
    device: &wgpu::Device,
    queue: &wgpu::Queue,
    adapter_name: &str,
    backend_name: &str,
    out_path: &Path,
) {
    let logical_w = 560.0_f32;
    let logical_h = 740.0_f32;
    let scale = 2.0_f32;
    let phys_w = (logical_w * scale) as u32;
    let phys_h = (logical_h * scale) as u32;

    let format = wgpu::TextureFormat::Rgba8UnormSrgb;
    let texture = device.create_texture(&wgpu::TextureDescriptor {
        label: Some("Offscreen Settings Target"),
        size: wgpu::Extent3d {
            width: phys_w,
            height: phys_h,
            depth_or_array_layers: 1,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format,
        usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::COPY_SRC,
        view_formats: &[],
    });
    let view = texture.create_view(&wgpu::TextureViewDescriptor::default());

    let egui_ctx = egui::Context::default();
    egui_ctx.set_visuals(egui::Visuals::dark());
    let mut egui_renderer = egui_wgpu::Renderer::new(device, format, None, 1, false);

    let shaders = builtin_shaders();
    let mut config = AppConfig {
        show_fps: true,
        ..AppConfig::default()
    };
    let status = SettingsStatus {
        adapter_name,
        backend_name,
        surface_size: (3840, 2160),
        render_size: (3840, 2160),
        pause_reason: PauseReason::Active,
        measured_fps: 60.0,
        cpu_load_percent: Some(18.0),
        gpu_load_percent: Some(24.0),
        last_shader_error: None,
    };

    let mut last_tris = Vec::new();
    let mut last_ppp = scale;
    let mut pending_free = Vec::new();
    for _ in 0..2 {
        let mut raw_input = egui::RawInput {
            screen_rect: Some(egui::Rect::from_min_size(
                egui::Pos2::ZERO,
                egui::vec2(logical_w, logical_h),
            )),
            ..Default::default()
        };
        raw_input.viewports.insert(
            egui::ViewportId::ROOT,
            egui::ViewportInfo {
                native_pixels_per_point: Some(scale),
                ..Default::default()
            },
        );
        let mut actions = SettingsUiActions::default();
        let output = egui_ctx.run(raw_input, |ctx| {
            SettingsWindow::build_ui(ctx, &mut config, &shaders, &status, &mut actions);
        });
        for (id, image_delta) in &output.textures_delta.set {
            egui_renderer.update_texture(device, queue, *id, image_delta);
        }
        pending_free.extend(output.textures_delta.free);
        last_ppp = output.pixels_per_point;
        last_tris = egui_ctx.tessellate(output.shapes, last_ppp);
    }

    let screen_descriptor = egui_wgpu::ScreenDescriptor {
        size_in_pixels: [phys_w, phys_h],
        pixels_per_point: last_ppp,
    };
    let mut encoder = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
        label: Some("Settings Shot Encoder"),
    });
    let mut cmd_bufs = egui_renderer.update_buffers(
        device,
        queue,
        &mut encoder,
        &last_tris,
        &screen_descriptor,
    );
    {
        let render_pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
            label: Some("Settings Shot Render Pass"),
            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                view: &view,
                resolve_target: None,
                ops: wgpu::Operations {
                    load: wgpu::LoadOp::Clear(wgpu::Color {
                        r: 0.08,
                        g: 0.09,
                        b: 0.11,
                        a: 1.0,
                    }),
                    store: wgpu::StoreOp::Store,
                },
            })],
            depth_stencil_attachment: None,
            timestamp_writes: None,
            occlusion_query_set: None,
        });
        egui_renderer.render(
            &mut render_pass.forget_lifetime(),
            &last_tris,
            &screen_descriptor,
        );
    }
    cmd_bufs.push(encoder.finish());
    queue.submit(cmd_bufs);
    for id in &pending_free {
        egui_renderer.free_texture(id);
    }

    let rgba = readback_texture_rgba(device, queue, &texture, phys_w, phys_h);
    fs::write(out_path, rgba).expect("write settings rgba");
}

#[test]
#[ignore]
fn capture_readme_screenshots() {
    let out_dir = Path::new(OUT_DIR);
    fs::create_dir_all(out_dir).expect("create screenshot temp dir");

    let instance = wgpu::Instance::new(&wgpu::InstanceDescriptor {
        backends: wgpu::Backends::VULKAN | wgpu::Backends::GL | wgpu::Backends::DX12,
        ..Default::default()
    });
    let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
        power_preference: wgpu::PowerPreference::HighPerformance,
        compatible_surface: None,
        force_fallback_adapter: false,
    }))
    .or_else(|| {
        pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::LowPower,
            compatible_surface: None,
            force_fallback_adapter: false,
        }))
    })
    .expect("No headless wgpu adapter found");

    let info = adapter.get_info();
    let backend_name = format!("{:?}", info.backend);
    eprintln!("Capturing screenshots with GPU: {} ({})", info.name, backend_name);

    let (device, queue) = pollster::block_on(adapter.request_device(
        &wgpu::DeviceDescriptor {
            label: Some("Screenshot Device"),
            required_features: wgpu::Features::empty(),
            required_limits: wgpu::Limits::default(),
            memory_hints: wgpu::MemoryHints::MemoryUsage,
        },
        None,
    ))
    .expect("create headless wgpu device");

    let shots: &[(&str, &str, f32, Option<FpsOverlayData>)] = &[
        (
            "aurora",
            "builtin:aurora",
            12.0,
            Some(FpsOverlayData {
                fps: 60.0,
                gpu_load_percent: Some(24.0),
            }),
        ),
        ("earth_3d", "builtin:earth_3d", 8.0, None),
        ("cyber_city", "builtin:cyber_city", 10.0, None),
        ("black_hole", "builtin:black_hole", 9.0, None),
        ("mandelbulb", "builtin:mandelbulb", 6.0, None),
        ("neon_moto_3d", "builtin:neon_moto_3d", 7.0, None),
    ];

    for &(name, shader_id, t, overlay) in shots {
        let out_path = out_dir.join(format!("{name}_1280x720.rgba"));
        render_shader_shot(&device, &queue, shader_id, t, 1280, 720, overlay, &out_path);
        eprintln!("Rendered {name}");
    }

    let settings_path = out_dir.join("settings_1120x1480.rgba");
    render_settings_shot(&device, &queue, &info.name, &backend_name, &settings_path);
    eprintln!("Rendered settings");
}
