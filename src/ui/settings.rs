//! Lightweight, on-demand Settings & Shader Gallery window powered by `egui`.
//!
//! This window is only created when the user opens Settings from the tray icon
//! and is completely destroyed on close — guaranteeing zero UI CPU/RAM/GPU
//! overhead while the wallpaper runs in the background.

use crate::config::{AppConfig, APP_NAME};
use crate::platform::PauseReason;
use crate::renderer::GpuContext;
use crate::shaders::ShaderEntry;
use std::sync::Arc;
use winit::dpi::LogicalSize;
use winit::event::WindowEvent;
use winit::event_loop::ActiveEventLoop;
use winit::window::{Window, WindowId};

/// Live diagnostics snapshot displayed in the Settings window.
pub struct SettingsStatus<'a> {
    pub adapter_name: &'a str,
    pub backend_name: &'a str,
    pub surface_size: (u32, u32),
    pub render_size: (u32, u32),
    pub pause_reason: PauseReason,
    pub measured_fps: f32,
    pub cpu_load_percent: Option<f32>,
    pub gpu_load_percent: Option<f32>,
    pub last_shader_error: Option<&'a str>,
}

/// Actions emitted by the Settings UI during a frame.
#[derive(Debug, Default)]
pub struct SettingsUiActions {
    pub config_changed: bool,
    pub selected_shader: Option<String>,
    pub reload_shaders: bool,
    pub open_shaders_folder: bool,
    pub toggle_autostart: Option<bool>,
}

/// On-demand GPU-rendered Settings window sharing the main `GpuContext`.
pub struct SettingsWindow {
    window: Arc<Window>,
    surface: wgpu::Surface<'static>,
    surface_config: wgpu::SurfaceConfiguration,
    surface_dirty: bool,
    egui_ctx: egui::Context,
    egui_state: egui_winit::State,
    egui_renderer: egui_wgpu::Renderer,
}

impl SettingsWindow {
    /// Creates and shows the Settings window.
    pub fn open(event_loop: &ActiveEventLoop, gpu: &Arc<GpuContext>) -> Result<Self, String> {
        let attrs = Window::default_attributes()
            .with_title(format!("{APP_NAME} Settings"))
            .with_inner_size(LogicalSize::new(560.0, 690.0))
            .with_min_inner_size(LogicalSize::new(460.0, 500.0))
            .with_resizable(true);

        let window = Arc::new(
            event_loop
                .create_window(attrs)
                .map_err(|e| format!("Failed to create settings window: {e}"))?,
        );

        let size = window.inner_size();
        let surface = gpu
            .instance
            .create_surface(window.clone())
            .map_err(|e| format!("Failed to create settings wgpu surface: {e}"))?;

        let caps = surface.get_capabilities(&gpu.adapter);
        let format = caps
            .formats
            .iter()
            .copied()
            .find(|f| f.is_srgb())
            .unwrap_or(caps.formats[0]);

        let surface_config = wgpu::SurfaceConfiguration {
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            format,
            width: size.width.max(1),
            height: size.height.max(1),
            present_mode: wgpu::PresentMode::Fifo,
            alpha_mode: caps.alpha_modes[0],
            view_formats: vec![],
            desired_maximum_frame_latency: 2,
        };
        surface.configure(&gpu.device, &surface_config);

        let egui_ctx = egui::Context::default();
        egui_ctx.set_visuals(egui::Visuals::dark());

        let egui_state = egui_winit::State::new(
            egui_ctx.clone(),
            egui::ViewportId::ROOT,
            &window,
            Some(window.scale_factor() as f32),
            None,
            None,
        );
        let egui_renderer = egui_wgpu::Renderer::new(&gpu.device, format, None, 1, false);

        Ok(Self {
            window,
            surface,
            surface_config,
            surface_dirty: false,
            egui_ctx,
            egui_state,
            egui_renderer,
        })
    }

    /// Returns the `WindowId` of this Settings window.
    pub fn id(&self) -> WindowId {
        self.window.id()
    }

    /// Returns a reference to the underlying `winit::window::Window`.
    pub fn window(&self) -> &Window {
        &self.window
    }

    /// Brings the Settings window to the foreground.
    pub fn focus(&self) {
        self.window.focus_window();
    }

    /// Requests a redraw of the Settings UI.
    pub fn request_redraw(&self) {
        self.window.request_redraw();
    }

    /// Forwards a `winit::event::WindowEvent` to `egui-winit`.
    pub fn handle_event(&mut self, event: &WindowEvent) {
        let mut resized = false;
        if let WindowEvent::Resized(new_size) = event {
            if new_size.width > 0
                && new_size.height > 0
                && (self.surface_config.width != new_size.width
                    || self.surface_config.height != new_size.height)
            {
                self.surface_config.width = new_size.width;
                self.surface_config.height = new_size.height;
                self.surface_dirty = true;
                resized = true;
            }
        }
        let response = self.egui_state.on_window_event(&self.window, event);
        if response.repaint || resized {
            self.window.request_redraw();
        }
    }

    /// Renders the Settings UI frame and returns any actions triggered by the user.
    pub fn render(
        &mut self,
        gpu: &GpuContext,
        config: &mut AppConfig,
        shaders: &[ShaderEntry],
        status: SettingsStatus<'_>,
    ) -> SettingsUiActions {
        let mut actions = SettingsUiActions::default();

        let raw_input = self.egui_state.take_egui_input(&self.window);
        let full_output = self.egui_ctx.run(raw_input, |ctx| {
            Self::build_ui(ctx, config, shaders, &status, &mut actions);
        });

        self.egui_state
            .handle_platform_output(&self.window, full_output.platform_output);

        let tris = self
            .egui_ctx
            .tessellate(full_output.shapes, full_output.pixels_per_point);

        for (id, image_delta) in &full_output.textures_delta.set {
            self.egui_renderer
                .update_texture(&gpu.device, &gpu.queue, *id, image_delta);
        }

        let screen_descriptor = egui_wgpu::ScreenDescriptor {
            size_in_pixels: [self.surface_config.width, self.surface_config.height],
            pixels_per_point: self.window.scale_factor() as f32,
        };

        if self.surface_dirty {
            if self.surface_config.width > 0 && self.surface_config.height > 0 {
                self.surface.configure(&gpu.device, &self.surface_config);
            }
            self.surface_dirty = false;
        }

        let output = match self.surface.get_current_texture() {
            Ok(frame) => frame,
            Err(wgpu::SurfaceError::Lost | wgpu::SurfaceError::Outdated) => {
                let size = self.window.inner_size();
                if size.width > 0 && size.height > 0 {
                    self.surface_config.width = size.width;
                    self.surface_config.height = size.height;
                    self.surface.configure(&gpu.device, &self.surface_config);
                }
                self.surface_dirty = false;
                return actions;
            }
            Err(err) => {
                log::warn!("Settings window surface error: {:?}", err);
                return actions;
            }
        };

        let view = output
            .texture
            .create_view(&wgpu::TextureViewDescriptor::default());

        let mut encoder = gpu
            .device
            .create_command_encoder(&wgpu::CommandEncoderDescriptor {
                label: Some("Settings UI Encoder"),
            });

        self.egui_renderer.update_buffers(
            &gpu.device,
            &gpu.queue,
            &mut encoder,
            &tris,
            &screen_descriptor,
        );

        {
            let render_pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("Settings UI Render Pass"),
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
            // `egui-wgpu` requires a `'static` render pass lifetime via `forget_lifetime()`.
            self.egui_renderer.render(
                &mut render_pass.forget_lifetime(),
                &tris,
                &screen_descriptor,
            );
        }

        gpu.queue.submit(std::iter::once(encoder.finish()));
        output.present();

        for id in &full_output.textures_delta.free {
            self.egui_renderer.free_texture(id);
        }

        actions
    }

    /// Lays out all Settings panels and controls.
    pub(crate) fn build_ui(
        ctx: &egui::Context,
        config: &mut AppConfig,
        shaders: &[ShaderEntry],
        status: &SettingsStatus<'_>,
        actions: &mut SettingsUiActions,
    ) {
        egui::CentralPanel::default().show(ctx, |ui| {
            egui::ScrollArea::vertical()
                .id_salt("settings_panel_scroll")
                .show(ui, |ui| {
                    // Header + Live GPU Status
                    ui.horizontal(|ui| {
                ui.heading(format!("{APP_NAME} — 4K GPU Live Wallpaper"));
                ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                    let btn_label = if config.manual_pause {
                        "Resume"
                    } else {
                        "Pause"
                    };
                    if ui.button(btn_label).clicked() {
                        config.manual_pause = !config.manual_pause;
                        actions.config_changed = true;
                    }
                });
            });

            ui.add_space(4.0);
            egui::Frame::group(ui.style()).show(ui, |ui| {
                ui.set_width(ui.available_width());
                ui.horizontal_wrapped(|ui| {
                    let status_color = if status.pause_reason.is_paused() {
                        egui::Color32::from_rgb(245, 185, 75)
                    } else {
                        egui::Color32::from_rgb(90, 225, 145)
                    };
                    ui.colored_label(status_color, format!("● {}", status.pause_reason.label()));
                    ui.separator();
                    ui.label(format!(
                        "Display: {}x{} (Render: {}x{})",
                        status.surface_size.0,
                        status.surface_size.1,
                        status.render_size.0,
                        status.render_size.1
                    ));
                });
                ui.small(format!(
                    "GPU: {} ({})",
                    status.adapter_name, status.backend_name
                ));
                let fps_text = if status.pause_reason.is_paused() || status.measured_fps <= 0.1 {
                    "--".to_string()
                } else {
                    format!("{:.0}", status.measured_fps)
                };
                let gpu_text = status
                    .gpu_load_percent
                    .map(|g| format!("{g:.0}%"))
                    .unwrap_or_else(|| "--".to_string());
                let cpu_text = status
                    .cpu_load_percent
                    .map(|c| format!("{c:.0}%"))
                    .unwrap_or_else(|| "--".to_string());
                ui.small(format!(
                    "Live Load: {fps_text} FPS | GPU: {gpu_text} | CPU: {cpu_text}"
                ));
            });

            // Show shader compilation error banner if a custom shader failed to compile.
            if let Some(err) = status.last_shader_error {
                ui.add_space(6.0);
                egui::Frame::group(ui.style())
                    .fill(egui::Color32::from_rgb(65, 22, 24))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.colored_label(
                            egui::Color32::from_rgb(255, 120, 120),
                            "Shader Compile Error (previous working shader remains active):",
                        );
                        egui::ScrollArea::vertical()
                            .max_height(72.0)
                            .show(ui, |ui| {
                                ui.monospace(err);
                            });
                    });
            }

            ui.add_space(10.0);

            // Shader Gallery Section
            ui.horizontal(|ui| {
                ui.strong("Shaders");
                ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                    if ui.button("Open Shaders Folder").clicked() {
                        actions.open_shaders_folder = true;
                    }
                    if ui.button("Rescan / Reload").clicked() {
                        actions.reload_shaders = true;
                    }
                });
            });
            ui.add_space(4.0);

            egui::ScrollArea::vertical()
                .id_salt("shader_list_scroll")
                .max_height(215.0)
                .show(ui, |ui| {
                    for shader in shaders {
                        let is_selected = shader.id == config.active_shader;
                        let frame_fill = if is_selected {
                            egui::Color32::from_rgb(32, 54, 78)
                        } else {
                            egui::Color32::from_rgb(26, 28, 34)
                        };

                        let resp = egui::Frame::group(ui.style())
                            .fill(frame_fill)
                            .show(ui, |ui| {
                                ui.set_width(ui.available_width());
                                ui.horizontal(|ui| {
                                    let badge = if shader.is_custom() {
                                        "[Custom]"
                                    } else {
                                        "[Built-in]"
                                    };
                                    if ui
                                        .selectable_label(
                                            is_selected,
                                            egui::RichText::new(&shader.name).strong(),
                                        )
                                        .clicked()
                                    {
                                        actions.selected_shader = Some(shader.id.clone());
                                    }
                                    ui.weak(badge);
                                });
                                ui.small(&shader.description);
                            });

                        if resp.response.interact(egui::Sense::click()).clicked() {
                            actions.selected_shader = Some(shader.id.clone());
                        }
                        ui.add_space(3.0);
                    }
                });

            ui.add_space(10.0);
            ui.separator();
            ui.add_space(6.0);

            // Performance & 4K Scaling Section
            ui.strong("Performance & 4K GPU Scaling");
            ui.add_space(4.0);

            ui.horizontal(|ui| {
                ui.label("FPS Limit:");
                for &(fps, label) in &[(30, "30"), (60, "60"), (120, "120"), (0, "VSync / Max")] {
                    if ui
                        .selectable_label(config.fps_limit == fps, label)
                        .clicked()
                    {
                        config.fps_limit = fps;
                        actions.config_changed = true;
                    }
                }
            });

            ui.horizontal(|ui| {
                ui.label("Render Scale:");
                for &(scale, label) in &[(0.50, "50%"), (0.75, "75%"), (1.00, "100% (Native 4K)")] {
                    let selected = (config.render_scale - scale).abs() < 0.01;
                    if ui.selectable_label(selected, label).clicked() {
                        config.render_scale = scale;
                        actions.config_changed = true;
                    }
                }
            });

            ui.horizontal(|ui| {
                ui.label("Animation Speed:");
                if ui
                    .add(egui::Slider::new(&mut config.speed, 0.1..=3.0).suffix("x"))
                    .changed()
                {
                    actions.config_changed = true;
                }
            });

            if ui
                .checkbox(
                    &mut config.show_fps,
                    "Show FPS / GPU overlay on wallpaper",
                )
                .changed()
            {
                actions.config_changed = true;
            }

            ui.add_space(8.0);
            ui.separator();
            ui.add_space(6.0);

            // Smart Pause & System Section
            ui.strong("Smart Pause & System");
            ui.add_space(4.0);

            if ui
                .checkbox(
                    &mut config.pause_on_fullscreen,
                    "Pause when a fullscreen or maximized window covers the desktop",
                )
                .changed()
            {
                actions.config_changed = true;
            }
            if ui
                .checkbox(
                    &mut config.pause_on_battery,
                    "Pause automatically when running on battery power",
                )
                .changed()
            {
                actions.config_changed = true;
            }
            if ui
                .checkbox(
                    &mut config.pause_on_lock,
                    "Pause when the screen is locked",
                )
                .changed()
            {
                actions.config_changed = true;
            }
            if ui
                .checkbox(
                    &mut config.pause_on_high_load,
                    "Pause automatically when GPU/CPU load is high or FPS drops",
                )
                .changed()
            {
                actions.config_changed = true;
            }
            if config.pause_on_high_load {
                ui.indent("high_load_thresholds", |ui| {
                    ui.horizontal(|ui| {
                        ui.label("Max GPU Load:");
                        let mut gpu_limit = config.max_gpu_load_percent as u32;
                        if ui
                            .add(egui::Slider::new(&mut gpu_limit, 40..=98).suffix("%"))
                            .changed()
                        {
                            config.max_gpu_load_percent = gpu_limit as u8;
                            actions.config_changed = true;
                        }
                    });
                    ui.horizontal(|ui| {
                        ui.label("GPU Resume Load:");
                        let max_resume = config.max_gpu_load_percent.saturating_sub(5).max(20) as u32;
                        let mut gpu_resume = (config.gpu_resume_load_percent as u32).clamp(20, max_resume);
                        if ui
                            .add(egui::Slider::new(&mut gpu_resume, 20..=max_resume).suffix("%"))
                            .changed()
                        {
                            config.gpu_resume_load_percent = gpu_resume as u8;
                            actions.config_changed = true;
                        }
                    });
                    ui.horizontal(|ui| {
                        ui.label("Max CPU Load:");
                        let mut cpu_limit = config.max_cpu_load_percent as u32;
                        if ui
                            .add(egui::Slider::new(&mut cpu_limit, 50..=95).suffix("%"))
                            .changed()
                        {
                            config.max_cpu_load_percent = cpu_limit as u8;
                            actions.config_changed = true;
                        }
                    });
                    ui.horizontal(|ui| {
                        ui.label("Min FPS Threshold:");
                        if ui
                            .add(egui::Slider::new(&mut config.min_fps_threshold, 8..=30).suffix(" FPS"))
                            .changed()
                        {
                            actions.config_changed = true;
                        }
                    });
                });
            }
            let autostart_label = if cfg!(target_os = "windows") {
                "Start with Windows"
            } else {
                "Start on Login"
            };
            if ui
                .checkbox(&mut config.start_with_os, autostart_label)
                .changed()
            {
                actions.toggle_autostart = Some(config.start_with_os);
                actions.config_changed = true;
            }
                });
        });
    }
}
