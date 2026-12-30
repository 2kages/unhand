package com.twokages.phoneconnector

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityService.ScreenshotResult
import android.accessibilityservice.GestureDescription
import android.accessibilityservice.GestureDescription.StrokeDescription
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Path
import android.graphics.Rect
import android.media.AudioManager
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.Display
import android.view.WindowInsets
import android.view.WindowManager
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction
import android.view.accessibility.AccessibilityWindowInfo
import java.io.ByteArrayOutputStream
import kotlin.coroutines.resume
import kotlin.math.roundToInt
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull

/** More than this on one screen is a mistake of the app, or of ours. */
private const val MOST_NODES = 3000
private const val DEEPEST = 100

private const val VOICE = "https://chatgpt.com/voice"

/** The phone through its accessibility service. */
class AndroidPhone(private val service: ControlService) : Phone {
    private val windowManager = service.getSystemService(WindowManager::class.java)
    private val packages = service.packageManager
    private val clipboard = service.getSystemService(ClipboardManager::class.java)
    private val audio = service.getSystemService(AudioManager::class.java)

    private fun needUnlocked() {
        val isOn = service.getSystemService(PowerManager::class.java).isInteractive
        if (!isOn || service.getSystemService(KeyguardManager::class.java).isKeyguardLocked) {
            throw Failure("the phone is locked or its screen is off. Ask the user to unlock it, then try again.")
        }
    }

    // Screen

    override suspend fun read(): Screen {
        needUnlocked()
        service.forgetViews()
        val metrics = windowManager.maximumWindowMetrics
        val (width, height) = metrics.bounds.run { width() to height() }
        val bars = metrics.windowInsets.getInsetsIgnoringVisibility(WindowInsets.Type.systemBars())
        val shown = service.windows.filter {
            it.type != AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY &&
                // The status bar and the navigation bar
                !(it.type == AccessibilityWindowInfo.TYPE_SYSTEM && it.box().run { bottom <= bars.top || top >= height - bars.bottom })
        }
        val reader = Reader()
        val apps = shown.filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION }
        val front = apps.find { it.isActive } ?: apps.firstOrNull() ?: shown.firstOrNull()
        var id = ""
        val windows = shown.map {
            val kind = when (it.type) {
                AccessibilityWindowInfo.TYPE_INPUT_METHOD -> Window.Kind.KEYBOARD
                AccessibilityWindowInfo.TYPE_APPLICATION -> Window.Kind.APP
                else -> Window.Kind.SYSTEM
            }
            val root = if (kind == Window.Kind.KEYBOARD) null else it.contents()
            if (it == front) id = root?.packageName?.toString().orEmpty()
            Window(kind, it.box(), root?.let { reader.node(it, 0) })
        }
        return Screen.of(name(id) ?: front?.title?.toString() ?: id, id, width, height, windows, reader.isComplete)
    }

    private fun AccessibilityWindowInfo.box() = Rect().also(::getBoundsInScreen).box()

    /** With everything in it at once where Android can do that: asking for each view alone takes long. */
    private fun AccessibilityWindowInfo.contents(): AccessibilityNodeInfo? =
        if (Build.VERSION.SDK_INT >= 33) getRoot(AccessibilityNodeInfo.FLAG_PREFETCH_DESCENDANTS_HYBRID) else root

    private fun name(id: String) = try {
        packages.getApplicationLabel(packages.getApplicationInfo(id, 0)).toString()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    override suspend fun picture(): ByteArray {
        needUnlocked()
        var tries = 0
        while (true) {
            when (val shot = service.withoutBar { shoot() } ?: throw Failure("taking a screenshot took too long.")) {
                is ScreenshotResult -> return shot.jpeg()
                // Android allows only so many a second.
                AccessibilityService.ERROR_TAKE_SCREENSHOT_INTERVAL_TIME_SHORT if tries++ < 5 -> delay(350.milliseconds)
                else -> throw Failure("Android refused to take a screenshot (error $shot).")
            }
        }
    }

    /** The picture, or the number of an error, or null. */
    private suspend fun shoot(): Any? = withTimeoutOrNull(8.seconds) {
        suspendCancellableCoroutine { done ->
            service.takeScreenshot(Display.DEFAULT_DISPLAY, service.mainExecutor, object : AccessibilityService.TakeScreenshotCallback {
                override fun onSuccess(screenshot: ScreenshotResult) = done.resume(screenshot)
                override fun onFailure(errorCode: Int) = done.resume(errorCode)
            })
        }
    }

    private fun ScreenshotResult.jpeg(): ByteArray = hardwareBuffer.use { buffer ->
        val full = Bitmap.wrapHardwareBuffer(buffer, colorSpace)!!.copy(Bitmap.Config.ARGB_8888, false)
        val scale = Screen.scale(full.width, full.height)
        val small = Bitmap.createScaledBitmap(full, (full.width * scale).roundToInt(), (full.height * scale).roundToInt(), true)
        ByteArrayOutputStream().also { small.compress(Bitmap.CompressFormat.JPEG, 70, it) }.toByteArray()
    }

    // Touch

    override suspend fun touch(vararg strokes: Stroke) =
        service.withoutBar(strokes.toList()) { send(strokes.map { StrokeDescription(it.path(), it.start, it.milliseconds) }) }

    override suspend fun drag(vararg strokes: Stroke) = service.withoutBar(strokes.toList()) {
        var last: StrokeDescription? = null
        strokes.forEachIndexed { i, stroke ->
            val goesOn = i < strokes.lastIndex
            val next = last?.continueStroke(stroke.path(), 0, stroke.milliseconds, goesOn) ?: StrokeDescription(stroke.path(), 0, stroke.milliseconds, goesOn)
            send(listOf(next))
            last = next
        }
    }

    private fun Stroke.path() = Path().apply {
        moveTo(from.x, from.y)
        lineTo(to.x, to.y)
    }

    private suspend fun send(strokes: List<StrokeDescription>) {
        needUnlocked()
        val gesture = GestureDescription.Builder().apply { strokes.forEach(::addStroke) }.build()
        val isDone = withTimeoutOrNull(strokes.maxOf { it.startTime + it.duration }.milliseconds + 4.seconds) {
            suspendCancellableCoroutine { done ->
                val isSent = service.dispatchGesture(gesture, object : AccessibilityService.GestureResultCallback() {
                    override fun onCompleted(gestureDescription: GestureDescription) = done.resume(true)
                    override fun onCancelled(gestureDescription: GestureDescription) = done.resume(false)
                }, null)
                if (!isSent) done.resume(false)
            }
        }
        if (isDone != true) throw Failure("the touch was cut short, perhaps because the user touched the screen too. Look at the screen before trying again.")
    }

    // Buttons

    override fun press(button: Button) {
        val action = when (button) {
            Button.BACK -> AccessibilityService.GLOBAL_ACTION_BACK
            Button.HOME -> AccessibilityService.GLOBAL_ACTION_HOME
            Button.RECENTS -> AccessibilityService.GLOBAL_ACTION_RECENTS
            Button.NOTIFICATIONS -> AccessibilityService.GLOBAL_ACTION_NOTIFICATIONS
            Button.CONTROL_CENTER -> AccessibilityService.GLOBAL_ACTION_QUICK_SETTINGS
            Button.LOCK -> AccessibilityService.GLOBAL_ACTION_LOCK_SCREEN
        }
        if (!service.performGlobalAction(action)) throw Failure("Android did not take this button.")
    }

    override fun volume(louder: Boolean) =
        audio.adjustVolume(if (louder) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI)

    // Apps

    override fun apps(): List<App> =
        packages.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { App(clean(it.loadLabel(packages).toString()), it.activityInfo.packageName) }.distinct().sortedBy { plain(it.name) }

    override fun isSelf(app: App) = app.id == service.packageName

    override fun open(app: App?, url: String?) {
        val intent = when {
            url == null -> packages.getLaunchIntentForPackage(app!!.id) ?: throw Failure("${app.name} can't be opened.")
            app == null -> Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_BROWSER).setData(Uri.parse(url))
            else -> Intent(Intent.ACTION_VIEW, Uri.parse(url)).setPackage(app.id)
        }
        start(intent, if (app != null && url != null) "${app.name} does not open such links." else "there is no browser on this phone.")
    }

    private fun start(intent: Intent, otherwise: String) = try {
        service.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (_: ActivityNotFoundException) {
        throw Failure(otherwise)
    }

    // Text

    override fun write(field: Item, text: String) {
        val what = Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text) }
        field.node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, what) // whether it worked is seen on the screen
    }

    override fun enter(field: Item) {
        field.node.refresh()
        if (!field.node.performAction(AccessibilityAction.ACTION_IME_ENTER.id)) throw Failure("the text is in the field, but it did not take Enter. Touch the button for it instead.")
    }

    private val Item.node get() = ref as AccessibilityNodeInfo

    /** Android shows the clipboard only to the window that has the focus. */
    override suspend fun copied(): String? {
        needUnlocked()
        return service.withFocus { clipboard.primaryClip?.getItemAt(0)?.coerceToText(service)?.toString()?.ifEmpty { null } }
    }

    override fun copy(text: String) = clipboard.setPrimaryClip(ClipData.newPlainText("", text))

    // Voice

    override fun openVoice() {
        needUnlocked()
        start(Intent(Intent.ACTION_VIEW, Uri.parse(VOICE)).setPackage(CHATGPT), "ChatGPT is not installed on this phone.")
    }

    /** Android hides which app listens, but not that a call uses the microphone. */
    override fun isInCall() = audio.activeRecordingConfigurations.any { it.clientAudioSource == MediaRecorder.AudioSource.VOICE_COMMUNICATION }
}

private fun Rect.box() = Box(left, top, right, bottom)

/** Turns Android's views into [Node]s. */
private class Reader {
    private var count = 0
    var isComplete = true
        private set

    fun node(info: AccessibilityNodeInfo, depth: Int): Node {
        val children = mutableListOf<Node>()
        for (i in 0 until info.childCount) {
            if (count >= MOST_NODES || depth >= DEEPEST) {
                isComplete = false
                break
            }
            val child = info.getChild(i) ?: continue // gone while it is being read
            if (!child.isVisibleToUser) continue
            count++
            children += node(child, depth + 1)
        }
        // Web pages and Compose name what they are here, as they have no class of their own for it.
        val role = info.extras.getCharSequence("AccessibilityNodeInfo.roleDescription")?.toString()?.lowercase()
        return Node(
            box = Rect().also(info::getBoundsInScreen).box(),
            role = role ?: info.className?.toString()?.substringAfterLast('.').orEmpty(),
            text = if (info.isShowingHintText) "" else info.text?.toString().orEmpty(),
            description = info.contentDescription?.toString().orEmpty(),
            hint = (info.hintText ?: info.text?.takeIf { info.isShowingHintText })?.toString().orEmpty(),
            state = (info.stateDescription ?: info.rangeInfo?.let { "${it.current.roundToInt()} of ${it.max.roundToInt()}" })?.toString().orEmpty(),
            id = info.viewIdResourceName?.substringAfter(":id/", "").orEmpty(),
            flags = buildSet {
                if (info.isClickable) add(Flag.CLICKABLE)
                if (info.isEditable) add(Flag.EDITABLE)
                if (info.isPassword) add(Flag.PASSWORD)
                if (info.isCheckable) add(Flag.CHECKABLE)
                if (info.isChecked) add(Flag.CHECKED)
                if (info.isSelected) add(Flag.SELECTED)
                if (info.isFocused) add(Flag.FOCUSED)
                if (!info.isEnabled) add(Flag.DISABLED)
            },
            children = children,
            ref = info,
        )
    }
}
