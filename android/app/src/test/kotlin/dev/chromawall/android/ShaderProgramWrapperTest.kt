package dev.chromawall.android

import dev.chromawall.android.data.ShaderCatalog
import dev.chromawall.android.gl.ShaderProgram
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShaderProgramWrapperTest {

    @Test
    fun builtinCatalogHas29UniqueShaders() {
        val builtins = ShaderCatalog.builtinShaders
        assertEquals(29, builtins.size)
        assertEquals(29, builtins.map { it.id }.toSet().size)
        builtins.forEach { item ->
            assertTrue("Missing name for ${item.id}", item.name.isNotBlank())
            assertTrue("Missing description for ${item.id}", item.description.isNotBlank())
            assertTrue("Missing assetName for ${item.id}", !item.assetName.isNullOrBlank())
        }
    }

    @Test
    fun wrapsChromaWallFsMainIntoGles300() {
        val raw = """
            vec4 fs_main(vec2 uv) {
                return vec4(uv, 0.5, 1.0);
            }
        """.trimIndent()
        val wrapped = ShaderProgram.buildFragmentSource(raw)
        assertTrue(wrapped.startsWith("#version 300 es"))
        assertTrue(wrapped.contains("uniform vec4 u_resolution;"))
        assertTrue(wrapped.contains("f_color = fs_main(v_uv);"))
    }

    @Test
    fun wrapsShadertoyMainImageAndStripsVersion() {
        val raw = """
            #version 450
            void mainImage(out vec4 fragColor, in vec2 fragCoord) {
                vec2 uv = fragCoord / iResolution.xy;
                fragColor = vec4(uv, 0.0, 1.0);
            }
        """.trimIndent()
        val wrapped = ShaderProgram.buildFragmentSource(raw)
        assertTrue(wrapped.startsWith("#version 300 es"))
        assertFalse(wrapped.contains("#version 450"))
        assertTrue(wrapped.contains("#define iResolution u_resolution.xyz"))
        assertTrue(wrapped.contains("mainImage(color, fragCoord);"))
    }
}
