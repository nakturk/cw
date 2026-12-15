//! ChromaWall — 4K GPU-accelerated procedural shader live wallpaper for Windows 11.
//!
//! Architecture highlights:
//! - Pure GPU rendering via `wgpu` (DirectX 12 on Windows 11, Vulkan-ready for Linux).
//! - Event-driven `ControlFlow::WaitUntil` pacing (never busy-spins CPU).
//! - Smart Pause halts GPU/CPU work to ~0% when covered by fullscreen/maximized apps,
//!   on battery, or when the session is locked.
//! - On-demand `egui` Settings window (0 UI overhead when closed).
//! - Event-driven `notify` file watcher for zero-overhead custom WGSL/GLSL hot-reload.

#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod config;
mod performance;
mod platform;
mod renderer;
#[cfg(test)]
mod screenshots;
mod shaders;
mod ui;

use crate::config::{AppConfig, AppPaths, APP_NAME};
use crate::performance::{PerformanceGuard, PerformancePolicy, ThrottleReason};
use crate::platform::{create_platform_host, MonitorRect, PausePolicy, PauseReason, PlatformHost};
use crate::renderer::shader::ShaderUniforms;
use crate::renderer::{FpsOverlayData, GpuContext, WallpaperRenderer};
use crate::shaders::{discover_shaders, ShaderEntry};
use crate::ui::settings::{SettingsStatus, SettingsWindow};
use crate::ui::tray::{TrayAction, TrayController};
use notify::{Event, RecommendedWatcher, RecursiveMode, Watcher};
use std::sync::mpsc::{self, Receiver};
use std::sync::Arc;
use std::time::{Duration, Instant};
use winit::application::ApplicationHandler;
use winit::dpi::{PhysicalPosition, PhysicalSize};
use winit::event::WindowEvent;
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoop};
use winit::window::{Window, WindowId};

/// Interval between Smart Pause and display geometry checks.
const SMART_PAUSE_CHECK_INTERVAL: Duration = Duration::from_millis(400);
/// Wake interval when rendering is paused (keeps tray responsive at ~0% CPU).
const PAUSED_POLL_INTERVAL: Duration = Duration::from_millis(120);
/// Debounce delay after a filesystem event in the custom shaders folder.
const HOT_RELOAD_DEBOUNCE: Duration = Duration::from_millis(150);

/// Main application state driven by the `winit` event loop.
struct ChromaWallApp {
    paths: AppPaths,
    config: AppConfig,
    platform: Box<dyn PlatformHost>,
    shaders: Vec<ShaderEntry>,

    // Wallpaper window & GPU rendering state (initialized in `resumed`)
    wallpaper_window: Option<Arc<Window>>,
    gpu: Option<Arc<GpuContext>>,
    renderer: Option<WallpaperRenderer>,
    tray: Option<TrayController>,
    settings_window: Option<SettingsWindow>,

    // Hot-reload watcher for custom shaders directory
    _watcher: Option<RecommendedWatcher>,
    fs_rx: Option<Receiver<notify::Result<Event>>>,
    pending_reload_at: Option<Instant>,

    // Runtime timing & status
    monitor_rect: MonitorRect,
    pause_reason: PauseReason,
    perf_guard: PerformanceGuard,
    last_pause_check: Instant,
    last_frame_time: Instant,
    elapsed_shader_time: f32,
    frame_count: u64,
    last_shader_error: Option<String>,
}

impl ChromaWallApp {
    /// Initializes configuration, platform host, shader catalog, and file watcher.
    fn new() -> Self {
        let paths = AppPaths::resolve();
        let mut config = AppConfig::load(&paths.config_file);
        let platform = create_platform_host();

        // Sync config autostart flag with the actual OS registry state.
        config.start_with_os = platform.is_autostart_enabled();
        let shaders = discover_shaders(&paths.shaders_dir);
        let monitor_rect = platform.primary_monitor_rect();

        // Set up event-driven file watcher for hot-reloading custom shaders.
        let (fs_tx, fs_rx) = mpsc::channel();
        let watcher = notify::recommended_watcher(move |res| {
            let _ = fs_tx.send(res);
        })
        .and_then(|mut w| {
            w.watch(&paths.shaders_dir, RecursiveMode::NonRecursive)?;
            Ok(w)
        });

        let (watcher_opt, fs_rx_opt) = match watcher {
            Ok(w) => (Some(w), Some(fs_rx)),
            Err(err) => {
                log::warn!("Failed to start shader hot-reload watcher: {}", err);
                (None, None)
            }
        };

        let now = Instant::now();
        Self {
            paths,
            config,
            platform,
            shaders,
            wallpaper_window: None,
            gpu: None,
            renderer: None,
            tray: None,
            settings_window: None,
            _watcher: watcher_opt,
            fs_rx: fs_rx_opt,
            pending_reload_at: None,
            monitor_rect,
            pause_reason: PauseReason::Active,
            perf_guard: PerformanceGuard::new(now),
            last_pause_check: now - SMART_PAUSE_CHECK_INTERVAL,
            last_frame_time: now,
            elapsed_shader_time: 0.0,
            frame_count: 0,
            last_shader_error: None,
        }
    }

    /// Loads and activates the shader matching `shader_id` (falling back to the first built-in).
    fn activate_shader(&mut self, shader_id: &str) {
        let entry = self
            .shaders
            .iter()
            .find(|s| s.id == shader_id)
            .or_else(|| self.shaders.first())
            .cloned();

        let Some(entry) = entry else {
            return;
        };

        let (Some(gpu), Some(renderer)) = (&self.gpu, &mut self.renderer) else {
            return;
        };

        match entry.load_source() {
            Ok((source, lang)) => match renderer.load_shader(&gpu.device, &source, lang) {
                Ok(()) => {
                    log::info!("Activated shader: {} ({})", entry.name, entry.id);
                    self.config.active_shader = entry.id;
                    self.last_shader_error = None;
                    self.perf_guard.reset(Instant::now());
                    let _ = self.config.save(&self.paths.config_file);
                    self.refresh_tray_menu();
                }
                Err(err) => {
                    log::error!("Failed to compile shader '{}': {}", entry.id, err);
                    self.last_shader_error = Some(err);
                }
            },
            Err(err) => {
                log::error!("Failed to load shader '{}': {}", entry.id, err);
                self.last_shader_error = Some(err);
            }
        }
    }

    /// Rescans the custom shaders directory, updates the tray menu, and reloads the active shader.
    fn rescan_and_reload_shaders(&mut self) {
        self.shaders = discover_shaders(&self.paths.shaders_dir);
        let active_id = self.config.active_shader.clone();
        self.activate_shader(&active_id);
        self.refresh_tray_menu();
        if let Some(settings) = &self.settings_window {
            settings.request_redraw();
        }
    }

    /// Synchronizes the system tray menu with the current shader catalog and pause state.
    fn refresh_tray_menu(&mut self) {
        if let Some(tray) = &mut self.tray {
            tray.update_menu(
                &self.shaders,
                &self.config.active_shader,
                self.config.manual_pause,
            );
        }
    }

    /// Evaluates manual pause, OS Smart Pause, and GPU/CPU performance guard policies.
    fn update_pause_state(&mut self) {
        let now = Instant::now();
        let new_reason = if self.config.manual_pause {
            if self.settings_window.is_some() {
                let cpu_load = self.platform.sample_cpu_load_percent();
                let gpu_load = self.platform.sample_gpu_load_percent();
                self.perf_guard.record_system_load(cpu_load, gpu_load);
            }
            PauseReason::Manual
        } else {
            let mut ignored: Vec<&Window> = Vec::with_capacity(2);
            if let Some(w) = &self.wallpaper_window {
                ignored.push(w.as_ref());
            }
            if let Some(s) = &self.settings_window {
                ignored.push(s.window());
            }
            let os_reason = self.platform.evaluate_pause_state(
                PausePolicy {
                    pause_on_fullscreen: self.config.pause_on_fullscreen,
                    pause_on_battery: self.config.pause_on_battery,
                    pause_on_lock: self.config.pause_on_lock,
                },
                &ignored,
            );
            if os_reason.is_paused() {
                if self.settings_window.is_some() {
                    let cpu_load = self.platform.sample_cpu_load_percent();
                    let gpu_load = self.platform.sample_gpu_load_percent();
                    self.perf_guard.record_system_load(cpu_load, gpu_load);
                }
                os_reason
            } else {
                let (cpu_load, gpu_load) =
                    if self.config.pause_on_high_load || self.settings_window.is_some() || self.config.show_fps {
                        (
                            self.platform.sample_cpu_load_percent(),
                            self.platform.sample_gpu_load_percent(),
                        )
                    } else {
                        (None, None)
                    };
                let is_rendering_active = self.pause_reason == PauseReason::Active;
                let min_fps = if self.config.fps_limit > 0 {
                    (self.config.min_fps_threshold as f32).min(self.config.fps_limit as f32 * 0.75)
                } else {
                    self.config.min_fps_threshold as f32
                };
                match self.perf_guard.evaluate(
                    PerformancePolicy {
                        enabled: self.config.pause_on_high_load,
                        max_cpu_percent: self.config.max_cpu_load_percent as f32,
                        max_gpu_percent: self.config.max_gpu_load_percent as f32,
                        gpu_resume_percent: self.config.gpu_resume_load_percent as f32,
                        min_fps,
                    },
                    cpu_load,
                    gpu_load,
                    is_rendering_active,
                    now,
                ) {
                    Some(ThrottleReason::GpuLoad) => PauseReason::HighGpuLoad,
                    Some(ThrottleReason::CpuLoad) => PauseReason::HighCpuLoad,
                    Some(ThrottleReason::LowFps) => PauseReason::LowGpuFps,
                    None => PauseReason::Active,
                }
            }
        };

        if new_reason != self.pause_reason {
            log::info!("Wallpaper state changed: {:?}", new_reason);
            self.pause_reason = new_reason;
            // Reset frame timestamp when resuming so `delta_time` doesn't jump.
            if !new_reason.is_paused() {
                self.last_frame_time = Instant::now();
            }
            if let Some(settings) = &self.settings_window {
                settings.request_redraw();
            }
        }
    }

    /// Checks whether the primary monitor resolution changed and updates the swapchain.
    fn check_monitor_resize(&mut self) {
        let current = self.platform.primary_monitor_rect();
        if current != self.monitor_rect {
            self.monitor_rect = current;
            if let Some(w) = &self.wallpaper_window {
                let _ = self.platform.attach_wallpaper_window(w);
                self.platform.maintain_wallpaper_layer(w);
            }
            if let (Some(gpu), Some(renderer)) = (&self.gpu, &mut self.renderer) {
                renderer.resize(&gpu.device, current.width, current.height);
            }
        }
    }

    /// Drains non-blocking file watcher events and triggers debounced hot-reload.
    fn poll_hot_reload(&mut self, now: Instant) {
        let mut saw_event = false;
        if let Some(rx) = &self.fs_rx {
            while let Ok(ev) = rx.try_recv() {
                if ev.is_ok() {
                    saw_event = true;
                }
            }
        }
        if saw_event {
            self.pending_reload_at = Some(now + HOT_RELOAD_DEBOUNCE);
        }
        if let Some(reload_at) = self.pending_reload_at {
            if now >= reload_at {
                self.pending_reload_at = None;
                log::info!("Custom shaders directory changed; hot-reloading...");
                self.rescan_and_reload_shaders();
            }
        }
    }

    /// Processes system tray clicks and context menu actions.
    fn poll_tray_actions(&mut self, event_loop: &ActiveEventLoop) {
        let actions = match &self.tray {
            Some(tray) => tray.poll_actions(),
            None => return,
        };

        for action in actions {
            match action {
                TrayAction::OpenSettings => {
                    if let Some(settings) = &self.settings_window {
                        settings.focus();
                    } else if let Some(gpu) = &self.gpu {
                        match SettingsWindow::open(event_loop, gpu) {
                            Ok(win) => {
                                win.request_redraw();
                                self.settings_window = Some(win);
                            }
                            Err(err) => log::error!("Failed to open Settings window: {}", err),
                        }
                    }
                }
                TrayAction::TogglePause => {
                    self.config.manual_pause = !self.config.manual_pause;
                    self.perf_guard.reset(Instant::now());
                    let _ = self.config.save(&self.paths.config_file);
                    self.update_pause_state();
                    self.refresh_tray_menu();
                }
                TrayAction::SelectShader(shader_id) => {
                    self.activate_shader(&shader_id);
                }
                TrayAction::OpenShadersFolder => {
                    self.platform.open_directory(&self.paths.shaders_dir);
                }
                TrayAction::Quit => {
                    log::info!("Quit requested from system tray.");
                    event_loop.exit();
                }
            }
        }
    }

    /// Renders a single wallpaper frame with updated uniforms.
    fn render_wallpaper_frame(&mut self, now: Instant) {
        let (Some(gpu), Some(renderer)) = (&self.gpu, &mut self.renderer) else {
            return;
        };

        let raw_dt = now.duration_since(self.last_frame_time).as_secs_f32();
        // Clamp delta time to avoid large jumps after sleep or pause.
        let dt = raw_dt.clamp(0.0, 0.1) * self.config.speed;
        self.last_frame_time = now;
        self.elapsed_shader_time += dt;
        self.frame_count = self.frame_count.wrapping_add(1);

        let (surf_w, surf_h) = renderer.surface_size();
        let (rend_w, rend_h) = renderer.render_size();
        let (cx, cy) = self.platform.cursor_position();

        // Convert top-left Win32 cursor coordinates to Shadertoy bottom-left origin.
        let norm_x = (cx / surf_w.max(1) as f32).clamp(0.0, 1.0);
        let norm_y = (1.0 - cy / surf_h.max(1) as f32).clamp(0.0, 1.0);

        let uniforms = ShaderUniforms {
            resolution: [
                rend_w as f32,
                rend_h as f32,
                rend_w as f32 / rend_h.max(1) as f32,
                self.config.render_scale,
            ],
            time: [
                self.elapsed_shader_time,
                dt,
                self.frame_count as f32,
                self.config.speed,
            ],
            mouse: [
                norm_x * rend_w as f32,
                norm_y * rend_h as f32,
                norm_x,
                norm_y,
            ],
        };

        let fps_overlay = self.config.show_fps.then(|| FpsOverlayData {
            fps: self.perf_guard.measured_fps(),
            gpu_load_percent: self.perf_guard.last_gpu_load(),
        });

        let render_start = Instant::now();
        match renderer.render(&gpu.device, &gpu.queue, uniforms, fps_overlay) {
            Ok(()) => {
                let render_ms = render_start.elapsed().as_secs_f32() * 1000.0;
                self.perf_guard.record_frame(render_ms, raw_dt, now);
            }
            Err(wgpu::SurfaceError::Lost | wgpu::SurfaceError::Outdated) => {
                if let Some(size) = self.wallpaper_window.as_ref().map(|w| w.inner_size()) {
                    if size.width > 0 && size.height > 0 {
                        log::debug!(
                            "Wallpaper surface lost/outdated; reconfiguring to {}x{}",
                            size.width,
                            size.height
                        );
                        renderer.reconfigure(&gpu.device, size.width, size.height);
                    }
                }
            }
            Err(wgpu::SurfaceError::Timeout) => {
                log::debug!("Wallpaper surface timed out; skipping frame.");
            }
            Err(err) => {
                log::warn!("Wallpaper render error: {:?}", err);
            }
        }
    }

    /// Computes the target interval between frames based on `config.fps_limit`.
    fn frame_interval(&self) -> Duration {
        if self.config.fps_limit == 0 {
            // Uncapped / VSync mode: schedule immediately; PresentMode::Fifo paces to display refresh.
            Duration::from_millis(1)
        } else {
            Duration::from_secs_f64(1.0 / (self.config.fps_limit as f64))
        }
    }
}

impl ApplicationHandler for ChromaWallApp {
    fn resumed(&mut self, event_loop: &ActiveEventLoop) {
        if self.wallpaper_window.is_some() {
            return;
        }

        self.monitor_rect = self.platform.primary_monitor_rect();

        // Create the borderless wallpaper window sized to the primary monitor's physical pixels.
        // On Linux, start hidden so `_NET_WM_WINDOW_TYPE_DESKTOP` is applied before mapping.
        let mut attrs = Window::default_attributes()
            .with_title(format!("{APP_NAME} Wallpaper"))
            .with_decorations(false)
            .with_resizable(false)
            .with_position(PhysicalPosition::new(
                self.monitor_rect.x,
                self.monitor_rect.y,
            ))
            .with_inner_size(PhysicalSize::new(
                self.monitor_rect.width,
                self.monitor_rect.height,
            ));

        #[cfg(target_os = "linux")]
        {
            attrs = attrs.with_visible(false).with_active(false);
        }

        let window = match event_loop.create_window(attrs) {
            Ok(w) => Arc::new(w),
            Err(err) => {
                log::error!("Failed to create wallpaper window: {}", err);
                event_loop.exit();
                return;
            }
        };

        // Attach the window behind the desktop icons.
        if let Err(err) = self.platform.attach_wallpaper_window(&window) {
            log::error!("Desktop attachment warning: {}", err);
        }

        #[cfg(target_os = "linux")]
        {
            window.set_visible(true);
            self.platform.maintain_wallpaper_layer(&window);
        }

        let inner_size = window.inner_size();
        let init_width = if inner_size.width > 0 {
            inner_size.width
        } else {
            self.monitor_rect.width
        };
        let init_height = if inner_size.height > 0 {
            inner_size.height
        } else {
            self.monitor_rect.height
        };

        // Initialize wgpu renderer & shared GPU context.
        match WallpaperRenderer::new(
            window.clone(),
            init_width,
            init_height,
            self.config.render_scale,
        ) {
            Ok((renderer, gpu)) => {
                self.renderer = Some(renderer);
                self.gpu = Some(gpu);
            }
            Err(err) => {
                log::error!("Failed to initialize GPU renderer: {}", err);
                event_loop.exit();
                return;
            }
        }

        self.wallpaper_window = Some(window);

        // Initialize the system tray icon and context menu.
        match TrayController::new(
            &self.shaders,
            &self.config.active_shader,
            self.config.manual_pause,
        ) {
            Ok(tray) => self.tray = Some(tray),
            Err(err) => log::error!("Failed to create tray icon: {}", err),
        }

        // Compile and activate the saved (or default) shader.
        let initial_shader = self.config.active_shader.clone();
        self.activate_shader(&initial_shader);
        self.update_pause_state();
        self.last_frame_time = Instant::now();
    }

    fn window_event(
        &mut self,
        event_loop: &ActiveEventLoop,
        window_id: WindowId,
        event: WindowEvent,
    ) {
        // Route events belonging to the optional Settings window.
        let is_settings = self
            .settings_window
            .as_ref()
            .is_some_and(|s| s.id() == window_id);

        if is_settings {
            if matches!(event, WindowEvent::CloseRequested) {
                // Destroy the Settings window completely to return UI overhead to 0.
                self.settings_window = None;
                return;
            }

            if let WindowEvent::RedrawRequested = event {
                let mut ui_actions = None;
                if let (Some(settings), Some(gpu), Some(renderer)) = (
                    self.settings_window.as_mut(),
                    self.gpu.as_ref(),
                    self.renderer.as_ref(),
                ) {
                    let status = SettingsStatus {
                        adapter_name: &gpu.adapter_name,
                        backend_name: &gpu.backend_name,
                        surface_size: renderer.surface_size(),
                        render_size: renderer.render_size(),
                        pause_reason: self.pause_reason,
                        measured_fps: self.perf_guard.measured_fps(),
                        cpu_load_percent: self.perf_guard.last_cpu_load(),
                        gpu_load_percent: self.perf_guard.last_gpu_load(),
                        last_shader_error: self.last_shader_error.as_deref(),
                    };
                    ui_actions = Some(settings.render(
                        gpu,
                        &mut self.config,
                        &self.shaders,
                        status,
                    ));
                }

                if let Some(actions) = ui_actions {
                    if let Some(shader_id) = actions.selected_shader {
                        self.activate_shader(&shader_id);
                    }
                    if actions.reload_shaders {
                        self.rescan_and_reload_shaders();
                    }
                    if actions.open_shaders_folder {
                        self.platform.open_directory(&self.paths.shaders_dir);
                    }
                    if let Some(enable_autostart) = actions.toggle_autostart {
                        if let Err(err) = self.platform.set_autostart(enable_autostart) {
                            log::error!("Failed to update Windows autostart: {}", err);
                            self.config.start_with_os = self.platform.is_autostart_enabled();
                        }
                    }
                    if actions.config_changed {
                        self.config.sanitize();
                        self.perf_guard.reset(Instant::now());
                        if let (Some(gpu), Some(renderer)) = (&self.gpu, &mut self.renderer) {
                            renderer.set_render_scale(&gpu.device, self.config.render_scale);
                        }
                        self.update_pause_state();
                        self.refresh_tray_menu();
                        let _ = self.config.save(&self.paths.config_file);
                    }
                }
                return;
            }

            if let Some(settings) = self.settings_window.as_mut() {
                settings.handle_event(&event);
            }
            return;
        }

        // Route events belonging to the wallpaper window.
        let is_wallpaper = self
            .wallpaper_window
            .as_ref()
            .is_some_and(|w| w.id() == window_id);

        if is_wallpaper {
            match event {
                WindowEvent::CloseRequested => event_loop.exit(),
                WindowEvent::Resized(new_size) => {
                    if let (Some(gpu), Some(renderer)) = (&self.gpu, &mut self.renderer) {
                        renderer.resize(&gpu.device, new_size.width, new_size.height);
                    }
                }
                WindowEvent::Focused(true) => {
                    if let Some(w) = &self.wallpaper_window {
                        self.platform.maintain_wallpaper_layer(w);
                    }
                }
                WindowEvent::RedrawRequested => {
                    if !self.pause_reason.is_paused() {
                        self.render_wallpaper_frame(Instant::now());
                    }
                }
                _ => {}
            }
        }
    }

    fn about_to_wait(&mut self, event_loop: &ActiveEventLoop) {
        let now = Instant::now();

        // Poll tray events & hot-reload watcher (both non-blocking, negligible CPU).
        self.poll_tray_actions(event_loop);
        self.poll_hot_reload(now);

        // Periodically evaluate Smart Pause and display resolution changes.
        if now.duration_since(self.last_pause_check) >= SMART_PAUSE_CHECK_INTERVAL {
            self.last_pause_check = now;
            self.check_monitor_resize();
            self.update_pause_state();
            if let Some(w) = &self.wallpaper_window {
                self.platform.maintain_wallpaper_layer(w);
            }
            if let Some(settings) = &self.settings_window {
                settings.request_redraw();
            }
        }

        if self.pause_reason.is_paused() {
            // Sleep while paused so CPU & GPU usage stay at ~0%.
            event_loop.set_control_flow(ControlFlow::WaitUntil(now + PAUSED_POLL_INTERVAL));
            return;
        }

        // Pace wallpaper frames cleanly using WaitUntil (never busy-spins CPU).
        let interval = self.frame_interval();
        let next_frame = self.last_frame_time + interval;
        if now >= next_frame {
            if let Some(window) = &self.wallpaper_window {
                window.request_redraw();
            }
            event_loop.set_control_flow(ControlFlow::WaitUntil(now + interval));
        } else {
            event_loop.set_control_flow(ControlFlow::WaitUntil(next_frame));
        }
    }
}

fn main() {
    env_logger::Builder::from_env(
        env_logger::Env::default().default_filter_or("info,wgpu_hal::vulkan::conv=error"),
    )
    .init();
    log::info!("Starting {APP_NAME}...");

    let event_loop = EventLoop::new().expect("Failed to create winit event loop");
    let mut app = ChromaWallApp::new();
    if let Err(err) = event_loop.run_app(&mut app) {
        log::error!("Event loop terminated with error: {}", err);
    }
}
