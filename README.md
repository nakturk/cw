# ChromaWall

Ultra-lightweight **4K GPU-accelerated procedural shader live wallpaper** for **Windows 11** and **Linux (X11)**, built in **Rust + `wgpu`** (with Wayland `wlr-layer-shell` support planned).

## Screenshots

| *Aurora Borealis* (with live FPS / GPU HUD overlay) | *Planet Earth 3D* |
| :---: | :---: |
| ![Aurora Borealis](docs/screenshots/aurora.png) | ![Planet Earth 3D](docs/screenshots/earth_3d.png) |
| *Cyberpunk Megacity 3D* | *Event Horizon* |
| ![Cyberpunk Megacity 3D](docs/screenshots/cyber_city.png) | ![Event Horizon](docs/screenshots/black_hole.png) |
| *Mandelbulb Fractal 3D* | *Neon Superbike 3D* |
| ![Mandelbulb Fractal 3D](docs/screenshots/mandelbulb.png) | ![Neon Superbike 3D](docs/screenshots/neon_moto_3d.png) |

### Settings & Live Diagnostics

<img src="docs/screenshots/settings.png" width="520" alt="ChromaWall Settings UI" />

## Key Features
- **Pure GPU Rendering (Near-0% CPU):** Uses `wgpu` (DirectX 12 on Windows 11, Vulkan on Linux) with a single full-screen triangle draw call and 48-byte uniform upload per frame.
- **4K Resolution & GPU Scaling:** Native 4K (`3840x2160`) direct rendering, plus optional 50% / 75% internal render scale with hardware bilinear upscaling to reduce GPU load.
- **29 Built-in 4K Procedural Shaders:**
  - *Aurora Borealis*, *Deep Cosmic Nebula*, *Liquid Silk Plasma*, *Synthwave Horizon*, *Starfield Drift*
  - *Deep Ocean Caustics*, *Digital Rain*, *Bioluminescent Metaballs*, *Event Horizon*, *Prismatic Voronoi Crystal*
  - *Midnight Sakura Wind*, *Holographic Topo Waves*, *Winter Snowfall*, *Thunderstorm Rain*
  - *Neon Cyber Tunnel 3D*, *Mandelbulb Fractal 3D*, *Cyberpunk Megacity 3D*, *Crystal Cavern 3D*, *Sunset Cloudscape 3D*
  - *Floating Monoliths 3D*, *Molten Planet Core 3D*, *Infinite Fractal Temple 3D*, *Bioluminescent Jellyfish 3D*, *Liquid Chrome Knot 3D*
  - *Planet Earth 3D*, *Neon Superbike 3D*, *Desert 4x4 Overland 3D*, *Black Stallion 3D*, *Nokia 3D*
- **Custom WGSL & Shadertoy-Compatible GLSL + Hot-Reload:** Drop `.wgsl`, `.glsl`, or `.frag` files into `%APPDATA%\ChromaWall\shaders\` (Windows) or `~/.config/chromawall/shaders/` (Linux) — edits are detected and hot-reloaded automatically without restarting.
- **Smart Pause (~0% CPU / 0% GPU):** Automatically pauses when a fullscreen or maximized window covers the primary display, when running on battery power, when the screen is locked, or when system GPU utilization, CPU load, or GPU FPS crosses configurable thresholds (with hysteresis & cooldown auto-resume).
- **Optional On-Wallpaper FPS / GPU HUD:** Toggleable lightweight native-resolution overlay displaying live FPS and GPU utilization directly on the wallpaper.
- **Zero-Overhead Settings UI:** Runs silently in the system tray (Windows System Tray or Linux GTK3/AppIndicator). Left-click the tray icon (or right-click → *Open Settings...*) to open the lightweight `egui` settings window; closing it destroys the UI completely.
- **Portable Single Binary:** Config is stored in `%APPDATA%\ChromaWall\config.toml` (Windows) or `~/.config/chromawall/config.toml` (Linux), with an optional *Start with Windows / OS* toggle in Settings.

## Running
Launch the portable release binary:

- **Windows 11:**
  ```powershell
  .\target\release\chromawall.exe
  ```
- **Linux (X11):**
  ```bash
  ./target/release/chromawall
  ```

## Building from Source

### Windows 11
Requires Rust (`stable-x86_64-pc-windows-msvc`) and Visual Studio C++ Build Tools:
```powershell
cargo test
cargo build --release
```

#### Windows 11 Installer (`.exe` Setup)
Requires [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install JRSoftware.InnoSetup`):
```powershell
.\packaging\windows\build-installer.ps1
```
This builds `target\windows-installer\ChromaWall-0.1.0-x64-Setup.exe` with Start Menu / optional Desktop shortcuts, optional *Start with Windows*, and clean Add/Remove Programs uninstallation.

### Linux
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
cargo build --release
./target/release/chromawall
```

#### Debian / Ubuntu / Linux Mint (`.deb` Package)
Build a `.deb` package and install it with `dpkg`:
```bash
./packaging/linux/build-deb.sh
sudo dpkg -i target/debian/chromawall_0.1.0_amd64.deb
```
If any runtime dependency is missing, resolve it with:
```bash
sudo apt-get install -f
```
To uninstall:
```bash
sudo dpkg -r chromawall
```

**Linux Status:**
- **Supported on X11:** `wgpu` Vulkan rendering, all 24+ 4K shaders, custom WGSL/GLSL hot-reload (`~/.config/chromawall/shaders/`), dedicated GTK3/AppIndicator system tray thread, `egui` Settings UI, X11 desktop attachment behind desktop icons (`_NET_WM_WINDOW_TYPE_DESKTOP`, EWMH restacking below `nemo-desktop`, X11 SHAPE click-through), XRandR primary monitor geometry, global cursor tracking (`query_pointer`), Smart Pause (battery via `/sys/class/power_supply`, X11 screensaver lock, fullscreen/maximized occlusion), and XDG autostart (`~/.config/autostart/chromawall.desktop`).
- **Remaining in `src/platform/linux.rs` (Wayland):**
  1. Attach the wallpaper window behind desktop icons via Wayland `wlr-layer-shell` (`Layer::Background`).
  2. Implement Wayland fullscreen window occlusion & D-Bus lock-screen detection for Smart Pause.

## Project Structure
- `src/main.rs` — Event-driven `winit` loop (`ControlFlow::WaitUntil`), hot-reload watcher, and Smart Pause scheduler
- `src/config.rs` — Persistent `config.toml` and OS config/shaders path management
- `src/platform/` — Cross-platform `PlatformHost` trait (`windows.rs` for Windows 11 `Progman`/`WorkerW` + 24H2 support; `linux.rs` for X11 desktop integration and Wayland detection)
- `src/renderer/` — `wgpu` rendering engine, scaled offscreen upscale pass, and `naga` WGSL/GLSL compiler
- `src/shaders/` — Built-in 4K WGSL shaders and custom shader discovery
- `src/ui/` — System tray controller and on-demand `egui` Settings window
- `packaging/linux/` — Debian `.deb` packaging script, `.desktop` entry, and SVG icon
- `packaging/windows/` — Windows 11 Inno Setup installer script (`.iss`), build script (`.ps1`), and multi-resolution `.ico` icon
- `android/` — Native Android (`Kotlin` + `OpenGL ES 3.0` + `Jetpack Compose`) live wallpaper app (`WallpaperService`) with all 29 GLSL ES 3.00 shaders, gyroscope tilt, touch orbit, Battery Saver & high-load/thermal Smart Pause, and `.glsl`/`.frag` import

### Android (Kotlin + OpenGL ES 3.0)
Requires JDK 17 and Android SDK (`compileSdk 36`, `minSdk 26`):
```powershell
cd android
.\gradlew.bat testDebugUnitTest assembleDebug
```
Install the generated debug APK onto a connected phone via ADB:
```powershell
adb install -r .\app\build\outputs\apk\debug\app-debug.apk
```
