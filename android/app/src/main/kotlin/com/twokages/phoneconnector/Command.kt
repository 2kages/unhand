package com.twokages.phoneconnector

import org.json.JSONObject

/** What an AI asks for. */
class Command(
    val id: String,
    val tool: String,
    val args: JSONObject,
    val from: Caller,
    /** When the AI gives up on it, by the clock on the wall. */
    val end: Long,
)

/** Who calls, as the relay sees it. */
data class Caller(
    val client: String,
    /** Which conversation, or only which connection. */
    val session: String,
    /** Whether [session] names the conversation itself and stays the same for days. */
    val lasting: Boolean,
)

class Reply(
    /** Written for the AI. */
    val text: String,
    /** A JPEG. */
    val image: ByteArray? = null,
    val error: Boolean = false,
    /** What was touched, for the owner's history. */
    val on: String? = null,
) {
    companion object {
        fun failed(why: String, on: String? = null) = Reply("ERROR: $why", error = true, on = on)
    }
}

/** Why a tool did not do what it was asked for, in words the AI can pass on to the owner. */
class Failure(why: String) : Exception(why)
