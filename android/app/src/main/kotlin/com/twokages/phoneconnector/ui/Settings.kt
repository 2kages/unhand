package com.twokages.phoneconnector.ui

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import com.twokages.phoneconnector.BuildConfig
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.R

/** The relay as people read it. */
val HOST = BuildConfig.RELAY.substringAfter("://")

@Composable
fun SettingsPage(connector: Connector, isUnlimited: Boolean, go: (Route) -> Unit, back: () -> Unit) {
    val context = LocalContext.current
    val uri = LocalUriHandler.current
    val service by connector.service.collectAsState()
    var isAsking by remember { mutableStateOf(false) }
    Page(bar = { Bar(stringResource(R.string.settings_title), back = back) }) {
        item { Section(stringResource(R.string.settings_connection)) }
        item {
            Card {
                Entry(stringResource(R.string.settings_changeAddress), R.drawable.ic_sync, isFirst = true) { isAsking = true }
                Entry(stringResource(R.string.settings_access), R.drawable.ic_accessibility_new, value = stringResource(if (service != null) R.string.settings_on else R.string.settings_off), end = R.drawable.ic_arrow_outward) { context.openAccessibility(connector) }
                Entry(stringResource(R.string.settings_battery), R.drawable.ic_battery_charging_full, value = stringResource(if (isUnlimited) R.string.settings_allowed else R.string.settings_notAllowed), end = R.drawable.ic_arrow_outward) {
                    if (isUnlimited) context.openPage(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS) else context.askForBackground()
                }
                Entry(stringResource(R.string.settings_setup), R.drawable.ic_checklist) { go(Route.Guided) }
            }
        }
        item { Section(stringResource(R.string.settings_general)) }
        item {
            Card {
                Entry(stringResource(R.string.settings_voice), R.drawable.ic_graphic_eq, isFirst = true) { go(Route.Voice) }
                if (Build.VERSION.SDK_INT >= 33) Entry(
                    stringResource(R.string.settings_language), R.drawable.ic_language, value = stringResource(R.string.settings_language_value), end = R.drawable.ic_arrow_outward,
                ) { context.openPage(Settings.ACTION_APP_LOCALE_SETTINGS, ofApp = true) }
            }
        }
        item { Section(stringResource(R.string.settings_about)) }
        item {
            Card {
                Entry(stringResource(R.string.settings_privacy), R.drawable.ic_privacy_tip, isFirst = true) { go(Route.Privacy) }
                Entry(stringResource(R.string.settings_github), R.drawable.ic_code, end = R.drawable.ic_arrow_outward) { uri.openUri(BuildConfig.SOURCE) }
                Entry(stringResource(R.string.settings_licences), R.drawable.ic_description) { go(Route.Licences) }
            }
        }
        item { Footer("${stringResource(R.string.settings_version)} ${BuildConfig.VERSION_NAME}", isCentred = true) }
    }
    if (isAsking) Ask(stringResource(R.string.settings_changeAddress_ask), stringResource(R.string.settings_changeAddress_body), stringResource(R.string.settings_changeAddress), { isAsking = false }) {
        isAsking = false
        connector.changeAddress()
    }
}

/** How "Talk to AI" can be started without opening the app. */
@Composable
fun VoicePage(back: () -> Unit) {
    val context = LocalContext.current
    Page(bar = { Bar(stringResource(R.string.settings_voice), back = back) }) {
        item { Title(stringResource(R.string.voice_title)) }
        item { Text(stringResource(R.string.home_talk_body), style = Type.body, color = colors.ink2) }
        item {
            Card {
                Entry(stringResource(R.string.talk_assistant), R.drawable.ic_record_voice_over, stringResource(R.string.talk_assistant_body), isFirst = true, isStrong = true) { context.openPage(Settings.ACTION_VOICE_INPUT_SETTINGS) }
            }
        }
        item { Section(stringResource(R.string.voice_needs)) }
        item {
            Card {
                Entry(stringResource(R.string.voice_needs_1), R.drawable.ic_smartphone, isFirst = true)
                Entry(stringResource(R.string.voice_needs_2), R.drawable.ic_touch_app)
                Entry(stringResource(R.string.voice_needs_3), R.drawable.ic_lock)
            }
        }
    }
}

@Composable
fun PrivacyPage(back: () -> Unit) = Page(bar = { Bar(stringResource(R.string.settings_privacy), back = back) }) {
    item {
        Card {
            Entry(stringResource(R.string.settings_privacy_screen, HOST), R.drawable.ic_forum, isFirst = true)
            Entry(stringResource(R.string.settings_privacy_history), R.drawable.ic_smartphone)
            Entry(stringResource(R.string.settings_privacy_relay), R.drawable.ic_lock)
        }
    }
}

@Composable
fun LicencesPage(back: () -> Unit) {
    val context = LocalContext.current
    val text = remember { context.assets.open("licences.txt").reader().readText() + "\n\n" + context.assets.open("OFL.txt").reader().readText() }
    Page(bar = { Bar(stringResource(R.string.settings_licences), back = back) }) { item { Text(text, style = Type.stamp, color = colors.ink2) } }
}

// Pages of Android

fun Context.openPage(action: String, ofApp: Boolean = false) =
    startActivity(Intent(action).apply { if (ofApp) data = Uri.parse("package:$packageName") })

/**
 * Opens a web page in a browser, even if an app has taken the links of that site for itself: what is to be done there
 * is on the website, not in the app.
 */
fun Context.browse(page: String) {
    val anyPage = Intent(Intent.ACTION_VIEW, Uri.fromParts("https", "", null)).addCategory(Intent.CATEGORY_BROWSABLE)
    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(page)).apply { selector = anyPage })
}

/** The page with the switch of the service is one tap further: Android opens that one only for itself. */
fun Context.openAccessibility(connector: Connector) {
    connector.isAwaited = true
    openPage(Settings.ACTION_ACCESSIBILITY_SETTINGS)
}

/** Android asks the owner itself. Google Play would not allow this; this app is not there. */
@SuppressLint("BatteryLife")
fun Context.askForBackground() = openPage(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, ofApp = true)
