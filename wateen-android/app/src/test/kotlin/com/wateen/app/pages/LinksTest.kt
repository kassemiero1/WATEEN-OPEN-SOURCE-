package com.wateen.app.pages

import java.io.File
import org.junit.Assert.*
import org.junit.Test

class LinksTest {
    /** Every page a tap asks for can be opened. */
    @Test fun everyLinkLeadsSomewhere() {
        val elsewhere = setOf("meal", "caffeine", "addActivity", "PUT", "DELETE") // sheets over Home, and the connector's own calls
        val links = File("src/main/kotlin").walk().filter { it.extension == "kt" }.flatMap { f -> Regex("""\bgo\("([A-Za-z]+(?:/[A-Za-z]+)?)""").findAll(f.readText()).map { it.groupValues[1] } }.toSet() - elsewhere
        assertTrue(links.size > 60); assertEquals(emptyList<String>(), links.filterNot(Stack::known))
        assertFalse(Stack.known("settings/nothing"))
    }
}
