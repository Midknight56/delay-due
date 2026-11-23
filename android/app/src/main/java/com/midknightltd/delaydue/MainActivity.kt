package com.midknightltd.delaydue

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.core.view.WindowCompat
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.Env
import com.midknightltd.delaydue.data.FileJobStore
import com.midknightltd.delaydue.data.FileStore
import com.midknightltd.delaydue.data.FirestoreAccount
import com.midknightltd.delaydue.debug.DebugHook
import com.midknightltd.delaydue.data.LocalOnlyAccount
import com.midknightltd.delaydue.ui.DelayDueApp as DelayDueUiApp
import com.midknightltd.hybridkit.ai.FirebaseEngine
import com.midknightltd.hybridkit.base.AndroidSignal
import com.midknightltd.hybridkit.base.KitFirebase
import com.midknightltd.hybridkit.core.Clock
import com.midknightltd.hybridkit.core.PrefsKeyValueStore
import com.midknightltd.hybridkit.gate.FirebaseDeviceControl
import com.midknightltd.hybridkit.ledger.FileLedgerStore
import com.google.firebase.appcheck.appCheck
import kotlinx.coroutines.tasks.await
import java.io.File
import java.util.UUID

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val darkIcons = resources.getBoolean(R.bool.theme_dark_system_icons)
        WindowCompat.getInsetsController(window, window.decorView).apply {
            isAppearanceLightStatusBars = darkIcons
            isAppearanceLightNavigationBars = darkIcons
        }
        val core = DebugHook.core(this, (application as DelayDueApp).scope) ?: realCore()
        setContent { DelayDueUiApp(core) }
        // Spec A 11: the phone model runs only while the app is the top foreground app; a blocked call waits for this.
        lifecycle.addObserver(androidx.lifecycle.LifecycleEventObserver { _, e ->
            when (e) {
                androidx.lifecycle.Lifecycle.Event.ON_START -> core.inFront.value = true
                androidx.lifecycle.Lifecycle.Event.ON_STOP -> core.inFront.value = false
                else -> {}
            }
        })
    }

    private fun realCore(): Core {
        val app = application as DelayDueApp
        return app.core ?: run {
            val defaults: Map<String, Any> = Core.remoteDefaults
            val kit = if (app.firebaseEnabled) {
                KitFirebase(applicationContext, BuildConfig.DEBUG, defaults).also { it.start() }
            } else null
            val engine = FirebaseEngine()
            val prefs = PrefsKeyValueStore(applicationContext)
            val deviceId = prefs.getString("device.id") ?: UUID.randomUUID().toString().also { prefs.putString("device.id", it) }
            val local = noBackupFilesDir
            Core(
                Env(
                    store = FileStore(local),
                    account = kit?.let(::FirestoreAccount) ?: LocalOnlyAccount(),
                    engine = engine,
                    deviceControl = FirebaseDeviceControl(engine),
                    prefs = prefs,
                    signal = AndroidSignal(applicationContext),
                    configValue = { kit?.configValue(it) },
                    refreshConfig = { kit?.refreshConfig() ?: false },
                    ledgerStore = FileLedgerStore(File(local, "local/ledger.json")),
                    jobStore = FileJobStore(File(local, "local/jobs.json")),
                    clock = Clock { System.currentTimeMillis() },
                    deviceId = deviceId,
                    scope = app.scope,
                    strictEvents = BuildConfig.DEBUG,
                    shareDir = cacheDir,
                    localCache = kit,
                    // Kit V48: one fresh App Check token before a refused job is tried once more.
                    refreshAppCheck = if (kit == null) null else {
                        { com.google.firebase.Firebase.appCheck.getAppCheckToken(true).await() }
                    },
                ),
            ).also { app.core = it }
        }
    }
}
