package com.twokages.phoneconnector

import java.io.File
import org.json.JSONException
import org.json.JSONObject

/** Calls that don't name their conversation belong to a new one after such a pause. */
private const val PAUSE = 30 * 60_000L

/** The room for pictures. Beyond it the oldest go; what was done stays. */
private const val ROOM = 500L shl 20

private const val CALLS = "calls.jsonl"

/**
 * What every conversation did on the phone, for its owner to look up later. It is kept on the phone and nowhere else: one
 * folder per conversation, `<start>-<hash>`, with a line for every call in `calls.jsonl` and the pictures they name.
 */
class History(private val place: File, private val room: Long = ROOM) {
    @Synchronized
    fun add(command: Command, reply: Reply, at: Long, milliseconds: Long) {
        val folder = conversation(command.from, at)
        val picture = reply.image?.let { File(folder, "$at.jpg").apply { writeBytes(it) }.name }
        val call = JSONObject()
            .put("at", at).put("client", command.from.client).put("tool", command.tool).put("args", command.args)
            .put("on", reply.on).put("ms", milliseconds).put("error", reply.error).put("text", reply.text).put("picture", picture)
        File(folder, CALLS).appendText("$call\n")
        if (picture != null) makeRoom()
    }

    private fun conversation(from: Caller, at: Long): File {
        val hash = sha256(from.session).take(12)
        val last = listed(place).lastOrNull { it.name.endsWith(hash) }
        if (last != null && (from.lasting || at - File(last, CALLS).lastModified() < PAUSE)) return last
        return File(place, "$at-$hash").apply { mkdirs() }
    }

    private fun makeRoom() {
        var left = room
        for (picture in listed(place).reversed().flatMap { listed(it).reversed() }.filter { it.extension == "jpg" }) {
            left -= picture.length()
            if (left < 0) picture.delete()
        }
    }

    /** The latest first. */
    fun all(): List<Conversation> = listed(place).reversed().mapNotNull { folder ->
        val calls = folder.calls()
        calls.firstOrNull()?.let { first ->
            // What the AI said it was up to, or else the first thing it did.
            val opening = calls.take(5)
            val title = opening.find { it.why != null } ?: opening.find { !it.isLook } ?: first
            Conversation(folder.name, first.client, first.at, title, calls.size, calls.count { it.isFailed })
        }
    }

    /**
     * The latest three calls of the AI that called last, if it was after [since], the latest at the end. [own]: the client
     * that the app's own calls name, which don't count.
     */
    fun latest(since: Long, own: String): List<Call> = listed(place)
        .map { folder -> folder.calls().filter { it.at >= since && it.client != own } }
        .filter { it.isNotEmpty() }.maxByOrNull { it.last().at }.orEmpty().takeLast(3)

    /** What was done in it, in this order. */
    fun calls(id: String): List<Call> = File(place, id).calls()

    fun file(id: String) = File(File(place, id), CALLS)

    /** If it is still going on, what comes next is written to a new folder. */
    @Synchronized
    fun delete(id: String) {
        File(place, id).deleteRecursively()
    }

    @Synchronized
    fun deleteAll() {
        listed(place).forEach { it.deleteRecursively() }
    }

    private fun File.calls() = File(this, CALLS).takeIf { it.exists() }?.readLines().orEmpty().mapNotNull {
        try {
            Call(JSONObject(it), this)
        } catch (_: JSONException) {
            null // cut off, as when the battery went flat
        }
    }
}

/** What is in a folder, the oldest first: every name begins with a time. */
private fun listed(folder: File): List<File> = folder.listFiles().orEmpty().sortedBy { it.name }

class Conversation(val id: String, val client: String, val start: Long, val title: Call, val calls: Int, val failed: Int)

class Call(line: JSONObject, folder: File) {
    val at = line.getLong("at")
    val client: String = line.getString("client")
    val tool: String = line.getString("tool")
    val args: JSONObject = line.getJSONObject("args")

    /** What the AI wanted with it. */
    val why = args.optString("why").ifEmpty { null }

    /** What was touched. */
    val on = line.optString("on").ifEmpty { null }
    val milliseconds = line.getLong("ms")
    val isFailed = line.getBoolean("error")
    val answer: String = line.getString("text")

    /** It may be gone: the oldest make room for new ones. */
    val picture = line.optString("picture").ifEmpty { null }?.let { File(folder, it) }
    val isLook get() = tool in setOf("phone_read", "phone_screenshot", "phone_apps")

    /** What the AI sent, a line for each value. */
    val sent get() = args.keys().asSequence().filter { it != "why" }.sorted().joinToString("\n") { "$it: ${args[it]}" }
}
