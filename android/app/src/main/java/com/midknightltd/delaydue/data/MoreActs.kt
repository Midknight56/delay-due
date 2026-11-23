package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.base.GoogleToken
import com.midknightltd.hybridkit.base.SignInState
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer

fun Core.accountKind(): String = when (val s = env.account.state.value) {
    is SignInState.SignedIn -> if (s.linkedEmail != null) "google" else "anonymous"
    else -> "none"
}

/** Changes made here that the account does not have yet (web pendingCount). */
fun Core.pendingChanges(): Int = workspace.value.unsynced.size


suspend fun Core.signOutAccount() = withAccountChange {
    telemetry.log("sign_out_start")
    val uid = (env.account.state.value as? SignInState.SignedIn)?.uid
    val saved = uid == null || parkOwner(uid)
    if (saved) env.account.signOut()
    telemetry.log("sign_out_end", mapOf("ok" to if (saved) "1" else "0"))
}

private fun ownerPark(uid: String) = "archive/owner-" +
    java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(uid.toByteArray())
private val jobRows = ListSerializer(JobRow.serializer())

internal suspend fun Core.parkOwner(uid: String): Boolean {
    val base = ownerPark(uid)
    val current = workspace.value
    if (current.ownerUid != uid && current.ownerUid != null) return false
    val private = privateData.value
    val jobs = env.jobStore.all()
    if (current.record == null && current.domainRecords.isEmpty() && current.unsynced.isEmpty() &&
        private.consent == null && jobs.isEmpty()) return true
    return try {
        env.store.putFile("$base/workspace.json", StoreJson.encodeToString(Workspace.serializer(), current).toByteArray())
        env.store.putFile("$base/private.json", StoreJson.encodeToString(PrivateData.serializer(), private.copy(prefs = null)).toByteArray())
        env.store.putFile("$base/jobs.json", StoreJson.encodeToString(jobRows, jobs.map { it.toRow() }).toByteArray())
        if (!savePrivate { PrivateData(prefs = it.prefs) }) return false
        jobs.forEach { env.jobStore.remove(it.id) }
        replaceWorkspace(Workspace(tourDone = current.tourDone))
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        false
    }
}

internal suspend fun Core.unparkOwner(uid: String): Boolean {
    val base = ownerPark(uid)
    val saved = env.store.getFile("$base/workspace.json") ?: return true
    return try {
        val parked = StoreJson.decodeFromString(Workspace.serializer(), saved.decodeToString())
        val private = env.store.getFile("$base/private.json")?.let {
            StoreJson.decodeFromString(PrivateData.serializer(), it.decodeToString())
        }
        val jobs = env.store.getFile("$base/jobs.json")?.let { StoreJson.decodeFromString(jobRows, it.decodeToString()) }.orEmpty()
        if (workspace.value.record != null && workspace.value != parked && !archiveCurrent()) return false
        if (private != null && !savePrivate { private.copy(prefs = it.prefs) }) return false
        jobs.forEach { env.jobStore.put(it.toJob()) }
        if (!replaceWorkspace(parked.copy(ownerUid = uid))) return false
        listOf("workspace.json", "private.json", "jobs.json").forEach { env.store.deleteFile("$base/$it") }
        true
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        false
    }
}

fun Core.askAgain() {
    savePrivate { it.copy(consent = (it.consent ?: Consent(updatedAt = now())).copy(textFeatures = emptyList(), updatedAt = now())) }
}

/** The copy's file name, as web: delay-due-copy-<today>.json. */
fun Core.copyName(): String = "delay-due-copy-${today()}.json"


fun Core.copyArchive(): ByteArray = logged("archive", mapOf("action" to "save"), { _: ByteArray -> "success" }) {
    telemetry.log("save_copy_start")
    buildCopy().also { telemetry.log("save_copy_end", mapOf("ok" to "1")) }
}

sealed interface LinkView {
    data object Linked : LinkView
    data class Clash(val handle: Any, val other: OtherWorkspace) : LinkView
    data object Cancelled : LinkView
    data object Blocked : LinkView
    data object Failed : LinkView
}

suspend fun Core.linkGoogle(token: GoogleToken): LinkView {
    telemetry.log("link_start", mapOf("provider" to "google"))
    val idToken = when (token) {
        is GoogleToken.Token -> token.idToken
        is GoogleToken.Cancelled -> return linkResult(LinkView.Cancelled, "cancelled")
        is GoogleToken.Failed -> return if (token.reason in setOf("auth/popup-blocked", "ERROR_WEB_CONTEXT_CANCELED")) {
            linkResult(LinkView.Blocked, "blocked")
        } else linkResult(LinkView.Failed, "failed")
    }
    if (env.account.state.value !is SignInState.SignedIn) env.account.ensure(online)
    return when (val result = env.account.linkGoogle(idToken)) {
        LinkOut.Linked -> LinkView.Linked.also {
            telemetry.log("link_end", mapOf("provider" to "google", "ok" to "1", "choice" to "this"))
        }
        is LinkOut.Collision -> env.account.peekWorkspace(result.handle)?.let { LinkView.Clash(result.handle, it) }
            ?: linkResult(LinkView.Failed, "failed")
        LinkOut.Cancelled -> linkResult(LinkView.Cancelled, "cancelled")
        LinkOut.Failed -> linkResult(LinkView.Failed, "failed")
    }
}

private fun Core.linkResult(view: LinkView, reason: String): LinkView = view.also {
    telemetry.log("link_end", mapOf("provider" to "google", "ok" to "0", "reason" to reason))
}

fun Core.startLink(token: suspend () -> GoogleToken) {
    if (!linkBusy.compareAndSet(expect = false, update = true)) return
    link.value = null
    env.scope.launch {
        try {
            link.value = linkGoogle(token())
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            link.value = linkResult(LinkView.Failed, "failed")
        } finally {
            linkBusy.value = false
        }
    }
}

fun Core.keepThisWorkspace() {
    telemetry.log("link_end", mapOf("provider" to "google", "ok" to "0", "choice" to "this"))
}

suspend fun Core.useAccountWorkspace(handle: Any): Boolean = withAccountChange {
    val old = workspace.value
    if (!archiveCurrent()) return@withAccountChange false
    val previousUid = (env.account.state.value as? SignInState.SignedIn)?.uid
    if (previousUid != null && !parkOwner(previousUid)) return@withAccountChange false
    if (!env.account.useAccount(handle)) {
        if (previousUid != null) unparkOwner(previousUid)
        return@withAccountChange false
    }
    val uid = (env.account.state.value as? SignInState.SignedIn)?.uid ?: return@withAccountChange false
    val tree = env.account.readTree(uid) ?: return@withAccountChange false
    val record = tree.record?.let { decodeWorkspaceRecord(it) ?: return@withAccountChange false }
    val domain = DomainSync.config()
    val rows = tree.children.mapValues { (key, row) -> domain.fill(key, row, null, tree.children, env.derivedFields) }
    val next = Workspace(record = record, ownerUid = uid, tourDone = old.tourDone || record != null, domainRecords = rows)
    if (!replaceWorkspace(next)) return@withAccountChange false
    telemetry.log("link_end", mapOf("provider" to "google", "ok" to "1", "choice" to "account"))
    true
}
