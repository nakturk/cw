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
        ShaderEntry {
            id: "builtin:neon_tunnel".to_string(),
            name: "Neon Cyber Tunnel 3D".to_string(),
            description:
                "Raymarched 3D twisting sci-fi neon corridor with glowing energy rings and cursor steering"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/neon_tunnel.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:mandelbulb".to_string(),
            name: "Mandelbulb Fractal 3D".to_string(),
            description:
                "Raymarched 3D power-8 Mandelbulb fractal with iridescent orbit-trap shading and cursor orbit"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/mandelbulb.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:cyber_city".to_string(),
            name: "Cyberpunk Megacity 3D".to_string(),
            description:
                "Raymarched 3D nocturnal skyscraper canyon flyover with neon windows and traffic streams"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/cyber_city.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:crystal_cavern".to_string(),
            name: "Crystal Cavern 3D".to_string(),
            description:
                "Raymarched 3D underground cave lined with glowing amethyst and aquamarine crystal clusters"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/crystal_cavern.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:volumetric_clouds".to_string(),
            name: "Sunset Cloudscape 3D".to_string(),
            description:
                "Volumetric 3D raymarched sunset sky gliding over sunlit billowing cumulus clouds"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/volumetric_clouds.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:floating_islands".to_string(),
            name: "Floating Monoliths 3D".to_string(),
            description:
                "Raymarched 3D levitating obsidian monoliths and glowing rune rings over a reflective twilight sea"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/floating_islands.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:molten_core".to_string(),
            name: "Molten Planet Core 3D".to_string(),
            description:
                "Raymarched 3D fractured volcanic planetoid with glowing magma fissures and orbiting embers"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/molten_core.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:infinite_temple".to_string(),
            name: "Infinite Fractal Temple 3D".to_string(),
            description:
                "Raymarched 3D recursive Menger-sponge architectural cathedral with golden volumetric glow"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/infinite_temple.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:deep_abyss".to_string(),
            name: "Bioluminescent Jellyfish 3D".to_string(),
            description:
                "Raymarched 3D translucent bioluminescent jellyfish pulsing gracefully in the deep ocean"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/deep_abyss.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:chrome_torus".to_string(),
            name: "Liquid Chrome Knot 3D".to_string(),
            description:
                "Raymarched 3D twisted liquid-chrome torus sculpture with iridescent studio reflections"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/chrome_torus.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:earth_3d".to_string(),
            name: "Planet Earth 3D".to_string(),
            description:
                "3D orbital planet Earth with continents, clouds, night city lights, atmosphere, and orbiting moon"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/earth_3d.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:neon_moto_3d".to_string(),
            name: "Neon Superbike 3D".to_string(),
            description:
                "Raymarched 3D cyber superbike leaning through a neon night highway with glowing wheel rims and trails"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/neon_moto_3d.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:offroad_4x4_3d".to_string(),
            name: "Desert 4x4 Overland 3D".to_string(),
            description:
                "Raymarched 3D expedition 4x4 off-roader climbing golden desert canyon dunes with LED lightbar and dust"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/offroad_4x4_3d.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:black_stallion_3d".to_string(),
            name: "Black Stallion 3D".to_string(),
            description:
                "Raymarched 3D glossy black stallion galloping across a misty golden twilight beach with cursor orbit"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/black_stallion_3d.wgsl"),
                language: ShaderLanguage::Wgsl,
            },
        },
        ShaderEntry {
            id: "builtin:nokia_3d".to_string(),
            name: "Nokia 3D".to_string(),
            description:
                "Slowly floating 3D extruded 2023 Nokia wordmark in deep space with electric blue bevel glow"
                    .to_string(),
            origin: ShaderOrigin::Builtin {
                source: include_str!("builtin/nokia_3d.wgsl"),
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
