package com.twokages.phoneconnector

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

private const val MINUTE = 60_000L

class HistoryTest {
    @get:Rule val folder = TemporaryFolder()
    private val start = System.currentTimeMillis()

    private fun History.add(session: String, lasting: Boolean, minutes: Long, tool: String = "phone_read", args: String = "{}", image: ByteArray? = null, error: Boolean = false, client: String = "ChatGPT") {
        val command = Command("1", tool, JSONObject(args), Caller(client, session, lasting), 0)
        add(command, Reply("a\nb", image, error), start + minutes * MINUTE, 12)
        // When a file was written tells whether a conversation is still going on.
        folder.root.listFiles()!!.filter { it.name.endsWith(sha256(session).take(12)) }.maxBy { it.name }.let { File(it, "calls.jsonl").setLastModified(start + minutes * MINUTE) }
    }

    @Test
    fun `keeps every conversation apart`() {
        val history = History(folder.root)
        history.add("one", true, 0)
        history.add("two", false, 1)
        history.add("one", true, 2)
        history.add("two", false, 3)
        assertEquals(2, history.all().size)
        // Later on it is the same conversation only for a client that names it.
        history.add("one", true, 100)
        history.add("two", false, 100)
        assertEquals(listOf(1, 2, 3), history.all().map { it.calls })
    }

    @Test
    fun `finds the first request of an AI, and not the app's own test`() {
        val history = History(folder.root)
        history.add("test", false, 0, "phone_touch", client = "PhoneConnector")
        assertTrue(history.latest(0, own = "PhoneConnector").isEmpty())
        for (tool in listOf("phone_apps", "phone_open", "phone_read", "phone_touch")) history.add("one", true, 1, tool)
        history.add("two", true, 2, "phone_type", client = "Codex")
        history.add("test", false, 3, "phone_touch", client = "PhoneConnector")
        // The AI that called last, and no more than three of its calls.
        assertEquals(listOf("Codex"), history.latest(0, "PhoneConnector").map { it.client })
        history.add("one", true, 4, "phone_scroll")
        assertEquals(listOf("phone_read", "phone_touch", "phone_scroll"), history.latest(0, "PhoneConnector").map { it.tool })
        // Looked at again, only what came since then counts.
        assertEquals(listOf("phone_scroll"), history.latest(start + 4 * MINUTE, "PhoneConnector").map { it.tool })
        assertTrue(history.latest(start + 5 * MINUTE, "PhoneConnector").isEmpty())
    }

    @Test
    fun `tells what was done`() {
        val history = History(folder.root)
        history.add("one", true, 0)
        history.add("one", true, 1, "phone_touch", """{"action":"tap","el":3,"why":"open the first result"}""", error = true)
        val conversation = history.all().single()
        assertEquals("open the first result", conversation.title.why)
        assertEquals(1, conversation.failed)
        val call = history.calls(conversation.id)[1]
        assertEquals("action: tap\nel: 3", call.sent)
        assertEquals("a\nb", call.answer)
        history.file(conversation.id).appendText("""{"at":1,""") // the battery went flat
        assertEquals(2, history.calls(conversation.id).size)
        history.delete(conversation.id)
        assertTrue(history.all().isEmpty())
    }

    @Test
    fun `lets the oldest pictures go when there is no room`() {
        val history = History(folder.root, room = 250)
        for (minute in 0..3L) history.add("one", true, minute, image = ByteArray(100))
        val pictures = history.calls(history.all().single().id).map { it.picture!!.exists() }
        assertEquals(listOf(false, false, true, true), pictures)
        history.deleteAll()
        assertFalse(folder.root.listFiles()!!.isNotEmpty())
    }
}
