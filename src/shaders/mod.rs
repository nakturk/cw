//! Shader catalog managing built-in 4K procedural shaders and dynamically
//! discovered custom WGSL/GLSL shaders in `%APPDATA%\ChromaWall\shaders\`.

use crate::renderer::shader::ShaderLanguage;
use std::fs;
use std::path::{Path, PathBuf};

/// Where a shader's source code originates.
#[derive(Debug, Clone)]
pub enum ShaderOrigin {
    /// Embedded directly in the executable binary.
    Builtin {
        source: &'static str,
        language: ShaderLanguage,
    },
    /// Loaded from a user file on disk (supports hot-reload).
    Custom {
        path: PathBuf,
        language: ShaderLanguage,
    },
}

/// Metadata entry describing an available wallpaper shader.
#[derive(Debug, Clone)]
pub struct ShaderEntry {
    /// Stable unique identifier saved in `config.toml` (e.g. `"builtin:aurora"` or `"custom:wave.glsl"`).
    pub id: String,
    /// Human-readable display name shown in the Tray menu and Settings UI.
    pub name: String,
    /// Short description of the visual style.
    pub description: String,
    /// Source origin (built-in or file path).
    pub origin: ShaderOrigin,
}

impl ShaderEntry {
    /// Reads the shader's source code and language (from memory for built-ins, from disk for custom).
    pub fn load_source(&self) -> Result<(String, ShaderLanguage), String> {
        match &self.origin {
            ShaderOrigin::Builtin { source, language } => Ok(((*source).to_string(), *language)),
            ShaderOrigin::Custom { path, language } => {
                let text = fs::read_to_string(path)
                    .map_err(|e| format!("Failed to read shader {:?}: {e}", path))?;
                Ok((text, *language))
            }
        }
    }

    /// Returns `true` if this entry is a custom user shader loaded from disk.
    pub fn is_custom(&self) -> bool {
        matches!(self.origin, ShaderOrigin::Custom { .. })
    }
}

/// Returns the curated built-in 4K procedural shaders embedded in the binary.
pub fn builtin_shaders() -> Vec<ShaderEntry> {
    vec![
        ShaderEntry {
            id: "builtin:aurora".to_string(),
            name: "Aurora Borealis".to_string(),
            description: "Flowing northern lights curtains over a 4K arctic night sky".to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/aurora.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:nebula".to_string(),
            name: "Deep Cosmic Nebula".to_string(),
            description: "Domain-warped deep space nebula with cursor gravity swirl".to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/nebula.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:silk_plasma".to_string(),
            name: "Liquid Silk Plasma".to_string(),
            description: "Ultra-low GPU cost iridescent liquid waves with cursor ripples".to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/silk_plasma.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:cyber_horizon".to_string(),
            name: "Synthwave Horizon".to_string(),
            description: "Crisp 4K retro-futuristic neon perspective grid and sunset".to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/cyber_horizon.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:starfield".to_string(),
            name: "Starfield Drift".to_string(),
            description: "Multi-layer 4K parallax starfield with subtle cursor steering".to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/starfield.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:ocean_caustics".to_string(),
            name: "Deep Ocean Caustics".to_string(),
            description: "Shimmering underwater sunlight caustics with cursor ripple waves"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/ocean_caustics.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:matrix_rain".to_string(),
            name: "Digital Rain".to_string(),
            description: "Crisp 4K procedural neon matrix glyph streams with cursor glow".to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/matrix_rain.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:lava_lamp".to_string(),
            name: "Bioluminescent Metaballs".to_string(),
            description: "Glossy drifting liquid orbs in obsidian space with a cursor-tracking orb"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/lava_lamp.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:black_hole".to_string(),
            name: "Event Horizon".to_string(),
            description: "Gravitational lensing black hole with swirling relativistic accretion disk"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/black_hole.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:voronoi_crystal".to_string(),
            name: "Prismatic Voronoi Crystal".to_string(),
            description: "Faceted 4K crystalline stained-glass reflections lit by your cursor"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/voronoi_crystal.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:sakura_wind".to_string(),
            name: "Midnight Sakura Wind".to_string(),
            description: "Moonlit twilight sky with cherry blossom petals steered by cursor wind"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/sakura_wind.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:cyber_waves".to_string(),
            name: "Holographic Topo Waves".to_string(),
            description: "Minimalist ultra-low-GPU 4K topographic contour lines with cursor lift"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/cyber_waves.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:snowfall".to_string(),
            name: "Winter Snowfall".to_string(),
            description: "Multi-layer 4K bokeh snowfall over a moonlit pine valley with cursor wind"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/snowfall.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:thunder_rain".to_string(),
            name: "Thunderstorm Rain".to_string(),
            description: "Heavy 4K storm rain, rolling clouds, and branching lightning bolts"
                .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/thunder_rain.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
    ]
}

/// Scans the user's custom shaders directory for `.wgsl`, `.glsl`, `.frag`, and `.fs` files
/// and merges them with the built-in shader catalog.
pub fn discover_shaders(shaders_dir: &Path) -> Vec<ShaderEntry> {
    let mut entries = builtin_shaders();

    let Ok(read_dir) = fs::read_dir(shaders_dir) else {
        return entries;
    };

    let mut custom_entries = Vec::new();
    for entry in read_dir.flatten() {
        let path = entry.path();
        if !path.is_file() {
            continue;
        }
        let Some(language) = ShaderLanguage::from_path(&path) else {
            continue;
        };
        let Some(file_name) = path.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        let display_name = path
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or(file_name)
            .to_string();

        let lang_label = match language {
            ShaderLanguage::Wgsl => "Custom WGSL",
            ShaderLanguage::Glsl => "Custom GLSL (Shadertoy)",
        };

        custom_entries.push(ShaderEntry {
            id: format!("custom:{file_name}"),
            name: display_name,
            description: format!("{lang_label} — {file_name}"),
            origin: ShaderOrigin::Custom { path, language },
        });
    }

    custom_entries.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    entries.extend(custom_entries);
    entries
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::renderer::shader::compile_shader;

    #[test]
    fn all_builtin_shaders_compile_and_validate() {
        for shader in builtin_shaders() {
            let (src, lang) = shader.load_source().expect("builtin source must load");
            compile_shader(&src, lang).unwrap_or_else(|err| {
                panic!("Built-in shader '{}' failed validation:\n{}", shader.id, err)
            });
        }
    }

    #[test]
    fn shadertoy_glsl_compiles_to_wgsl() {
        let sample = r#"
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec3 col = 0.5 + 0.5 * cos(iTime + uv.xyx + vec3(0.0, 2.0, 4.0));
    fragColor = vec4(col, 1.0);
}
"#;
        let compiled = compile_shader(sample, ShaderLanguage::Glsl)
            .expect("Shadertoy GLSL sample should compile cleanly");
        assert_eq!(compiled.fragment_entry, "main");
        assert!(!compiled.fragment_wgsl.is_empty());
    }
}
