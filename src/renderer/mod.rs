//! GPU rendering engine built on `wgpu` (DirectX 12 on Windows 11, Vulkan on Linux).
//!
//! Designed for 4K procedural shaders with near-zero CPU overhead:
//! - Single shared `wgpu::Device` & `Queue` across wallpaper and optional settings UI.
//! - Zero vertex buffers (full-screen triangle generated from `vertex_index`).
//! - Optional scaled offscreen target with hardware bilinear upscale when `render_scale < 1.0`.
//! - Safe pipeline hot-swapping via `wgpu` validation error scopes.

pub mod shader;

use crate::renderer::shader::{compile_shader, ShaderLanguage, ShaderUniforms};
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

    /// Renders a single frame of the active procedural shader.
    pub fn render(
        &mut self,
        device: &wgpu::Device,
        queue: &wgpu::Queue,
        uniforms: ShaderUniforms,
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

        queue.submit(std::iter::once(encoder.finish()));
        output.present();
        Ok(())
    }

    /// Reconfigures the swapchain after a `SurfaceError::Lost` or `Outdated` event.
    pub fn reconfigure(&self, device: &wgpu::Device) {
        self.surface.configure(device, &self.surface_config);
    }
}
