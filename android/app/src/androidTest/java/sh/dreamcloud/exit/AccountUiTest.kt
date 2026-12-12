package sh.dreamcloud.exit

import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test

class AccountUiTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    @Test fun welcomeNavigatesToEmailAndBack() {
        compose.onNodeWithTag("welcome.act.create").assertExists().performClick()
        compose.onNodeWithTag("auth_email.act.email").assertExists()
        compose.onNodeWithTag("auth_email.act.back").performClick()
        compose.onNodeWithTag("welcome.act.login").assertExists()
    }
}
