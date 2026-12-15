package dev.chromawall.android.gl

import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.os.SystemClock
import android.util.Log
import android.view.SurfaceHolder
import dev.chromawall.android.data.WallpaperSettings
import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

class EglRenderThread(
    private val surfaceHolder: SurfaceHolder,
    initialSource: String,
    initialSettings: WallpaperSettings,
) : Thread("ChromaWall-EGL") {

    private val lock = ReentrantLock()
    private val wakeCondition = lock.newCondition()
    private val renderer = WallpaperGlRenderer(initialSource, initialSettings)
    private val perfGuard = PerformanceGuard(SystemClock.elapsedRealtime())

    private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE

    private var width: Int = 0
    private var height: Int = 0
    private var visible: Boolean = true
    private var shouldQuit: Boolean = false
    private var settings: WallpaperSettings = initialSettings
    private var thermallyThrottled: Boolean = false

    fun onSurfaceSizeChanged(w: Int, h: Int) {
        lock.withLock {
            width = w.coerceAtLeast(1)
            height = h.coerceAtLeast(1)
            renderer.onSurfaceChanged(width, height)
            wakeCondition.signalAll()
        }
    }

    fun setVisible(isVisible: Boolean) {
        lock.withLock {
            if (visible != isVisible) {
                visible = isVisible
                if (visible) {
                    renderer.resetFrameClock()
                    perfGuard.reset(SystemClock.elapsedRealtime())
                }
                wakeCondition.signalAll()
            }
        }
    }

    fun setThermalThrottled(throttled: Boolean) {
        lock.withLock {
            if (thermallyThrottled != throttled) {
                thermallyThrottled = throttled
                wakeCondition.signalAll()
            }
        }
    }

    fun updateSettings(newSettings: WallpaperSettings, newShaderSource: String? = null) {
        lock.withLock {
            settings = newSettings
            renderer.updateSettings(newSettings, newShaderSource)
            perfGuard.reset(SystemClock.elapsedRealtime())
            wakeCondition.signalAll()
        }
    }

    fun setInputTarget(normX: Float, normY: Float) {
        renderer.setInputTarget(normX, normY)
    }

    fun requestQuit() {
        lock.withLock {
            shouldQuit = true
            wakeCondition.signalAll()
        }
    }

    override fun run() {
        if (!initEgl()) {
            Log.e(TAG, "Failed to initialize EGL14 context")
            return
        }

        renderer.initGl()

        try {
            var prevLoopStartNs = 0L
            var wasLoadPaused = false

            while (true) {
                var currentSettings: WallpaperSettings
                var isThrottledByLoad: Boolean

                lock.withLock {
                    while (!shouldQuit && (!visible || width <= 0 || height <= 0)) {
                        prevLoopStartNs = 0L
                        wakeCondition.await()
                    }
                    if (shouldQuit) {
                        return
                    }

                    currentSettings = settings
                    val effectiveMinFps = if (currentSettings.fpsLimit > 0) {
                        minOf(
                            currentSettings.minFpsThreshold.toFloat(),
                            currentSettings.fpsLimit.toFloat() * 0.75f,
                        )
                    } else {
                        currentSettings.minFpsThreshold.toFloat()
                    }

                    isThrottledByLoad = perfGuard.evaluate(
                        enabled = currentSettings.pauseOnHighLoad,
                        minFps = effectiveMinFps,
                        isThermallyThrottled = thermallyThrottled,
                        isRenderingActive = !wasLoadPaused,
                        nowMs = SystemClock.elapsedRealtime(),
                    )

                    if (isThrottledByLoad) {
                        if (!wasLoadPaused) {
                            Log.i(TAG, "Auto-pausing wallpaper due to high thermal/GPU load")
                        }
                        wasLoadPaused = true
                        prevLoopStartNs = 0L
                        wakeCondition.await(1000L, TimeUnit.MILLISECONDS)
                        continue
                    } else if (wasLoadPaused) {
                        Log.i(TAG, "Resuming wallpaper after load/cooldown recovery")
                        wasLoadPaused = false
                        renderer.resetFrameClock()
                        prevLoopStartNs = 0L
                    }
                }

                val frameStartNs = SystemClock.elapsedRealtimeNanos()
                val loopDtSec = if (prevLoopStartNs == 0L) {
                    1f / 60f
                } else {
                    ((frameStartNs - prevLoopStartNs) / 1_000_000_000f).coerceIn(0.001f, 2.0f)
                }
                prevLoopStartNs = frameStartNs

                renderer.drawFrame()

                if (!EGL14.eglSwapBuffers(eglDisplay, eglSurface)) {
                    val err = EGL14.eglGetError()
                    Log.w(TAG, "eglSwapBuffers failed: 0x${err.toString(16)}")
                }

                val frameEndNs = SystemClock.elapsedRealtimeNanos()
                val renderMs = (frameEndNs - frameStartNs) / 1_000_000f
                lock.withLock {
                    perfGuard.recordFrame(renderMs, loopDtSec)
                }

                if (currentSettings.fpsLimit > 0) {
                    val budgetNs = 1_000_000_000L / currentSettings.fpsLimit.toLong()
                    val elapsedNs = frameEndNs - frameStartNs
                    val sleepNs = budgetNs - elapsedNs
                    if (sleepNs > 1_000_000L) {
                        val sleepMs = sleepNs / 1_000_000L
                        val remNs = (sleepNs % 1_000_000L).toInt()
                        try {
                            sleep(sleepMs, remNs)
                        } catch (_: InterruptedException) {
                            // Wake promptly on quit or visibility change.
                        }
                    }
                }
            }
        } finally {
            renderer.release()
            releaseEgl()
        }
    }

    private fun initEgl(): Boolean {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        if (eglDisplay == EGL14.EGL_NO_DISPLAY) return false

        val version = IntArray(2)
        if (!EGL14.eglInitialize(eglDisplay, version, 0, version, 1)) return false

        val config = chooseEglConfig(EGL_OPENGL_ES3_BIT_KHR)
            ?: chooseEglConfig(EGL14.EGL_OPENGL_ES2_BIT)
            ?: return false

        val ctxAttribs = intArrayOf(
            EGL14.EGL_CONTEXT_CLIENT_VERSION, 3,
            EGL14.EGL_NONE,
        )
        eglContext = EGL14.eglCreateContext(eglDisplay, config, EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
        if (eglContext == EGL14.EGL_NO_CONTEXT) return false

        val surfAttribs = intArrayOf(EGL14.EGL_NONE)
        eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, config, surfaceHolder.surface, surfAttribs, 0)
        if (eglSurface == EGL14.EGL_NO_SURFACE) return false

        if (!EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) return false
        EGL14.eglSwapInterval(eglDisplay, 1)
        return true
    }

    private fun chooseEglConfig(renderableType: Int): EGLConfig? {
        val attribs = intArrayOf(
            EGL14.EGL_RENDERABLE_TYPE, renderableType,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT,
            EGL14.EGL_RED_SIZE, 8,
            EGL14.EGL_GREEN_SIZE, 8,
            EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val numConfigs = IntArray(1)
        if (!EGL14.eglChooseConfig(eglDisplay, attribs, 0, configs, 0, 1, numConfigs, 0)) {
            return null
        }
        return if (numConfigs[0] > 0) configs[0] else null
    }

    private fun releaseEgl() {
        if (eglDisplay != EGL14.EGL_NO_DISPLAY) {
            EGL14.eglMakeCurrent(
                eglDisplay,
                EGL14.EGL_NO_SURFACE,
                EGL14.EGL_NO_SURFACE,
                EGL14.EGL_NO_CONTEXT,
            )
            if (eglSurface != EGL14.EGL_NO_SURFACE) {
                EGL14.eglDestroySurface(eglDisplay, eglSurface)
            }
            if (eglContext != EGL14.EGL_NO_CONTEXT) {
                EGL14.eglDestroyContext(eglDisplay, eglContext)
            }
            EGL14.eglTerminate(eglDisplay)
        }
        eglSurface = EGL14.EGL_NO_SURFACE
        eglContext = EGL14.EGL_NO_CONTEXT
        eglDisplay = EGL14.EGL_NO_DISPLAY
    }

    companion object {
        private const val TAG = "EglRenderThread"
        private const val EGL_OPENGL_ES3_BIT_KHR = 0x0040
    }
}
