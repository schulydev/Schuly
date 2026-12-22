package com.schuly.app.widgets

import org.junit.Assert.assertEquals
import org.junit.Test

class ConfigTest {
    @Test fun everythingSurvivesSaving() {
        val c = Config("subject", "dark", "accent", 40, "rose", -1, -2, false, 2, "Maths", listOf("Maths", "Art"), false, false, false, false, false, false, false, false, false, listOf(Shortcut.GRADES, Shortcut.HOME), true)
        assertEquals(c, Config.parse(c.toJson()))
        assertEquals(Config(), Config.parse(Config().toJson()))
    }

    @Test fun whatIsMissingOrBrokenComesFromThePreset() {
        val base = Config(view = "graph", actions = listOf(Shortcut.HOME))
        assertEquals(base, Config.parse(null, base))
        assertEquals(base, Config.parse("not json", base))
        assertEquals(base.copy(theme = "light"), Config.parse("""{"theme":"light"}""", base))
        assertEquals(listOf(Shortcut.GRADES), Config.parse("""{"actions":["grades","gone"]}""", base).actions)
        assertEquals(100, Config.parse("""{"opacity":900}""").opacity)
    }
}
