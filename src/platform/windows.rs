//! Windows 11 desktop integration implementation.
//!
//! Responsibilities:
//! - Spawning and locating the desktop `WorkerW` host behind `SHELLDLL_DefView`
//!   (compatible with both Windows 10 / 11 <=23H2 and Windows 11 24H2).
//! - Querying physical primary monitor bounds and global cursor coordinates.
//! - Smart Pause detection: fullscreen/maximized occlusion, screen lock, and battery state.
//! - Registry-based autostart (`HKCU\Software\Microsoft\Windows\CurrentVersion\Run`).

use crate::config::APP_NAME;
use crate::platform::{MonitorRect, PausePolicy, PauseReason, PlatformHost};
use raw_window_handle::{HasWindowHandle, RawWindowHandle};
use std::cell::Cell;
use std::collections::HashMap;
use std::ffi::OsStr;
use std::os::windows::ffi::OsStrExt;
use std::path::Path;
use std::ptr;
use windows::core::PCWSTR;
use windows::Win32::Foundation::{BOOL, FILETIME, HWND, LPARAM, POINT, RECT, WPARAM};
use windows::Win32::Graphics::Gdi::{
    GetMonitorInfoW, MonitorFromPoint, MONITORINFO, MONITOR_DEFAULTTOPRIMARY,
};
use windows::Win32::System::Performance::{
    PdhAddEnglishCounterW, PdhCloseQuery, PdhCollectQueryData, PdhGetFormattedCounterArrayW,
    PdhOpenQueryW, PDH_FMT_COUNTERVALUE_ITEM_W, PDH_FMT_DOUBLE, PDH_HCOUNTER, PDH_HQUERY,
    PDH_MORE_DATA,
};
use windows::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
use windows::Win32::System::Registry::{
    RegCloseKey, RegDeleteValueW, RegOpenKeyExW, RegQueryValueExW, RegSetValueExW,
    HKEY, HKEY_CURRENT_USER, KEY_READ, KEY_WRITE, REG_SZ,
};
use windows::Win32::System::StationsAndDesktops::{
    CloseDesktop, GetUserObjectInformationW, OpenInputDesktop, DESKTOP_READOBJECTS, UOI_NAME,
};
use windows::Win32::System::Threading::GetSystemTimes;
use windows::Win32::UI::Shell::ShellExecuteW;
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, FindWindowExW, FindWindowW, GetClassNameW, GetCursorPos, GetForegroundWindow,
    GetWindowLongPtrW, GetWindowRect, IsIconic, IsWindowVisible, IsZoomed, SendMessageTimeoutW,
    SetParent, SetWindowLongPtrW, SetWindowPos, GWL_EXSTYLE, GWL_STYLE, HWND_TOP,
    SMTO_NORMAL, SWP_NOACTIVATE, SWP_SHOWWINDOW, SW_SHOWNORMAL, WS_CHILD, WS_EX_NOACTIVATE,
    WS_EX_TOOLWINDOW, WS_POPUP,
};
use winit::window::Window;

/// Registry subkey used for per-user Windows startup programs.
const RUN_REG_KEY: &str = "Software\\Microsoft\\Windows\\CurrentVersion\\Run";

const PDH_SUCCESS: u32 = 0;

/// PDH `\GPU Engine(*)\Utilization Percentage` sampler for Windows 10/11 (NVIDIA/AMD/Intel).
struct WindowsGpuPdh {
    query: PDH_HQUERY,
    counter: PDH_HCOUNTER,
}

impl WindowsGpuPdh {
    fn new() -> Option<Self> {
        unsafe {
            let mut query = PDH_HQUERY::default();
            if PdhOpenQueryW(PCWSTR::null(), 0, &mut query) != PDH_SUCCESS || query.is_invalid() {
                return None;
            }

            let counter_path = WindowsPlatformHost::to_wide("\\GPU Engine(*)\\Utilization Percentage");
            let mut counter = PDH_HCOUNTER::default();
            if PdhAddEnglishCounterW(query, PCWSTR(counter_path.as_ptr()), 0, &mut counter)
                != PDH_SUCCESS
                || counter.is_invalid()
            {
                let _ = PdhCloseQuery(query);
                return None;
            }

            // Collect initial baseline sample so subsequent polls return valid utilization deltas.
            let _ = PdhCollectQueryData(query);
            Some(Self { query, counter })
        }
    }

    fn strip_pid_prefix(instance_name: &str) -> &str {
        if let Some(rest) = instance_name.strip_prefix("pid_") {
            if let Some(pos) = rest.find('_') {
                if !rest[..pos].is_empty() && rest[..pos].bytes().all(|b| b.is_ascii_digit()) {
                    return &rest[pos + 1..];
                }
            }
        }
        instance_name
    }

    fn sample(&self) -> Option<f32> {
        unsafe {
            if PdhCollectQueryData(self.query) != PDH_SUCCESS {
                return None;
            }

            let mut buf_size = 0u32;
            let mut item_count = 0u32;
            let status = PdhGetFormattedCounterArrayW(
                self.counter,
                PDH_FMT_DOUBLE,
                &mut buf_size,
                &mut item_count,
                None,
            );
            if status != PDH_MORE_DATA || buf_size == 0 || item_count == 0 {
                return None;
            }

            // Use 8-byte aligned backing storage for PDH_FMT_COUNTERVALUE_ITEM_W array.
            let mut raw_buf = vec![0u64; (buf_size as usize).div_ceil(8)];
            let status = PdhGetFormattedCounterArrayW(
                self.counter,
                PDH_FMT_DOUBLE,
                &mut buf_size,
                &mut item_count,
                Some(raw_buf.as_mut_ptr() as *mut PDH_FMT_COUNTERVALUE_ITEM_W),
            );
            if status != PDH_SUCCESS || item_count == 0 {
                return None;
            }

            let items = std::slice::from_raw_parts(
                raw_buf.as_ptr() as *const PDH_FMT_COUNTERVALUE_ITEM_W,
                item_count as usize,
            );

            let mut engine_totals: HashMap<String, f64> = HashMap::new();
            for item in items {
                // PDH_CSTATUS_VALID_DATA (0) or PDH_CSTATUS_NEW_DATA (1)
                if item.FmtValue.CStatus > 1 || item.szName.0.is_null() {
                    continue;
                }
                let mut len = 0usize;
                while len < 512 && *item.szName.0.add(len) != 0 {
                    len += 1;
                }
                let name = String::from_utf16_lossy(std::slice::from_raw_parts(item.szName.0, len));
                let engine_key = Self::strip_pid_prefix(&name).to_string();
                let val = item.FmtValue.Anonymous.doubleValue;
                if val.is_finite() && val >= 0.0 {
                    *engine_totals.entry(engine_key).or_insert(0.0) += val;
                }
            }

            engine_totals
                .values()
                .copied()
                .reduce(f64::max)
                .map(|max_val| (max_val as f32).clamp(0.0, 100.0))
        }
    }
}

impl Drop for WindowsGpuPdh {
    fn drop(&mut self) {
        unsafe {
            let _ = PdhCloseQuery(self.query);
        }
    }
}

/// Windows 11 implementation of `PlatformHost`.
pub struct WindowsPlatformHost {
    prev_cpu_times: Cell<Option<(u64, u64, u64)>>,
    gpu_pdh: Option<WindowsGpuPdh>,
}

impl WindowsPlatformHost {
    /// Creates a new Windows platform host instance.
    pub fn new() -> Self {
        Self {
            prev_cpu_times: Cell::new(None),
            gpu_pdh: WindowsGpuPdh::new(),
        }
    }

    fn filetime_to_u64(ft: FILETIME) -> u64 {
        ((ft.dwHighDateTime as u64) << 32) | (ft.dwLowDateTime as u64)
    }

    /// Extracts the raw Win32 `HWND` from a `winit::window::Window`.
    fn extract_hwnd(window: &Window) -> Option<HWND> {
        let handle = window.window_handle().ok()?;
        match handle.as_raw() {
            RawWindowHandle::Win32(win32) => Some(HWND(win32.hwnd.get() as *mut _)),
            _ => None,
        }
    }

    /// Converts a Rust string slice into a null-terminated UTF-16 vector for Win32 calls.
    fn to_wide(s: &str) -> Vec<u16> {
        OsStr::new(s)
            .encode_wide()
            .chain(std::iter::once(0))
            .collect()
    }

    /// Sends the undocumented `0x052C` message to `Progman` to ensure a `WorkerW`
    /// desktop background host exists, and locates the proper parent window behind desktop icons.
    ///
    /// Supports both:
    /// - Classic Windows 10 / 11 (<= 23H2): `WorkerW` is a top-level sibling behind `SHELLDLL_DefView`.
    /// - Windows 11 24H2+: `WorkerW` may be created as a child of `Progman` beneath `SHELLDLL_DefView`.
    fn find_wallpaper_host() -> Result<HWND, String> {
        unsafe {
            let progman_class = Self::to_wide("Progman");
            let progman = FindWindowW(PCWSTR(progman_class.as_ptr()), PCWSTR::null())
                .map_err(|e| format!("Failed to find Progman window: {e}"))?;

            if progman.0.is_null() {
                return Err("Progman window handle is null".to_string());
            }

            // Trigger Explorer to spawn the WorkerW layer behind desktop icons.
            let mut result: usize = 0;
            let _ = SendMessageTimeoutW(
                progman,
                0x052C,
                WPARAM(0x0000_000D),
                LPARAM(0x0000_0001),
                SMTO_NORMAL,
                1000,
                Some(&mut result),
            );

            // Strategy 1 (Classic Windows 10 / 11 <=23H2):
            // Enumerate top-level windows to find the one containing `SHELLDLL_DefView`,
            // then grab the `WorkerW` window immediately following it.
            struct SearchState {
                worker_w: HWND,
            }
            let mut state = SearchState {
                worker_w: HWND(ptr::null_mut()),
            };

            unsafe extern "system" fn enum_windows_proc(hwnd: HWND, lparam: LPARAM) -> BOOL {
                unsafe {
                    let state = &mut *(lparam.0 as *mut SearchState);
                    let defview_class: Vec<u16> = "SHELLDLL_DefView\0".encode_utf16().collect();
                    let defview = FindWindowExW(
                        Some(hwnd),
                        None,
                        PCWSTR(defview_class.as_ptr()),
                        PCWSTR::null(),
                    );
                    if let Ok(dv) = defview {
                        if !dv.0.is_null() {
                            let worker_class: Vec<u16> = "WorkerW\0".encode_utf16().collect();
                            if let Ok(worker) = FindWindowExW(
                                None,
                                Some(hwnd),
                                PCWSTR(worker_class.as_ptr()),
                                PCWSTR::null(),
                            ) {
                                if !worker.0.is_null() {
                                    state.worker_w = worker;
                                    return BOOL(0); // Stop enumeration
                                }
                            }
                        }
                    }
                }
                BOOL(1)
            }

            let _ = EnumWindows(
                Some(enum_windows_proc),
                LPARAM(&mut state as *mut SearchState as isize),
            );

            if !state.worker_w.0.is_null() {
                log::info!("Attached via classic top-level WorkerW host.");
                return Ok(state.worker_w);
            }

            // Strategy 2 (Windows 11 24H2+ raised desktop):
            // Look for a `WorkerW` child directly inside `Progman` (behind `SHELLDLL_DefView`).
            let worker_class = Self::to_wide("WorkerW");
            if let Ok(child_worker) = FindWindowExW(
                Some(progman),
                None,
                PCWSTR(worker_class.as_ptr()),
                PCWSTR::null(),
            ) {
                if !child_worker.0.is_null() {
                    log::info!("Attached via Windows 11 24H2 child WorkerW inside Progman.");
                    return Ok(child_worker);
                }
            }

            // Strategy 3 (Fallback): Attach directly to Progman.
            log::warn!("WorkerW not found; falling back to Progman directly.");
            Ok(progman)
        }
    }

    /// Checks whether the active input desktop is not `"Default"` (i.e. lock screen / UAC).
    fn is_session_locked() -> bool {
        unsafe {
            let desktop = match OpenInputDesktop(
                windows::Win32::System::StationsAndDesktops::DESKTOP_CONTROL_FLAGS(0),
                false,
                DESKTOP_READOBJECTS,
            ) {
                Ok(h) => h,
                // OpenInputDesktop fails with access denied when the secure lock screen is active.
                Err(_) => return true,
            };

            let mut name_buf = [0u16; 128];
            let mut needed = 0u32;
            let ok = GetUserObjectInformationW(
                windows::Win32::Foundation::HANDLE(desktop.0),
                UOI_NAME,
                Some(name_buf.as_mut_ptr() as *mut _),
                (name_buf.len() * std::mem::size_of::<u16>()) as u32,
                Some(&mut needed),
            );
            let _ = CloseDesktop(desktop);

            if ok.is_err() {
                return false;
            }

            let len = name_buf.iter().position(|&c| c == 0).unwrap_or(name_buf.len());
            let desktop_name = String::from_utf16_lossy(&name_buf[..len]);
            !desktop_name.eq_ignore_ascii_case("Default")
        }
    }

    /// Returns `true` if the machine is currently running on battery power.
    fn is_on_battery() -> bool {
        unsafe {
            let mut status = SYSTEM_POWER_STATUS::default();
            if GetSystemPowerStatus(&mut status).is_ok() {
                // ACLineStatus == 0 means offline (running on battery).
                return status.ACLineStatus == 0;
            }
            false
        }
    }

    /// Reads the Win32 window class name for diagnostic filtering.
    fn window_class_name(hwnd: HWND) -> String {
        unsafe {
            let mut buf = [0u16; 128];
            let len = GetClassNameW(hwnd, &mut buf);
            if len > 0 {
                String::from_utf16_lossy(&buf[..len as usize])
            } else {
                String::new()
            }
        }
    }

    /// Detects if a foreground window is fullscreen or maximized over the primary monitor.
    fn is_primary_monitor_occluded(&self, ignored_hwnds: &[HWND]) -> bool {
        unsafe {
            let fg = GetForegroundWindow();
            if fg.0.is_null() || !IsWindowVisible(fg).as_bool() || IsIconic(fg).as_bool() {
                return false;
            }

            // Never pause because of our own windows (e.g., Settings UI).
            if ignored_hwnds.iter().any(|&h| h == fg) {
                return false;
            }

            // Ignore Windows shell / desktop background / taskbar windows.
            let class_name = Self::window_class_name(fg);
            if matches!(
                class_name.as_str(),
                "Progman"
                    | "WorkerW"
                    | "Shell_TrayWnd"
                    | "Shell_SecondaryTrayWnd"
                    | "NotifyIconOverflowWindow"
                    | "Windows.UI.Core.CoreWindow"
                    | "TopLevelWindowForOverflowXamlIsland"
            ) {
                return false;
            }

            let mut rect = RECT::default();
            if GetWindowRect(fg, &mut rect).is_err() {
                return false;
            }

            let monitor = self.primary_monitor_rect();
            let mon_left = monitor.x;
            let mon_top = monitor.y;
            let mon_right = monitor.x + monitor.width as i32;
            let mon_bottom = monitor.y + monitor.height as i32;

            // Compute intersection area with the primary monitor.
            let inter_w = (rect.right.min(mon_right) - rect.left.max(mon_left)).max(0) as i64;
            let inter_h = (rect.bottom.min(mon_bottom) - rect.top.max(mon_top)).max(0) as i64;
            let inter_area = inter_w * inter_h;
            let monitor_area = (monitor.width as i64) * (monitor.height as i64);

            if monitor_area <= 0 {
                return false;
            }

            // Trigger pause if the window is maximized on the primary monitor (covers >85%
            // accounting for taskbar) or covers >=95% in borderless/exclusive fullscreen.
            let coverage = (inter_area as f64) / (monitor_area as f64);
            let is_maximized = IsZoomed(fg).as_bool();
            (is_maximized && coverage >= 0.85) || coverage >= 0.95
        }
    }
}

impl PlatformHost for WindowsPlatformHost {
    fn attach_wallpaper_window(&self, window: &Window) -> Result<(), String> {
        let hwnd = Self::extract_hwnd(window)
            .ok_or_else(|| "Failed to extract Win32 HWND from wallpaper window".to_string())?;
        let host_hwnd = Self::find_wallpaper_host()?;
        let monitor = self.primary_monitor_rect();

        unsafe {
            // Convert window style to a borderless child window that does not steal focus
            // and never appears in Alt+Tab or the taskbar.
            let style = GetWindowLongPtrW(hwnd, GWL_STYLE);
            let new_style = (style & !(WS_POPUP.0 as isize)) | (WS_CHILD.0 as isize);
            SetWindowLongPtrW(hwnd, GWL_STYLE, new_style);

            let ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
            let new_ex_style =
                ex_style | (WS_EX_TOOLWINDOW.0 as isize) | (WS_EX_NOACTIVATE.0 as isize);
            SetWindowLongPtrW(hwnd, GWL_EXSTYLE, new_ex_style);

            // Reparent our rendering window into the desktop WorkerW layer.
            SetParent(hwnd, Some(host_hwnd))
                .map_err(|e| format!("SetParent to desktop host failed: {e}"))?;

            // Position the wallpaper window to fill the primary monitor exactly.
            // Coordinates inside WorkerW are relative to WorkerW's origin (0, 0 for primary).
            SetWindowPos(
                hwnd,
                Some(HWND_TOP),
                0,
                0,
                monitor.width as i32,
                monitor.height as i32,
                SWP_NOACTIVATE | SWP_SHOWWINDOW,
            )
            .map_err(|e| format!("SetWindowPos on wallpaper window failed: {e}"))?;
        }

        log::info!(
            "Wallpaper window attached to desktop at {}x{}",
            monitor.width,
            monitor.height
        );
        Ok(())
    }

    fn primary_monitor_rect(&self) -> MonitorRect {
        unsafe {
            let hmon = MonitorFromPoint(POINT { x: 0, y: 0 }, MONITOR_DEFAULTTOPRIMARY);
            let mut info = MONITORINFO {
                cbSize: std::mem::size_of::<MONITORINFO>() as u32,
                ..Default::default()
            };
            if GetMonitorInfoW(hmon, &mut info).as_bool() {
                let r = info.rcMonitor;
                return MonitorRect {
                    x: r.left,
                    y: r.top,
                    width: (r.right - r.left).max(1) as u32,
                    height: (r.bottom - r.top).max(1) as u32,
                };
            }
        }
        // Safe fallback if monitor query fails.
        MonitorRect {
            x: 0,
            y: 0,
            width: 1920,
            height: 1080,
        }
    }

    fn cursor_position(&self) -> (f32, f32) {
        unsafe {
            let mut pt = POINT::default();
            if GetCursorPos(&mut pt).is_ok() {
                let monitor = self.primary_monitor_rect();
                let x = (pt.x - monitor.x).clamp(0, monitor.width as i32) as f32;
                let y = (pt.y - monitor.y).clamp(0, monitor.height as i32) as f32;
                return (x, y);
            }
        }
        (0.0, 0.0)
    }

    fn evaluate_pause_state(
        &self,
        policy: PausePolicy,
        ignored_windows: &[&Window],
    ) -> PauseReason {
        if policy.pause_on_lock && Self::is_session_locked() {
            return PauseReason::SessionLocked;
        }
        if policy.pause_on_battery && Self::is_on_battery() {
            return PauseReason::OnBattery;
        }
        if policy.pause_on_fullscreen {
            let hwnds: Vec<HWND> = ignored_windows
                .iter()
                .filter_map(|w| Self::extract_hwnd(w))
                .collect();
            if self.is_primary_monitor_occluded(&hwnds) {
                return PauseReason::FullscreenOrMaximized;
            }
        }
        PauseReason::Active
    }

    fn set_autostart(&self, enabled: bool) -> Result<(), String> {
        unsafe {
            let key_path = Self::to_wide(RUN_REG_KEY);
            let value_name = Self::to_wide(APP_NAME);
            let mut hkey = HKEY::default();

            let open_res = RegOpenKeyExW(
                HKEY_CURRENT_USER,
                PCWSTR(key_path.as_ptr()),
                Some(0),
                KEY_WRITE,
                &mut hkey,
            );
            if open_res.is_err() {
                return Err(format!("Failed to open HKCU Run registry key: {open_res:?}"));
            }

            let op_result = if enabled {
                let exe_path = std::env::current_exe()
                    .map_err(|e| format!("Failed to resolve executable path: {e}"))?;
                let quoted = format!("\"{}\"", exe_path.display());
                let wide_val = Self::to_wide(&quoted);
                let byte_slice = std::slice::from_raw_parts(
                    wide_val.as_ptr() as *const u8,
                    wide_val.len() * std::mem::size_of::<u16>(),
                );
                let res = RegSetValueExW(
                    hkey,
                    PCWSTR(value_name.as_ptr()),
                    Some(0),
                    REG_SZ,
                    Some(byte_slice),
                );
                if res.is_ok() {
                    Ok(())
                } else {
                    Err(format!("Failed to set registry autostart value: {res:?}"))
                }
            } else {
                let res = RegDeleteValueW(hkey, PCWSTR(value_name.as_ptr()));
                // Ignore ERROR_FILE_NOT_FOUND when deleting an already absent entry.
                if res.is_ok() || res.0 == 2 {
                    Ok(())
                } else {
                    Err(format!("Failed to delete registry autostart value: {res:?}"))
                }
            };

            let _ = RegCloseKey(hkey);
            op_result
        }
    }

    fn is_autostart_enabled(&self) -> bool {
        unsafe {
            let key_path = Self::to_wide(RUN_REG_KEY);
            let value_name = Self::to_wide(APP_NAME);
            let mut hkey = HKEY::default();

            if RegOpenKeyExW(
                HKEY_CURRENT_USER,
                PCWSTR(key_path.as_ptr()),
                Some(0),
                KEY_READ,
                &mut hkey,
            )
            .is_err()
            {
                return false;
            }

            let mut data_len = 0u32;
            let exists = RegQueryValueExW(
                hkey,
                PCWSTR(value_name.as_ptr()),
                None,
                None,
                None,
                Some(&mut data_len),
            )
            .is_ok();

            let _ = RegCloseKey(hkey);
            exists
        }
    }

    fn open_directory(&self, path: &Path) {
        unsafe {
            let verb = Self::to_wide("open");
            let target = Self::to_wide(&path.to_string_lossy());
            let _ = ShellExecuteW(
                None,
                PCWSTR(verb.as_ptr()),
                PCWSTR(target.as_ptr()),
                PCWSTR::null(),
                PCWSTR::null(),
                SW_SHOWNORMAL,
            );
        }
    }

    fn sample_cpu_load_percent(&self) -> Option<f32> {
        let mut idle = FILETIME::default();
        let mut kernel = FILETIME::default();
        let mut user = FILETIME::default();
        let ok = unsafe {
            GetSystemTimes(Some(&mut idle), Some(&mut kernel), Some(&mut user)).is_ok()
        };
        if !ok {
            return None;
        }

        let cur = (
            Self::filetime_to_u64(idle),
            Self::filetime_to_u64(kernel),
            Self::filetime_to_u64(user),
        );
        let prev = self.prev_cpu_times.replace(Some(cur))?;

        let idle_delta = cur.0.saturating_sub(prev.0);
        let kernel_delta = cur.1.saturating_sub(prev.1);
        let user_delta = cur.2.saturating_sub(prev.2);
        // Win32 `kernel` time includes `idle` time.
        let total_delta = kernel_delta.saturating_add(user_delta);
        if total_delta == 0 {
            return None;
        }
        let busy_delta = total_delta.saturating_sub(idle_delta);
        Some(((busy_delta as f32 / total_delta as f32) * 100.0).clamp(0.0, 100.0))
    }

    fn sample_gpu_load_percent(&self) -> Option<f32> {
        self.gpu_pdh.as_ref().and_then(|pdh| pdh.sample())
    }
}
