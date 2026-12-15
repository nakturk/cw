package dev.chromawall.android.ui

import android.app.WallpaperManager
import android.content.ComponentName
import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.chromawall.android.data.ShaderCatalog
import dev.chromawall.android.data.ShaderCategory
import dev.chromawall.android.data.ShaderItem
import dev.chromawall.android.data.WallpaperPrefs
import dev.chromawall.android.data.WallpaperSettings
import dev.chromawall.android.wallpaper.ChromaWallpaperService
import java.util.Locale

private val ChromaDarkColors = darkColorScheme(
    primary = Color(0xFF38BDF8),
    onPrimary = Color(0xFF06131F),
    secondary = Color(0xFFA855F7),
    background = Color(0xFF0A0D14),
    surface = Color(0xFF121722),
    surfaceVariant = Color(0xFF1A2233),
    onBackground = Color(0xFFF1F5F9),
    onSurface = Color(0xFFF1F5F9),
    onSurfaceVariant = Color(0xFF94A3B8),
)

@Composable
fun ChromaWallTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = ChromaDarkColors,
        content = content,
    )
}

@Composable
fun ChromaWallScreen() {
    val context = LocalContext.current
    val prefs = remember { WallpaperPrefs(context) }

    var settings by remember { mutableStateOf(prefs.load()) }
    var shaders by remember { mutableStateOf(ShaderCatalog.discoverShaders(context)) }
    var selectedCategory by remember { mutableStateOf(ShaderCategory.ALL) }
    var selectedTab by remember { mutableIntStateOf(0) }
    var shaderError by remember { mutableStateOf<String?>(null) }
    var statusMessage by remember { mutableStateOf<String?>(null) }

    val activeItem = remember(shaders, settings.activeShaderId) {
        shaders.firstOrNull { it.id == settings.activeShaderId } ?: shaders.first()
    }
    val activeSource = remember(activeItem.id, shaders) {
        ShaderCatalog.loadShaderSource(context, activeItem).getOrElse { "" }
    }

    fun updateAndSave(updated: WallpaperSettings) {
        settings = updated
        prefs.save(updated)
    }

    val importLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument(),
    ) { uri ->
        if (uri != null) {
            ShaderCatalog.importCustomShader(context, uri)
                .onSuccess { imported ->
                    shaders = ShaderCatalog.discoverShaders(context)
                    selectedCategory = ShaderCategory.ALL
                    shaderError = null
                    statusMessage = "Imported ${imported.name}"
                    updateAndSave(settings.copy(activeShaderId = imported.id))
                }
                .onFailure { err ->
                    shaderError = err.message ?: "Failed to import shader file"
                }
        }
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column {
                    Text(
                        text = "ChromaWall",
                        style = MaterialTheme.typography.headlineSmall,
                        fontWeight = FontWeight.Bold,
                    )
                    Text(
                        text = "OpenGL ES 3.0 Procedural Live Wallpaper",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Surface(
                    shape = RoundedCornerShape(999.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant,
                ) {
                    Text(
                        text = "${shaders.size} Shaders",
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                        style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
            }

            Spacer(modifier = Modifier.height(12.dp))

            // Live Interactive 3D OpenGL ES Preview Card
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(210.dp)
                    .clip(RoundedCornerShape(18.dp))
                    .background(Color.Black),
            ) {
                ShaderPreviewView(
                    shaderId = activeItem.id,
                    shaderSource = activeSource,
                    settings = settings,
                    onShaderError = { err -> shaderError = err },
                    modifier = Modifier.fillMaxSize(),
                )

                Box(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(
                            Brush.verticalGradient(
                                listOf(Color.Transparent, Color(0xCC070A10)),
                            ),
                        )
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = activeItem.name,
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.SemiBold,
                                color = Color.White,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = "Drag preview to orbit / interact",
                                style = MaterialTheme.typography.labelSmall,
                                color = Color(0xFFCBD5E1),
                            )
                        }
                        if (activeItem.is3D) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = Color(0xFF0EA5E9).copy(alpha = 0.25f),
                                border = BorderStroke(1.dp, Color(0xFF38BDF8)),
                            ) {
                                Text(
                                    text = "3D",
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                    style = MaterialTheme.typography.labelSmall,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF7DD3FC),
                                )
                            }
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(12.dp))

            // Primary CTA: Apply as Android Live Wallpaper
            Button(
                onClick = {
                    val component = ComponentName(context, ChromaWallpaperService::class.java)
                    val changeIntent = Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER).apply {
                        putExtra(WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT, component)
                    }
                    runCatching {
                        context.startActivity(changeIntent)
                    }.onFailure {
                        runCatching {
                            context.startActivity(Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER))
                        }.onFailure { err ->
                            statusMessage = "Could not open wallpaper picker: ${err.message}"
                        }
                    }
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = MaterialTheme.colorScheme.primary,
                    contentColor = MaterialTheme.colorScheme.onPrimary,
                ),
            ) {
                Text(
                    text = "Set as Live Wallpaper",
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.Bold,
                )
            }

            statusMessage?.let { msg ->
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    text = msg,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.primary,
                )
            }

            shaderError?.let { err ->
                Spacer(modifier = Modifier.height(8.dp))
                Surface(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp),
                    color = Color(0xFF3F161B),
                    border = BorderStroke(1.dp, Color(0xFFEF4444)),
                ) {
                    Text(
                        text = err,
                        modifier = Modifier.padding(10.dp),
                        style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                        color = Color(0xFFFCA5A5),
                        maxLines = 4,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            // Tabs: Shaders | Performance & Controls
            PrimaryTabRow(
                selectedTabIndex = selectedTab,
                containerColor = MaterialTheme.colorScheme.surface,
            ) {
                Tab(
                    selected = selectedTab == 0,
                    onClick = { selectedTab = 0 },
                    text = { Text("Shaders") },
                )
                Tab(
                    selected = selectedTab == 1,
                    onClick = { selectedTab = 1 },
                    text = { Text("Performance & Controls") },
                )
            }

            Spacer(modifier = Modifier.height(10.dp))

            if (selectedTab == 0) {
                ShaderGalleryTab(
                    shaders = shaders,
                    activeShaderId = settings.activeShaderId,
                    selectedCategory = selectedCategory,
                    onSelectCategory = { selectedCategory = it },
                    onSelectShader = { item ->
                        shaderError = null
                        statusMessage = null
                        updateAndSave(settings.copy(activeShaderId = item.id))
                    },
                    onImportClick = { importLauncher.launch(arrayOf("*/*")) },
                    onDeleteCustom = { item ->
                        if (ShaderCatalog.deleteCustomShader(item)) {
                            shaders = ShaderCatalog.discoverShaders(context)
                            if (settings.activeShaderId == item.id) {
                                updateAndSave(settings.copy(activeShaderId = ShaderCatalog.builtinShaders.first().id))
                            }
                        }
                    },
                    modifier = Modifier.weight(1f),
                )
            } else {
                PerformanceSettingsTab(
                    settings = settings,
                    onUpdate = ::updateAndSave,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
private fun ShaderGalleryTab(
    shaders: List<ShaderItem>,
    activeShaderId: String,
    selectedCategory: ShaderCategory,
    onSelectCategory: (ShaderCategory) -> Unit,
    onSelectShader: (ShaderItem) -> Unit,
    onImportClick: () -> Unit,
    onDeleteCustom: (ShaderItem) -> Unit,
    modifier: Modifier = Modifier,
) {
    val filtered = remember(shaders, selectedCategory) {
        when (selectedCategory) {
            ShaderCategory.ALL -> shaders
            ShaderCategory.THREE_D -> shaders.filter { it.is3D }
            ShaderCategory.CUSTOM -> shaders.filter { it.isCustom }
            else -> shaders.filter { it.category == selectedCategory }
        }
    }

    Column(modifier = modifier.fillMaxWidth()) {
        LazyRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(vertical = 2.dp),
        ) {
            items(ShaderCategory.entries) { category ->
                FilterChip(
                    selected = selectedCategory == category,
                    onClick = { onSelectCategory(category) },
                    label = { Text(category.label) },
                )
            }
        }

        Spacer(modifier = Modifier.height(6.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "Showing ${filtered.size} shaders",
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            OutlinedButton(
                onClick = onImportClick,
                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp),
            ) {
                Text("Import .glsl / .frag", style = MaterialTheme.typography.labelMedium)
            }
        }

        Spacer(modifier = Modifier.height(8.dp))

        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(bottom = 16.dp),
        ) {
            items(filtered, key = { it.id }) { item ->
                val isSelected = item.id == activeShaderId
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onSelectShader(item) },
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = if (isSelected) Color(0xFF1A2D44) else MaterialTheme.colorScheme.surface,
                    ),
                    border = if (isSelected) {
                        BorderStroke(1.5.dp, MaterialTheme.colorScheme.primary)
                    } else {
                        BorderStroke(1.dp, Color(0xFF1E293B))
                    },
                ) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Row(
                                modifier = Modifier.weight(1f),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = item.name,
                                    style = MaterialTheme.typography.titleSmall,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                val badgeText = when {
                                    item.isCustom -> "Custom"
                                    item.is3D -> "3D"
                                    else -> "2D"
                                }
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = MaterialTheme.colorScheme.surfaceVariant,
                                ) {
                                    Text(
                                        text = badgeText,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = if (item.is3D) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                            if (item.isCustom) {
                                TextButton(
                                    onClick = { onDeleteCustom(item) },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                                ) {
                                    Text("Remove", color = Color(0xFFF87171), style = MaterialTheme.typography.labelSmall)
                                }
                            }
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = item.description,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun PerformanceSettingsTab(
    settings: WallpaperSettings,
    onUpdate: (WallpaperSettings) -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            text = "GPU Scaling & Frame Rate",
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.SemiBold,
        )

        Column {
            Text(
                text = "FPS Limit",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(30 to "30 FPS", 60 to "60 FPS", 0 to "Max / VSync").forEach { (fps, label) ->
                    FilterChip(
                        selected = settings.fpsLimit == fps,
                        onClick = { onUpdate(settings.copy(fpsLimit = fps)) },
                        label = { Text(label) },
                    )
                }
            }
        }

        Column {
            Text(
                text = "Render Scale (75% recommended for 3D shaders on mobile)",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(0.50f to "50%", 0.75f to "75%", 1.0f to "100% Native").forEach { (scale, label) ->
                    FilterChip(
                        selected = kotlin.math.abs(settings.renderScale - scale) < 0.01f,
                        onClick = { onUpdate(settings.copy(renderScale = scale)) },
                        label = { Text(label) },
                    )
                }
            }
        }

        Column {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("Animation Speed", style = MaterialTheme.typography.bodyMedium)
                Text(
                    text = String.format(Locale.US, "%.1fx", settings.speed),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.primary,
                )
            }
            Slider(
                value = settings.speed,
                onValueChange = { onUpdate(settings.copy(speed = it)) },
                valueRange = 0.1f..3.0f,
            )
        }

        HorizontalDivider(color = Color(0xFF1E293B))

        Text(
            text = "Sensors & Battery Smart Pause",
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.SemiBold,
        )

        SettingToggleRow(
            title = "Gyroscope 3D Tilt",
            subtitle = "Tilt your phone to orbit 3D scenes (only active while home screen is visible)",
            checked = settings.gyroEnabled,
            onCheckedChange = { onUpdate(settings.copy(gyroEnabled = it)) },
        )

        SettingToggleRow(
            title = "Touch & Swipe Parallax",
            subtitle = "Steer shaders with finger touch and home screen page swipes",
            checked = settings.touchEnabled,
            onCheckedChange = { onUpdate(settings.copy(touchEnabled = it)) },
        )

        SettingToggleRow(
            title = "Smart Pause in Battery Saver",
            subtitle = "Automatically pause rendering when Android Battery Saver mode is active",
            checked = settings.pauseOnPowerSave,
            onCheckedChange = { onUpdate(settings.copy(pauseOnPowerSave = it)) },
        )

        SettingToggleRow(
            title = "Auto-Pause on High Load / Low FPS",
            subtitle = "Pause when device gets warm or GPU FPS drops too low, then auto-resume on cooldown",
            checked = settings.pauseOnHighLoad,
            onCheckedChange = { onUpdate(settings.copy(pauseOnHighLoad = it)) },
        )

        if (settings.pauseOnHighLoad) {
            Column(modifier = Modifier.padding(start = 12.dp)) {
                Text(
                    text = "Minimum FPS Threshold",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(10, 15, 20).forEach { fps ->
                        FilterChip(
                            selected = settings.minFpsThreshold == fps,
                            onClick = { onUpdate(settings.copy(minFpsThreshold = fps)) },
                            label = { Text("$fps FPS") },
                        )
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(16.dp))
    }
}

@Composable
private fun SettingToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onCheckedChange(!checked) }
            .padding(vertical = 4.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f).padding(end = 12.dp)) {
            Text(title, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
            Text(
                subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}
