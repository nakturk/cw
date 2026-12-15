package dev.chromawall.android

import dev.chromawall.android.gl.PerformanceGuard
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PerformanceGuardTest {

    @Test
    fun briefLagSpikeDoesNotPause() {
        val guard = PerformanceGuard(0L)
        guard.recordFrame(120f, 0.12f)
        assertFalse(guard.evaluate(enabled = true, minFps = 15f, isThermallyThrottled = false, isRenderingActive = true, nowMs = 1000L))
        assertFalse(guard.evaluate(enabled = true, minFps = 15f, isThermallyThrottled = false, isRenderingActive = true, nowMs = 4000L))
        guard.recordFrame(12f, 0.016f)
        assertFalse(guard.evaluate(enabled = true, minFps = 15f, isThermallyThrottled = false, isRenderingActive = true, nowMs = 5000L))
    }

    @Test
    fun sustainedLowFpsPausesAndCooldownResumes() {
        val guard = PerformanceGuard(0L)
        // Warmup is 3500ms (first sample >= 3500 is at sec=4 / 4000ms), hold is 3500ms -> pauses at 7500ms (sec=8)
        for (sec in 1..8) {
            val nowMs = sec * 1000L
            guard.recordFrame(110f, 0.125f) // ~8 FPS
            val paused = guard.evaluate(
                enabled = true,
                minFps = 15f,
                isThermallyThrottled = false,
                isRenderingActive = true,
                nowMs = nowMs,
            )
            if (sec < 8) {
                assertFalse("Should not pause before warmup + hold at sec=$sec", paused)
            } else {
                assertTrue("Should pause after sustained low FPS at sec=$sec", paused)
            }
        }

        // Still paused during 12s cooldown, resumes once elapsed
        assertTrue(guard.evaluate(true, 15f, false, false, 15_000L))
        assertFalse(guard.evaluate(true, 15f, false, false, 20_500L))
    }

    @Test
    fun thermalThrottlingPausesAndResumesWhenCool() {
        val guard = PerformanceGuard(0L)
        assertFalse(guard.evaluate(true, 15f, isThermallyThrottled = true, isRenderingActive = true, nowMs = 500L))
        assertTrue(guard.evaluate(true, 15f, isThermallyThrottled = true, isRenderingActive = true, nowMs = 2600L))

        // Brief cool reading does not immediately resume until 4s hold elapses
        assertTrue(guard.evaluate(true, 15f, isThermallyThrottled = false, isRenderingActive = false, nowMs = 3000L))
        assertFalse(guard.evaluate(true, 15f, isThermallyThrottled = false, isRenderingActive = false, nowMs = 7100L))
    }

    @Test
    fun resetClearsThrottleStateImmediately() {
        val guard = PerformanceGuard(0L)
        guard.evaluate(true, 15f, isThermallyThrottled = true, isRenderingActive = true, nowMs = 0L)
        assertTrue(guard.evaluate(true, 15f, isThermallyThrottled = true, isRenderingActive = true, nowMs = 2100L))

        guard.reset(3000L)
        assertFalse(guard.evaluate(true, 15f, isThermallyThrottled = false, isRenderingActive = true, nowMs = 3000L))
    }
}
