package com.midknightltd.delaydue.debug

import android.app.Activity
import com.midknightltd.delaydue.data.Core
import kotlinx.coroutines.CoroutineScope

/** A release build has no test world. */
object DebugHook {
    @Suppress("UNUSED_PARAMETER")
    fun core(activity: Activity, scope: CoroutineScope): Core? = null
}
