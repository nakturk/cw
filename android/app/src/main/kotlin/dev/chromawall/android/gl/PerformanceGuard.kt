package dev.chromawall.android.gl

class PerformanceGuard(initialNowMs: Long = 0L) {

    private enum class ThrottledBy {
        THERMAL,
        GPU_FPS,
    }

    var measuredFps: Float = 0f
        private set
    var avgFrameMs: Float = 0f
        private set

    private var throttledBy: ThrottledBy? = null
    private var throttledSinceMs: Long = -1L
    private var lastResumedAtMs: Long = -1L
    private var warmupUntilMs: Long = initialNowMs + WARMUP_GRACE_MS

    private var thermalSinceMs: Long = -1L
    private var lowFpsSinceMs: Long = -1L
    private var coolSinceMs: Long = -1L

    private var cooldownLevel: Int = 0
    private var hasFrameSamples: Boolean = false

    fun reset(nowMs: Long) {
        measuredFps = 0f
        avgFrameMs = 0f
        throttledBy = null
        throttledSinceMs = -1L
        lastResumedAtMs = -1L
        warmupUntilMs = nowMs + WARMUP_GRACE_MS
        thermalSinceMs = -1L
        lowFpsSinceMs = -1L
        coolSinceMs = -1L
        cooldownLevel = 0
        hasFrameSamples = false
    }

    fun recordFrame(renderMs: Float, frameDtSec: Float) {
        val safeDt = frameDtSec.coerceIn(0.001f, 2.0f)
        val instFps = 1.0f / safeDt
        if (!hasFrameSamples) {
            measuredFps = instFps
            avgFrameMs = renderMs.coerceAtLeast(0f)
            hasFrameSamples = true
        } else {
            val alpha = 0.2f
            measuredFps += (instFps - measuredFps) * alpha
            avgFrameMs += (renderMs.coerceAtLeast(0f) - avgFrameMs) * alpha
        }
    }

    fun evaluate(
        enabled: Boolean,
        minFps: Float,
        isThermallyThrottled: Boolean,
        isRenderingActive: Boolean,
        nowMs: Long,
    ): Boolean {
        if (!enabled) {
            throttledBy = null
            throttledSinceMs = -1L
            thermalSinceMs = -1L
            lowFpsSinceMs = -1L
            coolSinceMs = -1L
            return false
        }

        val currentThrottle = throttledBy
        if (currentThrottle != null) {
            when (currentThrottle) {
                ThrottledBy.THERMAL -> {
                    if (!isThermallyThrottled) {
                        if (coolSinceMs < 0L) coolSinceMs = nowMs
                        if (nowMs - coolSinceMs >= THERMAL_RESUME_HOLD_MS) {
                            resume(nowMs, isGpu = false)
                            return false
                        }
                    } else {
                        coolSinceMs = -1L
                    }
                    return true
                }
                ThrottledBy.GPU_FPS -> {
                    val cooldownMs = COOLDOWN_STEPS_MS[cooldownLevel]
                    val elapsed = throttledSinceMs < 0L || (nowMs - throttledSinceMs >= cooldownMs)
                    if (elapsed && !isThermallyThrottled) {
                        resume(nowMs, isGpu = true)
                        return false
                    }
                    return true
                }
            }
        }

        if (cooldownLevel > 0 && lastResumedAtMs >= 0L &&
            (nowMs - lastResumedAtMs >= HEALTHY_RESET_HOLD_MS) &&
            thermalSinceMs < 0L && lowFpsSinceMs < 0L
        ) {
            cooldownLevel = 0
        }

        // 1. Sustained thermal pressure (Android PowerManager thermal status >= MODERATE)
        if (isThermallyThrottled) {
            if (thermalSinceMs < 0L) thermalSinceMs = nowMs
            if (nowMs - thermalSinceMs >= THERMAL_PAUSE_HOLD_MS) {
                enterThrottle(ThrottledBy.THERMAL, nowMs)
                return true
            }
        } else {
            thermalSinceMs = -1L
        }

        // 2. Sustained GPU FPS drop past initial shader warm-up grace
        val safeMinFps = minFps.coerceAtLeast(1f)
        val maxFrameMs = 1000f / safeMinFps
        val gpuOverloaded = isRenderingActive &&
            nowMs >= warmupUntilMs &&
            hasFrameSamples &&
            (measuredFps < safeMinFps || avgFrameMs > maxFrameMs)

        if (gpuOverloaded) {
            if (lowFpsSinceMs < 0L) lowFpsSinceMs = nowMs
            if (nowMs - lowFpsSinceMs >= GPU_PAUSE_HOLD_MS) {
                enterThrottle(ThrottledBy.GPU_FPS, nowMs)
                return true
            }
        } else {
            lowFpsSinceMs = -1L
        }

        return false
    }

    private fun enterThrottle(reason: ThrottledBy, nowMs: Long) {
        if (reason == ThrottledBy.GPU_FPS && lastResumedAtMs >= 0L &&
            (nowMs - lastResumedAtMs < HEALTHY_RESET_HOLD_MS)
        ) {
            cooldownLevel = (cooldownLevel + 1).coerceAtMost(COOLDOWN_STEPS_MS.lastIndex)
        }
        throttledBy = reason
        throttledSinceMs = nowMs
        thermalSinceMs = -1L
        lowFpsSinceMs = -1L
        coolSinceMs = -1L
    }

    private fun resume(nowMs: Long, isGpu: Boolean) {
        throttledBy = null
        throttledSinceMs = -1L
        lastResumedAtMs = nowMs
        warmupUntilMs = nowMs + WARMUP_GRACE_MS
        thermalSinceMs = -1L
        lowFpsSinceMs = -1L
        coolSinceMs = -1L
        if (isGpu) {
            hasFrameSamples = false
            measuredFps = 0f
            avgFrameMs = 0f
        }
    }

    companion object {
        private const val WARMUP_GRACE_MS = 3500L
        private const val THERMAL_PAUSE_HOLD_MS = 2000L
        private const val THERMAL_RESUME_HOLD_MS = 4000L
        private const val GPU_PAUSE_HOLD_MS = 3500L
        private const val HEALTHY_RESET_HOLD_MS = 10_000L
        private val COOLDOWN_STEPS_MS = longArrayOf(12_000L, 20_000L, 30_000L)
    }
}
