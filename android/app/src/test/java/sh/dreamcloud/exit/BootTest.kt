package sh.dreamcloud.exit

import org.junit.Assert.assertEquals
import org.junit.Test

class BootTest {
    @Test fun packageName() = assertEquals("sh.dreamcloud.exit", MainActivity::class.java.packageName)
}
