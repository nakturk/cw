package dev.chromawall.android.ui

import android.annotation.SuppressLint
import android.opengl.GLSurfaceView
import android.view.MotionEvent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import dev.chromawall.android.data.WallpaperSettings
import dev.chromawall.android.gl.WallpaperGlRenderer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

@SuppressLint("ClickableViewAccessibility")
@Composable
fun ShaderPreviewView(
    shaderId: String,
    shaderSource: String,
    settings: WallpaperSettings,
    onShaderError: (String?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current

    val stateHolder = remember {
        PreviewStateHolder(
            initialShaderId = shaderId,
            initialSource = shaderSource,
            initialSettings = settings,
            onShaderError = onShaderError,
        )
    }

    val glSurfaceView = remember(context) {
        GLSurfaceView(context).apply {
            setEGLContextClientVersion(3)
            preserveEGLContextOnPause = true
            setRenderer(object : GLSurfaceView.Renderer {
                override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
                    stateHolder.renderer.initGl()
                }

                override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
                    stateHolder.renderer.onSurfaceChanged(width, height)
                }

                override fun onDrawFrame(gl: GL10?) {
                    stateHolder.renderer.drawFrame()
                }
            })
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY

            setOnTouchListener { view, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                        view.parent?.requestDisallowInterceptTouchEvent(true)
                        val w = view.width.coerceAtLeast(1).toFloat()
                        val h = view.height.coerceAtLeast(1).toFloat()
                        val nx = (event.x / w).coerceIn(0f, 1f)
                        val ny = (1f - event.y / h).coerceIn(0f, 1f)
                        stateHolder.renderer.setInputTarget(nx, ny)
                    }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                        view.parent?.requestDisallowInterceptTouchEvent(false)
                    }
                }
                true
            }
        }
    }

    DisposableEffect(lifecycleOwner, glSurfaceView) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> {
                    stateHolder.renderer.resetFrameClock()
                    glSurfaceView.onResume()
                }
                Lifecycle.Event.ON_PAUSE -> glSurfaceView.onPause()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            glSurfaceView.queueEvent { stateHolder.renderer.release() }
        }
    }

    AndroidView(
        factory = { glSurfaceView },
        update = { view ->
            val shaderChanged = stateHolder.lastShaderId != shaderId || stateHolder.lastSource != shaderSource
            val settingsChanged = stateHolder.lastSettings != settings
            if (shaderChanged || settingsChanged) {
                stateHolder.lastShaderId = shaderId
                stateHolder.lastSource = shaderSource
                stateHolder.lastSettings = settings
                val srcToPush = if (shaderChanged) shaderSource else null
                view.queueEvent {
                    stateHolder.renderer.updateSettings(settings, srcToPush)
                }
            }
        },
        modifier = modifier,
    )
}

private class PreviewStateHolder(
    initialShaderId: String,
    initialSource: String,
    initialSettings: WallpaperSettings,
    onShaderError: (String?) -> Unit,
) {
    var lastShaderId: String = initialShaderId
    var lastSource: String = initialSource
    var lastSettings: WallpaperSettings = initialSettings
    val renderer = WallpaperGlRenderer(
        initialSource = initialSource,
        initialSettings = initialSettings,
        onShaderError = onShaderError,
    )
}
