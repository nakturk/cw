//! Shader uniform definitions, WGSL validation, and Shadertoy-compatible GLSL
//! to WGSL compilation using `naga`.

use bytemuck::{Pod, Zeroable};
use naga::back::wgsl as wgsl_back;
use naga::front::glsl as glsl_front;
use naga::front::wgsl as wgsl_front;
use naga::valid::{Capabilities, ValidationFlags, Validator};
use std::path::Path;

/// GPU uniform buffer uploaded once per frame (48 bytes, 16-byte aligned).
#[repr(C)]
#[derive(Debug, Clone, Copy, Pod, Zeroable)]
pub struct ShaderUniforms {
    /// `x` = render width (px), `y` = render height (px), `z` = aspect ratio, `w` = render scale.
    pub resolution: [f32; 4],
    /// `x` = elapsed time (seconds), `y` = frame delta (seconds), `z` = frame index, `w` = speed.
    pub time: [f32; 4],
    /// `xy` = cursor in render pixels (bottom-left origin), `zw` = normalized cursor `[0..1]`.
    pub mouse: [f32; 4],
}

/// Source format of a wallpaper shader.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ShaderLanguage {
    Wgsl,
    Glsl,
}

impl ShaderLanguage {
    /// Infers shader language from a file extension.
    pub fn from_path(path: &Path) -> Option<Self> {
        let ext = path.extension()?.to_str()?.to_ascii_lowercase();
        match ext.as_str() {
            "wgsl" => Some(Self::Wgsl),
            "glsl" | "frag" | "fs" => Some(Self::Glsl),
            _ => None,
        }
    }
}

/// Result of compiling and validating a shader into WGSL modules ready for `wgpu`.
pub struct CompiledShader {
    /// Validated WGSL source for the vertex stage.
    pub vertex_wgsl: String,
    /// Entry point name in `vertex_wgsl`.
    pub vertex_entry: &'static str,
    /// Validated WGSL source for the fragment stage.
    pub fragment_wgsl: String,
    /// Entry point name in `fragment_wgsl`.
    pub fragment_entry: &'static str,
}

/// Shared full-screen triangle vertex shader (zero vertex buffer needed).
/// Outputs `uv` in `[0, 1]` with `y = 0` at the bottom (Shadertoy convention).
pub const FULLSCREEN_VERTEX_WGSL: &str = r#"
struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn vs_main(@builtin(vertex_index) vertex_index: u32) -> VertexOutput {
    // Oversized triangle covering clip space [-1, 1] x [-1, 1].
    var positions = array<vec2<f32>, 3>(
        vec2<f32>(-1.0, -1.0),
        vec2<f32>( 3.0, -1.0),
        vec2<f32>(-1.0,  3.0),
    );
    var uvs = array<vec2<f32>, 3>(
        vec2<f32>(0.0, 0.0),
        vec2<f32>(2.0, 0.0),
        vec2<f32>(0.0, 2.0),
    );

    var out: VertexOutput;
    out.position = vec4<f32>(positions[vertex_index], 0.0, 1.0);
    out.uv = uvs[vertex_index];
    return out;
}
"#;

/// Standard `Uniforms` block prepended to WGSL fragment shaders that omit it.
const WGSL_UNIFORM_HEADER: &str = r#"
struct Uniforms {
    resolution: vec4<f32>,
    time: vec4<f32>,
    mouse: vec4<f32>,
};

@group(0) @binding(0)
var<uniform> u: Uniforms;
"#;

/// Compiles and validates either a WGSL or Shadertoy-compatible GLSL fragment shader.
/// Returns a clear error string on syntax/validation failure without panicking `wgpu`.
pub fn compile_shader(source: &str, language: ShaderLanguage) -> Result<CompiledShader, String> {
    match language {
        ShaderLanguage::Wgsl => compile_wgsl(source),
        ShaderLanguage::Glsl => compile_glsl(source),
    }
}

/// Validates a WGSL shader, automatically injecting `Uniforms` if not already declared.
fn compile_wgsl(source: &str) -> Result<CompiledShader, String> {
    let fragment_wgsl = if source.contains("@group(0)") {
        source.to_string()
    } else {
        format!("{WGSL_UNIFORM_HEADER}\n{source}")
    };

    // Parse and validate with naga so broken user shaders are caught gracefully.
    let module = wgsl_front::parse_str(&fragment_wgsl)
        .map_err(|err| format!("WGSL parse error:\n{}", err.emit_to_string(&fragment_wgsl)))?;

    let mut validator = Validator::new(ValidationFlags::all(), Capabilities::all());
    validator
        .validate(&module)
        .map_err(|err| format!("WGSL validation error:\n{}", err.emit_to_string(&fragment_wgsl)))?;

    // Verify that `fs_main` exists as a fragment entry point.
    let has_fs_main = module
        .entry_points
        .iter()
        .any(|ep| ep.name == "fs_main" && ep.stage == naga::ShaderStage::Fragment);
    if !has_fs_main {
        return Err(
            "WGSL shader must define `@fragment fn fs_main(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32>`"
                .to_string(),
        );
    }

    Ok(CompiledShader {
        vertex_wgsl: FULLSCREEN_VERTEX_WGSL.to_string(),
        vertex_entry: "vs_main",
        fragment_wgsl,
        fragment_entry: "fs_main",
    })
}

/// Wraps Shadertoy-style GLSL (`mainImage`) into GLSL 450, validates it, and translates
/// it to WGSL via `naga`.
fn compile_glsl(source: &str) -> Result<CompiledShader, String> {
    // Strip any `#version` directive from user code because we prepend `#version 450`.
    let cleaned_source: String = source
        .lines()
        .filter(|line| !line.trim_start().starts_with("#version"))
        .collect::<Vec<_>>()
        .join("\n");

    let has_main_image = cleaned_source.contains("mainImage");
    let wrapper_footer = if has_main_image {
        r#"
void main() {
    vec2 fragCoord = v_uv * u_resolution.xy;
    vec4 color = vec4(0.0, 0.0, 0.0, 1.0);
    mainImage(color, fragCoord);
    f_color = vec4(color.rgb, 1.0);
}
"#
    } else {
        ""
    };

    let full_glsl = format!(
        r#"#version 450

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 f_color;

layout(set = 0, binding = 0) uniform Uniforms {{
    vec4 u_resolution;
    vec4 u_time;
    vec4 u_mouse;
}};

#define iResolution u_resolution.xyz
#define iTime       u_time.x
#define iTimeDelta  u_time.y
#define iFrame      int(u_time.z)
#define iMouse      u_mouse

{cleaned_source}
{wrapper_footer}
"#
    );

    let mut frontend = glsl_front::Frontend::default();
    let options = glsl_front::Options::from(naga::ShaderStage::Fragment);
    let module = frontend.parse(&options, &full_glsl).map_err(|errors| {
        let details = errors
            .errors
            .iter()
            .map(|e| format!("  - {e}"))
            .collect::<Vec<_>>()
            .join("\n");
        format!("GLSL parse error:\n{details}")
    })?;

    let mut validator = Validator::new(ValidationFlags::all(), Capabilities::all());
    let module_info = validator
        .validate(&module)
        .map_err(|err| format!("GLSL validation error:\n{}", err.emit_to_string(&full_glsl)))?;

    let fragment_wgsl =
        wgsl_back::write_string(&module, &module_info, wgsl_back::WriterFlags::empty())
            .map_err(|err| format!("GLSL->WGSL translation error: {err}"))?;

    Ok(CompiledShader {
        vertex_wgsl: FULLSCREEN_VERTEX_WGSL.to_string(),
        vertex_entry: "vs_main",
        fragment_wgsl,
        fragment_entry: "main",
    })
}
