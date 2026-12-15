//! Cross-platform abstraction layer for desktop wallpaper hosting,
//! input/cursor queries, Smart Pause detection, and OS login autostart.
//!
//! Windows 11 is implemented in `windows.rs`. A Linux implementation
//! (`linux.rs`) can be added behind the exact same `PlatformHost` trait
//! using Wayland `wlr-layer-shell` or X11 `_NET_WM_WINDOW_TYPE_DESKTOP`.

use std::path::Path;
use winit::window::Window;

#[cfg(target_os = "windows")]
mod windows;

#[cfg(target_os = "linux")]
mod linux;

/// Physical pixel rectangle of the primary display.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MonitorRect {
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
}

/// Configuration flags governing Smart Pause checks.
#[derive(Debug, Clone, Copy)]
pub struct PausePolicy {
    pub pause_on_fullscreen: bool,
    pub pause_on_battery: bool,
    pub pause_on_lock: bool,
}

/// Reason why the wallpaper renderer is currently paused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PauseReason {
    /// Rendering is active.
    Active,
    /// User manually paused rendering from the tray or settings UI.
    Manual,
    /// A fullscreen or maximized window is covering the primary display.
    FullscreenOrMaximized,
    /// The system is running on battery power.
    OnBattery,
    /// The desktop session is locked or switched away from the default desktop.
    SessionLocked,
    /// System GPU utilization is sustained above the configured threshold.
    HighGpuLoad,
    /// System CPU load is sustained above the configured threshold.
    HighCpuLoad,
    /// Wallpaper GPU frame rate dropped below the minimum threshold.
    LowGpuFps,
}

impl PauseReason {
    /// Returns `true` when rendering should be halted to save GPU/CPU power.
    pub fn is_paused(self) -> bool {
        !matches!(self, PauseReason::Active)
    }

    /// Human-readable status text shown in the Settings UI.
    pub fn label(self) -> &'static str {
        match self {
            PauseReason::Active => "Running",
            PauseReason::Manual => "Paused (Manual)",
            PauseReason::FullscreenOrMaximized => "Paused (Fullscreen / Maximized Window)",
            PauseReason::OnBattery => "Paused (Battery Power)",
            PauseReason::SessionLocked => "Paused (Screen Locked)",
            PauseReason::HighGpuLoad => "Paused (High GPU Load)",
            PauseReason::HighCpuLoad => "Paused (High CPU Load)",
            PauseReason::LowGpuFps => "Paused (Low GPU FPS)",
        }
    }
}

/// Platform-specific desktop integration interface.
pub trait PlatformHost {
    /// Attaches the borderless wallpaper window behind the desktop icons on the primary monitor.
    fn attach_wallpaper_window(&self, window: &Window) -> Result<(), String>;

    /// Keeps the wallpaper window stacked behind desktop icons (e.g., X11 `nemo-desktop`).
    fn maintain_wallpaper_layer(&self, _window: &Window) {}

    /// Returns the physical pixel bounds of the primary monitor.
    fn primary_monitor_rect(&self) -> MonitorRect;

    /// Returns the current global cursor position in physical pixels relative to the primary monitor.
    fn cursor_position(&self) -> (f32, f32);

    /// Evaluates Smart Pause rules and returns whether rendering should be paused.
    /// `ignored_windows` contains handles of our own windows (wallpaper + settings) so we never
    /// pause because of ourselves.
    fn evaluate_pause_state(
        &self,
        policy: PausePolicy,
        ignored_windows: &[&Window],
    ) -> PauseReason;

    /// Enables or disables launching the application automatically at OS login.
    fn set_autostart(&self, enabled: bool) -> Result<(), String>;

    /// Checks whether OS login autostart is currently enabled.
    fn is_autostart_enabled(&self) -> bool;

    /// Opens the given directory in the OS file manager (Explorer on Windows, xdg-open on Linux).
    fn open_directory(&self, path: &Path);

    /// Samples aggregate OS CPU utilization `[0.0..100.0]` since the previous call.
    fn sample_cpu_load_percent(&self) -> Option<f32> {
        None
    }

    /// Samples aggregate OS GPU utilization `[0.0..100.0]`.
    fn sample_gpu_load_percent(&self) -> Option<f32> {
        None
    }
}

/// Creates the platform-specific host implementation for the current operating system.
pub fn create_platform_host() -> Box<dyn PlatformHost> {
    #[cfg(target_os = "windows")]
    {
        Box::new(windows::WindowsPlatformHost::new())
    }

    #[cfg(target_os = "linux")]
    {
        Box::new(linux::LinuxPlatformHost::new())
    }
}
