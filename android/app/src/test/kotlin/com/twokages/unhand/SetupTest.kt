package com.twokages.unhand

import org.junit.Assert.assertEquals
import org.junit.Test

class SetupTest {
    @Test
    fun `goes through the pages in the order of the design`() {
        val pages = Stage.entries.filter { it != Stage.DONE }
        assertEquals("WELCOME, ACCESS, BATTERY, TEST, CHOOSE, ADD, TRY", pages.joinToString())
        // The numbered steps: one page each, but for the fourth, which asks for the AI first.
        assertEquals(listOf(0, 1, 2, 3, 4, 4, 5), pages.map { it.number })
        assertEquals(Stage.STEPS, pages.maxOf { it.number })
        assertEquals(Stage.TRY, pages.last())
    }

    @Test
    fun `can wait once the phone does its part`() {
        assertEquals(listOf(Stage.TEST, Stage.CHOOSE, Stage.ADD, Stage.TRY), Stage.entries.filter { it.canWait })
    }

    @Test
    fun `goes on where the owner left, unless the service is off again`() {
        assertEquals(Stage.TRY, Stage.resume(Stage.TRY, hasService = true))
        assertEquals(Stage.ACCESS, Stage.resume(Stage.TRY, hasService = false))
        assertEquals(Stage.WELCOME, Stage.resume(Stage.WELCOME, hasService = false))
        assertEquals(Stage.DONE, Stage.resume(Stage.DONE, hasService = true))
    }

    @Test
    fun `offers ChatGPT, Claude and any other AI`() {
        assertEquals("CHATGPT, CLAUDE, OTHER", Ai.entries.joinToString())
    }
}
