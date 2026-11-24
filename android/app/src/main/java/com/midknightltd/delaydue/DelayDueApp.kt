package com.midknightltd.delaydue

import android.app.Application
import android.util.Log
import com.google.firebase.FirebaseApp
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.logic.Shared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class DelayDueApp : Application() {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    var core: Core? = null
    var firebaseEnabled: Boolean = false
        private set

    override fun onCreate() {
        super.onCreate()
        Shared.reader = { path -> assets.open("shared/$path").use { it.readBytes().toString(Charsets.UTF_8) } }
        Shared.bytesReader = { path -> assets.open("shared/$path").use { it.readBytes() } }
        Shared.lister = { path -> assets.list("shared/$path").orEmpty().toList() }
        firebaseEnabled = FirebaseApp.initializeApp(this) != null
        if (!firebaseEnabled) Log.i("DelayDue", "Firebase is off: no project configuration")
    }
}
