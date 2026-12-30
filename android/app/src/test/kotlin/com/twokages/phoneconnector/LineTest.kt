package com.twokages.phoneconnector

import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The line against a relay that is only pretended. */
class LineTest {
    private val relay = MockWebServer()
    private val scope = CoroutineScope(Dispatchers.Default)
    private val sockets = LinkedBlockingQueue<WebSocket>()
    private val heard = LinkedBlockingQueue<String>()
    private val closed = LinkedBlockingQueue<Int>()
    private val runs = AtomicInteger()
    private var act: suspend (Command) -> Reply = { Reply("did ${it.tool} ${it.args}") }
    private val account by lazy { Account(relay.url("/").toString().trimEnd('/')) }
    private val line by lazy {
        Line(account, { runs.incrementAndGet(); act(it) }, { _, _, _, _ -> }).apply {
            start(scope)
            letIn(true)
        }
    }

    private fun expectPhone() = relay.enqueue(MockResponse().withWebSocketUpgrade(object : WebSocketListener() {
        override fun onOpen(webSocket: WebSocket, response: Response) { sockets.add(webSocket) }
        override fun onMessage(webSocket: WebSocket, text: String) { heard.add(text) }
        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { closed.add(code); webSocket.close(code, null) }
    }))

    private fun <T> LinkedBlockingQueue<T>.next(): T = poll(5, TimeUnit.SECONDS) ?: throw AssertionError("nothing came")
    private fun request(): RecordedRequest = relay.takeRequest(5, TimeUnit.SECONDS) ?: throw AssertionError("the phone did not call")
    private fun command(id: String, tool: String = "phone_read", left: Long = 50_000) =
        """{"id":"$id","tool":"$tool","args":{"el":3},"from":{"client":"ChatGPT","session":"v1/abc","lasting":true},"left":$left}"""

    @After
    fun end() {
        scope.cancel()
        relay.shutdown()
    }

    @Test
    fun `says who it is, does what it is told and answers`() {
        expectPhone()
        line
        val request = request()
        assertEquals("/phone/${account.id}", request.path)
        assertEquals("Bearer ${account.secret}", request.getHeader("Authorization"))
        assertEquals(sha256(account.key), request.getHeader("X-Address-Key"))
        assertEquals("android", request.getHeader("X-Platform"))
        val socket = sockets.next()
        for (id in listOf("a", "b")) socket.send(command(id))
        for (id in listOf("a", "b")) {
            val answer = JSONObject(heard.next())
            assertEquals(id, answer.getString("id"))
            assertEquals("""did phone_read {"el":3}""", answer.getString("text"))
            assertTrue(!answer.getBoolean("error") && answer.isNull("image"))
        }
    }

    @Test
    fun `hears when an AI connects, and has nothing to answer`() {
        expectPhone()
        line
        assertEquals("1", request().getHeader("X-Hello"))
        val socket = sockets.next()
        socket.send("""{"hello":{"client":"Claude"}}""")
        socket.send(command("a"))
        heard.next() // the answer to the command, so the hello before it was read
        assertEquals(1, line.hellos.value)
        assertEquals(1, runs.get())
        assertTrue(heard.isEmpty())
    }

    @Test
    fun `does nothing twice when the relay asks again after a break`() {
        expectPhone()
        expectPhone()
        val go = CompletableDeferred<Unit>()
        act = { go.await(); Reply("done") }
        line
        val first = sockets.next()
        first.send(command("a"))
        while (runs.get() == 0) Thread.sleep(5)
        first.close(1011, "broken")
        val second = sockets.next()
        second.send(command("a")) // still being done
        go.complete(Unit)
        assertEquals("done", JSONObject(heard.next()).getString("text"))
        second.send(command("a")) // done
        assertEquals("done", JSONObject(heard.next()).getString("text"))
        assertEquals(1, runs.get())
    }

    @Test
    fun `leaves what came too late`() {
        expectPhone()
        line
        sockets.next().send(command("a", left = -1))
        assertTrue(JSONObject(heard.next()).getString("text").contains("had to wait too long"))
        assertEquals(0, runs.get())
    }

    @Test
    fun `stops at once when it is switched off, and calls again when it is on`() {
        expectPhone()
        expectPhone()
        var wasStopped = false
        act = { try { awaitCancellation() } finally { wasStopped = true } }
        line
        sockets.next().send(command("a"))
        while (runs.get() == 0) Thread.sleep(5)
        line.letIn(false)
        assertEquals(4001, closed.next())
        while (line.work.value?.ended == 0L) Thread.sleep(5)
        assertTrue(wasStopped)
        assertNull(sockets.poll(1500, TimeUnit.MILLISECONDS))
        assertEquals(Line.Status.Off, line.status.value)
        line.letIn(true)
        sockets.next()
    }

    @Test
    fun `calls again at once with a new address`() {
        expectPhone()
        expectPhone()
        line
        request()
        sockets.next()
        val new = account.withNewAddress()
        line.change(new)
        assertEquals(sha256(new.key), request().getHeader("X-Address-Key"))
    }

    @Test
    fun `asks whether the line holds when the phone wakes up`() {
        expectPhone()
        expectPhone()
        line
        val socket = sockets.next()
        while (line.status.value != Line.Status.Ready) Thread.sleep(5)
        line.moved()
        assertEquals("ping", heard.next())
        socket.send("pong")
        Thread.sleep(300) // until it is there
        line.moved()
        assertEquals("ping", heard.next())
        sockets.poll(8, TimeUnit.SECONDS) ?: throw AssertionError("a dead line was kept") // no pong this time
    }

    @Test
    fun `makes an address as the relay wants it`() {
        assertTrue(Regex("https://relay.example.com/mcp/[a-z0-9]{52}").matches(Account("https://relay.example.com").address))
    }
}
