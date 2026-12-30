package com.twokages.phoneconnector.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.twokages.phoneconnector.Ai
import com.twokages.phoneconnector.Connector
import com.twokages.phoneconnector.Stage
import java.io.Serializable

/** Where the owner is. */
sealed interface Route : Serializable {
    data object Setup : Route { private fun readResolve(): Any = Setup }
    data object Home : Route { private fun readResolve(): Any = Home }
    data object Settings : Route { private fun readResolve(): Any = Settings }

    /** The setup once more, from its beginning. */
    data object Guided : Route { private fun readResolve(): Any = Guided }
    data object Voice : Route { private fun readResolve(): Any = Voice }
    data object Privacy : Route { private fun readResolve(): Any = Privacy }
    data object Licences : Route { private fun readResolve(): Any = Licences }
    data object Guide : Route { private fun readResolve(): Any = Guide }
    data class Add(val ai: Ai) : Route
    data object Test : Route { private fun readResolve(): Any = Test }
    data object History : Route { private fun readResolve(): Any = History }
    data class Talk(val id: String) : Route
    data class Step(val id: String, val number: Int) : Route
}

@Composable
fun App(connector: Connector, isUnlimited: Boolean) {
    var way by rememberSaveable { mutableStateOf(ArrayList(listOf(if (connector.setup == Stage.DONE) Route.Home else Route.Setup))) }
    val go = { to: Route -> way = ArrayList(way + to) }
    val back = { if (way.size > 1) way = ArrayList(way.dropLast(1)) }
    val holder = rememberSaveableStateHolder()
    BackHandler(way.size > 1) { back() }
    CompositionLocalProvider(LocalContentColor provides colors.ink) {
        AnimatedContent(way, Modifier.fillMaxSize().background(colors.page), {
            val side = if (targetState.size >= initialState.size) 1 else -1
            slideInHorizontally { side * it / 8 } + fadeIn() togetherWith slideOutHorizontally { -side * it / 8 } + fadeOut()
        }, label = "page") { shown ->
            val route = shown.last()
            holder.SaveableStateProvider(route.toString()) {
                Box {
                    when (route) {
                        Route.Setup -> Setup(connector, isUnlimited, isGuide = false) { way = arrayListOf(Route.Home) }
                        Route.Guided -> Setup(connector, isUnlimited, isGuide = true, back)
                        Route.Home -> Home(connector, isUnlimited, go)
                        Route.Settings -> SettingsPage(connector, isUnlimited, go, back)
                        Route.Voice -> VoicePage(back)
                        Route.Privacy -> PrivacyPage(back)
                        Route.Licences -> LicencesPage(back)
                        Route.Guide -> GuidePage(connector, go, back)
                        is Route.Add -> AddPage(connector, route.ai, back)
                        Route.Test -> TestPage(connector, back)
                        Route.History -> HistoryPage(connector, go, back)
                        is Route.Talk -> ConversationPage(connector, route.id, go, back)
                        is Route.Step -> CallPage(connector, route.id, route.number, back)
                    }
                }
            }
        }
    }
}
