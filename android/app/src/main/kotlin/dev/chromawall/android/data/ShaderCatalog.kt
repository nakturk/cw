package dev.chromawall.android.data

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File

enum class ShaderCategory(val label: String) {
    ALL("All"),
    THREE_D("3D"),
    SPACE("Space"),
    CYBER("Cyber"),
    NATURE("Nature"),
    ABSTRACT("Abstract"),
    CUSTOM("Custom"),
}

data class ShaderItem(
    val id: String,
    val name: String,
    val description: String,
    val category: ShaderCategory,
    val is3D: Boolean,
    val assetName: String? = null,
    val customFile: File? = null,
) {
    val isCustom: Boolean get() = customFile != null
}

object ShaderCatalog {

    val builtinShaders: List<ShaderItem> = listOf(
        ShaderItem(
            id = "builtin:earth_3d",
            name = "Planet Earth 3D",
            description = "3D orbital planet Earth with continents, clouds, night city lights, atmosphere, and moon",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "earth_3d.glsl",
        ),
        ShaderItem(
            id = "builtin:nokia_3d",
            name = "Nokia 3D",
            description = "Slowly floating 3D extruded 2023 Nokia wordmark in deep space with electric blue bevel glow",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "nokia_3d.glsl",
        ),
        ShaderItem(
            id = "builtin:black_stallion_3d",
            name = "Black Stallion 3D",
            description = "Raymarched 3D glossy black stallion galloping across a misty golden twilight beach",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "black_stallion_3d.glsl",
        ),
        ShaderItem(
            id = "builtin:neon_moto_3d",
            name = "Neon Superbike 3D",
            description = "Raymarched 3D cyber superbike leaning through a neon night highway with glowing wheel rims",
            category = ShaderCategory.CYBER,
            is3D = true,
            assetName = "neon_moto_3d.glsl",
        ),
        ShaderItem(
            id = "builtin:offroad_4x4_3d",
            name = "Desert 4x4 Overland 3D",
            description = "Raymarched 3D expedition 4x4 off-roader climbing golden desert canyon dunes at sunset",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "offroad_4x4_3d.glsl",
        ),
        ShaderItem(
            id = "builtin:mandelbulb",
            name = "Mandelbulb Fractal 3D",
            description = "Raymarched 3D power-8 Mandelbulb fractal with iridescent orbit-trap shading",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "mandelbulb.glsl",
        ),
        ShaderItem(
            id = "builtin:neon_tunnel",
            name = "Neon Cyber Tunnel 3D",
            description = "Raymarched 3D twisting sci-fi neon corridor with glowing energy rings",
            category = ShaderCategory.CYBER,
            is3D = true,
            assetName = "neon_tunnel.glsl",
        ),
        ShaderItem(
            id = "builtin:cyber_city",
            name = "Cyberpunk Megacity 3D",
            description = "Raymarched 3D nocturnal skyscraper canyon flyover with neon windows and traffic streams",
            category = ShaderCategory.CYBER,
            is3D = true,
            assetName = "cyber_city.glsl",
        ),
        ShaderItem(
            id = "builtin:crystal_cavern",
            name = "Crystal Cavern 3D",
            description = "Raymarched 3D underground cave lined with glowing amethyst and aquamarine crystals",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "crystal_cavern.glsl",
        ),
        ShaderItem(
            id = "builtin:volumetric_clouds",
            name = "Sunset Cloudscape 3D",
            description = "Volumetric 3D raymarched sunset sky gliding over sunlit billowing cumulus clouds",
            category = ShaderCategory.NATURE,
            is3D = true,
            assetName = "volumetric_clouds.glsl",
        ),
        ShaderItem(
            id = "builtin:floating_islands",
            name = "Floating Monoliths 3D",
            description = "Raymarched 3D levitating obsidian monoliths and rune rings over a reflective twilight sea",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "floating_islands.glsl",
        ),
        ShaderItem(
            id = "builtin:molten_core",
            name = "Molten Planet Core 3D",
            description = "Raymarched 3D fractured volcanic planetoid with glowing magma fissures and ember ring",
            category = ShaderCategory.SPACE,
            is3D = true,
            assetName = "molten_core.glsl",
        ),
        ShaderItem(
            id = "builtin:infinite_temple",
            name = "Infinite Fractal Temple 3D",
            description = "Raymarched 3D recursive Menger-sponge architectural cathedral with golden volumetric glow",
            category = ShaderCategory.THREE_D,
            is3D = true,
            assetName = "infinite_temple.glsl",
        ),
        ShaderItem(
            id = "builtin:deep_abyss",
            name = "Bioluminescent Jellyfish 3D",
            description = "Raymarched 3D translucent bioluminescent jellyfish pulsing gracefully in the deep ocean",
            category = ShaderCategory.NATURE,
            is3D = true,
            assetName = "deep_abyss.glsl",
        ),
        ShaderItem(
            id = "builtin:chrome_torus",
            name = "Liquid Chrome Knot 3D",
            description = "Raymarched 3D twisted liquid-chrome torus sculpture with iridescent studio reflections",
            category = ShaderCategory.ABSTRACT,
            is3D = true,
            assetName = "chrome_torus.glsl",
        ),
        ShaderItem(
            id = "builtin:aurora",
            name = "Aurora Borealis",
            description = "Flowing northern lights curtains over an arctic night sky",
            category = ShaderCategory.NATURE,
            is3D = false,
            assetName = "aurora.glsl",
        ),
        ShaderItem(
            id = "builtin:nebula",
            name = "Deep Cosmic Nebula",
            description = "Domain-warped deep space nebula with cursor/tilt gravity swirl",
            category = ShaderCategory.SPACE,
            is3D = false,
            assetName = "nebula.glsl",
        ),
        ShaderItem(
            id = "builtin:silk_plasma",
            name = "Liquid Silk Plasma",
            description = "Ultra-low GPU cost iridescent liquid waves with touch ripples",
            category = ShaderCategory.ABSTRACT,
            is3D = false,
            assetName = "silk_plasma.glsl",
        ),
        ShaderItem(
            id = "builtin:cyber_horizon",
            name = "Synthwave Horizon",
            description = "Crisp retro-futuristic neon perspective grid and sunset",
            category = ShaderCategory.CYBER,
            is3D = false,
            assetName = "cyber_horizon.glsl",
        ),
        ShaderItem(
            id = "builtin:starfield",
            name = "Starfield Drift",
            description = "Multi-layer parallax starfield with smooth steering",
            category = ShaderCategory.SPACE,
            is3D = false,
            assetName = "starfield.glsl",
        ),
        ShaderItem(
            id = "builtin:ocean_caustics",
            name = "Deep Ocean Caustics",
            description = "Shimmering underwater sunlight caustics with ripple waves",
            category = ShaderCategory.NATURE,
            is3D = false,
            assetName = "ocean_caustics.glsl",
        ),
        ShaderItem(
            id = "builtin:matrix_rain",
            name = "Digital Rain",
            description = "Crisp procedural neon matrix glyph streams with glow",
            category = ShaderCategory.CYBER,
            is3D = false,
            assetName = "matrix_rain.glsl",
        ),
        ShaderItem(
            id = "builtin:lava_lamp",
            name = "Bioluminescent Metaballs",
            description = "Glossy drifting liquid orbs in obsidian space",
            category = ShaderCategory.ABSTRACT,
            is3D = false,
            assetName = "lava_lamp.glsl",
        ),
        ShaderItem(
            id = "builtin:black_hole",
            name = "Event Horizon",
            description = "Gravitational lensing black hole with swirling relativistic accretion disk",
            category = ShaderCategory.SPACE,
            is3D = false,
            assetName = "black_hole.glsl",
        ),
        ShaderItem(
            id = "builtin:voronoi_crystal",
            name = "Prismatic Voronoi Crystal",
            description = "Faceted crystalline stained-glass reflections lit dynamically",
            category = ShaderCategory.ABSTRACT,
            is3D = false,
            assetName = "voronoi_crystal.glsl",
        ),
        ShaderItem(
            id = "builtin:sakura_wind",
            name = "Midnight Sakura Wind",
            description = "Moonlit twilight sky with cherry blossom petals drifting in the wind",
            category = ShaderCategory.NATURE,
            is3D = false,
            assetName = "sakura_wind.glsl",
        ),
        ShaderItem(
            id = "builtin:cyber_waves",
            name = "Holographic Topo Waves",
            description = "Minimalist ultra-low-GPU topographic contour lines",
            category = ShaderCategory.CYBER,
            is3D = false,
            assetName = "cyber_waves.glsl",
        ),
        ShaderItem(
            id = "builtin:snowfall",
            name = "Winter Snowfall",
            description = "Multi-layer bokeh snowfall over a moonlit pine valley",
            category = ShaderCategory.NATURE,
            is3D = false,
            assetName = "snowfall.glsl",
        ),
        ShaderItem(
            id = "builtin:thunder_rain",
            name = "Thunderstorm Rain",
            description = "Heavy storm rain, rolling clouds, and branching lightning bolts",
            category = ShaderCategory.NATURE,
            is3D = false,
            assetName = "thunder_rain.glsl",
        ),
    )

    fun customShadersDir(context: Context): File =
        File(context.filesDir, "custom_shaders").apply { mkdirs() }

    fun discoverShaders(context: Context): List<ShaderItem> {
        val dir = customShadersDir(context)
        val custom = dir.listFiles()
            ?.filter { file ->
                file.isFile && file.extension.lowercase() in setOf("glsl", "frag", "fs")
            }
            ?.sortedBy { it.name.lowercase() }
            ?.map { file ->
                ShaderItem(
                    id = "custom:${file.name}",
                    name = file.nameWithoutExtension.replace('_', ' '),
                    description = "Custom GLSL (Shadertoy) — ${file.name}",
                    category = ShaderCategory.CUSTOM,
                    is3D = false,
                    customFile = file,
                )
            }
            .orEmpty()
        return builtinShaders + custom
    }

    fun findById(context: Context, id: String): ShaderItem =
        discoverShaders(context).firstOrNull { it.id == id } ?: builtinShaders.first()

    fun loadShaderSource(context: Context, item: ShaderItem): Result<String> = runCatching {
        when {
            item.customFile != null -> item.customFile.readText()
            item.assetName != null -> context.assets.open("shaders/${item.assetName}").bufferedReader().use { it.readText() }
            else -> error("Shader ${item.id} has no source")
        }
    }

    fun importCustomShader(context: Context, uri: Uri): Result<ShaderItem> = runCatching {
        val rawName = queryDisplayName(context, uri) ?: "custom_${System.currentTimeMillis()}.glsl"
        val cleanName = rawName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val finalName = if (cleanName.substringAfterLast('.', "").lowercase() in setOf("glsl", "frag", "fs")) {
            cleanName
        } else {
            "$cleanName.glsl"
        }

        val text = context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
            ?: error("Unable to open selected file")

        val outFile = File(customShadersDir(context), finalName)
        outFile.writeText(text)

        ShaderItem(
            id = "custom:${outFile.name}",
            name = outFile.nameWithoutExtension.replace('_', ' '),
            description = "Custom GLSL (Shadertoy) — ${outFile.name}",
            category = ShaderCategory.CUSTOM,
            is3D = false,
            customFile = outFile,
        )
    }

    fun deleteCustomShader(item: ShaderItem): Boolean =
        item.customFile?.delete() ?: false

    private fun queryDisplayName(context: Context, uri: Uri): String? {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) return cursor.getString(idx)
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/')
    }
}
