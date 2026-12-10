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
Requires Rust (`stable-x86_64-pc-windows-msvc`) and Visual Studio C++ Build Tools:
```powershell
cargo test
cargo build --release
```

## Project Structure
- `src/main.rs` — Event-driven `winit` loop (`ControlFlow::WaitUntil`), hot-reload watcher, and Smart Pause scheduler
- `src/config.rs` — Persistent `config.toml` and `%APPDATA%\ChromaWall\shaders\` path management
- `src/platform/` — Cross-platform `PlatformHost` trait (`windows.rs` for Windows 11 `Progman`/`WorkerW` + 24H2 support; `linux.rs` stub for Wayland/X11)
- `src/renderer/` — `wgpu` rendering engine, scaled offscreen upscale pass, and `naga` WGSL/GLSL compiler
- `src/shaders/` — Built-in 4K WGSL shaders and custom shader discovery
- `src/ui/` — System tray controller and on-demand `egui` Settings window
