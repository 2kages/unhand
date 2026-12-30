package com.twokages.phoneconnector

import android.app.Application
import android.content.Context
import android.content.IntentFilter
import android.content.Intent
import android.content.BroadcastReceiver
import android.net.ConnectivityManager
import android.net.Network
import android.widget.Toast
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONException
import org.json.JSONObject

class Main : Application() {
    lateinit var connector: Connector
        private set

    override fun onCreate() {
        super.onCreate()
        connector = Connector(this)
    }
}

val Context.connector get() = (applicationContext as Main).connector

/** Ties everything together: what the owner allows, the service that reads and touches the screen, and the line to the relay. */
class Connector(private val context: Context) {
    private val settings = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
    private val secrets = Secrets(context.getSharedPreferences("secrets", Context.MODE_PRIVATE), BuildConfig.RELAY)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    val history = History(File(context.filesDir, "history"))

    private val _account = MutableStateFlow(secrets.load())
    val account: StateFlow<Account> = _account

    /** The switch "Allow control". Off: nobody can read or touch anything. */
    private val _isAllowed = MutableStateFlow(settings.getBoolean("allowed", true))
    val isAllowed: StateFlow<Boolean> = _isAllowed

    /** The switch "MCP on". Off: AIs can't call in. */
    private val _isOpen = MutableStateFlow(settings.getBoolean("open", true))
    val isOpen: StateFlow<Boolean> = _isOpen

    /** The accessibility service, while Android runs it. */
    val service = MutableStateFlow<ControlService?>(null)

    private val _isOnline = MutableStateFlow(false)
    val isOnline: StateFlow<Boolean> = _isOnline

    /** Goes up with every call that is done. */
    private val _calls = MutableStateFlow(0)
    val calls: StateFlow<Int> = _calls
    private val deletions = MutableStateFlow(0)

    /** The history, the latest first, kept up to date while it is shown. Null before it is read. */
    val conversations: StateFlow<List<Conversation>?> =
        combine(_calls, deletions) { _, _ -> history.all() }.flowOn(Dispatchers.IO).stateIn(scope, SharingStarted.WhileSubscribed(), null)

    @Volatile private var tools: Pair<ControlService, Tools>? = null
    val line = Line(_account.value, ::run, ::record)

    init {
        line.start(scope)
        scope.launch {
            combine(service, isAllowed, isOpen) { service, allowed, open -> service != null && allowed && open }
                .distinctUntilChanged().collect(line::letIn)
        }
        context.getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                _isOnline.value = true
                line.moved()
            }

            override fun onLost(network: Network) { _isOnline.value = false }
        })
        // Android lets the line break while the phone sleeps.
        context.registerReceiver(object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = line.moved()
        }, IntentFilter(Intent.ACTION_SCREEN_ON))
    }

    fun allow(isAllowed: Boolean) {
        settings.edit().putBoolean("allowed", isAllowed).apply()
        _isAllowed.value = isAllowed
    }

    fun open(isOpen: Boolean) {
        settings.edit().putBoolean("open", isOpen).apply()
        _isOpen.value = isOpen
    }

    /** A conversation of the history, or all of them. */
    fun forget(id: String?) {
        if (id == null) history.deleteAll() else history.delete(id)
        deletions.update { it + 1 }
    }

    /** The address before it ends to work. */
    fun changeAddress() {
        val new = _account.value.withNewAddress()
        secrets.save(new)
        _account.value = new
        line.change(new)
    }

    private suspend fun run(command: Command): Reply {
        val service = service.value ?: return context.getString(R.string.common_app).let {
            Reply.failed("the accessibility service of $it is off. Ask the user to open $it and turn it on.")
        }
        val (_, tools) = tools?.takeIf { it.first == service } ?: (service to Tools(AndroidPhone(service))).also { tools = it }
        service.barShown()
        return tools.call(command)
    }

    private fun record(command: Command, reply: Reply, at: Long, milliseconds: Long) {
        try {
            history.add(command, reply, at, milliseconds)
        } catch (_: IOException) {
            // The phone is full. That is no reason to stop.
        }
        _calls.update { it + 1 }
        if (command.tool == TALK) say(if (reply.error) R.string.talk_failed else R.string.talk_listening)
    }

    /** The owner wants to talk with an AI: switches everything on, and has ChatGPT listen in the background. */
    fun talk() {
        when {
            service.value == null -> say(R.string.talk_needAccess)
            context.packageManager.getLaunchIntentForPackage(CHATGPT) == null -> say(R.string.talk_missing)
            else -> {
                allow(true)
                open(true)
                line.letIn(true)
                val from = Caller(context.getString(R.string.common_app), TALK, lasting = false)
                line.add(Command("", TALK, JSONObject(), from, System.currentTimeMillis() + 60_000))
            }
        }
    }

    private fun say(text: Int) {
        scope.launch(Dispatchers.Main) { Toast.makeText(context, text, Toast.LENGTH_LONG).show() }
    }

    /** Has the button called [name] pressed as an AI would do it, by the address. The answer: why it failed. */
    suspend fun press(name: String): String? = withContext(Dispatchers.IO) {
        val args = JSONObject().put("action", "tap").put("text", name).put("why", context.getString(R.string.test_why))
        val call = JSONObject().put("jsonrpc", "2.0").put("id", 1).put("method", "tools/call")
            .put("params", JSONObject().put("name", "phone_touch").put("arguments", args))
        val request = Request.Builder().url(_account.value.address)
            .header("Accept", "application/json, text/event-stream")
            .header("User-Agent", context.getString(R.string.common_app)) // the name in the history
            .post(call.toString().toRequestBody("application/json".toMediaType())).build()
        try {
            val http = OkHttpClient.Builder().readTimeout(30, TimeUnit.SECONDS).build()
            http.newCall(request).execute().use { answer ->
                if (!answer.isSuccessful) return@withContext "HTTP ${answer.code}"
                val result = JSONObject(answer.body!!.string()).getJSONObject("result")
                if (!result.optBoolean("isError")) return@withContext null
                // Written for an AI, with the screen in the lines after the first.
                val text = (result.getJSONArray("content")[0] as JSONObject).getString("text")
                text.lineSequence().first().removePrefix("ERROR: ").replaceFirstChar(Char::uppercase)
            }
        } catch (e: IOException) {
            e.message ?: e.javaClass.simpleName
        } catch (_: JSONException) {
            context.getString(R.string.test_oddAnswer)
        }
    }

    /** The owner went to Android's settings to turn the service on. When it starts, it brings the app back. */
    @Volatile var isAwaited = false

    /** Which page of the setup the owner has got to. [Stage.DONE]: it is finished. */
    var setup: Stage
        get() = Stage.entries.find { it.name == settings.getString("setup", null) } ?: Stage.WELCOME
        set(stage) = settings.edit().putString("setup", stage.name).apply()

    /** The AI that the owner has chosen. */
    var ai: Ai
        get() = Ai.entries.find { it.name == settings.getString("ai", null) } ?: Ai.CHATGPT
        set(ai) = settings.edit().putString("ai", ai.name).apply()
}

const val CHATGPT = "com.openai.chatgpt"
