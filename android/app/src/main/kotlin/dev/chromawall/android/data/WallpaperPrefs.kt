package dev.chromawall.android.data

import android.content.Context
import android.content.SharedPreferences

data class WallpaperSettings(
    val activeShaderId: String = "builtin:earth_3d",
    val fpsLimit: Int = 60,
    val renderScale: Float = 0.75f,
    val speed: Float = 1.0f,
    val gyroEnabled: Boolean = true,
    val touchEnabled: Boolean = true,
    val pauseOnPowerSave: Boolean = true,
    val pauseOnHighLoad: Boolean = true,
    val minFpsThreshold: Int = 15,
)

class WallpaperPrefs(context: Context) {

    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun load(): WallpaperSettings = WallpaperSettings(
        activeShaderId = prefs.getString(KEY_ACTIVE_SHADER, "builtin:earth_3d") ?: "builtin:earth_3d",
        fpsLimit = prefs.getInt(KEY_FPS_LIMIT, 60),
        renderScale = prefs.getFloat(KEY_RENDER_SCALE, 0.75f).coerceIn(0.5f, 1.0f),
        speed = prefs.getFloat(KEY_SPEED, 1.0f).coerceIn(0.1f, 3.0f),
        gyroEnabled = prefs.getBoolean(KEY_GYRO_ENABLED, true),
        touchEnabled = prefs.getBoolean(KEY_TOUCH_ENABLED, true),
        pauseOnPowerSave = prefs.getBoolean(KEY_PAUSE_POWER_SAVE, true),
        pauseOnHighLoad = prefs.getBoolean(KEY_PAUSE_HIGH_LOAD, true),
        minFpsThreshold = prefs.getInt(KEY_MIN_FPS_THRESHOLD, 15).coerceIn(8, 30),
    )

    fun save(settings: WallpaperSettings) {
        prefs.edit()
            .putString(KEY_ACTIVE_SHADER, settings.activeShaderId)
            .putInt(KEY_FPS_LIMIT, settings.fpsLimit)
            .putFloat(KEY_RENDER_SCALE, settings.renderScale.coerceIn(0.5f, 1.0f))
            .putFloat(KEY_SPEED, settings.speed.coerceIn(0.1f, 3.0f))
            .putBoolean(KEY_GYRO_ENABLED, settings.gyroEnabled)
            .putBoolean(KEY_TOUCH_ENABLED, settings.touchEnabled)
            .putBoolean(KEY_PAUSE_POWER_SAVE, settings.pauseOnPowerSave)
            .putBoolean(KEY_PAUSE_HIGH_LOAD, settings.pauseOnHighLoad)
            .putInt(KEY_MIN_FPS_THRESHOLD, settings.minFpsThreshold.coerceIn(8, 30))
            .apply()
    }

    fun registerListener(listener: SharedPreferences.OnSharedPreferenceChangeListener) {
        prefs.registerOnSharedPreferenceChangeListener(listener)
    }

    fun unregisterListener(listener: SharedPreferences.OnSharedPreferenceChangeListener) {
        prefs.unregisterOnSharedPreferenceChangeListener(listener)
    }

    companion object {
        private const val PREFS_NAME = "chromawall_prefs"
        private const val KEY_ACTIVE_SHADER = "active_shader_id"
        private const val KEY_FPS_LIMIT = "fps_limit"
        private const val KEY_RENDER_SCALE = "render_scale"
        private const val KEY_SPEED = "speed"
        private const val KEY_GYRO_ENABLED = "gyro_enabled"
        private const val KEY_TOUCH_ENABLED = "touch_enabled"
        private const val KEY_PAUSE_POWER_SAVE = "pause_on_power_save"
        private const val KEY_PAUSE_HIGH_LOAD = "pause_on_high_load"
        private const val KEY_MIN_FPS_THRESHOLD = "min_fps_threshold"
    }
}
