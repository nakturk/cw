package dev.chromawall.android.gl

import android.opengl.GLES30

class ShaderProgram private constructor(
    val programId: Int,
    private val uResolutionLoc: Int,
    private val uTimeLoc: Int,
    private val uMouseLoc: Int,
    private val uTextureLoc: Int,
) {
    fun use() {
        GLES30.glUseProgram(programId)
    }

    fun setUniforms(
        width: Float,
        height: Float,
        aspect: Float,
        renderScale: Float,
        elapsedSec: Float,
        deltaSec: Float,
        frameIndex: Float,
        speed: Float,
        mousePxX: Float,
        mousePxY: Float,
        mouseNormX: Float,
        mouseNormY: Float,
    ) {
        if (uResolutionLoc >= 0) {
            GLES30.glUniform4f(uResolutionLoc, width, height, aspect, renderScale)
        }
        if (uTimeLoc >= 0) {
            GLES30.glUniform4f(uTimeLoc, elapsedSec, deltaSec, frameIndex, speed)
        }
        if (uMouseLoc >= 0) {
            GLES30.glUniform4f(uMouseLoc, mousePxX, mousePxY, mouseNormX, mouseNormY)
        }
    }

    fun setTextureUnit(unit: Int) {
        if (uTextureLoc >= 0) {
            GLES30.glUniform1i(uTextureLoc, unit)
        }
    }

    fun delete() {
        if (programId != 0) {
            GLES30.glDeleteProgram(programId)
        }
    }

    companion object {
        const val FULLSCREEN_VERTEX_GLSL = """#version 300 es
out vec2 v_uv;

void main() {
    vec2 positions[3] = vec2[3](
        vec2(-1.0, -1.0),
        vec2( 3.0, -1.0),
        vec2(-1.0,  3.0)
    );
    vec2 uvs[3] = vec2[3](
        vec2(0.0, 0.0),
        vec2(2.0, 0.0),
        vec2(0.0, 2.0)
    );
    gl_Position = vec4(positions[gl_VertexID], 0.0, 1.0);
    v_uv = uvs[gl_VertexID];
}
"""

        private const val BLIT_FRAGMENT_GLSL = """#version 300 es
precision mediump float;
in vec2 v_uv;
out vec4 f_color;
uniform sampler2D u_tex;

void main() {
    f_color = texture(u_tex, v_uv);
}
"""

        fun buildFragmentSource(rawSource: String): String {
            val cleaned = rawSource
                .lineSequence()
                .filterNot { it.trimStart().startsWith("#version") }
                .joinToString("\n")

            val hasMainImage = cleaned.contains("mainImage")
            val hasFsMain = cleaned.contains("fs_main")
            val hasMain = Regex("""\bvoid\s+main\s*\(""").containsMatchIn(cleaned)

            val shadertoyHeader = if (hasMainImage) {
                """
#define iResolution u_resolution.xyz
#define iTime       u_time.x
#define iTimeDelta  u_time.y
#define iFrame      int(u_time.z)
#define iMouse      u_mouse
"""
            } else {
                ""
            }

            val footer = when {
                hasMainImage -> """
void main() {
    vec2 fragCoord = v_uv * u_resolution.xy;
    vec4 color = vec4(0.0, 0.0, 0.0, 1.0);
    mainImage(color, fragCoord);
    f_color = vec4(color.rgb, 1.0);
}
"""
                hasFsMain && !hasMain -> """
void main() {
    f_color = fs_main(v_uv);
}
"""
                else -> ""
            }

            return """#version 300 es
precision highp float;

in vec2 v_uv;
out vec4 f_color;

uniform vec4 u_resolution;
uniform vec4 u_time;
uniform vec4 u_mouse;
$shadertoyHeader
$cleaned
$footer
"""
        }

        fun compileWallpaperShader(rawFragmentSource: String): Result<ShaderProgram> =
            compile(FULLSCREEN_VERTEX_GLSL, buildFragmentSource(rawFragmentSource))

        fun compileBlitShader(): Result<ShaderProgram> =
            compile(FULLSCREEN_VERTEX_GLSL, BLIT_FRAGMENT_GLSL)

        private fun compile(vertexSrc: String, fragmentSrc: String): Result<ShaderProgram> = runCatching {
            val vs = compileStage(GLES30.GL_VERTEX_SHADER, vertexSrc)
            val fs = try {
                compileStage(GLES30.GL_FRAGMENT_SHADER, fragmentSrc)
            } catch (t: Throwable) {
                GLES30.glDeleteShader(vs)
                throw t
            }

            val program = GLES30.glCreateProgram()
            if (program == 0) {
                GLES30.glDeleteShader(vs)
                GLES30.glDeleteShader(fs)
                error("glCreateProgram returned 0")
            }

            GLES30.glAttachShader(program, vs)
            GLES30.glAttachShader(program, fs)
            GLES30.glLinkProgram(program)
            GLES30.glDeleteShader(vs)
            GLES30.glDeleteShader(fs)

            val linkStatus = IntArray(1)
            GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, linkStatus, 0)
            if (linkStatus[0] == 0) {
                val log = GLES30.glGetProgramInfoLog(program)
                GLES30.glDeleteProgram(program)
                error("Program link error:\n$log")
            }

            ShaderProgram(
                programId = program,
                uResolutionLoc = GLES30.glGetUniformLocation(program, "u_resolution"),
                uTimeLoc = GLES30.glGetUniformLocation(program, "u_time"),
                uMouseLoc = GLES30.glGetUniformLocation(program, "u_mouse"),
                uTextureLoc = GLES30.glGetUniformLocation(program, "u_tex"),
            )
        }

        private fun compileStage(type: Int, source: String): Int {
            val shader = GLES30.glCreateShader(type)
            if (shader == 0) error("glCreateShader($type) returned 0")
            GLES30.glShaderSource(shader, source)
            GLES30.glCompileShader(shader)

            val compiled = IntArray(1)
            GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, compiled, 0)
            if (compiled[0] == 0) {
                val log = GLES30.glGetShaderInfoLog(shader)
                GLES30.glDeleteShader(shader)
                val label = if (type == GLES30.GL_VERTEX_SHADER) "Vertex" else "Fragment"
                error("$label shader compile error:\n$log")
            }
            return shader
        }
    }
}
