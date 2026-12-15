package dev.chromawall.android.gl

import android.opengl.GLES30
import android.os.SystemClock
import dev.chromawall.android.data.WallpaperSettings
import java.nio.ByteBuffer

class WallpaperGlRenderer(
    initialSource: String,
    initialSettings: WallpaperSettings,
    private val onShaderError: ((String?) -> Unit)? = null,
) {
    private val stateLock = Any()

    @Volatile
    private var settings: WallpaperSettings = initialSettings
    private var pendingShaderSource: String? = initialSource
    private var hasPendingCompile: Boolean = true

    @Volatile
    private var targetInputX: Float = 0.5f

    @Volatile
    private var targetInputY: Float = 0.5f

    private var smoothInputX: Float = 0.5f
    private var smoothInputY: Float = 0.5f

    private var surfaceWidth: Int = 1
    private var surfaceHeight: Int = 1

    private var activeProgram: ShaderProgram? = null
    private var blitProgram: ShaderProgram? = null
    private var vaoId: Int = 0

    private var fboId: Int = 0
    private var fboTexId: Int = 0
    private var fboWidth: Int = 0
    private var fboHeight: Int = 0

    private var lastFrameNs: Long = 0L
    private var elapsedShaderSec: Float = 0f
    private var frameCounter: Float = 0f

    fun initGl() {
        val vaos = IntArray(1)
        GLES30.glGenVertexArrays(1, vaos, 0)
        vaoId = vaos[0]
        GLES30.glBindVertexArray(vaoId)

        GLES30.glDisable(GLES30.GL_DEPTH_TEST)
        GLES30.glDisable(GLES30.GL_CULL_FACE)

        blitProgram = ShaderProgram.compileBlitShader().getOrNull()
        lastFrameNs = SystemClock.elapsedRealtimeNanos()
    }

    fun onSurfaceChanged(width: Int, height: Int) {
        surfaceWidth = width.coerceAtLeast(1)
        surfaceHeight = height.coerceAtLeast(1)
    }

    fun updateSettings(newSettings: WallpaperSettings, newShaderSource: String? = null) {
        synchronized(stateLock) {
            settings = newSettings
            if (newShaderSource != null) {
                pendingShaderSource = newShaderSource
                hasPendingCompile = true
            }
        }
    }

    fun setInputTarget(normX: Float, normY: Float) {
        targetInputX = normX.coerceIn(0f, 1f)
        targetInputY = normY.coerceIn(0f, 1f)
    }

    fun resetFrameClock() {
        lastFrameNs = SystemClock.elapsedRealtimeNanos()
    }

    fun drawFrame() {
        val currentSettings: WallpaperSettings
        var sourceToCompile: String? = null
        synchronized(stateLock) {
            currentSettings = settings
            if (hasPendingCompile) {
                sourceToCompile = pendingShaderSource
                hasPendingCompile = false
            }
        }

        if (sourceToCompile != null) {
            val compiled = ShaderProgram.compileWallpaperShader(sourceToCompile!!)
            compiled.onSuccess { prog ->
                activeProgram?.delete()
                activeProgram = prog
                onShaderError?.invoke(null)
            }.onFailure { err ->
                onShaderError?.invoke(err.message ?: "Shader compilation failed")
                if (activeProgram == null) {
                    activeProgram = ShaderProgram.compileWallpaperShader(FALLBACK_SHADER).getOrNull()
                }
            }
        }

        val prog = activeProgram ?: return

        val nowNs = SystemClock.elapsedRealtimeNanos()
        val rawDt = if (lastFrameNs == 0L) 1f / 60f else (nowNs - lastFrameNs) / 1_000_000_000f
        lastFrameNs = nowNs
        val dt = rawDt.coerceIn(0.0001f, 0.1f)

        elapsedShaderSec += dt * currentSettings.speed
        frameCounter += 1f

        val lerpAlpha = (dt * 7.5f).coerceIn(0.02f, 1f)
        smoothInputX += (targetInputX - smoothInputX) * lerpAlpha
        smoothInputY += (targetInputY - smoothInputY) * lerpAlpha

        val scale = currentSettings.renderScale.coerceIn(0.5f, 1f)
        val useScaledFbo = scale < 0.99f && blitProgram != null
        val renderW = if (useScaledFbo) (surfaceWidth * scale).toInt().coerceAtLeast(1) else surfaceWidth
        val renderH = if (useScaledFbo) (surfaceHeight * scale).toInt().coerceAtLeast(1) else surfaceHeight

        if (vaoId != 0) {
            GLES30.glBindVertexArray(vaoId)
        }

        if (useScaledFbo) {
            ensureOffscreenFbo(renderW, renderH)
            GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, fboId)
        } else {
            GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
        }

        GLES30.glViewport(0, 0, renderW, renderH)
        prog.use()
        val aspect = renderW.toFloat() / renderH.toFloat().coerceAtLeast(1f)
        prog.setUniforms(
            width = renderW.toFloat(),
            height = renderH.toFloat(),
            aspect = aspect,
            renderScale = scale,
            elapsedSec = elapsedShaderSec,
            deltaSec = dt,
            frameIndex = frameCounter,
            speed = currentSettings.speed,
            mousePxX = smoothInputX * renderW,
            mousePxY = smoothInputY * renderH,
            mouseNormX = smoothInputX,
            mouseNormY = smoothInputY,
        )
        GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3)

        if (useScaledFbo) {
            val blit = blitProgram ?: return
            GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
            GLES30.glViewport(0, 0, surfaceWidth, surfaceHeight)
            blit.use()
            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, fboTexId)
            blit.setTextureUnit(0)
            GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3)
        }
    }

    private fun ensureOffscreenFbo(width: Int, height: Int) {
        if (fboId != 0 && fboWidth == width && fboHeight == height) {
            return
        }
        deleteOffscreenFbo()

        val texs = IntArray(1)
        GLES30.glGenTextures(1, texs, 0)
        fboTexId = texs[0]
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, fboTexId)
        GLES30.glTexImage2D(
            GLES30.GL_TEXTURE_2D,
            0,
            GLES30.GL_RGBA8,
            width,
            height,
            0,
            GLES30.GL_RGBA,
            GLES30.GL_UNSIGNED_BYTE,
            null as ByteBuffer?,
        )
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)

        val fbos = IntArray(1)
        GLES30.glGenFramebuffers(1, fbos, 0)
        fboId = fbos[0]
        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, fboId)
        GLES30.glFramebufferTexture2D(
            GLES30.GL_FRAMEBUFFER,
            GLES30.GL_COLOR_ATTACHMENT0,
            GLES30.GL_TEXTURE_2D,
            fboTexId,
            0,
        )
        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
        fboWidth = width
        fboHeight = height
    }

    private fun deleteOffscreenFbo() {
        if (fboId != 0) {
            GLES30.glDeleteFramebuffers(1, intArrayOf(fboId), 0)
            fboId = 0
        }
        if (fboTexId != 0) {
            GLES30.glDeleteTextures(1, intArrayOf(fboTexId), 0)
            fboTexId = 0
        }
        fboWidth = 0
        fboHeight = 0
    }

    fun release() {
        activeProgram?.delete()
        activeProgram = null
        blitProgram?.delete()
        blitProgram = null
        deleteOffscreenFbo()
        if (vaoId != 0) {
            GLES30.glDeleteVertexArrays(1, intArrayOf(vaoId), 0)
            vaoId = 0
        }
    }

    companion object {
        private const val FALLBACK_SHADER = """
vec4 fs_main(vec2 uv) {
    vec3 col = 0.5 + 0.5 * cos(u_time.x + uv.xyx + vec3(0.0, 2.0, 4.0));
    return vec4(col, 1.0);
}
"""
    }
}
