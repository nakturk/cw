//! Linux platform host stub for future Wayland (`wlr-layer-shell`) and X11 support.
//!
//! Implementing this module alongside `wgpu`'s Vulkan backend enables full native
//! Linux support without touching the GPU renderer, shader compiler, or UI layers.

use crate::platform::{MonitorRect, PausePolicy, PauseReason, PlatformHost};
use std::path::Path;
use winit::window::Window;

/// Linux implementation placeholder of `PlatformHost`.
pub struct LinuxPlatformHost;

impl LinuxPlatformHost {
    pub fn new() -> Self {
        Self
    }
}

impl PlatformHost for LinuxPlatformHost {
    fn attach_wallpaper_window(&self, _window: &Window) -> Result<(), String> {
        // TODO(linux): Use `wlr-layer-shell` (Background layer) on Wayland
        // or `_NET_WM_WINDOW_TYPE_DESKTOP` / root window on X11.
        Ok(())
    }

    fn primary_monitor_rect(&self) -> MonitorRect {
        MonitorRect {
            x: 0,
            y: 0,
            width: 1920,
            height: 1080,
        }
    }

    fn cursor_position(&self) -> (f32, f32) {
        (0.0, 0.0)
    }

    fn evaluate_pause_state(
        &self,
        _policy: PausePolicy,
        _ignored_windows: &[&Window],
    ) -> PauseReason {
        PauseReason::Active
    }

    fn set_autostart(&self, _enabled: bool) -> Result<(), String> {
        // TODO(linux): Write/remove `~/.config/autostart/chromawall.desktop`.
        Ok(())
    }

    fn is_autostart_enabled(&self) -> bool {
        false
    }

    fn open_directory(&self, path: &Path) {
        let _ = std::process::Command::new("xdg-open").arg(path).spawn();
    }
}
