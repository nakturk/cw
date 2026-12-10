//! System tray icon and native context menu management.
//!
//! Uses a procedurally generated RGBA icon so the application stays a single
//! portable executable with zero external asset files.

use crate::config::APP_NAME;
use crate::shaders::ShaderEntry;
use tray_icon::menu::{CheckMenuItem, Menu, MenuEvent, MenuId, MenuItem, PredefinedMenuItem, Submenu};
use tray_icon::{Icon, MouseButton, MouseButtonState, TrayIcon, TrayIconBuilder, TrayIconEvent};

/// High-level user actions triggered from the system tray icon or context menu.
#[derive(Debug, Clone)]
pub enum TrayAction {
    OpenSettings,
    TogglePause,
    SelectShader(String),
    OpenShadersFolder,
    Quit,
}

/// Manages the OS system tray icon and its dynamic context menu.
pub struct TrayController {
    tray_icon: TrayIcon,
    open_settings_id: MenuId,
    toggle_pause_id: MenuId,
    open_folder_id: MenuId,
    quit_id: MenuId,
    /// Maps menu item IDs to shader catalog IDs for quick switching.
    shader_item_ids: Vec<(MenuId, String)>,
}

impl TrayController {
    /// Creates the system tray icon with an initial menu built from the shader catalog.
    pub fn new(
        shaders: &[ShaderEntry],
        active_shader_id: &str,
        is_manual_paused: bool,
    ) -> Result<Self, String> {
        let icon = generate_tray_icon()?;
        let (menu, open_settings_id, toggle_pause_id, open_folder_id, quit_id, shader_item_ids) =
            Self::build_menu(shaders, active_shader_id, is_manual_paused);

        let tray_icon = TrayIconBuilder::new()
            .with_tooltip(format!("{APP_NAME} — 4K GPU Live Wallpaper"))
            .with_icon(icon)
            .with_menu(Box::new(menu))
            .with_menu_on_left_click(false)
            .build()
            .map_err(|e| format!("Failed to create system tray icon: {e}"))?;

        Ok(Self {
            tray_icon,
            open_settings_id,
            toggle_pause_id,
            open_folder_id,
            quit_id,
            shader_item_ids,
        })
    }

    /// Rebuilds the tray menu when the shader list, active shader, or pause state changes.
    pub fn update_menu(
        &mut self,
        shaders: &[ShaderEntry],
        active_shader_id: &str,
        is_manual_paused: bool,
    ) {
        let (menu, open_settings_id, toggle_pause_id, open_folder_id, quit_id, shader_item_ids) =
            Self::build_menu(shaders, active_shader_id, is_manual_paused);
        self.open_settings_id = open_settings_id;
        self.toggle_pause_id = toggle_pause_id;
        self.open_folder_id = open_folder_id;
        self.quit_id = quit_id;
        self.shader_item_ids = shader_item_ids;
        self.tray_icon.set_menu(Some(Box::new(menu)));
    }

    /// Polls non-blocking tray click and menu selection events.
    pub fn poll_actions(&self) -> Vec<TrayAction> {
        let mut actions = Vec::new();

        // Left-clicking the tray icon opens the Settings window.
        while let Ok(event) = TrayIconEvent::receiver().try_recv() {
            if let TrayIconEvent::Click {
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                ..
            } = event
            {
                actions.push(TrayAction::OpenSettings);
            }
        }

        // Handle right-click context menu selections.
        while let Ok(event) = MenuEvent::receiver().try_recv() {
            let id = event.id;
            if id == self.open_settings_id {
                actions.push(TrayAction::OpenSettings);
            } else if id == self.toggle_pause_id {
                actions.push(TrayAction::TogglePause);
            } else if id == self.open_folder_id {
                actions.push(TrayAction::OpenShadersFolder);
            } else if id == self.quit_id {
                actions.push(TrayAction::Quit);
            } else if let Some((_, shader_id)) =
                self.shader_item_ids.iter().find(|(item_id, _)| *item_id == id)
            {
                actions.push(TrayAction::SelectShader(shader_id.clone()));
            }
        }

        actions
    }

    /// Constructs the native OS context menu hierarchy.
    fn build_menu(
        shaders: &[ShaderEntry],
        active_shader_id: &str,
        is_manual_paused: bool,
    ) -> (
        Menu,
        MenuId,
        MenuId,
        MenuId,
        MenuId,
        Vec<(MenuId, String)>,
    ) {
        let menu = Menu::new();

        let open_settings = MenuItem::new("Open Settings...", true, None);
        let toggle_pause = CheckMenuItem::new("Paused", true, is_manual_paused, None);
        let shaders_submenu = Submenu::new("Shaders", true);
        let open_folder = MenuItem::new("Open Custom Shaders Folder", true, None);
        let quit = MenuItem::new("Quit", true, None);

        let mut shader_item_ids = Vec::with_capacity(shaders.len());
        let mut added_custom_sep = false;

        for shader in shaders {
            if shader.is_custom() && !added_custom_sep {
                let _ = shaders_submenu.append(&PredefinedMenuItem::separator());
                added_custom_sep = true;
            }
            let is_active = shader.id == active_shader_id;
            let item = CheckMenuItem::new(&shader.name, true, is_active, None);
            shader_item_ids.push((item.id().clone(), shader.id.clone()));
            let _ = shaders_submenu.append(&item);
        }

        let _ = menu.append(&open_settings);
        let _ = menu.append(&toggle_pause);
        let _ = menu.append(&PredefinedMenuItem::separator());
        let _ = menu.append(&shaders_submenu);
        let _ = menu.append(&open_folder);
        let _ = menu.append(&PredefinedMenuItem::separator());
        let _ = menu.append(&quit);

        (
            menu,
            open_settings.id().clone(),
            toggle_pause.id().clone(),
            open_folder.id().clone(),
            quit.id().clone(),
            shader_item_ids,
        )
    }
}

/// Procedurally generates a crisp 32x32 RGBA aurora-orb icon for the system tray.
fn generate_tray_icon() -> Result<Icon, String> {
    const SIZE: u32 = 32;
    let mut rgba = vec![0u8; (SIZE * SIZE * 4) as usize];

    for y in 0..SIZE {
        for x in 0..SIZE {
            let nx = (x as f32 + 0.5) / SIZE as f32 * 2.0 - 1.0;
            let ny = (y as f32 + 0.5) / SIZE as f32 * 2.0 - 1.0;
            let dist = (nx * nx + ny * ny).sqrt();

            let idx = ((y * SIZE + x) * 4) as usize;
            if dist <= 0.92 {
                // Smooth circular anti-aliased alpha edge
                let alpha = ((0.92 - dist) / 0.12).clamp(0.0, 1.0);
                // Diagonal aurora gradient (emerald -> cyan -> violet)
                let grad = ((nx - ny) * 0.5 + 0.5).clamp(0.0, 1.0);
                let glow = (1.0 - dist).clamp(0.0, 1.0).powf(1.6);

                let r = (25.0 + grad * 135.0 + glow * 45.0).clamp(0.0, 255.0) as u8;
                let g = (210.0 - grad * 90.0 + glow * 45.0).clamp(0.0, 255.0) as u8;
                let b = (165.0 + grad * 85.0).clamp(0.0, 255.0) as u8;

                rgba[idx] = r;
                rgba[idx + 1] = g;
                rgba[idx + 2] = b;
                rgba[idx + 3] = (alpha * 255.0) as u8;
            }
        }
    }

    Icon::from_rgba(rgba, SIZE, SIZE).map_err(|e| format!("Failed to build tray icon: {e}"))
}
