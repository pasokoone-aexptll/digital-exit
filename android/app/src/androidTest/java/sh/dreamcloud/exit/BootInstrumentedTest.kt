package sh.dreamcloud.exit

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class BootInstrumentedTest {
    @Test fun applicationId() = assertEquals("sh.dreamcloud.exit", InstrumentationRegistry.getInstrumentation().targetContext.packageName)
}
