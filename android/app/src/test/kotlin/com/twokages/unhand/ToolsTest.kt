package com.twokages.unhand

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.testTimeSource
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class) // testTimeSource
class ToolsTest {
    private val phone = FakePhone()

    private fun command(tool: String, args: String = "{}", session: String = "one") =
        Command("1", tool, JSONObject(args), Caller("ChatGPT", session, lasting = true), Long.MAX_VALUE)

    private fun test(act: suspend TestScope.(Tools) -> Unit) = runTest { act(Tools(phone, testTimeSource)) }

    @Test
    fun `touches the middle of what it was shown, and answers with the new screen`() = test { tools ->
        phone.show(button("Next", 400))
        tools.call(command("phone_read"))
        phone.doing = { it.show(text("Page 2", 400)) }
        val reply = tools.call(command("phone_touch", """{"action":"tap","el":0}"""))
        assertEquals(Point(540f, 450f), phone.touches.single().single().from)
        assertEquals("Next", reply.on)
        assertTrue(reply.text, reply.text.contains("Page 2"))
    }

    @Test
    fun `follows a button that has moved`() = test { tools ->
        phone.show(button("Next", 400), button("Stop", 600))
        tools.call(command("phone_read"))
        phone.show(button("New", 200), button("Next", 800))
        tools.call(command("phone_touch", """{"action":"tap","el":0}"""))
        assertEquals(850f, phone.touches.single().single().from.y)
    }

    @Test
    fun `touches nothing if it shows something else now`() = test { tools ->
        phone.show(button("Cancel", 400, ref = 7))
        tools.call(command("phone_read"))
        phone.show(button("Pay", 400, ref = 7))
        val reply = tools.call(command("phone_touch", """{"action":"tap","el":0}"""))
        assertTrue(reply.error && reply.text.startsWith("ERROR: [0] is no longer there") && reply.text.contains("Pay"))
        assertTrue(phone.touches.isEmpty())
    }

    @Test
    fun `numbers count only in the conversation that was shown them`() = test { tools ->
        phone.show(button("Next", 400))
        tools.call(command("phone_read"))
        assertTrue(tools.call(command("phone_touch", """{"action":"tap","el":0}""", session = "two")).error)
        assertTrue(phone.touches.isEmpty())
    }

    @Test
    fun `finds a button by its words, or says which ones there are`() = test { tools ->
        phone.show(button("Send", 400), button("Send later", 600), button("Edit all", 800), button("Edit one", 1000))
        assertFalse(tools.call(command("phone_touch", """{"action":"tap","text":"send"}""")).error)
        assertEquals(450f, phone.touches.single().single().from.y)
        val reply = tools.call(command("phone_touch", """{"action":"tap","text":"edit"}"""))
        assertTrue(reply.text, reply.error && reply.text.contains("""[2] "Edit all" [3] "Edit one""""))
        assertTrue(tools.call(command("phone_touch", """{"action":"tap","text":"Delete"}""")).text.contains("is not on the screen"))
    }

    @Test
    fun `counts coordinates in the pixels of the picture`() = test { tools ->
        phone.show(text("Map", 400))
        val reply = tools.call(command("phone_touch", """{"action":"swipe","x":288,"y":640,"x2":100,"y2":640}"""))
        val from = phone.touches.single().single().from
        assertEquals(540f, from.x, 0.1f)
        assertEquals(1200f, from.y, 0.1f)
        assertTrue(reply.text.startsWith("Done, but the screen did not change."))
    }

    @Test
    fun `scrolls as often as asked, towards what is to be seen`() = test { tools ->
        phone.show(text("List", 400))
        tools.call(command("phone_touch", """{"action":"scroll","direction":"down","times":3}"""))
        assertEquals(3, phone.touches.size)
        assertTrue(phone.touches.all { it[0].from.y > it[0].to.y && it[1].from == it[1].to })
    }

    @Test
    fun `types into a field, replacing or adding`() = test { tools ->
        phone.show(field("old", 300))
        phone.doing = { it.show(field(it.written ?: "old", 300, Flag.FOCUSED)) }
        tools.call(command("phone_read"))
        assertFalse(tools.call(command("phone_type", """{"text":"new","el":0,"enter":true}""")).error)
        assertEquals("new", phone.written)
        assertTrue(phone.wasEntered)
        tools.call(command("phone_type", """{"text":" text","append":true}"""))
        assertEquals("new text", phone.written)
    }

    @Test
    fun `says so if the text did not get in, and presses no Enter`() = test { tools ->
        phone.show(field("", 300, Flag.FOCUSED))
        val reply = tools.call(command("phone_type", """{"text":"new","enter":true}"""))
        assertTrue(reply.error && reply.text.contains("may not have gone in"))
        assertFalse(phone.wasEntered)
    }

    @Test
    fun `never types a password, nor without a field`() = test { tools ->
        phone.show(field("", 300, Flag.PASSWORD, Flag.FOCUSED))
        assertTrue(tools.call(command("phone_type", """{"text":"1234"}""")).text.contains("password field"))
        phone.show(text("Nothing", 300))
        assertTrue(tools.call(command("phone_type", """{"text":"1234"}""")).text.contains("no text field"))
        assertNull(phone.written)
    }

    /** Shows the form with [open] being edited. What is written goes into that field. */
    private fun form(open: String?) =
        phone.show(*listOf("Name", "Birthday").mapIndexed { i, it -> input(it, 300 + 200 * i, phone.written.takeIf { _ -> phone.writtenIn == it }.orEmpty(), it == open) }.toTypedArray())

    @Test
    fun `tries once more if the touch misses and the old field stays open`() = test { tools ->
        form("Name")
        tools.call(command("phone_read"))
        phone.doing = { form(if (it.touches.size < 2) "Name" else "Birthday") }
        val reply = tools.call(command("phone_type", """{"text":"May 1","el":1,"enter":true}"""))
        assertFalse(reply.text, reply.error)
        assertEquals(listOf("Birthday", "Birthday"), listOf(phone.writtenIn, phone.enteredIn))
        assertEquals(listOf(550f, 550f), phone.touches.map { it.single().from.y })
    }

    @Test
    fun `types nothing into another field than the wanted one`() = test { tools ->
        for (before in listOf("Name", null)) { // the old one stays open, or a neighbour is hit
            phone.touches.clear()
            form(before)
            tools.call(command("phone_read"))
            phone.doing = { form("Name") }
            val reply = tools.call(command("phone_type", """{"text":"May 1","el":1,"enter":true}"""))
            assertTrue(reply.text, reply.error && reply.text.contains("nothing was typed") && reply.text.contains(""""Name" text field (typing here)"""))
            assertEquals(2, phone.touches.size)
        }
        assertNull(phone.written)
        assertFalse(phone.wasEntered)
    }

    @Test
    fun `goes along when the app puts another field in place of the touched one`() = test { tools ->
        phone.show(input("Name", 300, isOpen = true), input("Search", 2000))
        tools.call(command("phone_read"))
        phone.doing = { it.show(input("Search or type a web address", 100, it.written.orEmpty(), isOpen = true)) }
        assertFalse(tools.call(command("phone_type", """{"text":"phở","el":1,"enter":true}""")).error)
        assertEquals("Search or type a web address", phone.enteredIn)
        assertEquals(1, phone.touches.size)
    }

    @Test
    fun `goes along with a button that opens a field`() = test { tools ->
        phone.show(button("Find", 300))
        tools.call(command("phone_read"))
        phone.doing = { it.show(button("Find", 300), input("Find in page", 100, it.written.orEmpty(), isOpen = true)) }
        assertFalse(tools.call(command("phone_type", """{"text":"phở","el":0}""")).error)
        assertEquals("Find in page", phone.writtenIn)
    }

    @Test
    fun `types nothing if the touch opens no field`() = test { tools ->
        form(null)
        tools.call(command("phone_read"))
        val reply = tools.call(command("phone_type", """{"text":"Leo","el":0}"""))
        assertTrue(reply.error && reply.text.contains("nothing was typed"))
        assertNull(phone.written)
    }

    @Test
    fun `presses no Enter while the old text stands in the field`() = test { tools ->
        for ((old, new) in listOf("Yes, tomorrow at 8" to "Yes", "Yes" to "👍")) {
            phone.show(input("Message", 300, old, isOpen = true))
            val reply = tools.call(command("phone_type", """{"text":"$new","enter":true}"""))
            assertTrue(reply.text, reply.error && reply.text.contains("may not have gone in"))
        }
        phone.show(input("Message", 300, "Yes", isOpen = true))
        assertFalse("it stood there before", tools.call(command("phone_type", """{"text":"Yes"}""")).error)
        assertFalse(phone.wasEntered)
    }

    @Test
    fun `presses Enter only in the field it has written into, or the one in its place`() = test { tools ->
        phone.show(input("Name", 300, isOpen = true), input("Amount", 500))
        phone.doing = { it.show(input("Name", 300, "Leo"), input("Amount", 500, isOpen = true)) }
        val reply = tools.call(command("phone_type", """{"text":"Leo","enter":true}"""))
        assertTrue(reply.text, reply.error && reply.text.contains("Enter was not pressed"))
        assertFalse(phone.wasEntered)

        phone.show(input("Find", 300, isOpen = true))
        phone.doing = { it.show(input("Search", 100, "Leo", isOpen = true)) }
        assertFalse(tools.call(command("phone_type", """{"text":"Leo","enter":true}""")).error)
        assertEquals("Search", phone.enteredIn)
    }

    @Test
    fun `waits for a text to come, and to go`() = test { tools ->
        phone.show(text("Loading", 300))
        phone.onRead = { if (it == 4) phone.show(text("Your order", 300)) }
        assertTrue(tools.call(command("phone_wait", """{"text":"your ORDER"}""")).text.startsWith("App:"))
        assertTrue(tools.call(command("phone_wait", """{"text":"Loading","gone":true}""")).text.startsWith("App:"))
        val reply = tools.call(command("phone_wait", """{"text":"Delivered","seconds":2}"""))
        assertTrue(!reply.error && reply.text.startsWith("Waited 2 seconds"))
    }

    @Test
    fun `finds an app by its name`() {
        fun names(name: String) = choose(phone.apps(), name).map { it.name }
        assertEquals(listOf("Máy ảnh"), names("may anh"))
        assertEquals(listOf("Google"), names("google"))
        assertEquals(listOf("Google Maps"), names("maps"))
        assertEquals(listOf("Điện thoại"), names("dien thoai"))
        assertEquals(listOf("Google", "Google Maps"), names("goo"))
        assertTrue(names("Zalo").isEmpty())
    }

    @Test
    fun `opens apps and links, and nothing else`() = test { tools ->
        phone.show(text("Home", 300))
        assertTrue(tools.call(command("phone_open", """{"app":"google maps"}""")).text.startsWith("App: Google Maps"))
        assertFalse(tools.call(command("phone_open", """{"url":"https://example.com"}""")).error)
        assertTrue(tools.call(command("phone_open", """{"url":"tel:112"}""")).error)
        assertTrue(tools.call(command("phone_open", """{"app":"Zalo"}""")).text.contains("Google Maps"))
        assertEquals(2, phone.opened.size)
    }

    @Test
    fun `closes an app by swiping its card away, again if that is lost`() = test { tools ->
        phone.app = App("Google Maps", "id.google maps")
        phone.show(text("Map", 300))
        val card = Node(Box(100, 400, 980, 1900), "FrameLayout", description = "Google Maps", flags = setOf(Flag.CLICKABLE), ref = "card")
        phone.doing = { if (it.pressed.lastOrNull() == Button.RECENTS && it.touches.size < 2) it.show(card) else it.show(text("Home", 300)) }
        val reply = tools.call(command("phone_close", """{"app":"Google Maps"}"""))
        assertTrue(reply.text, reply.text.startsWith("Closed."))
        assertEquals(2, phone.touches.size)
        assertTrue(phone.touches.all { it.single().from == Point(540f, 1150f) && it.single().to.y < 100 })
        assertEquals(listOf(Button.RECENTS, Button.HOME), phone.pressed)
    }

    @Test
    fun `reads and writes the clipboard, and sends a picture with its text`() = test { tools ->
        assertEquals("There is no text in the clipboard.", tools.call(command("phone_clipboard")).text)
        tools.call(command("phone_clipboard", """{"text":"abc"}"""))
        assertTrue(tools.call(command("phone_clipboard")).text.endsWith("\nabc"))
        phone.show(text("Map", 300))
        val shot = tools.call(command("phone_screenshot"))
        assertTrue(shot.image != null && shot.text.contains("Map"))
        assertTrue(tools.call(command("phone_dance")).error)
    }
}
