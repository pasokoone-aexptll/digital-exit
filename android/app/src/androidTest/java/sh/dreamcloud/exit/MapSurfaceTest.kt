package sh.dreamcloud.exit

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import org.junit.Rule
import org.junit.Test

class MapSurfaceTest {
    @get:Rule val compose = createComposeRule()
    @Test fun blankMapCanRenderWithoutStyleConfiguration() {
        compose.setContent { MapSurface() }
        compose.onNodeWithTag("map.surface").assertExists()
    }
}
