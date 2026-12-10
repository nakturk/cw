//! Linux platform host implementation (Wayland & X11 ready).
//!
//! Already implemented natively for Linux:
//! - XDG Login Autostart (`~/.config/autostart/chromawall.desktop`)
//! - Battery power Smart Pause detection via `/sys/class/power_supply/`
//! - File manager integration via `xdg-open`
//! - Wayland vs X11 session detection
//!
//! Remaining Linux desktop-integration hooks to implement on a Linux machine:
//! - `attach_wallpaper_window`:
//!   - Wayland: bind `zwlr_layer_shell_v1` (Layer::Background, exclusive_zone = -1,
//!     anchor all edges) using `smithay-client-toolkit` or `wayland-protocols-wlr`.
//!   - X11: set `_NET_WM_WINDOW_TYPE` to `_NET_WM_WINDOW_TYPE_DESKTOP`,
//!     `_NET_WM_STATE_BELOW` + `_NET_WM_STATE_STICKY` + `_NET_WM_STATE_SKIP_TASKBAR`
//!     using `x11rb`.
//! - `primary_monitor_rect`: query via `winit::window::Window::primary_monitor()` or XRandR/wl_output.
//! - `cursor_position`: query via `x11rb` (`query_pointer`) on X11 (Wayland restricts global cursor).
//! - `is_primary_monitor_occluded`: check `_NET_ACTIVE_WINDOW` + `_NET_WM_STATE_FULLSCREEN` on X11
//!   or compositor IPC (Hyprland/Sway/GNOME/KDE) on Wayland.

use crate::config::APP_NAME;
use crate::platform::{MonitorRect, PausePolicy, PauseReason, PlatformHost};
use std::fs;
use std::path::{Path, PathBuf};
use winit::window::Window;

/// Linux implementation of `PlatformHost`.
pub struct LinuxPlatformHost {
    is_wayland: bool,
}

impl LinuxPlatformHost {
    /// Creates a new Linux platform host and detects the active display server.
    pub fn new() -> Self {
        let is_wayland = std::env::var_os("WAYLAND_DISPLAY").is_some()
            || std::env::var("XDG_SESSION_TYPE")
                .map(|v| v.eq_ignore_ascii_case("wayland"))
                .unwrap_or(false);

        log::info!(
            "Linux session detected: {}",
            if is_wayland { "Wayland" } else { "X11" }
        );
        Self { is_wayland }
    }

    /// Resolves `~/.config/autostart/chromawall.desktop` (respecting `XDG_CONFIG_HOME`).
    fn autostart_desktop_file() -> Option<PathBuf> {
        let config_base = std::env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))?;
        Some(config_base.join("autostart").join("chromawall.desktop"))
    }

    /// Checks `/sys/class/power_supply/` to determine whether the machine is running on battery.
    fn is_on_battery() -> bool {
        let Ok(entries) = fs::read_dir("/sys/class/power_supply") else {
            return false;
        };

        let mut saw_battery = false;
        let mut any_ac_online = false;

        for entry in entries.flatten() {
            let path = entry.path();
            let supply_type = fs::read_to_string(path.join("type"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();

            if supply_type == "mains" {
                if let Ok(online) = fs::read_to_string(path.join("online")) {
                    if online.trim() == "1" {
                        any_ac_online = true;
                    }
                }
            } else if supply_type == "battery" {
                saw_battery = true;
                if let Ok(status) = fs::read_to_string(path.join("status")) {
                    if status.trim().eq_ignore_ascii_case("discharging") {
                        return true;
                    }
                }
            }
        }

        saw_battery && !any_ac_online
    }
}

impl PlatformHost for LinuxPlatformHost {
    fn attach_wallpaper_window(&self, _window: &Window) -> Result<(), String> {
        if self.is_wayland {
            log::warn!(
                "Wayland wallpaper layer attachment (wlr-layer-shell) is not yet implemented; \
                 running as a borderless window for development."
            );
        } else {
            log::warn!(
                "X11 desktop window attachment (_NET_WM_WINDOW_TYPE_DESKTOP) is not yet implemented; \
                 running as a borderless window for development."
            );
        }
        Ok(())
    }

    fn primary_monitor_rect(&self) -> MonitorRect {
        // Fallback default; winit's Resized event updates the swapchain to actual display size.
        MonitorRect {
            x: 0,
            y: 0,
            width: 1920,
            height: 1080,
        }
    }

    fn cursor_position(&self) -> (f32, f32) {
        // TODO(linux): Query pointer via x11rb on X11; Wayland intentionally isolates global cursor.
        (0.0, 0.0)
    }

    fn evaluate_pause_state(
        &self,
        policy: PausePolicy,
        _ignored_windows: &[&Window],
    ) -> PauseReason {
        if policy.pause_on_battery && Self::is_on_battery() {
            return PauseReason::OnBattery;
        }
        // TODO(linux): Implement fullscreen occlusion & lock-screen checks (D-Bus ScreenSaver / X11).
        PauseReason::Active
    }

    fn set_autostart(&self, enabled: bool) -> Result<(), String> {
        let desktop_file = Self::autostart_desktop_file()
            .ok_or_else(|| "Could not resolve XDG autostart directory".to_string())?;

        if enabled {
            if let Some(parent) = desktop_file.parent() {
                fs::create_dir_all(parent)
                    .map_err(|e| format!("Failed to create autostart directory: {e}"))?;
            }
            let exe_path = std::env::current_exe()
                .map_err(|e| format!("Failed to resolve executable path: {e}"))?;

            let content = format!(
                "[Desktop Entry]\n\
                 Type=Application\n\
                 Name={APP_NAME}\n\
                 Comment=4K GPU-accelerated procedural shader live wallpaper\n\
                 Exec=\"{}\"\n\
                 Terminal=false\n\
                 X-GNOME-Autostart-enabled=true\n",
                exe_path.display()
            );
            fs::write(&desktop_file, content)
                .map_err(|e| format!("Failed to write {:?}: {e}", desktop_file))?;
        } else if desktop_file.exists() {
            fs::remove_file(&desktop_file)
                .map_err(|e| format!("Failed to remove {:?}: {e}", desktop_file))?;
        }
        Ok(())
    }

    fn is_autostart_enabled(&self) -> bool {
        Self::autostart_desktop_file().is_some_and(|p| p.exists())
    }

    fn open_directory(&self, path: &Path) {
        let _ = std::process::Command::new("xdg-open").arg(path).spawn();
    }
}
