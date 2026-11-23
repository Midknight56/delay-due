package com.midknightltd.delaydue.data

import com.midknightltd.hybridkit.base.KitFirebase
import com.midknightltd.hybridkit.base.SignInState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull

data class OtherWorkspace(val count: Int, val savedAt: String?, val name: String? = null)

sealed interface LinkOut {
    data object Linked : LinkOut
    data class Collision(val handle: Any) : LinkOut
    data object Cancelled : LinkOut
    data object Failed : LinkOut
}

data class CloudTree(val record: JsonObject?, val children: Map<String, JsonObject> = emptyMap())

enum class DomainWrite { ACKNOWLEDGED, CONFLICT, REFUSED }

interface Account {
    val state: StateFlow<SignInState>
    val isFreshEmptyMemoryRemote: Boolean get() = false
    suspend fun ensure(online: Boolean): SignInState
    suspend fun write(path: String, data: JsonObject): Boolean
    suspend fun applyDomain(path: String, before: JsonObject?, after: JsonObject?): DomainWrite
    suspend fun delete(path: String): Boolean
    suspend fun listIds(collection: String): List<String>?
    suspend fun deleteUser(): Boolean
    /** Writes the deletion marker at [path] with the server time when the server does not have it yet (16.A4). */
    suspend fun markDeletion(path: String): Boolean
    /**
     * A fresh sign in token and a new connection to the database, as a new app run has. On the emulator on 18 Nov the
     * marker read was refused (PERMISSION_DENIED) for the rest of one app run, Try again included, and a new run passed.
     */
    suspend fun refreshSession() {}
    suspend fun signOut()
    suspend fun linkGoogle(idToken: String): LinkOut
    suspend fun peekWorkspace(handle: Any): OtherWorkspace?
    suspend fun useAccount(handle: Any): Boolean
    suspend fun readTree(uid: String): CloudTree?
    /** One document as the server holds it now (never the cache), or null when it is not there or cannot be read. */
    suspend fun read(path: String): JsonObject? = null
}

open class LocalOnlyAccount(initial: SignInState = SignInState.NeedsSignal, var acceptWrites: Boolean = false) : Account {
    private val s = MutableStateFlow(initial)
    override val state: StateFlow<SignInState> get() = s
    val written = mutableMapOf<String, JsonObject>()
    override val isFreshEmptyMemoryRemote: Boolean get() = written.isEmpty()

    override suspend fun ensure(online: Boolean): SignInState = s.value

    override suspend fun read(path: String): JsonObject? {
        if (!acceptWrites) return null
        val domain = DomainSync.config()
        val target = domain.target(path) ?: return null
        return written[path]?.takeIf { domain.allows(target, it) }
    }

    override suspend fun write(path: String, data: JsonObject): Boolean {
        if (!acceptWrites) return false
        if (!rulesAllow(path, data)) return false
        written[path] = data
        return true
    }

    private fun rulesAllow(path: String, data: JsonObject): Boolean {
        val domain = DomainSync.config()
        val target = domain.target(path) ?: return false
        if (!domain.allows(target, data)) return false
        if ("${path.substringBefore("/workspaces/")}/deletion/marker" in written) return false
        if (target.kind != "workspace") return path.substringBeforeLast('/').substringBeforeLast('/') in written
        val old = written[path] ?: return true
        val revision = (old["revision"] as? JsonPrimitive)?.content?.toIntOrNull() ?: return false
        return listOf("id", "schema_version", "created_at").all { data[it] == old[it] } &&
            data["revision"] == JsonPrimitive(revision + 1)
    }

    override suspend fun applyDomain(path: String, before: JsonObject?, after: JsonObject?): DomainWrite {
        if (!acceptWrites) return DomainWrite.REFUSED
        val domain = DomainSync.config()
        val target = domain.target(path)?.takeIf { it.collection != null } ?: return DomainWrite.REFUSED
        val current = written[path]
        val result = checkDomainWrite(domain, target, before, after, current)
        if (result != null) return result
        if (after == null) written.remove(path)
        else {
            if (!rulesAllow(path, after)) return DomainWrite.REFUSED
            written[path] = after
        }
        return DomainWrite.ACKNOWLEDGED
    }

    override suspend fun delete(path: String): Boolean {
        if (!acceptWrites) return false
        written.remove(path)
        log += Logged("delete", path, null)
        return true
    }

    /** Every delete, in order (tests save it for the rules replay). */
    data class Logged(val op: String, val path: String, val data: Map<String, Any?>?)
    val log = mutableListOf<Logged>()

    override suspend fun listIds(collection: String): List<String>? =
        if (!acceptWrites) null else written.keys.filter {
            it.startsWith("$collection/") && it.removePrefix("$collection/").none { c -> c == '/' }
        }.map { it.substringAfterLast('/') }

    /** Test hook: this app run's session is refused until [refreshSession] (the emulator fault of 18 Nov). */
    var staleSession = false
    var refreshes = 0
    override suspend fun refreshSession() { refreshes++; staleSession = false }

    override suspend fun markDeletion(path: String): Boolean {
        if (!acceptWrites || staleSession) return false
        if (path !in written) {
            written[path] = JsonObject(mapOf("schema_version" to kotlinx.serialization.json.JsonPrimitive(1)))
            log += Logged("set", path, deletionFields())
        }
        return true
    }

    var userDeleted = false
    /** Test hook: the sign in cannot be deleted (Firebase "requires recent login"). */
    var refuseUserDelete = false
    override suspend fun deleteUser(): Boolean {
        if (!acceptWrites || refuseUserDelete) return false
        userDeleted = true
        s.value = SignInState.Unknown
        return true
    }

    override suspend fun signOut() {
        s.value = SignInState.Unknown
    }

    /** Test hook: another person signs in on this device (R26). */
    fun signInAs(uid: String, email: String? = null) { s.value = SignInState.SignedIn(uid, email) }

    var linkAnswer: LinkOut = LinkOut.Failed
    var other: OtherWorkspace? = null
    val trees = mutableMapOf<String, CloudTree>()

    override suspend fun linkGoogle(idToken: String): LinkOut = linkAnswer.also {
        if (it == LinkOut.Linked) s.value = SignInState.SignedIn((s.value as? SignInState.SignedIn)?.uid ?: "uid-test", "person@gmail.com")
    }
    override suspend fun peekWorkspace(handle: Any): OtherWorkspace? = other
    override suspend fun useAccount(handle: Any): Boolean {
        s.value = SignInState.SignedIn("uid-other", "person@gmail.com")
        return true
    }
    override suspend fun readTree(uid: String): CloudTree? {
        if (!acceptWrites) return null
        val prefix = "users/$uid/workspaces/"
        val seeded = trees.entries.firstOrNull { it.key.startsWith(prefix) }
        val root = written.entries.filter { it.key.startsWith(prefix) && it.key.count { ch -> ch == '/' } == 3 }
            .maxByOrNull { (it.value["updated_at"] as? JsonPrimitive)?.content.orEmpty() }
        val path = seeded?.key ?: root?.key ?: return CloudTree(null)
        val record = (seeded?.value?.record ?: root?.value) ?: return CloudTree(null)
        val domain = DomainSync.config()
        val target = domain.target(path) ?: return null
        if (!domain.allows(target, record)) return null
        val children = readDomainChildren(path) ?: return null
        val supplied = seeded?.value?.children.orEmpty()
        for ((key, value) in supplied) {
            val child = domain.target("$path/$key")?.takeIf { it.collection != null } ?: return null
            if (!domain.allows(child, value)) return null
        }
        return CloudTree(record, children + supplied)
    }
}

class FirestoreAccount(private val kit: KitFirebase) : Account {
    override val state: StateFlow<SignInState> get() = kit.signInState
    override suspend fun ensure(online: Boolean): SignInState = kit.ensureSignedIn(online)

    override suspend fun write(path: String, data: JsonObject): Boolean = runCatching {
        val domain = DomainSync.config()
        val target = domain.target(path) ?: return false
        if (!domain.allows(target, data)) return false
        kit.firestore.document(path).set(cloudMap(data)).await()
        true
    }.getOrDefault(false)

    override suspend fun applyDomain(path: String, before: JsonObject?, after: JsonObject?): DomainWrite = runCatching {
        val domain = DomainSync.config()
        val target = domain.target(path)?.takeIf { it.collection != null } ?: return DomainWrite.REFUSED
        val ref = kit.firestore.document(path)
        kit.firestore.runTransaction { tx ->
            val current = tx.get(ref).data?.let(::json)
            val result = checkDomainWrite(domain, target, before, after, current)
            if (result != null) result
            else {
                if (after == null) tx.delete(ref) else tx.set(ref, cloudMap(after))
                DomainWrite.ACKNOWLEDGED
            }
        }.await()
    }.getOrDefault(DomainWrite.REFUSED)

    override suspend fun delete(path: String): Boolean = runCatching {
        kit.firestore.document(path).delete().await()
        true
    }.getOrDefault(false)

    /** From the server, never the cache: Delete my data must see what the account really holds (web getDocsFromServer). */
    override suspend fun listIds(collection: String): List<String>? = runCatching {
        kit.firestore.collection(collection).get(com.google.firebase.firestore.Source.SERVER).await().documents.map { it.id }
    }.getOrNull()

    override suspend fun markDeletion(path: String): Boolean = runCatching {
        val ref = kit.firestore.document(path)
        if (!ref.get(com.google.firebase.firestore.Source.SERVER).await().exists()) ref.set(deletionFields()).await()
        true
    }.getOrDefault(false)

    override suspend fun refreshSession() {
        runCatching { kit.auth.currentUser?.getIdToken(true)?.await() }
        runCatching { kit.firestore.disableNetwork().await() }
        runCatching { kit.firestore.enableNetwork().await() }
    }

    override suspend fun deleteUser(): Boolean = runCatching {
        kit.auth.currentUser?.delete()?.await()
        true
    }.getOrDefault(false)

    override suspend fun signOut() = kit.signOut()

    override suspend fun linkGoogle(idToken: String): LinkOut = when (val r = kit.linkGoogle(idToken)) {
        is com.midknightltd.hybridkit.base.LinkResult.Linked -> LinkOut.Linked
        is com.midknightltd.hybridkit.base.LinkResult.InUse -> LinkOut.Collision(r.credential)
        com.midknightltd.hybridkit.base.LinkResult.Cancelled -> LinkOut.Cancelled
        is com.midknightltd.hybridkit.base.LinkResult.Failed -> LinkOut.Failed
    }

    override suspend fun peekWorkspace(handle: Any): OtherWorkspace? =
        kit.peek(handle as com.google.firebase.auth.AuthCredential) { db, uid ->
            val newest = latestWorkspace(db, uid)
            if (newest == null) OtherWorkspace(0, null)
            else {
                val jobs = newest.reference.collection("jobs").get(com.google.firebase.firestore.Source.SERVER).await().size()
                OtherWorkspace(1 + jobs, newest.getString("updated_at"), newest.getString("name"))
            }
        }

    private suspend fun latestWorkspace(db: com.google.firebase.firestore.FirebaseFirestore, uid: String) =
        db.collection("users/$uid/workspaces")
            .orderBy("updated_at", com.google.firebase.firestore.Query.Direction.DESCENDING)
            .limit(1)
            .get(com.google.firebase.firestore.Source.SERVER)
            .await().documents.firstOrNull()

    override suspend fun useAccount(handle: Any): Boolean =
        kit.signInWith(handle as com.google.firebase.auth.AuthCredential) is SignInState.SignedIn

    override suspend fun read(path: String): JsonObject? = runCatching {
        val domain = DomainSync.config()
        val target = domain.target(path) ?: return null
        kit.firestore.document(path).get(com.google.firebase.firestore.Source.SERVER).await().data
            ?.let(::json)?.takeIf { domain.allows(target, it) }
    }.getOrNull()

    override suspend fun readTree(uid: String): CloudTree? = runCatching {
        val root = latestWorkspace(kit.firestore, uid) ?: return CloudTree(null)
        val domain = DomainSync.config()
        val target = domain.target(root.reference.path) ?: return null
        val record = root.data?.let(::json)?.takeIf { domain.allows(target, it) } ?: return null
        val children = readDomainChildren(root.reference.path) ?: return null
        CloudTree(record, children)
    }.getOrNull()

    /** A Firestore document as the app's JSON: a time becomes its ISO text, as the app stores it. */
    private fun json(m: Map<String, Any?>): JsonObject = JsonObject(m.mapValues { (_, v) -> element(v) })

    private fun element(v: Any?): JsonElement = when (v) {
        null -> JsonNull
        is com.google.firebase.Timestamp -> JsonPrimitive(v.toDate().toInstant().toString())
        is String -> JsonPrimitive(v)
        is Boolean -> JsonPrimitive(v)
        is Number -> JsonPrimitive(v)
        is Map<*, *> -> JsonObject(v.entries.associate { (k, x) -> k.toString() to element(x) })
        is List<*> -> JsonArray(v.map { element(it) })
        else -> JsonPrimitive(v.toString())
    }

    private fun cloudMap(o: JsonObject): Map<String, Any?> = cloudFields(o)
}

private fun checkDomainWrite(
    domain: DomainSync, target: DomainSync.Target, before: JsonObject?, after: JsonObject?, current: JsonObject?,
): DomainWrite? = when {
    after != null && !domain.allows(target, after) -> DomainWrite.REFUSED
    current != null && !domain.allows(target, current) -> DomainWrite.REFUSED
    current == after -> DomainWrite.ACKNOWLEDGED
    current != before -> DomainWrite.CONFLICT
    else -> null
}

/**
 * A record as Firestore fields. Times stay the ISO text the app stores: firebase/firestore.rules checks them with
 * ts(v), which needs "v is string", so a Timestamp is refused (PERMISSION_DENIED on every workspace).
 * Whole numbers stay whole, for the rules' "is int".
 */
internal fun cloudFields(o: JsonObject): Map<String, Any?> = o.mapValues { plainField(it.value) }

private fun plainField(e: JsonElement): Any? = when (e) {
    is JsonNull -> null
    is JsonObject -> cloudFields(e)
    is JsonArray -> e.map { plainField(it) }
    is JsonPrimitive -> when {
        e.isString -> e.content
        e.booleanOrNull != null -> e.booleanOrNull
        e.longOrNull != null -> e.longOrNull
        e.doubleOrNull != null -> e.doubleOrNull
        else -> e.content
    }
}

/** The deletion marker as the rules want it: schema_version 1 and started_at equal to the server's request time. */
internal fun deletionFields(): Map<String, Any?> =
    mapOf("schema_version" to 1, "started_at" to com.google.firebase.firestore.FieldValue.serverTimestamp())
