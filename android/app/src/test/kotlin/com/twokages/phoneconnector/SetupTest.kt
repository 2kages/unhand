package com.twokages.phoneconnector

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SetupTest {
    @Test
    fun `goes through the pages in the order of the design`() {
        val pages = Stage.entries.filter { it != Stage.DONE }
        assertEquals("WELCOME, DOES, ACCESS, BATTERY, TEST, CHOOSE, ADD, TRY", pages.joinToString())
        // The numbered steps: one page each, but for the fourth, which asks for the AI first.
        assertEquals(listOf(0, 0, 1, 2, 3, 4, 4, 5), pages.map { it.number })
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
        assertEquals(Stage.DOES, Stage.resume(Stage.DOES, hasService = false))
        assertEquals(Stage.DONE, Stage.resume(Stage.DONE, hasService = true))
    }

    @Test
    fun `writes the command that adds the address`() {
        val address = Account("https://relay.example.com", id = "i".repeat(20), key = "k".repeat(32)).address
        assertEquals("claude mcp add --transport http --scope user phone https://relay.example.com/mcp/${"i".repeat(20)}${"k".repeat(32)}", Ai.CLAUDE_CODE.command(address))
        assertEquals("codex mcp add phone --url $address", Ai.CODEX.command(address))
        for (ai in listOf(Ai.CHATGPT, Ai.CLAUDE, Ai.GEMINI, Ai.OTHER)) assertNull(ai.command(address))
    }

    @Test
    fun `shows an address without most of its key`() {
        val account = Account("https://relay.example.com", key = "a".repeat(24) + "12345678")
        assertEquals("https://relay.example.com/mcp/…12345678", account.shown)
    }
}
