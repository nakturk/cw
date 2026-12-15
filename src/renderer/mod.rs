//! GPU rendering engine built on `wgpu` (DirectX 12 on Windows 11, Vulkan on Linux).
//!
//! Designed for 4K procedural shaders with near-zero CPU overhead:
//! - Single shared `wgpu::Device` & `Queue` across wallpaper and optional settings UI.
//! - Zero vertex buffers (full-screen triangle generated from `vertex_index`).
//! - Optional scaled offscreen target with hardware bilinear upscale when `render_scale < 1.0`.
//! - Safe pipeline hot-swapping via `wgpu` validation error scopes.

pub mod shader;

use crate::renderer::shader::{compile_shader, ShaderLanguage, ShaderUniforms};
use bytemuck::{Pod, Zeroable};
use std::sync::Arc;
use winit::window::Window;

/// Bilinear blit shader used only when `render_scale < 1.0` to upscale the offscreen target to 4K.
const BLIT_WGSL: &str = r#"
struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn vs_blit(@builtin(vertex_index) vertex_index: u32) -> VertexOutput {
    var positions = array<vec2<f32>, 3>(
        vec2<f32>(-1.0, -1.0),
        vec2<f32>( 3.0, -1.0),
        vec2<f32>(-1.0,  3.0),
    );
    // Texture UV has y=0 at the top.
    var uvs = array<vec2<f32>, 3>(
        vec2<f32>(0.0,  1.0),
        vec2<f32>(2.0,  1.0),
        vec2<f32>(0.0, -1.0),
    );
    var out: VertexOutput;
    out.position = vec4<f32>(positions[vertex_index], 0.0, 1.0);
    out.uv = uvs[vertex_index];
    return out;
}

@group(0) @binding(0)
var t_source: texture_2d<f32>;
@group(0) @binding(1)
var s_linear: sampler;

@fragment
fn fs_blit(in: VertexOutput) -> @location(0) vec4<f32> {
    return textureSample(t_source, s_linear, in.uv);
}
"#;

/// Data displayed by the optional native-resolution FPS / GPU HUD overlay.
#[derive(Debug, Clone, Copy)]
pub struct FpsOverlayData {
    pub fps: f32,
    pub gpu_load_percent: Option<f32>,
}

/// GPU uniform payload for the FPS / GPU HUD badge (96 bytes, 16-byte aligned).
#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
pub(crate) struct FpsOverlayUniforms {
    /// `[surface_w, surface_h, scale, char_count]`
    pub(crate) layout: [f32; 4],
    /// 20 packed glyph IDs (5 `vec4<u32>`).
    pub(crate) chars: [[u32; 4]; 5],
}

pub(crate) const FPS_OVERLAY_WGSL: &str = r#"
struct HudUniforms {
    metrics: vec4<f32>,
    chars: array<vec4<u32>, 5>,
};

@group(0) @binding(0)
var<uniform> hud: HudUniforms;

struct HudVertexOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_px: vec2<f32>,
    @location(1) box_size: vec2<f32>,
};

fn hud_box_dims() -> vec4<f32> {
    let scale = max(hud.metrics.z, 1.0);
    let char_count = max(hud.metrics.w, 1.0);
    let pad_x = 8.0 * scale;
    let pad_y = 5.0 * scale;
    let text_w = max(char_count * 6.0 - 1.0, 0.0) * scale;
    let box_w = pad_x * 2.0 + text_w;
    let box_h = pad_y * 2.0 + 7.0 * scale;
    let margin = 18.0 * scale;
    let box_left = max(hud.metrics.x - margin - box_w, 0.0);
    let box_top = margin;
    return vec4<f32>(box_left, box_top, box_w, box_h);
}

@vertex
fn vs_hud(@builtin(vertex_index) vertex_index: u32) -> HudVertexOut {
    let dims = hud_box_dims();
    let box_left = dims.x;
    let box_top = dims.y;
    let box_w = dims.z;
    let box_h = dims.w;

    var corner = vec2<f32>(0.0, 0.0);
    switch vertex_index {
        case 0u: { corner = vec2<f32>(0.0, 0.0); }
        case 1u: { corner = vec2<f32>(1.0, 0.0); }
        case 2u: { corner = vec2<f32>(0.0, 1.0); }
        case 3u: { corner = vec2<f32>(1.0, 0.0); }
        case 4u: { corner = vec2<f32>(1.0, 1.0); }
        default: { corner = vec2<f32>(0.0, 1.0); }
    }

    let px = box_left + corner.x * box_w;
    let py = box_top + corner.y * box_h;
    let surf_w = max(hud.metrics.x, 1.0);
    let surf_h = max(hud.metrics.y, 1.0);

    var out: HudVertexOut;
    out.position = vec4<f32>(
        (px / surf_w) * 2.0 - 1.0,
        1.0 - (py / surf_h) * 2.0,
        0.0,
        1.0
    );
    out.local_px = corner * vec2<f32>(box_w, box_h);
    out.box_size = vec2<f32>(box_w, box_h);
    return out;
}

fn get_char_id(idx: i32) -> u32 {
    let v_idx = idx / 4;
    let lane = idx - v_idx * 4;
    var v = vec4<u32>(0u);
    switch v_idx {
        case 0: { v = hud.chars[0]; }
        case 1: { v = hud.chars[1]; }
        case 2: { v = hud.chars[2]; }
        case 3: { v = hud.chars[3]; }
        case 4: { v = hud.chars[4]; }
        default: { return 0u; }
    }
    switch lane {
        case 0: { return v.x; }
        case 1: { return v.y; }
        case 2: { return v.z; }
        default: { return v.w; }
    }
}

fn pack4(r0: u32, r1: u32, r2: u32, r3: u32) -> u32 {
    return r0 | (r1 << 5u) | (r2 << 10u) | (r3 << 15u);
}

fn pack3(r4: u32, r5: u32, r6: u32) -> u32 {
    return r4 | (r5 << 5u) | (r6 << 10u);
}

fn glyph_bits(id: u32) -> vec2<u32> {
    switch id {
        case 1u:  { return vec2<u32>(pack4(0x0Eu, 0x11u, 0x13u, 0x15u), pack3(0x19u, 0x11u, 0x0Eu)); } // '0'
        case 2u:  { return vec2<u32>(pack4(0x04u, 0x0Cu, 0x04u, 0x04u), pack3(0x04u, 0x04u, 0x0Eu)); } // '1'
        case 3u:  { return vec2<u32>(pack4(0x0Eu, 0x11u, 0x01u, 0x06u), pack3(0x08u, 0x10u, 0x1Fu)); } // '2'
        case 4u:  { return vec2<u32>(pack4(0x0Eu, 0x11u, 0x01u, 0x06u), pack3(0x01u, 0x11u, 0x0Eu)); } // '3'
        case 5u:  { return vec2<u32>(pack4(0x02u, 0x06u, 0x0Au, 0x12u), pack3(0x1Fu, 0x02u, 0x02u)); } // '4'
        case 6u:  { return vec2<u32>(pack4(0x1Fu, 0x10u, 0x1Eu, 0x01u), pack3(0x01u, 0x11u, 0x0Eu)); } // '5'
        case 7u:  { return vec2<u32>(pack4(0x06u, 0x08u, 0x10u, 0x1Eu), pack3(0x11u, 0x11u, 0x0Eu)); } // '6'
        case 8u:  { return vec2<u32>(pack4(0x1Fu, 0x01u, 0x02u, 0x04u), pack3(0x08u, 0x08u, 0x08u)); } // '7'
        case 9u:  { return vec2<u32>(pack4(0x0Eu, 0x11u, 0x11u, 0x0Eu), pack3(0x11u, 0x11u, 0x0Eu)); } // '8'
        case 10u: { return vec2<u32>(pack4(0x0Eu, 0x11u, 0x11u, 0x0Fu), pack3(0x01u, 0x02u, 0x0Cu)); } // '9'
        case 11u: { return vec2<u32>(pack4(0x1Fu, 0x10u, 0x10u, 0x1Eu), pack3(0x10u, 0x10u, 0x10u)); } // 'F'
        case 12u: { return vec2<u32>(pack4(0x1Eu, 0x11u, 0x11u, 0x1Eu), pack3(0x10u, 0x10u, 0x10u)); } // 'P'
        case 13u: { return vec2<u32>(pack4(0x0Fu, 0x10u, 0x10u, 0x0Eu), pack3(0x01u, 0x01u, 0x1Eu)); } // 'S'
        case 14u: { return vec2<u32>(pack4(0x0Eu, 0x11u, 0x10u, 0x17u), pack3(0x11u, 0x11u, 0x0Eu)); } // 'G'
        case 15u: { return vec2<u32>(pack4(0x11u, 0x11u, 0x11u, 0x11u), pack3(0x11u, 0x11u, 0x0Eu)); } // 'U'
        case 16u: { return vec2<u32>(pack4(0x19u, 0x1Au, 0x02u, 0x04u), pack3(0x08u, 0x0Bu, 0x13u)); } // '%'
        case 17u: { return vec2<u32>(pack4(0x04u, 0x04u, 0x04u, 0x04u), pack3(0x04u, 0x04u, 0x04u)); } // '|'
        case 18u: { return vec2<u32>(pack4(0x00u, 0x00u, 0x00u, 0x1Fu), pack3(0x00u, 0x00u, 0x00u)); } // '-'
        default:  { return vec2<u32>(0u, 0u); }
    }
}

fn sample_glyph(id: u32, col: i32, row: i32) -> f32 {
    if id == 0u || col < 0 || col >= 5 || row < 0 || row >= 7 {
        return 0.0;
    }
    let b = glyph_bits(id);
    var row_bits = 0u;
    if row < 4 {
        row_bits = (b.x >> (u32(row) * 5u)) & 31u;
    } else {
        row_bits = (b.y >> (u32(row - 4) * 5u)) & 31u;
    }
    let bit = (row_bits >> u32(4 - col)) & 1u;
    return select(0.0, 1.0, bit != 0u);
}

@fragment
fn fs_hud(in: HudVertexOut) -> @location(0) vec4<f32> {
    let scale = max(hud.metrics.z, 1.0);
    let char_count = i32(hud.metrics.w + 0.5);
    let pad_x = 8.0 * scale;
    let pad_y = 5.0 * scale;

    // Rounded pill SDF in local pixel coordinates.
    let half_size = in.box_size * 0.5;
    let radius = min(5.0 * scale, min(half_size.x, half_size.y));
    let p = abs(in.local_px - half_size) - (half_size - vec2<f32>(radius));
    let dist = length(max(p, vec2<f32>(0.0))) + min(max(p.x, p.y), 0.0) - radius;

    let bg_alpha = 1.0 - smoothstep(-0.75, 0.75, dist);
    if bg_alpha <= 0.001 {
        discard;
    }

    let border_alpha = (1.0 - smoothstep(0.0, 1.4, abs(dist + 0.6))) * 0.35;
    var color = vec3<f32>(0.05, 0.06, 0.09);
    var alpha = 0.74 * bg_alpha;

    // Mix subtle border highlight.
    color = mix(color, vec3<f32>(0.45, 0.85, 0.75), border_alpha);

    // Sample 5x7 glyph bitmap inside padded text region.
    let gx = floor((in.local_px.x - pad_x) / scale);
    let gy = floor((in.local_px.y - pad_y) / scale);
    let ix = i32(gx);
    let iy = i32(gy);

    if ix >= 0 && iy >= 0 && iy < 7 {
        let char_idx = ix / 6;
        let col = ix - char_idx * 6;
        if char_idx < char_count && col < 5 {
            let id = get_char_id(char_idx);
            if sample_glyph(id, col, iy) > 0.5 {
                let text_col = select(
                    vec3<f32>(0.92, 0.96, 0.98),
                    vec3<f32>(0.45, 0.92, 0.72),
                    id == 17u
                );
                color = text_col;
                alpha = 0.98 * bg_alpha;
            }
        }
    }

    return vec4<f32>(color, alpha);
}
"#;

fn char_to_glyph_id(ch: u8) -> u32 {
    match ch {
        b'0'..=b'9' => (ch - b'0' + 1) as u32,
        b'F' => 11,
        b'P' => 12,
        b'S' => 13,
        b'G' => 14,
        b'U' => 15,
        b'%' => 16,
        b'|' => 17,
        b'-' => 18,
        _ => 0,
    }
}

pub(crate) fn encode_fps_overlay_chars(data: FpsOverlayData) -> (usize, [[u32; 4]; 5]) {
    let fps_text = if data.fps <= 0.1 {
        "--".to_string()
    } else {
        format!("{}", (data.fps.round() as u32).min(999))
    };

    let text = match data.gpu_load_percent {
        Some(gpu) => {
            let gpu_pct = (gpu.round().clamp(0.0, 100.0)) as u32;
            format!("{fps_text} FPS | GPU {gpu_pct}%")
        }
        None => format!("{fps_text} FPS"),
    };

    let mut chars = [[0u32; 4]; 5];
    let bytes = text.as_bytes();
    let count = bytes.len().min(20);
    for (i, &b) in bytes.iter().take(count).enumerate() {
        chars[i / 4][i % 4] = char_to_glyph_id(b);
    }
    (count, chars)
}

/// Shared GPU context holding the `wgpu` instance, adapter, device, and queue.
pub struct GpuContext {
    pub instance: wgpu::Instance,
    pub adapter: wgpu::Adapter,
    pub device: wgpu::Device,
    pub queue: wgpu::Queue,
    pub adapter_name: String,
    pub backend_name: String,
}

/// Offscreen render target + bind group used when `render_scale < 1.0`.
struct ScaledTarget {
    width: u32,
    height: u32,
    view: wgpu::TextureView,
    blit_bind_group: wgpu::BindGroup,
}

/// Full-screen procedural shader renderer attached to the desktop wallpaper window.
pub struct WallpaperRenderer {
    surface: wgpu::Surface<'static>,
    surface_config: wgpu::SurfaceConfiguration,
    uniform_buffer: wgpu::Buffer,
    uniform_bind_group_layout: wgpu::BindGroupLayout,
    uniform_bind_group: wgpu::BindGroup,
    shader_pipeline: Option<wgpu::RenderPipeline>,
    blit_pipeline: wgpu::RenderPipeline,
    blit_bind_group_layout: wgpu::BindGroupLayout,
    blit_sampler: wgpu::Sampler,
    hud_buffer: wgpu::Buffer,
    hud_bind_group: wgpu::BindGroup,
    hud_pipeline: wgpu::RenderPipeline,
    scaled_target: Option<ScaledTarget>,
    render_scale: f32,
}

impl WallpaperRenderer {
    /// Creates a new `WallpaperRenderer` and initializes the shared `GpuContext`.
    pub fn new(
        window: Arc<Window>,
        width: u32,
        height: u32,
        render_scale: f32,
    ) -> Result<(Self, Arc<GpuContext>), String> {
        let backends = if cfg!(target_os = "windows") {
            wgpu::Backends::DX12 | wgpu::Backends::VULKAN
        } else {
            wgpu::Backends::VULKAN | wgpu::Backends::GL
        };

        let instance = wgpu::Instance::new(&wgpu::InstanceDescriptor {
            backends,
            ..Default::default()
        });

        let surface = instance
            .create_surface(window)
            .map_err(|e| format!("Failed to create wallpaper wgpu surface: {e}"))?;

        // Build adapter/device on the same instance that owns the surface.
        let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::LowPower,
            compatible_surface: Some(&surface),
            force_fallback_adapter: false,
        }))
        .or_else(|| {
            pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
                power_preference: wgpu::PowerPreference::HighPerformance,
                compatible_surface: Some(&surface),
                force_fallback_adapter: false,
            }))
        })
        .ok_or_else(|| "No compatible GPU adapter found".to_string())?;

        let info = adapter.get_info();
        log::info!("Selected GPU adapter: {} ({:?})", info.name, info.backend);

        let (device, queue) = pollster::block_on(adapter.request_device(
            &wgpu::DeviceDescriptor {
                label: Some("ChromaWall GPU Device"),
                required_features: wgpu::Features::empty(),
                required_limits: wgpu::Limits::default(),
                memory_hints: wgpu::MemoryHints::MemoryUsage,
            },
            None,
        ))
        .map_err(|e| format!("Failed to create wgpu device: {e}"))?;

        let gpu = Arc::new(GpuContext {
            instance,
            adapter,
            device,
            queue,
            adapter_name: info.name,
            backend_name: format!("{:?}", info.backend),
        });

        let caps = surface.get_capabilities(&gpu.adapter);
        // Prefer a standard non-sRGB or sRGB 8-bit format (procedural shaders typically output display-ready sRGB).
        let format = caps
            .formats
            .iter()
            .copied()
            .find(|f| {
                matches!(
                    f,
                    wgpu::TextureFormat::Bgra8Unorm | wgpu::TextureFormat::Rgba8Unorm
                )
            })
            .unwrap_or(caps.formats[0]);

        let present_mode = if caps.present_modes.contains(&wgpu::PresentMode::Fifo) {
            wgpu::PresentMode::Fifo
        } else {
            caps.present_modes[0]
        };

        let surface_config = wgpu::SurfaceConfiguration {
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            format,
            width: width.max(1),
            height: height.max(1),
            present_mode,
            alpha_mode: caps.alpha_modes[0],
            view_formats: vec![],
            desired_maximum_frame_latency: 2,
        };
        surface.configure(&gpu.device, &surface_config);

        // Uniform buffer (48 bytes) + bind group.
        let initial_uniforms = ShaderUniforms {
            resolution: [width as f32, height as f32, width as f32 / height.max(1) as f32, render_scale],
            time: [0.0; 4],
            mouse: [0.0; 4],
        };
        let uniform_buffer = gpu.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("Shader Uniform Buffer"),
            size: std::mem::size_of::<ShaderUniforms>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        gpu.queue
            .write_buffer(&uniform_buffer, 0, bytemuck::bytes_of(&initial_uniforms));

        let uniform_bind_group_layout =
            gpu.device
                .create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
                    label: Some("Shader Uniform Bind Group Layout"),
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

        let uniform_bind_group = gpu.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("Shader Uniform Bind Group"),
            layout: &uniform_bind_group_layout,
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: uniform_buffer.as_entire_binding(),
            }],
        });

        // Blit pipeline for upscaling when render_scale < 1.0.
        let blit_bind_group_layout =
            gpu.device
                .create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
                    label: Some("Blit Bind Group Layout"),
                    entries: &[
                        wgpu::BindGroupLayoutEntry {
                            binding: 0,
                            visibility: wgpu::ShaderStages::FRAGMENT,
                            ty: wgpu::BindingType::Texture {
                                sample_type: wgpu::TextureSampleType::Float { filterable: true },
                                view_dimension: wgpu::TextureViewDimension::D2,
                                multisampled: false,
                            },
                            count: None,
                        },
                        wgpu::BindGroupLayoutEntry {
                            binding: 1,
                            visibility: wgpu::ShaderStages::FRAGMENT,
                            ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                            count: None,
                        },
                    ],
                });

        let blit_sampler = gpu.device.create_sampler(&wgpu::SamplerDescriptor {
            label: Some("Blit Linear Sampler"),
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            ..Default::default()
        });

        let blit_module = gpu
            .device
            .create_shader_module(wgpu::ShaderModuleDescriptor {
                label: Some("Blit Upscale Shader"),
                source: wgpu::ShaderSource::Wgsl(BLIT_WGSL.into()),
            });

        let blit_pipeline_layout =
            gpu.device
                .create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                    label: Some("Blit Pipeline Layout"),
                    bind_group_layouts: &[&blit_bind_group_layout],
                    push_constant_ranges: &[],
                });

        let blit_pipeline = gpu
            .device
            .create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some("Blit Upscale Pipeline"),
                layout: Some(&blit_pipeline_layout),
                vertex: wgpu::VertexState {
                    module: &blit_module,
                    entry_point: Some("vs_blit"),
                    buffers: &[],
                    compilation_options: wgpu::PipelineCompilationOptions::default(),
                },
                fragment: Some(wgpu::FragmentState {
                    module: &blit_module,
                    entry_point: Some("fs_blit"),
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

        // Native-resolution FPS / GPU HUD overlay pipeline (zero overhead when disabled).
        let hud_buffer = gpu.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("FPS Overlay Uniform Buffer"),
            size: std::mem::size_of::<FpsOverlayUniforms>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });

        let hud_bind_group_layout =
            gpu.device
                .create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
                    label: Some("FPS Overlay Bind Group Layout"),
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

        let hud_bind_group = gpu.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("FPS Overlay Bind Group"),
            layout: &hud_bind_group_layout,
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: hud_buffer.as_entire_binding(),
            }],
        });

        let hud_module = gpu
            .device
            .create_shader_module(wgpu::ShaderModuleDescriptor {
                label: Some("FPS Overlay Shader"),
                source: wgpu::ShaderSource::Wgsl(FPS_OVERLAY_WGSL.into()),
            });

        let hud_pipeline_layout =
            gpu.device
                .create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                    label: Some("FPS Overlay Pipeline Layout"),
                    bind_group_layouts: &[&hud_bind_group_layout],
                    push_constant_ranges: &[],
                });

        let hud_pipeline = gpu
            .device
            .create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some("FPS Overlay Pipeline"),
                layout: Some(&hud_pipeline_layout),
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

        let mut renderer = Self {
            surface,
            surface_config,
            uniform_buffer,
            uniform_bind_group_layout,
            uniform_bind_group,
            shader_pipeline: None,
            blit_pipeline,
            blit_bind_group_layout,
            blit_sampler,
            hud_buffer,
            hud_bind_group,
            hud_pipeline,
            scaled_target: None,
            render_scale: render_scale.clamp(0.5, 1.0),
        };
        renderer.rebuild_scaled_target(&gpu.device);

        Ok((renderer, gpu))
    }

    /// Returns the native swapchain resolution in physical pixels.
    pub fn surface_size(&self) -> (u32, u32) {
        (self.surface_config.width, self.surface_config.height)
    }

    /// Returns the active internal render resolution (accounts for `render_scale`).
    pub fn render_size(&self) -> (u32, u32) {
        if let Some(target) = &self.scaled_target {
            (target.width, target.height)
        } else {
            self.surface_size()
        }
    }

    /// Resizes the wallpaper swapchain and optional scaled render target.
    pub fn resize(&mut self, device: &wgpu::Device, width: u32, height: u32) {
        if width == 0 || height == 0 {
            return;
        }
        if self.surface_config.width == width && self.surface_config.height == height {
            return;
        }
        self.surface_config.width = width;
        self.surface_config.height = height;
        self.surface.configure(device, &self.surface_config);
        self.rebuild_scaled_target(device);
    }

    /// Updates the internal GPU render resolution scale (`0.5..=1.0`).
    pub fn set_render_scale(&mut self, device: &wgpu::Device, scale: f32) {
        let clamped = scale.clamp(0.5, 1.0);
        if (self.render_scale - clamped).abs() < 0.005 {
            return;
        }
        self.render_scale = clamped;
        self.rebuild_scaled_target(device);
    }

    /// Allocates or releases the offscreen scaled render target.
    fn rebuild_scaled_target(&mut self, device: &wgpu::Device) {
        if self.render_scale >= 0.995 {
            self.scaled_target = None;
            return;
        }

        let target_w = ((self.surface_config.width as f32) * self.render_scale)
            .round()
            .max(1.0) as u32;
        let target_h = ((self.surface_config.height as f32) * self.render_scale)
            .round()
            .max(1.0) as u32;

        let texture = device.create_texture(&wgpu::TextureDescriptor {
            label: Some("Scaled Wallpaper Offscreen Target"),
            size: wgpu::Extent3d {
                width: target_w,
                height: target_h,
                depth_or_array_layers: 1,
            },
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format: self.surface_config.format,
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
            view_formats: &[],
        });

        let view = texture.create_view(&wgpu::TextureViewDescriptor::default());
        let blit_bind_group = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("Scaled Target Blit Bind Group"),
            layout: &self.blit_bind_group_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: wgpu::BindingResource::TextureView(&view),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: wgpu::BindingResource::Sampler(&self.blit_sampler),
                },
            ],
        });

        self.scaled_target = Some(ScaledTarget {
            width: target_w,
            height: target_h,
            view,
            blit_bind_group,
        });
    }

    /// Compiles and hot-swaps the active wallpaper shader pipeline.
    /// If compilation fails, the previous working pipeline remains active.
    pub fn load_shader(
        &mut self,
        device: &wgpu::Device,
        source: &str,
        language: ShaderLanguage,
    ) -> Result<(), String> {
        let compiled = compile_shader(source, language)?;

        // Guard wgpu shader/pipeline creation with a validation error scope so a bad
        // user shader can never panic the application.
        device.push_error_scope(wgpu::ErrorFilter::Validation);

        let vs_module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("Wallpaper Vertex Shader"),
            source: wgpu::ShaderSource::Wgsl(compiled.vertex_wgsl.into()),
        });

        let fs_module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("Wallpaper Fragment Shader"),
            source: wgpu::ShaderSource::Wgsl(compiled.fragment_wgsl.into()),
        });

        let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("Wallpaper Pipeline Layout"),
            bind_group_layouts: &[&self.uniform_bind_group_layout],
            push_constant_ranges: &[],
        });

        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("Wallpaper Shader Pipeline"),
            layout: Some(&pipeline_layout),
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
                    format: self.surface_config.format,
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

        if let Some(err) = pollster::block_on(device.pop_error_scope()) {
            return Err(format!("GPU pipeline validation error: {err}"));
        }

        self.shader_pipeline = Some(pipeline);
        Ok(())
    }

    /// Renders a single frame of the active procedural shader and optional FPS / GPU HUD overlay.
    pub fn render(
        &mut self,
        device: &wgpu::Device,
        queue: &wgpu::Queue,
        uniforms: ShaderUniforms,
        fps_overlay: Option<FpsOverlayData>,
    ) -> Result<(), wgpu::SurfaceError> {
        let Some(pipeline) = &self.shader_pipeline else {
            return Ok(());
        };

        // Upload 48 bytes of uniforms (negligible CPU cost).
        queue.write_buffer(&self.uniform_buffer, 0, bytemuck::bytes_of(&uniforms));

        let output = self.surface.get_current_texture()?;
        let surface_view = output
            .texture
            .create_view(&wgpu::TextureViewDescriptor::default());

        let mut encoder = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
            label: Some("Wallpaper Frame Encoder"),
        });

        if let Some(scaled) = &self.scaled_target {
            // Pass 1: Render procedural shader into the scaled offscreen texture.
            {
                let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("Wallpaper Scaled Pass"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &scaled.view,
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
                pass.set_pipeline(pipeline);
                pass.set_bind_group(0, &self.uniform_bind_group, &[]);
                pass.draw(0..3, 0..1);
            }

            // Pass 2: Hardware bilinear upscale to the native 4K swapchain.
            {
                let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("Wallpaper Upscale Blit Pass"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &surface_view,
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
                pass.set_pipeline(&self.blit_pipeline);
                pass.set_bind_group(0, &scaled.blit_bind_group, &[]);
                pass.draw(0..3, 0..1);
            }
        } else {
            // Single direct pass at native 4K resolution (zero intermediate copies).
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("Wallpaper Native 4K Pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &surface_view,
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
            pass.set_pipeline(pipeline);
            pass.set_bind_group(0, &self.uniform_bind_group, &[]);
            pass.draw(0..3, 0..1);
        }

        if let Some(overlay) = fps_overlay {
            let (surf_w, surf_h) = self.surface_size();
            let scale = ((surf_h as f32) / 540.0).round().clamp(2.0, 4.0);
            let (char_count, chars) = encode_fps_overlay_chars(overlay);
            let hud_uniforms = FpsOverlayUniforms {
                layout: [surf_w as f32, surf_h as f32, scale, char_count as f32],
                chars,
            };
            queue.write_buffer(&self.hud_buffer, 0, bytemuck::bytes_of(&hud_uniforms));

            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("Wallpaper FPS Overlay Pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &surface_view,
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
            pass.set_pipeline(&self.hud_pipeline);
            pass.set_bind_group(0, &self.hud_bind_group, &[]);
            pass.draw(0..6, 0..1);
        }

        queue.submit(std::iter::once(encoder.finish()));
        output.present();
        Ok(())
    }

    /// Reconfigures the swapchain after a `SurfaceError::Lost` or `Outdated` event,
    /// syncing dimensions from the live window size.
    pub fn reconfigure(&mut self, device: &wgpu::Device, width: u32, height: u32) {
        if width == 0 || height == 0 {
            return;
        }
        let size_changed =
            self.surface_config.width != width || self.surface_config.height != height;
        self.surface_config.width = width;
        self.surface_config.height = height;
        self.surface.configure(device, &self.surface_config);
        if size_changed {
            self.rebuild_scaled_target(device);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fps_overlay_wgsl_validates_with_naga() {
        let module = naga::front::wgsl::parse_str(FPS_OVERLAY_WGSL)
            .expect("FPS_OVERLAY_WGSL should parse");
        let mut validator = naga::valid::Validator::new(
            naga::valid::ValidationFlags::all(),
            naga::valid::Capabilities::default(),
        );
        validator
            .validate(&module)
            .expect("FPS_OVERLAY_WGSL should validate");
    }

    #[test]
    fn encode_fps_overlay_formats_with_and_without_gpu() {
        let (len_with_gpu, chars_with_gpu) = encode_fps_overlay_chars(FpsOverlayData {
            fps: 59.8,
            gpu_load_percent: Some(24.4),
        });
        assert_eq!(len_with_gpu, "60 FPS | GPU 24%".len());
        assert_eq!(chars_with_gpu[0][0], char_to_glyph_id(b'6'));
        assert_eq!(chars_with_gpu[0][1], char_to_glyph_id(b'0'));

        let (len_no_gpu, chars_no_gpu) = encode_fps_overlay_chars(FpsOverlayData {
            fps: 0.0,
            gpu_load_percent: None,
        });
        assert_eq!(len_no_gpu, "-- FPS".len());
        assert_eq!(chars_no_gpu[0][0], char_to_glyph_id(b'-'));
        assert_eq!(chars_no_gpu[0][1], char_to_glyph_id(b'-'));
    }
}
