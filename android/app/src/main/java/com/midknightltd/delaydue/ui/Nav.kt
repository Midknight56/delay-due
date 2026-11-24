package com.midknightltd.delaydue.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember

enum class MainTab(val key: String, val icon: String) {
    Home("cases.title", "airplane_ticket"),
    More("tab.more", "more_horiz");

    val title: String get() = S(key)
}

sealed interface Screen {
    data object Tour : Screen
    data object Setup : Screen
    data class Main(val tab: MainTab = MainTab.Home) : Screen
    data class Case(val id: String, val sheet: CaseSection? = null) : Screen
    data object RulePack : Screen
    data class TariffCard(val id: String) : Screen
    data object GateScreen : Screen
    data class WhatGoesUpScreen(val ask: Boolean = false) : Screen
    data object LedgerScreen : Screen
    data object AboutScreen : Screen
}

fun Screen.tab(): MainTab? = when (this) {
    is Screen.Main -> tab
    is Screen.Case -> MainTab.Home
    Screen.Tour, Screen.Setup -> null
    Screen.GateScreen, is Screen.WhatGoesUpScreen, Screen.LedgerScreen, Screen.AboutScreen,
    Screen.RulePack, is Screen.TariffCard -> MainTab.More
}

class NavState(initial: Screen) {
    val current: MutableState<Screen> = mutableStateOf(initial)
    var showDoneCases by mutableStateOf(false)
    private val stack = mutableListOf<Screen>()

    fun to(screen: Screen) {
        stack.add(current.value)
        current.value = screen
    }

    fun replaceCaseSheet(screen: Screen.Case) {
        current.value = screen
    }

    fun back(): Boolean {
        if (stack.isNotEmpty()) {
            current.value = stack.removeAt(stack.size - 1)
            return true
        }
        return false
    }

    /**
     * Where the system Back goes: the screen before this one; with none, Home tab; on Home (and the first
     * run screens) null, so the system closes the app as on any Android app.
     */
    fun backTarget(): Screen? {
        if (stack.isNotEmpty()) return stack.last()
        val c = current.value
        if (c is Screen.Tour || c is Screen.Setup) return null
        if (c is Screen.Main && c.tab == MainTab.Home) return null
        return Screen.Main(MainTab.Home)
    }

    /** The system Back. True when the app took it. */
    fun systemBack(): Boolean {
        if (back()) return true
        val to = backTarget() ?: return false
        replace(to)
        return true
    }

    fun replace(screen: Screen) {
        stack.clear()
        current.value = screen
    }
}

/**
 * The stack lives in [core] (navHolder) with the screen it started on, so an activity made again with the same start
 * opens on the screen it was on, not the first tab. A different start screen gets a new stack.
 */
@Composable
fun rememberNavState(initial: Screen = Screen.Main(MainTab.Home), core: com.midknightltd.delaydue.data.Core? = null): NavState {
    return remember {
        val kept = core?.navHolder as? Pair<*, *>
        (kept?.takeIf { it.first == initial }?.second as? NavState) ?: NavState(initial).also { core?.navHolder = initial to it }
    }
}
