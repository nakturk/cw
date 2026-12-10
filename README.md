# ChromaWall

Ultra-lightweight **4K GPU-accelerated procedural shader live wallpaper** for **Windows 11**, built in **Rust + `wgpu`** with a cross-platform architecture ready for **Linux** (Wayland `wlr-layer-shell` / X11).

## Key Features
- **Pure GPU Rendering (Near-0% CPU):** Uses `wgpu` (DirectX 12 on Windows 11, Vulkan on Linux) with a single full-screen triangle draw call and 48-byte uniform upload per frame.
- **4K Resolution & GPU Scaling:** Native 4K (`3840x2160`) direct rendering, plus optional 50% / 75% internal render scale with hardware bilinear upscaling to reduce GPU load.
- **14 Built-in 4K Procedural Shaders:**
  - *Aurora Borealis*, *Deep Cosmic Nebula*, *Liquid Silk Plasma*, *Synthwave Horizon*, *Starfield Drift*
  - *Deep Ocean Caustics*, *Digital Rain*, *Bioluminescent Metaballs*, *Event Horizon*, *Prismatic Voronoi Crystal*
  - *Midnight Sakura Wind*, *Holographic Topo Waves*, *Winter Snowfall*, *Thunderstorm Rain*
- **Custom WGSL & Shadertoy-Compatible GLSL + Hot-Reload:** Drop `.wgsl`, `.glsl`, or `.frag` files into `%APPDATA%\ChromaWall\shaders\` — edits are detected and hot-reloaded automatically without restarting.
- **Smart Pause (~0% CPU / 0% GPU):** Automatically pauses when a fullscreen or maximized window covers the primary display, when running on battery power, or when the screen is locked.
- **Zero-Overhead Settings UI:** Runs silently in the Windows System Tray. Left-click the tray icon (or right-click → *Open Settings...*) to open the lightweight `egui` settings window; closing it destroys the UI completely.
- **Portable Single `.exe`:** Config is stored in `%APPDATA%\ChromaWall\config.toml`, with an optional *Start with Windows* toggle in Settings.

## Running
Launch the portable release binary:
```powershell
.\target\release\chromawall.exe
```

## Building from Source

### Windows 11
Requires Rust (`stable-x86_64-pc-windows-msvc`) and Visual Studio C++ Build Tools:
```powershell
cargo test
cargo build --release
```

### Linux (Development Guide)
Install system development libraries for `wgpu` (Vulkan), `winit` (Wayland/X11), and `tray-icon` (GTK3/AppIndicator):

- **Ubuntu / Debian:**
  ```bash
  sudo apt install build-essential pkg-config libgtk-3-dev libayatana-appindicator3-dev libxdo-dev libwayland-dev libxkbcommon-dev libvulkan-dev
  ```
- **Arch Linux:**
  ```bash
  sudo pacman -S base-devel pkgconf gtk3 libayatana-appindicator xdotool wayland libxkbcommon vulkan-icd-loader
  ```
- **Fedora:**
  ```bash
  sudo dnf install gcc pkg-config gtk3-devel libayatana-appindicator-gtk3-devel libxdo-devel wayland-devel libxkbcommon-devel vulkan-loader-devel
  ```

Then pull and build:
```bash
git clone https://github.com/nakturk/cw.git
cd cw
cargo test
cargo run
```

**Linux Status:**
- **Ready out of the box:** `wgpu` Vulkan rendering, all 14 4K shaders, custom WGSL/GLSL hot-reload (`~/.config/chromawall/shaders/`), `egui` Settings UI, XDG autostart (`~/.config/autostart/chromawall.desktop`), and `/sys/class/power_supply` battery Smart Pause.
- **Next steps in `src/platform/linux.rs`:**
  1. Attach the wallpaper window behind desktop icons via Wayland `wlr-layer-shell` (`Layer::Background`) or X11 `_NET_WM_WINDOW_TYPE_DESKTOP`.
  2. Implement Linux fullscreen window occlusion & D-Bus lock-screen detection for Smart Pause.
  3. Initialize GTK (`gtk::init()`) on Linux if using `tray-icon` with GTK3/AppIndicator (or switch to `ksni` for pure Wayland StatusNotifierItem).

## Project Structure
- `src/main.rs` — Event-driven `winit` loop (`ControlFlow::WaitUntil`), hot-reload watcher, and Smart Pause scheduler
- `src/config.rs` — Persistent `config.toml` and `%APPDATA%\ChromaWall\shaders\` path management
- `src/platform/` — Cross-platform `PlatformHost` trait (`windows.rs` for Windows 11 `Progman`/`WorkerW` + 24H2 support; `linux.rs` stub for Wayland/X11)
- `src/renderer/` — `wgpu` rendering engine, scaled offscreen upscale pass, and `naga` WGSL/GLSL compiler
- `src/shaders/` — Built-in 4K WGSL shaders and custom shader discovery
- `src/ui/` — System tray controller and on-demand `egui` Settings window
