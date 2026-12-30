package com.twokages.phoneconnector

/** An app that can be opened. */
data class App(val name: String, val id: String)

data class Point(val x: Float, val y: Float)

/** One way of one finger, straight and even. [start]: milliseconds after the touch began. */
data class Stroke(val from: Point, val to: Point, val milliseconds: Long, val start: Long = 0)

enum class Button { BACK, HOME, RECENTS, NOTIFICATIONS, CONTROL_CENTER, LOCK }

/** The phone as the tools see it. Whatever can't be done throws a [Failure]. */
interface Phone {
    suspend fun read(): Screen

    /** A JPEG, as large as [Screen.told] says. */
    suspend fun picture(): ByteArray

    /** All at once: each stroke is another finger, or the same one later on. */
    suspend fun touch(vararg strokes: Stroke)

    /** One finger, one stroke after the other, without being lifted. */
    suspend fun drag(vararg strokes: Stroke)

    fun press(button: Button)
    fun volume(louder: Boolean)
    fun apps(): List<App>

    /** Whether this is the app that lets the AI in. */
    fun isSelf(app: App): Boolean

    /** Brings an app to the front, with a link for it if given. A link alone goes to the browser. */
    fun open(app: App?, url: String?)

    /** Replaces the text of a field that was just read. */
    fun write(field: Item, text: String)

    /** Presses the key that the keyboard shows for this field: Enter, Search, Send, … */
    fun enter(field: Item)

    /** The text that was copied last. */
    suspend fun copied(): String?
    fun copy(text: String)

    /** Opens ChatGPT in its voice mode. */
    fun openVoice()

    /** Whether some app has a voice call or a voice chat open. */
    fun isInCall(): Boolean
}
