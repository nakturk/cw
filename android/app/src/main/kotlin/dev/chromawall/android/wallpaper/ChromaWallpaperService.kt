package dev.chromawall.android.wallpaper

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.PowerManager
import android.service.wallpaper.WallpaperService
import android.view.MotionEvent
import android.view.SurfaceHolder
import dev.chromawall.android.data.ShaderCatalog
import dev.chromawall.android.data.WallpaperPrefs
import dev.chromawall.android.data.WallpaperSettings
import dev.chromawall.android.gl.EglRenderThread

class ChromaWallpaperService : WallpaperService() {

    override fun onCreateEngine(): Engine = ChromaEngine()

    inner class ChromaEngine : Engine(), SensorEventListener {

        private val prefs = WallpaperPrefs(this@ChromaWallpaperService)
        private var settings: WallpaperSettings = prefs.load()
        private var currentShaderId: String = settings.activeShaderId

        private var renderThread: EglRenderThread? = null
        private var surfaceWidth: Int = 1
        private var surfaceHeight: Int = 1
        private var isSurfaceVisible: Boolean = true

        private var sensorManager: SensorManager? = null
        private var tiltSensor: Sensor? = null
        private var sensorRegistered: Boolean = false

        private var powerManager: PowerManager? = null
        private var receiverRegistered: Boolean = false
        private val thermalListener: PowerManager.OnThermalStatusChangedListener? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                PowerManager.OnThermalStatusChangedListener { status ->
                    renderThread?.setThermalThrottled(status >= PowerManager.THERMAL_STATUS_MODERATE)
                }
            } else {
                null
            }

        private var parallaxX: Float = 0.5f
        private var gyroNormX: Float = 0.5f
        private var gyroNormY: Float = 0.5f
        private var touchActive: Boolean = false

        private val powerSaveReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                syncPauseAndSensors()
            }
        }

        private val prefListener = SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
            val updated = prefs.load()
            val shaderChanged = updated.activeShaderId != currentShaderId
            settings = updated
            if (shaderChanged) {
                currentShaderId = updated.activeShaderId
                val item = ShaderCatalog.findById(this@ChromaWallpaperService, currentShaderId)
                val source = ShaderCatalog.loadShaderSource(this@ChromaWallpaperService, item).getOrNull()
                renderThread?.updateSettings(updated, source)
            } else {
                renderThread?.updateSettings(updated, null)
            }
            syncPauseAndSensors()
        }

        override fun onCreate(surfaceHolder: SurfaceHolder) {
            super.onCreate(surfaceHolder)
            setTouchEventsEnabled(true)
            setOffsetNotificationsEnabled(true)

            sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            tiltSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_GRAVITY)
                ?: sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)

            powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
            prefs.registerListener(prefListener)

            val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
            registerReceiver(powerSaveReceiver, filter)
            receiverRegistered = true

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && thermalListener != null) {
                powerManager?.addThermalStatusListener(thermalListener)
            }
        }

        override fun onSurfaceCreated(holder: SurfaceHolder) {
            super.onSurfaceCreated(holder)
            settings = prefs.load()
            currentShaderId = settings.activeShaderId
            val item = ShaderCatalog.findById(this@ChromaWallpaperService, currentShaderId)
            val source = ShaderCatalog.loadShaderSource(this@ChromaWallpaperService, item)
                .getOrElse { "" }

            val thread = EglRenderThread(holder, source, settings)
            renderThread = thread
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val throttled = (powerManager?.currentThermalStatus ?: PowerManager.THERMAL_STATUS_NONE) >=
                    PowerManager.THERMAL_STATUS_MODERATE
                thread.setThermalThrottled(throttled)
            }
            thread.start()
            syncPauseAndSensors()
        }

        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            super.onSurfaceChanged(holder, format, width, height)
            surfaceWidth = width.coerceAtLeast(1)
            surfaceHeight = height.coerceAtLeast(1)
            renderThread?.onSurfaceSizeChanged(surfaceWidth, surfaceHeight)
        }

        override fun onVisibilityChanged(visible: Boolean) {
            super.onVisibilityChanged(visible)
            isSurfaceVisible = visible
            syncPauseAndSensors()
        }

        override fun onOffsetsChanged(
            xOffset: Float,
            yOffset: Float,
            xOffsetStep: Float,
            yOffsetStep: Float,
            xPixelOffset: Int,
            yPixelOffset: Int,
        ) {
            super.onOffsetsChanged(xOffset, yOffset, xOffsetStep, yOffsetStep, xPixelOffset, yPixelOffset)
            parallaxX = xOffset.coerceIn(0f, 1f)
            if (!touchActive) {
                pushCombinedInput()
            }
        }

        override fun onTouchEvent(event: MotionEvent) {
            if (!settings.touchEnabled) {
                super.onTouchEvent(event)
                return
            }
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                    touchActive = true
                    val nx = (event.x / surfaceWidth.toFloat()).coerceIn(0f, 1f)
                    val ny = (1f - event.y / surfaceHeight.toFloat()).coerceIn(0f, 1f)
                    renderThread?.setInputTarget(nx, ny)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    touchActive = false
                    pushCombinedInput()
                }
            }
            super.onTouchEvent(event)
        }

        override fun onSensorChanged(event: SensorEvent) {
            if (!settings.gyroEnabled || touchActive) return
            val gx = event.values[0]
            val gz = event.values[2]
            // Map device tilt smoothly to [0..1] camera orbit coordinates
            gyroNormX = (0.5f - (gx / 9.81f) * 0.65f).coerceIn(0f, 1f)
            gyroNormY = (0.5f + ((gz - 4.5f) / 9.81f) * 0.55f).coerceIn(0f, 1f)
            pushCombinedInput()
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

        override fun onSurfaceDestroyed(holder: SurfaceHolder) {
            unregisterTiltSensor()
            renderThread?.requestQuit()
            try {
                renderThread?.join(800)
            } catch (_: InterruptedException) {
                // Ignore during teardown
            }
            renderThread = null
            super.onSurfaceDestroyed(holder)
        }

        override fun onDestroy() {
            unregisterTiltSensor()
            prefs.unregisterListener(prefListener)
            if (receiverRegistered) {
                try {
                    unregisterReceiver(powerSaveReceiver)
                } catch (_: IllegalArgumentException) {
                    // Already unregistered
                }
                receiverRegistered = false
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && thermalListener != null) {
                powerManager?.removeThermalStatusListener(thermalListener)
            }
            super.onDestroy()
        }

        private fun syncPauseAndSensors() {
            val powerSavePaused = settings.pauseOnPowerSave && (powerManager?.isPowerSaveMode == true)
            val active = isSurfaceVisible && !powerSavePaused
            renderThread?.setVisible(active)

            if (active && settings.gyroEnabled) {
                registerTiltSensor()
            } else {
                unregisterTiltSensor()
            }
        }

        private fun pushCombinedInput() {
            val baseX = if (settings.gyroEnabled) gyroNormX else 0.5f
            val baseY = if (settings.gyroEnabled) gyroNormY else 0.5f
            val combinedX = (baseX + (parallaxX - 0.5f) * 0.35f).coerceIn(0f, 1f)
            renderThread?.setInputTarget(combinedX, baseY)
        }

        private fun registerTiltSensor() {
            val sensor = tiltSensor ?: return
            if (!sensorRegistered) {
                sensorManager?.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
                sensorRegistered = true
            }
        }

        private fun unregisterTiltSensor() {
            if (sensorRegistered) {
                sensorManager?.unregisterListener(this)
                sensorRegistered = false
            }
        }
    }
}
