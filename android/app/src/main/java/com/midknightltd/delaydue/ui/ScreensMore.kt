package com.midknightltd.delaydue.ui

import android.content.Intent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.accountKind
import com.midknightltd.delaydue.data.askAgain
import com.midknightltd.delaydue.data.LinkView
import com.midknightltd.delaydue.data.keepThisWorkspace
import com.midknightltd.delaydue.data.renameWorkspace
import com.midknightltd.delaydue.data.syncChipWords
import com.midknightltd.delaydue.data.startLink
import com.midknightltd.delaydue.data.useAccountWorkspace
import com.midknightltd.delaydue.data.copyArchive
import com.midknightltd.delaydue.data.OlderWorkspace
import com.midknightltd.delaydue.data.RestoreOut
import com.midknightltd.delaydue.data.olderWorkspaces
import com.midknightltd.delaydue.data.openOlderWorkspace
import com.midknightltd.delaydue.data.restoreCopy
import com.midknightltd.delaydue.data.copyName
import com.midknightltd.delaydue.data.deleteMyData
import com.midknightltd.delaydue.data.Format
import com.midknightltd.delaydue.data.pendingChanges
import com.midknightltd.delaydue.data.setCloudHelp
import com.midknightltd.delaydue.data.setSync
import com.midknightltd.delaydue.data.signOutAccount
import com.midknightltd.delaydue.logic.Shared
import kotlinx.coroutines.launch
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File

/** Gets a Google ID token for Link Google. Tests give their own; the app uses Credential Manager. */
val LocalGoogleToken = androidx.compose.runtime.staticCompositionLocalOf<(suspend (android.content.Context) -> com.midknightltd.hybridkit.base.GoogleToken)?> { null }

/** Credential Manager with the project's web client id, which the google-services plugin reads from the config file. */
private suspend fun realGoogleToken(ctx: android.content.Context): com.midknightltd.hybridkit.base.GoogleToken {
    val id = ctx.resources.getIdentifier("default_web_client_id", "string", ctx.packageName)
    if (id == 0) return com.midknightltd.hybridkit.base.GoogleToken.Failed("NO_WEB_CLIENT")
    var c = ctx
    while (c !is android.app.Activity && c is android.content.ContextWrapper) c = c.baseContext
    // Token, Cancelled (the did not finish line) or Failed (the did not work line); the kit logs the reason.
    val clientId = ctx.getString(id)
    if (clientId.isBlank()) return com.midknightltd.hybridkit.base.GoogleToken.Failed("FIREBASE_DISABLED")
    return com.midknightltd.hybridkit.base.GoogleSignIn.idToken(c, clientId)
}


@Composable
fun ScreensMore(
    core: Core,
    onOpenGate: () -> Unit,
    onOpenLedger: () -> Unit,
    onOpenWhatGoesUp: (Boolean) -> Unit,
    onOpenAbout: () -> Unit,
    onOpenRulePack: () -> Unit,
    onOpenHome: () -> Unit = {},
) {
    val ws by core.workspace.collectAsState()
    val privateData by core.privateData.collectAsState()
    val account by core.env.account.state.collectAsState()
    val consent = privateData.consent
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val tokenHook = LocalGoogleToken.current

    // Saved with the screen, so a restart keeps the open card (the account card while the Google picker is up).
    var open by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    var syncAsk by remember { mutableStateOf(false) }
    fun toggle(name: String) { open = if (open == name) null else name }

    // S19 "Open a saved copy" (16.A8): the size is read first, then the file as a stream, off the main thread.
    var restoreMsg by remember { mutableStateOf<String?>(null) }
    var ready by remember { mutableStateOf<RestoreOut.Ready?>(null) }
    var picked by remember { mutableStateOf<OlderWorkspace?>(null) }
    var olderTick by remember { mutableStateOf(0) }
    fun took(size: Long, input: () -> java.io.InputStream) {
        scope.launch {
            val r = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { core.restoreCopy(size, input) }
            when (r) {
                is RestoreOut.Ready -> { ready = r; restoreMsg = null }
                RestoreOut.TooBig -> restoreMsg = S("restore.too_big")
                RestoreOut.Bad -> restoreMsg = S("restore.bad")
            }
            olderTick++
        }
    }
    val picker = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val size = context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.SIZE), null, null, null)
                ?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else -1L } ?: -1L
            took(size) { context.contentResolver.openInputStream(uri) ?: throw java.io.IOException("no stream") }
        }
    }
    fun openWorkspace(name: String) {
        if (core.openOlderWorkspace(name)) { ready = null; picked = null; open = null; olderTick++; onOpenHome() }
    }

    Column(modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).testTag("more-screen")) {
        LocalPageHead.current?.invoke()
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(text = S("tab.more"), style = AppType.title, color = AppTheme.pal.text)

        MoreLink(
            title = S("more.model"),
            subtitle = if (core.gate.isReady) S("more.model_ready") else S("more.model_not_ready"),
            onClick = onOpenGate,
        )

        CardBox {
            Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PalSwitch(
                    title = S("more.cloud"),
                    line = if (consent?.cloudHelpOn == true) core.closedReason()?.let { S("up.blocked", "why" to reasonWords(it)) } else S("more.cloud_line_off"),
                    on = consent?.cloudHelpOn ?: false,
                    // As web: the switch only turns cloud help on or off; the questions wait behind the Continue below.
                    onToggle = { core.setCloudHelp(!(consent?.cloudHelpOn ?: false)) },
                )
                val why = if (consent?.cloudHelpOn == true) core.closedReason() else null
                if (why == "questions" || why == "age") {
                    ActionButton(text = S("up.continue"), primary = true, modifier = Modifier.testTag("more-cloud-continue"), onClick = { onOpenWhatGoesUp(true) })
                }
                Text(text = S("more.models", "list" to core.config.models("cloud_models_light").joinToString(", ")), style = AppType.small, color = AppTheme.pal.secondText)
                Text(text = S(if (consent?.syncOn == true) "more.cloud_off" else "up.sync_off"),
                    style = AppType.small, color = AppTheme.pal.secondText)
                if (consent?.textFeatures?.isNotEmpty() == true) {
                    ActionButton(text = S("more.ask_again"), primary = false, modifier = Modifier.testTag("more-ask-again"), onClick = { core.askAgain() })
                }
                ActionButton(text = S("up.title"), primary = false, onClick = { onOpenWhatGoesUp(false) })
            }
        }

        CardBox {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PalSwitch(
                    title = S("more.sync"),
                    line = S("more.sync_line"),
                    on = consent?.syncOn ?: false,
                    modifier = Modifier.testTag("more-sync"),
                    onToggle = { if (consent?.syncOn == true) core.setSync(false) else syncAsk = true },
                )
                if (syncAsk) {
                    Text(text = S("more.sync_on_title"), style = AppType.bodyBold, color = AppTheme.pal.text)
                    Text(text = S("more.sync_on_line"), style = AppType.small, color = AppTheme.pal.secondText)
                    Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                        ActionButton(text = S("more.enable_sync"), primary = true, modifier = Modifier.weight(1f).testTag("more-sync-yes"), onClick = { syncAsk = false; core.setSync(true) })
                        ActionButton(text = S("more.keep_local"), primary = false, modifier = Modifier.weight(1f), onClick = { syncAsk = false })
                    }
                }
            }
        }

        MoreLink(title = S("more.ledger"), subtitle = S("more.ledger_line"), onClick = onOpenLedger)

        if (ws.record != null) {
            MoreLink(title = S("more.workspace"), subtitle = "", tag = "more-workspace", onClick = { toggle("workspace") })
            if (open == "workspace") WorkspaceCard(core) { open = null }
        }

        MoreLink(
            title = S("more.account"),
            subtitle = syncChipWords(consent?.syncOn == true, account is com.midknightltd.hybridkit.base.SignInState.SignedIn, ws.unsynced.size),
            tag = "more-account",
            onClick = { toggle("account") },
        )
        if (open == "account") {
            var outAsk by remember { mutableStateOf(false) }
            val link by core.link.collectAsState()
            val linkBusy by core.linkBusy.collectAsState()
            val kind = remember(account) { core.accountKind() }
            CardBox(modifier = Modifier.testTag("more-account-card")) {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    Text(
                        text = when (kind) { "google" -> S("more.google"); "anonymous" -> S("more.anonymous"); else -> S("more.not_signed") },
                        style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-account-kind"),
                    )
                    if (kind != "google") {
                        ActionButton(
                            text = S("more.link_google"), primary = true, enabled = !linkBusy && core.online,
                            modifier = Modifier.fillMaxWidth().testTag("more-link-google"),
                            onClick = { core.startLink { (tokenHook ?: ::realGoogleToken)(context) } },
                        )
                    }
                    when (val l = link) {
                        is LinkView.Clash -> Column(modifier = Modifier.testTag("more-collision"), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                            Text(text = S("more.collision"), style = AppType.body, color = AppTheme.pal.text)
                            Text(text = S("more.this_device"), style = AppType.bodyBold, color = AppTheme.pal.text)
                            ws.record?.let { Text(text = it.name, style = AppType.body, color = AppTheme.pal.text) }
                            Text(text = sideText(if (ws.record == null) 0 else 1, ws.record?.updatedAt), style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-side-device"))
                            Text(text = S("more.your_account"), style = AppType.bodyBold, color = AppTheme.pal.text)
                            l.other.name?.let { Text(text = it, style = AppType.body, color = AppTheme.pal.text) }
                            Text(text = sideText(l.other.count, l.other.savedAt), style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-side-account"))
                            ActionButton(text = S("more.use_account"), primary = false, modifier = Modifier.fillMaxWidth().testTag("more-use-account"), onClick = {
                                scope.launch {
                                    if (core.useAccountWorkspace(l.handle)) {
                                        core.link.value = null
                                        onOpenHome()
                                    } else core.link.value = LinkView.Failed
                                }
                            })
                            Text(text = S("more.use_account_note"), style = AppType.small, color = AppTheme.pal.secondText)
                            ActionButton(text = S("more.keep_this"), primary = true, modifier = Modifier.fillMaxWidth().testTag("more-keep-this"), onClick = {
                                core.keepThisWorkspace(); core.link.value = null
                            })
                            Text(text = S("more.keep_this_note"), style = AppType.small, color = AppTheme.pal.secondText)
                        }
                        LinkView.Cancelled -> Text(text = S("more.link_cancelled"), style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-link-cancelled"))
                        LinkView.Blocked -> Text(text = S("more.link_blocked"), style = AppType.body, color = AppTheme.pal.error, modifier = Modifier.testTag("more-link-blocked"))
                        LinkView.Failed -> Text(text = S("more.link_failed"), style = AppType.body, color = AppTheme.pal.error, modifier = Modifier.testTag("more-link-failed"))
                        else -> {}
                    }
                    if (kind != "none") {
                        if (!outAsk) {
                            ActionButton(text = S("more.sign_out"), kind = ActionKind.Danger, modifier = Modifier.testTag("more-sign-out"), onClick = { outAsk = true })
                        } else {
                            val pending = core.pendingChanges()
                            if (pending > 0) Text(text = S("more.sign_out_warn", "n" to pending), style = AppType.small, color = AppTheme.pal.secondText)
                            Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                                ActionButton(text = S("more.sign_out"), kind = ActionKind.Danger, modifier = Modifier.weight(1f).testTag("more-sign-out-yes"), onClick = { scope.launch { core.signOutAccount(); outAsk = false } })
                                ActionButton(text = S("common.cancel"), primary = false, modifier = Modifier.weight(1f), onClick = { outAsk = false })
                            }
                        }
                    }
                }
            }
        }

        MoreLink(title = S("more.copy"), subtitle = S("more.copy_line"), tag = "more-copy", onClick = { toggle("copy") })
        if (open == "copy") {
            CardBox {
                ActionButton(text = S("more.copy"), primary = true, modifier = Modifier.fillMaxWidth().testTag("more-copy-make"), onClick = {
                    val out = File(File(context.cacheDir, "export"), core.copyName())
                    out.parentFile?.mkdirs()
                    out.writeBytes(core.copyArchive())
                    val uri = FileProvider.getUriForFile(context, "${context.packageName}.copies", out)
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "application/json"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    open = null
                })
            }
        }

        MoreLink(title = S("more.restore"), subtitle = "", tag = "more-restore", onClick = { toggle("restore"); ready = null; restoreMsg = null })
        if (open == "restore") {
            CardBox {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    restoreMsg?.let { Text(text = it, style = AppType.body, color = AppTheme.pal.error, modifier = Modifier.testTag("more-restore-error")) }
                    val r = ready
                    if (r != null) {
                        Text(text = S("restore.ready", "date" to Format.date(r.madeOn), "n" to r.count), style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-restore-ready"))
                        Text(text = S("restore.kept"), style = AppType.small, color = AppTheme.pal.secondText)
                        Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                            ActionButton(text = S("restore.open"), primary = true, modifier = Modifier.weight(1f).testTag("more-restore-open"), onClick = { openWorkspace(r.name) })
                            ActionButton(text = S("restore.keep"), primary = false, modifier = Modifier.weight(1f).testTag("more-restore-keep"), onClick = { ready = null; open = null })
                        }
                    } else {
                        ActionButton(text = S("more.restore"), primary = true, modifier = Modifier.fillMaxWidth().testTag("more-restore-pick"), onClick = {
                            picker.launch(arrayOf("application/json", "*/*"))
                        })
                    }
                }
            }
        }

        MoreLink(title = S("more.older"), subtitle = "", tag = "more-older", onClick = { toggle("older"); picked = null })
        if (open == "older") {
            CardBox {
                Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    val rows = remember(olderTick, ws) { core.olderWorkspaces() }
                    val p = picked
                    if (p != null) {
                        Text(text = p.name, style = AppType.bodyBold, color = AppTheme.pal.text)
                        Text(text = S("more.older_row", "date" to Format.date(p.date), "n" to p.count), style = AppType.body, color = AppTheme.pal.text)
                        Text(text = S("restore.kept"), style = AppType.small, color = AppTheme.pal.secondText)
                        Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                            ActionButton(text = S("restore.open"), primary = true, modifier = Modifier.weight(1f).testTag("more-older-open"), onClick = { openWorkspace(p.key) })
                            ActionButton(text = S("common.cancel"), primary = false, modifier = Modifier.weight(1f), onClick = { picked = null })
                        }
                    } else {
                        if (rows.isEmpty()) Text(text = S("more.copy_none"), style = AppType.small, color = AppTheme.pal.secondText)
                        rows.forEach { row ->
                            ActionButton(text = S("more.older_named", "name" to row.name, "date" to Format.date(row.date), "n" to row.count), primary = false,
                                modifier = Modifier.fillMaxWidth().testTag("more-older-${row.key}"), onClick = { picked = row })
                        }
                    }
                }
            }
        }

        MoreLink(title = S("more.delete"), subtitle = "", tag = "more-delete", onClick = { toggle("delete") })
        if (open == "delete") DeleteCard(core, onOpenCopy = { open = "copy" }) { open = null }

        // The policy page the web build makes from PRIVACY.md, opened in the browser (shared/tables/app.json privacy_url).
        val uri = LocalUriHandler.current
        MoreLink(
            title = S("more.privacy"),
            subtitle = "",
            tag = "more-privacy",
            onClick = { uri.openUri(Shared.json("tables/app.json")["privacy_url"]?.jsonPrimitive?.content.orEmpty()) },
        )

        MoreLink(
            title = S("more.about"),
            subtitle = S("about.version", "v" to Shared.json("tables/app.json")["version"]?.jsonPrimitive?.content.orEmpty()),
            onClick = onOpenAbout,
        )
        ActionButton(S("pack.title"), onClick = onOpenRulePack)

        Spacer(modifier = Modifier.height(16.dp))
    }
    }
}

@Composable
private fun WorkspaceCard(core: Core, onDone: () -> Unit) {
    val record = core.workspace.value.record ?: return
    var name by androidx.compose.runtime.saveable.rememberSaveable(record.id) { mutableStateOf(record.name) }
    CardBox {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            HintField(label = S("setup.name"), value = name, onValueChange = { name = it }, placeholder = "")
            ActionButton(text = S("common.save"), primary = true, enabled = name.trim().length in 1..60,
                onClick = { if (core.renameWorkspace(name)) onDone() })
        }
    }
}

/** Shows what is removed before asking for the confirmation phrase. */
@Composable
private fun DeleteCard(core: Core, onOpenCopy: () -> Unit, onDone: () -> Unit) {
    var step by remember { mutableStateOf(1) }
    var typed by remember { mutableStateOf("") }
    // Web DeleteSheet: null, "working", or "failed" (the delete stopped; the sign in and this copy stay, Try again).
    var phase by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val cloud = core.consent.syncOn && core.env.account.state.value is com.midknightltd.hybridkit.base.SignInState.SignedIn
    fun go(withCloud: Boolean) {
        phase = "working"
        scope.launch { if (core.deleteMyData(withCloud)) { phase = null; onDone() } else phase = "failed" }
    }
    CardBox(modifier = Modifier.testTag("more-delete-card")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            Text(text = S("delete.step1"), style = AppType.bodyBold, color = AppTheme.pal.text)
            if (phase == "failed") {
                Text(text = S("delete.failed"), style = AppType.body, color = AppTheme.pal.error, modifier = Modifier.testTag("more-delete-failed"))
                Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    ActionButton(text = S("common.retry"), kind = ActionKind.Danger, modifier = Modifier.weight(1f).testTag("more-delete-retry"), onClick = { go(cloud) })
                    ActionButton(text = S("common.cancel"), primary = false, modifier = Modifier.weight(1f), onClick = onDone)
                }
            } else if (phase == "working") {
                Text(text = S("delete.working"), style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-delete-working"))
            } else if (step == 1) {
                Text(text = S("delete.scope_local"), style = AppType.body, color = AppTheme.pal.text)
                if (cloud) Text(text = S("delete.scope_cloud"), style = AppType.body, color = AppTheme.pal.text)
                val archives = remember { core.env.store.archiveCount() }
                if (archives > 0) Text(text = S("delete.scope_archives", "n" to archives), style = AppType.body, color = AppTheme.pal.text, modifier = Modifier.testTag("more-delete-archives"))
                Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    ActionButton(text = S("delete.export_first"), primary = false, modifier = Modifier.weight(1f), onClick = onOpenCopy)
                    ActionButton(text = S("common.next"), kind = ActionKind.Danger, modifier = Modifier.weight(1f).testTag("more-delete-next"), onClick = { step = 2 })
                }
            } else {
                HintField(label = S("delete.type"), value = typed, onValueChange = { typed = it }, placeholder = "", modifier = Modifier.testTag("more-delete-type"))
                val noSignal = cloud && !core.online
                if (noSignal) Text(text = S("delete.needs_signal"), style = AppType.body, color = AppTheme.pal.error, modifier = Modifier.testTag("more-delete-needs-signal"))
                Row(horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    ActionButton(
                        text = if (noSignal) S("delete.local_only") else S("delete.go"), kind = ActionKind.Danger, enabled = typed.trim() == S("delete.phrase"),
                        modifier = Modifier.weight(1f).testTag("more-delete-go"),
                        onClick = { go(cloud && !noSignal) },
                    )
                    ActionButton(text = S("common.cancel"), primary = false, modifier = Modifier.weight(1f), onClick = onDone)
                }
            }
        }
    }
}

@Composable
private fun MoreLink(title: String, subtitle: String, onClick: () -> Unit, tag: String? = null) {
    CardBox(modifier = Modifier.clickable { onClick() }.then(if (tag != null) Modifier.testTag(tag) else Modifier)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(text = title, style = AppType.title, color = AppTheme.pal.text)
                if (subtitle.isNotEmpty()) Text(text = subtitle, style = AppType.small, color = AppTheme.pal.secondText)
            }
            Text(text = ">", style = AppType.title, color = AppTheme.pal.secondText)
        }
    }
}

/** One side of the R29 choice: its record count and, when known, the day it was last saved. */
private fun sideText(n: Int, saved: String?): String =
    if (saved != null) S("more.collision_row", "n" to n, "date" to com.midknightltd.delaydue.data.Format.date(saved)) else S("more.collision_row_new", "n" to n)
