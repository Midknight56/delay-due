package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.base.SignInState
import java.io.File
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import com.midknightltd.hybridkit.queue.JobStatus

val Core.deviceReady: Boolean
    get() = gate.isReady




fun Core.createWorkspace(name: String, fields: JsonObject = JsonObject(emptyMap())): Boolean = logged("workspace_create", result = ::ok) {
    val clean = name.trim()
    if (clean.codePointCount(0, clean.length) !in 1..60) return@logged false
    if (fields.keys.any { it in WorkspaceRecordSerializer.shellFields }) return@logged false
    save({ current ->
        if (current.record != null) null
        else {
            val time = now()
            val record = WorkspaceRecord(newId(), name = clean, createdAt = time, updatedAt = time, domainFields = fields)
            current.copy(record = record, tourDone = true)
        }
    }, "workspace").also { saved -> if (saved) telemetry.log("workspace_create") }
}

fun Core.renameWorkspace(name: String): Boolean = logged("workspace_edit", result = ::ok) {
    val clean = name.trim()
    if (clean.codePointCount(0, clean.length) !in 1..60) return@logged false
    save({ current ->
        current.record?.let { record ->
            val revision = if ("workspace" in current.unsynced) record.revision else record.revision + 1
            current.copy(record = record.copy(name = clean, revision = revision, updatedAt = now()))
        }
    }, "workspace")
}

fun Core.setTourDone(done: Boolean): Boolean = save({ it.copy(tourDone = done) })

private fun Core.setSyncValue(on: Boolean) {
    telemetry.log("sync_switch", mapOf("on" to if (on) "1" else "0"))
    savePrivate { it.copy(consent = (it.consent ?: Consent(updatedAt = now())).copy(syncOn = on, updatedAt = now())) }
    if (on) {
        env.scope.launch { syncNow() }
    }
}

fun Core.setCloudHelp(on: Boolean) {
    telemetry.log("cloud_switch", mapOf("on" to if (on) "1" else "0"))
    // Off takes back every Send for queued work, and work not yet sent is cancelled (16.A2): a later yes revives none.
    if (!on) env.scope.launch { for (j in env.jobStore.all()) if (j.status == JobStatus.WAITING || j.status == JobStatus.WAITING_QUOTA) env.jobStore.remove(j.id) }
    savePrivate { it.copy(consent = (it.consent ?: Consent(updatedAt = now())).copy(cloudHelpOn = on, fileGrants = if (on) it.consent?.fileGrants.orEmpty() else emptyList(), updatedAt = now())) }
}

fun Core.answerEligibility(adult: Boolean, country: String?) {
    savePrivate {
        it.copy(
            consent = (it.consent ?: Consent(updatedAt = now())).copy(
                adult = if (adult) "yes" else "no",
                currentCountry = country,
                updatedAt = now(),
            ),
        )
    }
}



fun Core.setSync(on: Boolean) = logged("sync_change", mapOf("on" to if (on) "1" else "0"), { "success" }) {
    setSyncValue(on)
}

private suspend fun Account.deleteCollection(path: String, kind: String, domain: DomainSync): Boolean {
    while (true) {
        val pending = listIds(path) ?: return false
        if (pending.isEmpty()) return true
        for (id in pending) {
            val child = "$path/$id"
            for (nested in domain.children(kind)) {
                if (!deleteCollection("$child/$nested", nested, domain)) return false
            }
            if (!delete(child)) return false
        }
    }
}

suspend fun Core.deleteMyData(cloud: Boolean): Boolean = withAccountChange {
    telemetry.log("delete_data_start")
    if (cloud) {
        val acc = env.account
        if (!online) return@withAccountChange false
        val uid = (acc.ensure(true) as? SignInState.SignedIn)?.uid ?: return@withAccountChange false
        val workspaces = "users/$uid/workspaces"
        // The marker first, once: after it the rules refuse every record write from any device (16.A4).
        // A refused marker gets a fresh session and one more try (18 Nov emulator: refused for the rest of the app run).
        val marker = "users/$uid/deletion/marker"
        if (!acc.markDeletion(marker)) {
            acc.refreshSession()
            if (!acc.markDeletion(marker)) return@withAccountChange false
        }
        val domain = DomainSync.config()
        for (id in acc.listIds(workspaces) ?: return@withAccountChange false) {
            val root = "$workspaces/$id"
            for (kind in listOf("jobs") + domain.roots()) {
                if (!acc.deleteCollection("$root/$kind", kind, domain)) return@withAccountChange false
            }
            if (!acc.delete(root)) return@withAccountChange false
        }
        if (acc.listIds(workspaces)?.isEmpty() != true) return@withAccountChange false
        if (!acc.deleteUser()) return@withAccountChange false
    }
    // The kit's stores on this device: the queue's jobs (they hold the exact text that would go up), the ledger file,
    // every key value pref (the device id among them) and Firestore's offline cache. Every step runs even when one
    // fails; the app's own files go either way, and a failed step makes the delete report false.
    val kitDone = runCatching {
        com.midknightltd.hybridkit.core.deleteDeviceData(stores = listOf(env.prefs), ledger = env.ledgerStore, queue = queue, cache = env.localCache)
    }.isSuccess
    deleteAllData()
    val copiesDone = env.shareDir?.let { File(it, "export").deleteRecursively() } ?: true
    kitDone && copiesDone
}


fun Core.deleteAllData() {
    clearWorkspace()
    telemetry.log("delete_data_end", mapOf("ok" to "1"))
    telemetry.clear()
}

internal inline fun <T> Core.logged(base: String, params: Map<String, Any> = emptyMap(), result: (T) -> String, block: () -> T): T {
    telemetry.log("${base}_start", params)
    val out = try { block() } catch (e: Throwable) { telemetry.log("${base}_end", params + ("result" to "failed")); throw e }
    telemetry.log("${base}_end", params + ("result" to result(out)))
    return out
}

private fun ok(b: Boolean) = if (b) "success" else "failed"
