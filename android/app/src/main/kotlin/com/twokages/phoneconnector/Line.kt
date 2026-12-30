package com.twokages.phoneconnector

import java.util.Base64
import java.util.concurrent.TimeUnit
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.onTimeout
import kotlinx.coroutines.selects.select
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONException
import org.json.JSONObject

private val PING = 25.seconds
private val PONG = 10.seconds
private val LONGEST_PAUSE = 60.seconds

/** Tells the relay that the owner switched this off, and that it need not wait for the phone to come back. */
private const val OFF = 4001

/** How many commands are remembered, so that none is done twice. */
private const val REMEMBERED = 16

/**
 * The line to the relay, where AIs call. The phone holds it open, so it needs no address of its own and works on any
 * network. `docs/protocol.md` has the rules.
 *
 * [run] does one command, [record] hears of each that is done: how it went, when it began, and how many milliseconds it took.
 */
@OptIn(ExperimentalCoroutinesApi::class) // onTimeout
class Line(
    account: Account,
    private val run: suspend (Command) -> Reply,
    private val record: (Command, Reply, Long, Long) -> Unit,
) {
    sealed interface Status {
        data object Off : Status
        data object Connecting : Status
        data object Ready : Status

        /** It is tried again before long. */
        data class Lost(val why: String) : Status
    }

    private val _status = MutableStateFlow<Status>(Status.Off)
    val status: StateFlow<Status> = _status

    /** The client whose command is being done, or was the last one, and when that ended (0: right now). */
    data class Work(val client: String, val ended: Long)

    private val _work = MutableStateFlow<Work?>(null)
    val work: StateFlow<Work?> = _work

    /**
     * How often an AI has connected to the address since the app started. Not to rely on: only a relay that knows of it says
     * so, and only to a phone that is connected at that moment.
     */
    private val _hellos = MutableStateFlow(0)
    val hellos: StateFlow<Int> = _hellos

    private val account = MutableStateFlow(account)
    private val open = MutableStateFlow(false)
    private val kick = Channel<Unit>(Channel.CONFLATED)
    private val todo = Channel<Command>(Channel.UNLIMITED)
    private val done = Channel<Pair<String, String>>(Channel.UNLIMITED)
    private val http = OkHttpClient.Builder().callTimeout(15, TimeUnit.SECONDS).build()

    fun start(scope: CoroutineScope) {
        scope.launch { work() }
        scope.launch { talk() }
    }

    /** Lets AIs call in, or not: then they hear so at once, and what they have asked for stops. */
    fun letIn(isOpen: Boolean) {
        open.value = isOpen
        if (!isOpen) kick.trySend(Unit)
    }

    /** Another key: the address before it ends to work. */
    fun change(to: Account) {
        account.value = to
        kick.trySend(Unit)
    }

    /** The phone woke up or is on another network: look at once whether the line still holds. */
    fun moved() {
        kick.trySend(Unit)
    }

    /** A command of the owner's own, without an id. It waits for its turn and stands in the history like the others. */
    fun add(command: Command) {
        todo.trySend(command)
    }

    /** One command after the other: the phone has one screen. */
    private suspend fun work() {
        for (command in todo) {
            _work.value = Work(command.from.client, 0)
            val at = System.currentTimeMillis()
            val reply = if (at > command.end) Reply.failed("not run, because it had to wait too long.") else unlessStopped { run(command) }
            val took = System.currentTimeMillis() - at
            val answer = JSONObject()
                .put("id", command.id).put("text", reply.text).put("error", reply.error)
                .put("image", reply.image?.let(Base64.getEncoder()::encodeToString) ?: JSONObject.NULL)
            if (command.id.isNotEmpty()) done.trySend(command.id to answer.toString())
            record(command, reply, at, took)
            _work.value = Work(command.from.client, System.currentTimeMillis())
        }
    }

    private suspend fun unlessStopped(act: suspend () -> Reply): Reply = coroutineScope {
        val reply = async { act() }
        val stopped = async { open.first { !it } }
        select {
            stopped.onAwait { Reply.failed("stopped, because the user has just turned off \"MCP on\" or \"Allow control\".") }
            reply.onAwait { it }
        }.also { coroutineContext.cancelChildren() }
    }

    private suspend fun talk() {
        val taken = Taken()
        var pause = 1.seconds
        while (true) {
            if (!open.value) {
                _status.value = Status.Off
                open.first { it }
            }
            _status.value = Status.Connecting
            val start = System.nanoTime()
            val used = account.value
            try {
                listen(used, taken)
            } catch (lost: Lost) {
                if (!open.value || account.value != used) continue
                _status.value = Status.Lost(lost.message!!)
            }
            if ((System.nanoTime() - start) / 1_000_000 > 1.minutes.inWholeMilliseconds) pause = 1.seconds
            select {
                onTimeout(pause) { pause = minOf(pause * 2, LONGEST_PAUSE) }
                kick.onReceive { pause = 1.seconds }
            }
        }
    }

    /** Until the connection breaks. */
    private suspend fun listen(account: Account, taken: Taken): Nothing {
        val news = Channel<News>(Channel.UNLIMITED)
        val socket = http.newWebSocket(request(account), Ear(news))
        try {
            var isReady = false
            var isAsked = false // whether a pong is on its way
            var deadline = Long.MAX_VALUE
            fun patience(time: Duration) { deadline = System.nanoTime() / 1_000_000 + time.inWholeMilliseconds }
            while (true) {
                select {
                    news.onReceive {
                        when (it) {
                            is News.Gone -> throw Lost(it.why)
                            News.Opened -> { isReady = true; _status.value = Status.Ready }
                            is News.Said -> if (it.text != "pong") take(it.text, taken)?.let(socket::send)
                        }
                        isAsked = false
                        patience(PING)
                    }
                    done.onReceive { (id, answer) ->
                        if (id in taken) taken[id] = answer
                        if (isReady) socket.send(answer)
                    }
                    if (isReady) kick.onReceive {
                        if (!open.value) {
                            socket.close(OFF, "off")
                            throw Lost("off")
                        }
                        if (this@Line.account.value != account) throw Lost("another address")
                        socket.send("ping")
                        isAsked = true
                        patience(PONG / 2)
                    }
                    onTimeout((deadline - System.nanoTime() / 1_000_000).milliseconds) {
                        if (isAsked) throw Lost("no answer")
                        socket.send("ping")
                        isAsked = true
                        patience(PONG)
                    }
                }
            }
        } finally {
            if (open.value) socket.cancel()
        }
    }

    /** Passes a command on. For one that is finished already: its answer. A hello is only counted. */
    private fun take(message: String, taken: Taken): String? {
        val command = try {
            val said = JSONObject(message)
            if (said.has("hello")) {
                _hellos.value++
                return null
            }
            read(said)
        } catch (_: JSONException) {
            return null // not ours
        }
        if (command.id in taken) return taken[command.id]
        taken[command.id] = null
        todo.trySend(command)
        return null
    }

    private fun read(message: JSONObject): Command {
        val from = message.optJSONObject("from") ?: JSONObject()
        val client = from.optString("client", "AI")
        return Command(
            message.getString("id"), message.getString("tool"), message.optJSONObject("args") ?: JSONObject(),
            Caller(client, from.optString("session", client), from.optBoolean("lasting")),
            System.currentTimeMillis() + message.optLong("left"),
        )
    }

    private fun request(account: Account) = Request.Builder()
        .url("${account.relay}/phone/${account.id}")
        .header("Authorization", "Bearer ${account.secret}")
        .header("X-Address-Key", sha256(account.key))
        .header("X-Platform", "android")
        .header("X-Hello", "1") // tell this phone when an AI connects
        .build()
}

/** Commands taken lately, with the answer once there is one: the relay asks again after a break in the connection. */
private class Taken : LinkedHashMap<String, String?>() {
    override fun removeEldestEntry(eldest: Map.Entry<String, String?>) = size > REMEMBERED
}

private class Lost(why: String) : Exception(why)

private sealed interface News {
    data object Opened : News
    class Said(val text: String) : News
    class Gone(val why: String) : News
}

private class Ear(private val news: Channel<News>) : WebSocketListener() {
    override fun onOpen(webSocket: WebSocket, response: Response) = tell(News.Opened)
    override fun onMessage(webSocket: WebSocket, text: String) = tell(News.Said(text))
    override fun onClosing(webSocket: WebSocket, code: Int, reason: String) = tell(News.Gone("closed ($code)"))
    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) =
        tell(News.Gone(response?.let { "HTTP ${it.code}" } ?: t.message ?: t.javaClass.simpleName))

    private fun tell(what: News) { news.trySend(what) }
}
