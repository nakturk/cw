//! Application configuration management and filesystem path resolution.
//!
//! Stores user preferences in `%APPDATA%\ChromaWall\config.toml` on Windows
//! (and `~/.config/chromawall/config.toml` on Linux) and ensures the custom
//! shaders directory exists.

use directories::ProjectDirs;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Path, PathBuf};

/// Application name used for config directories, registry autostart, and window titles.
pub const APP_NAME: &str = "ChromaWall";

/// Persistent user configuration serialized to `config.toml`.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct AppConfig {
    /// Identifier of the active shader (e.g. `"builtin:aurora"` or `"custom:my_shader.glsl"`).
    pub active_shader: String,
    /// Target frame rate cap (`0` means uncapped / VSync rate).
    pub fps_limit: u32,
    /// Internal GPU render resolution scale factor (0.50 to 1.00 of native 4K resolution).
    pub render_scale: f32,
    /// Multiplier for shader time progression (0.1 to 3.0).
    pub speed: f32,
    /// Whether the user manually paused rendering.
    pub manual_pause: bool,
    /// Automatically pause rendering when a fullscreen or maximized window covers the primary display.
    pub pause_on_fullscreen: bool,
    /// Automatically pause rendering when running on battery power.
    pub pause_on_battery: bool,
    /// Automatically pause rendering when the desktop session is locked.
    pub pause_on_lock: bool,
    /// Automatically pause rendering when system CPU load is high or GPU FPS drops too low.
    pub pause_on_high_load: bool,
    /// System CPU load threshold (%) above which Smart Pause engages.
    pub max_cpu_load_percent: u8,
    /// System GPU utilization threshold (%) above which Smart Pause engages.
    pub max_gpu_load_percent: u8,
    /// System GPU utilization threshold (%) below which Smart Pause resumes.
    pub gpu_resume_load_percent: u8,
    /// Minimum acceptable wallpaper FPS before GPU overload pause triggers.
    pub min_fps_threshold: u32,
    /// Whether to render a lightweight FPS / GPU overlay directly on the wallpaper.
    pub show_fps: bool,
    /// Whether the application is registered to launch at OS login.
    pub start_with_os: bool,
}

impl Default for AppConfig {
    fn default() -> Self {
        Self {
            active_shader: "builtin:aurora".to_string(),
            fps_limit: 60,
            render_scale: 1.0,
            speed: 1.0,
            manual_pause: false,
            pause_on_fullscreen: true,
            pause_on_battery: true,
            pause_on_lock: true,
            pause_on_high_load: true,
            max_cpu_load_percent: 75,
            max_gpu_load_percent: 85,
            gpu_resume_load_percent: 65,
            min_fps_threshold: 15,
            show_fps: false,
            start_with_os: false,
        }
    }
}

/// Resolved application directories for configuration and custom shader storage.
#[derive(Debug, Clone)]
pub struct AppPaths {
    /// Path to `config.toml`.
    pub config_file: PathBuf,
    /// Directory where users drop custom `.wgsl`, `.glsl`, or `.frag` shader files.
    pub shaders_dir: PathBuf,
}

impl AppPaths {
    /// Resolves and creates the application's config and custom shaders directories.
    pub fn resolve() -> Self {
        let base_dir = ProjectDirs::from("dev", "chromawall", APP_NAME)
            .map(|dirs| dirs.config_dir().to_path_buf())
            .unwrap_or_else(|| {
                std::env::current_exe()
                    .ok()
                    .and_then(|exe| exe.parent().map(|p| p.to_path_buf()))
                    .unwrap_or_else(|| PathBuf::from("."))
            });

        let shaders_dir = base_dir.join("shaders");
        let config_file = base_dir.join("config.toml");

        if let Err(err) = fs::create_dir_all(&shaders_dir) {
            log::warn!("Failed to create shaders directory {:?}: {}", shaders_dir, err);
        }

        // Write a tiny README into the shaders folder on first run so users know how to add shaders.
        let readme_path = shaders_dir.join("README.txt");
        if !readme_path.exists() {
            let readme_content = "\
ChromaWall Custom Shaders Folder
================================
Drop .wgsl, .glsl, or .frag files into this folder.
Changes are detected and hot-reloaded automatically!

1. Shadertoy-compatible GLSL (.glsl / .frag):
   Write a standard `void mainImage(out vec4 fragColor, in vec2 fragCoord)` function.
   Available uniforms:
     - vec3  iResolution  (viewport width, height, aspect)
     - float iTime        (elapsed seconds)
     - float iTimeDelta   (frame delta seconds)
     - int   iFrame       (frame counter)
     - vec4  iMouse       (xy: pixel cursor pos, zw: normalized 0..1 cursor pos)

2. Native WGSL (.wgsl):
   Provide a `@fragment fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32>`
   entry point using the standard `Uniforms` struct at `@group(0) @binding(0)`.
";
            let _ = fs::write(&readme_path, readme_content);
        }

        Self {
            config_file,
            shaders_dir,
        }
    }
}

impl AppConfig {
    /// Loads configuration from disk, falling back to defaults if missing or invalid.
    pub fn load(path: &Path) -> Self {
        match fs::read_to_string(path) {
            Ok(content) => match toml::from_str::<AppConfig>(&content) {
                Ok(mut cfg) => {
                    cfg.sanitize();
                    cfg
                }
                Err(err) => {
                    log::warn!("Failed to parse config file {:?}: {}. Using defaults.", path, err);
                    Self::default()
                }
            },
            Err(_) => {
                let defaults = Self::default();
                let _ = defaults.save(path);
                defaults
            }
        }
    }

    /// Persists the current configuration to `config.toml`.
    pub fn save(&self, path: &Path) -> Result<(), String> {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).map_err(|e| format!("Failed to create config dir: {e}"))?;
        }
        let serialized =
            toml::to_string_pretty(self).map_err(|e| format!("Failed to serialize config: {e}"))?;
        fs::write(path, serialized).map_err(|e| format!("Failed to write config file: {e}"))
    }

    /// Clamps numeric fields into safe operating ranges.
    pub fn sanitize(&mut self) {
        self.render_scale = self.render_scale.clamp(0.5, 1.0);
        self.speed = self.speed.clamp(0.1, 3.0);
        if self.fps_limit > 0 {
            self.fps_limit = self.fps_limit.clamp(10, 240);
        }
        self.max_cpu_load_percent = self.max_cpu_load_percent.clamp(50, 95);
        self.max_gpu_load_percent = self.max_gpu_load_percent.clamp(40, 98);
        let max_resume = self.max_gpu_load_percent.saturating_sub(5).max(20);
        self.gpu_resume_load_percent = self.gpu_resume_load_percent.clamp(20, max_resume);
        self.min_fps_threshold = self.min_fps_threshold.clamp(8, 30);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gpu_thresholds_defaults_and_sanitize() {
        let mut cfg = AppConfig::default();
        assert_eq!(cfg.max_gpu_load_percent, 85);
        assert_eq!(cfg.gpu_resume_load_percent, 65);
        assert!(!cfg.show_fps);

        cfg.max_gpu_load_percent = 50;
        cfg.gpu_resume_load_percent = 90;
        cfg.sanitize();
        assert_eq!(cfg.max_gpu_load_percent, 50);
        assert_eq!(cfg.gpu_resume_load_percent, 45);
        assert!(cfg.gpu_resume_load_percent <= cfg.max_gpu_load_percent - 5);

        cfg.max_gpu_load_percent = 10;
        cfg.gpu_resume_load_percent = 5;
        cfg.sanitize();
        assert_eq!(cfg.max_gpu_load_percent, 40);
        assert_eq!(cfg.gpu_resume_load_percent, 20);
    }
}
