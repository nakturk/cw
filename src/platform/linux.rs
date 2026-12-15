//! Linux platform host implementation (X11 & Wayland).
//!
//! Implemented natively for Linux:
//! - X11 desktop wallpaper attachment (`_NET_WM_WINDOW_TYPE_DESKTOP`, EWMH states, all-desktops)
//! - X11 XRandR primary monitor geometry & global cursor position (`query_pointer`)
//! - Smart Pause: battery (`/sys/class/power_supply/`), X11 screensaver lock, and X11 fullscreen/maximized occlusion
//! - XDG Login Autostart (`~/.config/autostart/chromawall.desktop`)
//! - File manager integration via `xdg-open`
//! - Wayland vs X11 session detection (Wayland `wlr-layer-shell` hook ready to add)

use crate::config::APP_NAME;
use crate::platform::{MonitorRect, PausePolicy, PauseReason, PlatformHost};
use raw_window_handle::{HasWindowHandle, RawWindowHandle};
use std::cell::Cell;
use std::fs;
use std::path::{Path, PathBuf};
use winit::window::Window;
use x11rb::connection::Connection;
use x11rb::protocol::randr;
use x11rb::protocol::screensaver;
use x11rb::protocol::shape;
use x11rb::protocol::xproto::{
    AtomEnum, ClientMessageEvent, ClipOrdering, ConfigureWindowAux, ConnectionExt as _, EventMask,
    PropMode, StackMode,
};
use x11rb::rust_connection::RustConnection;
use x11rb::wrapper::ConnectionExt as _;

x11rb::atom_manager! {
    X11Atoms: X11AtomsCookie {
        _NET_WM_WINDOW_TYPE,
        _NET_WM_WINDOW_TYPE_DESKTOP,
        _NET_WM_WINDOW_TYPE_DOCK,
        _NET_WM_STATE,
        _NET_WM_STATE_STICKY,
        _NET_WM_STATE_SKIP_TASKBAR,
        _NET_WM_STATE_SKIP_PAGER,
        _NET_WM_STATE_FULLSCREEN,
        _NET_WM_STATE_MAXIMIZED_VERT,
        _NET_WM_STATE_MAXIMIZED_HORZ,
        _NET_WM_STATE_HIDDEN,
        _NET_WM_DESKTOP,
        _NET_CURRENT_DESKTOP,
        _NET_ACTIVE_WINDOW,
        _NET_CLIENT_LIST_STACKING,
        _NET_RESTACK_WINDOW,
    }
}

struct X11State {
    conn: RustConnection,
    screen_num: usize,
    root: u32,
    atoms: X11Atoms,
}

/// Linux implementation of `PlatformHost`.
pub struct LinuxPlatformHost {
    is_wayland: bool,
    x11: Option<X11State>,
    prev_cpu_times: Cell<Option<(u64, u64)>>,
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

        let x11 = if !is_wayland {
            match Self::init_x11() {
                Ok(state) => Some(state),
                Err(err) => {
                    log::warn!("Failed to initialize X11 connection: {err}");
                    None
                }
            }
        } else {
            None
        };

        Self {
            is_wayland,
            x11,
            prev_cpu_times: Cell::new(None),
        }
    }

    fn init_x11() -> Result<X11State, String> {
        let (conn, screen_num) =
            x11rb::connect(None).map_err(|e| format!("x11rb::connect failed: {e}"))?;
        let root = conn
            .setup()
            .roots
            .get(screen_num)
            .ok_or_else(|| "Missing X11 root screen".to_string())?
            .root;
        let atoms = X11Atoms::new(&conn)
            .map_err(|e| format!("Failed to request X11 atoms: {e}"))?
            .reply()
            .map_err(|e| format!("Failed to intern X11 atoms: {e}"))?;
        Ok(X11State {
            conn,
            screen_num,
            root,
            atoms,
        })
    }

    fn extract_x11_window(window: &Window) -> Option<u32> {
        let handle = window.window_handle().ok()?;
        match handle.as_raw() {
            RawWindowHandle::Xlib(h) => Some(h.window as u32),
            RawWindowHandle::Xcb(h) => Some(h.window.get()),
            _ => None,
        }
    }

    fn get_u32_list_property(state: &X11State, window: u32, atom: u32) -> Vec<u32> {
        let Ok(cookie) = state.conn.get_property(
            false,
            window,
            atom,
            AtomEnum::ANY,
            0,
            1024,
        ) else {
            return Vec::new();
        };
        let Ok(reply) = cookie.reply() else {
            return Vec::new();
        };
        reply
            .value32()
            .map(|iter| iter.collect())
            .unwrap_or_default()
    }

    fn send_wm_state_add(state: &X11State, window: u32, atom1: u32, atom2: u32) {
        let event = ClientMessageEvent::new(
            32,
            window,
            state.atoms._NET_WM_STATE,
            [1, atom1, atom2, 1, 0],
        );
        let _ = state.conn.send_event(
            false,
            state.root,
            EventMask::SUBSTRUCTURE_REDIRECT | EventMask::SUBSTRUCTURE_NOTIFY,
            event,
        );
    }

    fn send_restack(state: &X11State, window: u32, sibling: u32, detail: u32) {
        let event = ClientMessageEvent::new(
            32,
            window,
            state.atoms._NET_RESTACK_WINDOW,
            [2, sibling, detail, 0, 0],
        );
        let _ = state.conn.send_event(
            false,
            state.root,
            EventMask::SUBSTRUCTURE_REDIRECT | EventMask::SUBSTRUCTURE_NOTIFY,
            event,
        );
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

    fn is_session_locked(&self) -> bool {
        let Some(state) = &self.x11 else {
            return false;
        };
        let Ok(cookie) = screensaver::query_info(&state.conn, state.root) else {
            return false;
        };
        let Ok(reply) = cookie.reply() else {
            return false;
        };
        reply.state == u8::from(screensaver::State::ON)
    }

    fn is_primary_monitor_occluded(&self, ignored_windows: &[&Window]) -> bool {
        let Some(state) = &self.x11 else {
            return false;
        };

        let ignored_ids: Vec<u32> = ignored_windows
            .iter()
            .filter_map(|w| Self::extract_x11_window(w))
            .collect();

        let monitor = self.primary_monitor_rect();
        let monitor_area = (monitor.width as i64) * (monitor.height as i64);
        if monitor_area <= 0 {
            return false;
        }
        let mon_right = monitor.x as i64 + monitor.width as i64;
        let mon_bottom = monitor.y as i64 + monitor.height as i64;

        let current_desktop = Self::get_u32_list_property(
            state,
            state.root,
            state.atoms._NET_CURRENT_DESKTOP,
        )
        .first()
        .copied();

        let mut candidates = Self::get_u32_list_property(
            state,
            state.root,
            state.atoms._NET_CLIENT_LIST_STACKING,
        );
        if candidates.is_empty() {
            candidates = Self::get_u32_list_property(
                state,
                state.root,
                state.atoms._NET_ACTIVE_WINDOW,
            );
        }

        for win in candidates.into_iter().rev() {
            if win == 0 || ignored_ids.contains(&win) {
                continue;
            }

            let win_types =
                Self::get_u32_list_property(state, win, state.atoms._NET_WM_WINDOW_TYPE);
            if win_types.contains(&state.atoms._NET_WM_WINDOW_TYPE_DESKTOP)
                || win_types.contains(&state.atoms._NET_WM_WINDOW_TYPE_DOCK)
            {
                continue;
            }

            if let Some(cur_desk) = current_desktop {
                if let Some(&win_desk) =
                    Self::get_u32_list_property(state, win, state.atoms._NET_WM_DESKTOP).first()
                {
                    if win_desk != 0xFFFF_FFFF && win_desk != cur_desk {
                        continue;
                    }
                }
            }

            let wm_state = Self::get_u32_list_property(state, win, state.atoms._NET_WM_STATE);
            if wm_state.contains(&state.atoms._NET_WM_STATE_HIDDEN) {
                continue;
            }

            let is_fullscreen = wm_state.contains(&state.atoms._NET_WM_STATE_FULLSCREEN);
            let is_maximized = wm_state.contains(&state.atoms._NET_WM_STATE_MAXIMIZED_VERT)
                && wm_state.contains(&state.atoms._NET_WM_STATE_MAXIMIZED_HORZ);
            if !is_fullscreen && !is_maximized {
                continue;
            }

            let Ok(geom) = state.conn.get_geometry(win).and_then(|c| Ok(c.reply())) else {
                continue;
            };
            let Ok(geom) = geom else {
                continue;
            };
            let Ok(trans) = state
                .conn
                .translate_coordinates(win, state.root, 0, 0)
                .and_then(|c| Ok(c.reply()))
            else {
                continue;
            };
            let Ok(trans) = trans else {
                continue;
            };

            let win_x = trans.dst_x as i64;
            let win_y = trans.dst_y as i64;
            let win_right = win_x + geom.width as i64;
            let win_bottom = win_y + geom.height as i64;

            let overlap_w = (mon_right.min(win_right) - (monitor.x as i64).max(win_x)).max(0);
            let overlap_h = (mon_bottom.min(win_bottom) - (monitor.y as i64).max(win_y)).max(0);
            let overlap_area = overlap_w * overlap_h;

            if overlap_area * 2 >= monitor_area {
                return true;
            }
        }

        false
    }
}

impl PlatformHost for LinuxPlatformHost {
    fn attach_wallpaper_window(&self, window: &Window) -> Result<(), String> {
        if self.is_wayland {
            log::warn!(
                "Wayland wallpaper layer attachment (wlr-layer-shell) is not yet implemented; \
                 running as a borderless window for development."
            );
            return Ok(());
        }

        let Some(state) = &self.x11 else {
            return Err("X11 connection is not available".to_string());
        };
        let win = Self::extract_x11_window(window)
            .ok_or_else(|| "Failed to extract X11 window handle".to_string())?;

        state
            .conn
            .change_property32(
                PropMode::REPLACE,
                win,
                state.atoms._NET_WM_WINDOW_TYPE,
                AtomEnum::ATOM,
                &[state.atoms._NET_WM_WINDOW_TYPE_DESKTOP],
            )
            .map_err(|e| format!("Failed to set _NET_WM_WINDOW_TYPE: {e}"))?;

        state
            .conn
            .change_property32(
                PropMode::REPLACE,
                win,
                state.atoms._NET_WM_DESKTOP,
                AtomEnum::CARDINAL,
                &[0xFFFF_FFFF],
            )
            .map_err(|e| format!("Failed to set _NET_WM_DESKTOP: {e}"))?;

        state
            .conn
            .change_property32(
                PropMode::REPLACE,
                win,
                state.atoms._NET_WM_STATE,
                AtomEnum::ATOM,
                &[
                    state.atoms._NET_WM_STATE_STICKY,
                    state.atoms._NET_WM_STATE_SKIP_TASKBAR,
                    state.atoms._NET_WM_STATE_SKIP_PAGER,
                ],
            )
            .map_err(|e| format!("Failed to set _NET_WM_STATE: {e}"))?;

        Self::send_wm_state_add(
            state,
            win,
            state.atoms._NET_WM_STATE_STICKY,
            state.atoms._NET_WM_STATE_SKIP_TASKBAR,
        );
        Self::send_wm_state_add(
            state,
            win,
            state.atoms._NET_WM_STATE_SKIP_PAGER,
            0,
        );

        let _ = shape::rectangles(
            &state.conn,
            shape::SO::SET,
            shape::SK::INPUT,
            ClipOrdering::UNSORTED,
            win,
            0,
            0,
            &[],
        );

        let rect = self.primary_monitor_rect();
        state
            .conn
            .configure_window(
                win,
                &ConfigureWindowAux::new()
                    .x(rect.x)
                    .y(rect.y)
                    .width(rect.width)
                    .height(rect.height)
                    .stack_mode(StackMode::BELOW),
            )
            .map_err(|e| format!("Failed to configure X11 wallpaper geometry: {e}"))?;

        state
            .conn
            .flush()
            .map_err(|e| format!("Failed to flush X11 connection: {e}"))?;
        let _ = state.conn.get_input_focus().and_then(|c| Ok(c.reply()));

        log::info!(
            "Attached X11 wallpaper window 0x{:x} as _NET_WM_WINDOW_TYPE_DESKTOP ({}x{} at {},{})",
            win,
            rect.width,
            rect.height,
            rect.x,
            rect.y
        );
        Ok(())
    }

    fn maintain_wallpaper_layer(&self, window: &Window) {
        if self.is_wayland {
            return;
        }
        let Some(state) = &self.x11 else {
            return;
        };
        let Some(win) = Self::extract_x11_window(window) else {
            return;
        };

        let stacking = Self::get_u32_list_property(
            state,
            state.root,
            state.atoms._NET_CLIENT_LIST_STACKING,
        );
        let my_pos = stacking.iter().position(|&w| w == win);
        let lowest_other_desktop = stacking.iter().copied().enumerate().find(|&(_, other_win)| {
            other_win != 0
                && other_win != win
                && Self::get_u32_list_property(state, other_win, state.atoms._NET_WM_WINDOW_TYPE)
                    .contains(&state.atoms._NET_WM_WINDOW_TYPE_DESKTOP)
        });

        if let Some((other_pos, other_win)) = lowest_other_desktop {
            if my_pos.is_none_or(|p| p > other_pos) {
                let _ = state.conn.configure_window(
                    win,
                    &ConfigureWindowAux::new().stack_mode(StackMode::BELOW),
                );
                Self::send_restack(state, win, other_win, 1);
                Self::send_restack(state, other_win, win, 0);
                let _ = state.conn.flush();
                log::info!(
                    "Restacked X11 wallpaper window 0x{:x} below desktop icon window 0x{:x}",
                    win,
                    other_win
                );
            }
        } else if my_pos.is_none() {
            let _ = state.conn.configure_window(
                win,
                &ConfigureWindowAux::new().stack_mode(StackMode::BELOW),
            );
            let _ = state.conn.flush();
        }
    }

    fn primary_monitor_rect(&self) -> MonitorRect {
        if let Some(state) = &self.x11 {
            if let Ok(res_cookie) = randr::get_screen_resources_current(&state.conn, state.root) {
                if let Ok(res) = res_cookie.reply() {
                    let config_ts = res.config_timestamp;

                    // Try primary RandR output first.
                    if let Ok(prim_cookie) = randr::get_output_primary(&state.conn, state.root) {
                        if let Ok(prim) = prim_cookie.reply() {
                            if prim.output != 0 {
                                if let Ok(out_cookie) =
                                    randr::get_output_info(&state.conn, prim.output, config_ts)
                                {
                                    if let Ok(out) = out_cookie.reply() {
                                        if out.crtc != 0 {
                                            if let Ok(crtc_cookie) = randr::get_crtc_info(
                                                &state.conn,
                                                out.crtc,
                                                config_ts,
                                            ) {
                                                if let Ok(crtc) = crtc_cookie.reply() {
                                                    if crtc.width > 0 && crtc.height > 0 {
                                                        return MonitorRect {
                                                            x: crtc.x as i32,
                                                            y: crtc.y as i32,
                                                            width: crtc.width as u32,
                                                            height: crtc.height as u32,
                                                        };
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Fallback to the first active CRTC.
                    for &crtc_id in &res.crtcs {
                        if let Ok(crtc_cookie) =
                            randr::get_crtc_info(&state.conn, crtc_id, config_ts)
                        {
                            if let Ok(crtc) = crtc_cookie.reply() {
                                if crtc.width > 0 && crtc.height > 0 {
                                    return MonitorRect {
                                        x: crtc.x as i32,
                                        y: crtc.y as i32,
                                        width: crtc.width as u32,
                                        height: crtc.height as u32,
                                    };
                                }
                            }
                        }
                    }
                }
            }

            if let Some(screen) = state.conn.setup().roots.get(state.screen_num) {
                if screen.width_in_pixels > 0 && screen.height_in_pixels > 0 {
                    return MonitorRect {
                        x: 0,
                        y: 0,
                        width: screen.width_in_pixels as u32,
                        height: screen.height_in_pixels as u32,
                    };
                }
            }
        }

        // Fallback default; winit's Resized event updates the swapchain to actual display size.
        MonitorRect {
            x: 0,
            y: 0,
            width: 1920,
            height: 1080,
        }
    }

    fn cursor_position(&self) -> (f32, f32) {
        let Some(state) = &self.x11 else {
            return (0.0, 0.0);
        };
        let Ok(cookie) = state.conn.query_pointer(state.root) else {
            return (0.0, 0.0);
        };
        let Ok(reply) = cookie.reply() else {
            return (0.0, 0.0);
        };
        let rect = self.primary_monitor_rect();
        (
            reply.root_x as f32 - rect.x as f32,
            reply.root_y as f32 - rect.y as f32,
        )
    }

    fn evaluate_pause_state(
        &self,
        policy: PausePolicy,
        ignored_windows: &[&Window],
    ) -> PauseReason {
        if policy.pause_on_battery && Self::is_on_battery() {
            return PauseReason::OnBattery;
        }
        if policy.pause_on_lock && self.is_session_locked() {
            return PauseReason::SessionLocked;
        }
        if policy.pause_on_fullscreen && self.is_primary_monitor_occluded(ignored_windows) {
            return PauseReason::FullscreenOrMaximized;
        }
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

    fn sample_cpu_load_percent(&self) -> Option<f32> {
        let content = fs::read_to_string("/proc/stat").ok()?;
        let line = content.lines().find(|l| l.starts_with("cpu "))?;
        let mut nums = line
            .split_whitespace()
            .skip(1)
            .filter_map(|v| v.parse::<u64>().ok());

        let user = nums.next()?;
        let nice = nums.next()?;
        let system = nums.next()?;
        let idle = nums.next()?;
        let iowait = nums.next().unwrap_or(0);
        let rest: u64 = nums.sum();

        let idle_all = idle.saturating_add(iowait);
        let total = user
            .saturating_add(nice)
            .saturating_add(system)
            .saturating_add(idle_all)
            .saturating_add(rest);

        let cur = (idle_all, total);
        let prev = self.prev_cpu_times.replace(Some(cur))?;

        let total_delta = cur.1.saturating_sub(prev.1);
        if total_delta == 0 {
            return None;
        }
        let idle_delta = cur.0.saturating_sub(prev.0);
        let busy_delta = total_delta.saturating_sub(idle_delta);
        Some(((busy_delta as f32 / total_delta as f32) * 100.0).clamp(0.0, 100.0))
    }
}
