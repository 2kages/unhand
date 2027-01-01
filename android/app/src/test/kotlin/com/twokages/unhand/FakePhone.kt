package com.twokages.unhand

import com.twokages.unhand.Flag.CLICKABLE

/** A phone of 1080 x 2400 whose screen is a list of windows. [doing] says what a touch or a button changes. */
class FakePhone(var windows: List<Window> = emptyList()) : Phone {
    var app = App("Settings", "com.android.settings")
    val touches = mutableListOf<List<Stroke>>()
    val pressed = mutableListOf<Button>()
    val opened = mutableListOf<Pair<App?, String?>>()
    var written: String? = null
    /** The fields that [written] and Enter went to. */
    var writtenIn: Any? = null
    var enteredIn: Any? = null
    val wasEntered get() = enteredIn != null
    var steps = 0
    var clipboard: String? = null
    var doing: (FakePhone) -> Unit = {}
    var reads = 0
    var onRead: (Int) -> Unit = {}

    fun show(vararg nodes: Node) { windows = listOf(window(*nodes)) }

    override suspend fun read(): Screen {
        onRead(++reads)
        return Screen.of(app.name, app.id, 1080, 2400, windows)
    }

    override suspend fun picture() = byteArrayOf(1, 2, 3)
    override suspend fun touch(vararg strokes: Stroke) { touches += strokes.toList(); doing(this) }
    override suspend fun drag(vararg strokes: Stroke) = touch(*strokes)
    override fun press(button: Button) { pressed += button; doing(this) }
    override fun volume(louder: Boolean) { steps += if (louder) 1 else -1 }
    override fun apps() = listOf("Máy ảnh", "Ảnh", "Google", "Google Maps", "Điện thoại", "Settings").map { App(it, "id.${plain(it)}") }
    override fun isSelf(app: App) = false
    override fun open(app: App?, url: String?) { opened += app to url; app?.let { this.app = it }; doing(this) }
    override fun write(field: Item, text: String) { written = text; writtenIn = field.ref; doing(this) }
    override fun enter(field: Item) { enteredIn = field.ref }
    override suspend fun copied() = clipboard
    override fun copy(text: String) { clipboard = text }
    override fun openVoice() = Unit
    override fun isInCall() = false
}

val FULL = Box(0, 0, 1080, 2400)

fun window(vararg nodes: Node, kind: Window.Kind = Window.Kind.APP, box: Box = FULL) = Window(kind, box, Node(box, children = nodes.toList()))

fun button(text: String, top: Int, ref: Any? = text, vararg children: Node) =
    Node(Box(0, top, 1080, top + 100), "Button", text, flags = setOf(CLICKABLE), ref = ref, children = children.toList())

fun text(text: String, top: Int) = Node(Box(0, top, 1080, top + 50), "TextView", text, ref = text)

fun field(text: String, top: Int, vararg flags: Flag) =
    Node(Box(0, top, 1080, top + 100), "EditText", text, hint = "Search", flags = setOf(Flag.EDITABLE, CLICKABLE, *flags), ref = "field")

/** A field of a form, with its hint as the name. */
fun input(hint: String, top: Int, text: String = "", isOpen: Boolean = false, ref: Any = hint) =
    Node(Box(0, top, 1080, top + 100), "EditText", text, hint = hint, flags = setOfNotNull(Flag.EDITABLE, CLICKABLE, Flag.FOCUSED.takeIf { isOpen }), ref = ref)
