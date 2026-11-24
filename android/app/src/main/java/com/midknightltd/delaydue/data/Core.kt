package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.hybridkit.ai.CloudSwitch
import com.midknightltd.hybridkit.ai.HybridRouter
import com.midknightltd.hybridkit.ai.ModelEngine
import com.midknightltd.hybridkit.base.ModelConfig
import com.midknightltd.hybridkit.base.SignInState
import com.midknightltd.hybridkit.core.Clock
import com.midknightltd.hybridkit.core.KeyValueStore
import com.midknightltd.hybridkit.core.SignalSource
import com.midknightltd.hybridkit.gate.DeviceModelControl
import com.midknightltd.hybridkit.gate.ModelGate
import com.midknightltd.hybridkit.ledger.HybridLedger
import com.midknightltd.hybridkit.ledger.LedgerStore
import com.midknightltd.hybridkit.preview.DenyList
import com.midknightltd.hybridkit.preview.DenyRule
import com.midknightltd.hybridkit.preview.PayloadLog
import com.midknightltd.hybridkit.preview.PreviewPresenter
import com.midknightltd.hybridkit.preview.WhatGoesUp
import com.midknightltd.hybridkit.queue.CloudQueue
import com.midknightltd.hybridkit.queue.ExponentialBackoff
import com.midknightltd.hybridkit.queue.JobStore
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

class Env(
    val store: DeviceStore,
    val account: Account,
    val engine: ModelEngine,
    val deviceControl: DeviceModelControl,
    val prefs: KeyValueStore,
    val signal: SignalSource,
    val configValue: (String) -> String?,
    val refreshConfig: suspend () -> Boolean,
    val ledgerStore: LedgerStore,
    val jobStore: JobStore,
    val clock: Clock,
    val deviceId: String,
    val scope: CoroutineScope,
    val today: () -> String = { java.time.LocalDate.now().toString() },
    /** Debug builds and tests refuse an event or value outside the shared event tables; a release drops it. */
    val strictEvents: Boolean = true,
    /** The app's cache folder: export/ holds shared copies. */
    val shareDir: java.io.File? = null,
    /** The kit's cloud cache on this device (Firestore's offline cache); Delete my data clears it. */
    val localCache: com.midknightltd.hybridkit.core.LocalCache? = null,
    /** Gets a fresh App Check token (kit V48: one refresh, then the job is tried once more). */
    val refreshAppCheck: (suspend () -> Unit)? = null,
    val derivedFields: DerivedFields? = null,
)

class Core(val env: Env) {
    companion object {
        /** The in app Remote Config defaults: the same values as firebase/remoteconfig.template.json (a test holds them equal). */
        val remoteDefaults: Map<String, String> = mapOf(
            "cloud_enabled" to "false",
            "cloud_allowed_countries" to "[\"US\",\"CA\",\"AU\",\"NZ\",\"JM\"]",
            "cloud_policy_version" to "1",
            "cloud_models_light" to "gemini-3.5-flash-lite,gemini-3.8-flash",
            "cloud_models_heavy" to "gemini-3.5-flash-lite,gemini-4-hydrogen,gemini-3.8-flash",
            "queue_min_gap_ms" to "4000",
        )

        /** The models the app may name: shared/tables/model-allowlist.json. */
        val allowList: Set<String> by lazy {
            Json.parseToJsonElement(Shared.text("tables/model-allowlist.json")).jsonArray.map { it.jsonPrimitive.content }.toSet()
        }

        // The code table is a privacy check: a missing or broken table stops the app start, it never turns the check off.
        private fun codeRules(): List<DenyRule> = try {
            DenyRule.fromCodeTable(Shared.text("tables/personal_codes.json"))
        } catch (e: Exception) {
            throw IllegalStateException("shared/tables/personal_codes.json is missing or unreadable: ${e.message}", e)
        }
    }

    private val ws = MutableStateFlow(env.store.loadWorkspace())
    val workspace: StateFlow<Workspace> = ws.asStateFlow()

    private val priv = MutableStateFlow(env.store.loadPrivate())
    val privateData: StateFlow<PrivateData> = priv.asStateFlow()

    val writeError = MutableStateFlow<String?>(null)

    /** Set when a saved file exists but could not be read: nothing is saved until [reload] reads it (FileStore). */
    val loadProblem = MutableStateFlow(env.store.loadProblem)

    /** "Try again" on the load error: read the saved files again. */
    fun reload() = synchronized(wsLock) {
        publishWorkspace(env.store.loadWorkspace())
        priv.value = env.store.loadPrivate()
        loadProblem.value = env.store.loadProblem
    }
    private val problemsFlow = MutableStateFlow<Map<String, List<String>>>(emptyMap())
    val syncProblems: StateFlow<Map<String, List<String>>> = problemsFlow.asStateFlow()

    /** R27: rows changed here and on another device since the last sync. Both versions are kept until the person picks. */
    private val conflictsFlow = MutableStateFlow<Set<String>>(emptySet())
    val conflicts: StateFlow<Set<String>> = conflictsFlow.asStateFlow()

    /** The phone model's own words after its last try (spec A 11): busy, or its battery share used. Null after an answer. */
    internal val deviceNoteFlow = MutableStateFlow<String?>(null)
    val deviceNote: StateFlow<String?> = deviceNoteFlow.asStateFlow()

    /** True while the app is the top foreground app. MainActivity sets it on start and stop (spec A 11, BACKGROUND_USE_BLOCKED). */
    val inFront = MutableStateFlow(true)

    /**
     * S19 Link Google: its answer and whether it is out. Kept in the core, not the screen, so an activity made again while
     * the Google picker is up (a restart) still gets the answer and shows it.
     */
    val link = MutableStateFlow<LinkView?>(null)
    val linkBusy = MutableStateFlow(false)

    /** The screen stack (ui NavState), kept here for the same reason: a restart stays on the screen it was on. */
    var navHolder: Any? = null

    val defaults: Map<String, String> = remoteDefaults

    val config = ModelConfig(env.configValue, defaults, allowList)

    /** A number from Remote Config, or its in app default. */

    /** Checks a model answer against its shared schema file (bounds included). */
    val guard = com.midknightltd.hybridkit.guard.SchemaGuard { path -> Shared.text("schemas/$path") }

    val gate = ModelGate(env.deviceControl, env.prefs) { config.deviceOption() }
    val ledger = HybridLedger(env.ledgerStore, env.clock)

    val router = HybridRouter(
        engine = env.engine,
        gate = gate,
        signal = env.signal,
        cloud = CloudSwitch { config.cloudOn(cloudHelpPasses()) },
        clock = env.clock,
        listener = object : com.midknightltd.hybridkit.ai.RunListener {
            override suspend fun onRun(record: com.midknightltd.hybridkit.ai.RunRecord) { ledger.onRun(record); logReject(record) }
        },
    )

    /** The app's events, as web logs them: kept in memory on this device only, cleared by Delete my data. */
    val telemetry = com.midknightltd.hybridkit.telemetry.Telemetry(
        com.midknightltd.hybridkit.telemetry.parseEventsTable(eventsTable().toString()),
        strict = env.strictEvents,
        featureIds = router::featureIds,
    )

    data class SheetRequest(val payload: com.midknightltd.hybridkit.preview.Payload, val answer: CompletableDeferred<com.midknightltd.hybridkit.preview.Decision>)
    val sheetFlow = MutableStateFlow<SheetRequest?>(null)
    /** One What goes up sheet at a time: a second ask waits its turn (a second sheet overwrote the first, which waited forever). */
    private val sheetTurn = kotlinx.coroutines.sync.Mutex()

    val whatGoesUp = WhatGoesUp(
        prefs = env.prefs,
        deny = DenyList(
            listOf(
                DenyRule("email", Regex("""[\w.+-]+@[\w-]+\.[\w.]+""")),
                DenyRule(
                    "phone", Regex("""\+?\d[\d\p{Zs}()-]{7,}\d"""),
                    allow = listOf(Regex("""\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])""")),
                ),
            ) + codeRules(),
        ).apply { setValues(DomainSync.config().storedPersonalValues(ws.value.domainRecords.values)) },
        log = PayloadLog(env.prefs),
        clock = env.clock,
        presenter = PreviewPresenter { payload -> sheetTurn.withLock {
            val req = SheetRequest(payload, CompletableDeferred())
            sheetFlow.value = req
            try {
                req.answer.await().also { d ->
                    val kind = when (payload.attachments.firstOrNull()?.kind) { "image" -> "photo"; "pdf" -> "pdf"; else -> "text" }
                    telemetry.log(if (d == com.midknightltd.hybridkit.preview.Decision.SEND) "preview_send" else "preview_not_now",
                        mapOf("feature" to featureCode(payload.feature), "kind" to kind))
                }
            } finally { sheetFlow.value = null }
        } },
    )

    val queue = CloudQueue(
        store = env.jobStore,
        // R39: attempt 20 is the last automatic one; attempt 21 needs Try now (runNow). Web sets maxAttempts 20 too.
        policy = ExponentialBackoff(failAfterTries = 20),
        // R10: a run that lapsed with no saved answer may have reached the cloud: held as uncertain until Try now.
        holdLapsed = true,
        models = { kind -> config.models(if (kind == SECOND_READER) "cloud_models_light" else "cloud_models_heavy") },
        deviceId = env.deviceId,
        clock = env.clock,
        hasStandingYes = { false },
        // Kit V48: after an App Check or sign in failure, a fresh App Check token and sign in, then one more try.
        refreshAuth = { runCatching { env.refreshAppCheck?.invoke() }; env.account.ensure(true) },
    )

    init {
        AppFeatures.forEach(router::register)
        registerModelTest()
        registerCaseReaders()
        registerTariff()
        registerLetter()
    }

    val prefs: Prefs get() = priv.value.prefs ?: Prefs(deviceId = env.deviceId)
    val consent: Consent get() = priv.value.consent ?: Consent(updatedAt = now())

    val online: Boolean get() = env.signal.online.value
    val waitingCount: Int get() = ws.value.unsynced.size
    val syncWords: String get() = syncChipWords(consent.syncOn, env.account.state.value is SignInState.SignedIn, waitingCount)

    private val stampFormatter = java.time.format.DateTimeFormatter.ofPattern("uuuu-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(java.time.ZoneOffset.UTC)
    fun now(): String = stampFormatter.format(Instant.ofEpochMilli(env.clock.nowMs()))
    fun today(): String = env.today()
    fun newId(): String = UUID.randomUUID().toString().lowercase()

    val cloudCountries: List<String> by lazy {
        runCatching {
            val root = Shared.json("rules/cloud-regions.json")
            root["codes"]?.jsonArray?.map { it.jsonPrimitive.content } ?: emptyList()
        }.getOrDefault(emptyList())
    }

    fun cloudHelpPasses(): Boolean {
        val c = consent
        return c.cloudHelpOn && c.adult == "yes" && (c.currentCountry?.let { it in cloudCountries } ?: false) && allowedListMatches()
    }

    /**
     * T38: the fetched `cloud_allowed_countries` must be the same list as shared rules/cloud-regions.json. A list that
     * differs or does not parse keeps every cloud path closed (as web consent.ts cloudClosed, reason allowed_list).
     */
    fun allowedListMatches(): Boolean {
        val raw = env.configValue("cloud_allowed_countries") ?: defaults["cloud_allowed_countries"] ?: return false
        val arr = runCatching { kotlinx.serialization.json.Json.parseToJsonElement(raw) as? kotlinx.serialization.json.JsonArray }.getOrNull() ?: return false
        val codes = arr.map { (it as? kotlinx.serialization.json.JsonPrimitive)?.takeIf { p -> p.isString }?.content?.uppercase() ?: return false }
        return codes.sorted() == cloudCountries.map { it.uppercase() }.sorted()
    }

    private val startJob = java.util.concurrent.atomic.AtomicReference<kotlinx.coroutines.Job?>(null)

    /**
     * The launch start, once per core, in the core's own scope: an activity made again while it runs does not stop it
     * (20 Nov emulator: "settings fetch failed: ForgottenCoroutineScopeException"). The screen calls this, not [start].
     */
    fun launchStart(): kotlinx.coroutines.Job {
        startJob.get()?.let { return it }
        val job = env.scope.launch(start = kotlinx.coroutines.CoroutineStart.LAZY) {
            start()
            startSecondReaderRetries()
            if (online) env.scope.launch { reviewPendingSecondReaders() }
        }
        return if (startJob.compareAndSet(null, job)) job.also { it.start() } else { job.cancel(); startJob.get()!! }
    }

    /**
     * Signal seen by the screen: [onSignal] in the core's scope, after the launch start, so a launch with signal fetches
     * the settings once (it fetched twice, 27 ms apart, in 5 of 5 release starts on 20 Nov).
     */
    private var previousSignal: Boolean? = null

    @Synchronized
    fun observeSignal(online: Boolean) {
        val reconnected = online && previousSignal == false
        previousSignal = online
        val launch = launchStart()
        if (reconnected) env.scope.launch { launch.join(); onSignal() }
    }

    suspend fun start() {
        val onlineAtStart = online
        // As web (consent.ts makes the record at first start): the screens read the saved record, so it must exist.
        if (priv.value.consent == null) savePrivate { it.copy(consent = Consent(updatedAt = now())) }
        gate.refresh()
        if (onlineAtStart) {
            if (env.refreshConfig()) config.markFresh()
            val s = env.account.ensure(true)
            if (s is SignInState.SignedIn) syncNow()
        }
    }

    suspend fun onSignal() {
        if (!online) return
        if (!config.freshThisSession && env.refreshConfig()) config.markFresh()
        if (env.account.ensure(true) is SignInState.SignedIn) syncNow()
        reviewPendingSecondReaders()
        // A signal coming back runs queued work only while the cloud is open (16.A2); each send checks its grant too.
        if (cloudOpen()) queue.runDue(true)
    }


    private val wsLock = Any()
    private var savingWorkspace = false

    fun save(change: (Workspace) -> Workspace?, vararg dirty: String): Boolean {
        val saved = synchronized(wsLock) {
            if (loadProblem.value != null || savingWorkspace) return false
            val changed = change(ws.value) ?: return false
            val bases = domainBases(ws.value, changed, dirty) ?: return false
            saveLocked(changed.copy(unsynced = changed.unsynced + dirty, domainBases = bases))
        }
        if (saved && dirty.isNotEmpty() && consent.syncOn) env.scope.launch { syncNow() }
        return saved
    }

    private fun domainBases(previous: Workspace, changed: Workspace, dirty: Array<out String>): Map<String, JsonObject?>? {
        val keys = dirty.filter { it != "workspace" }
        if (keys.isEmpty()) return changed.domainBases
        val workspaceId = changed.record?.id ?: return null
        val domain = DomainSync.config()
        val bases = changed.domainBases.toMutableMap()
        for (key in keys) {
            val target = domain.target("users/device/workspaces/$workspaceId/$key") ?: return null
            if (target.collection == null) return null
            val next = changed.domainRecords[key]?.let { domain.body(target, it) }
            if (next != null && !domain.allows(target, next)) return null
            if (key !in previous.unsynced) {
                bases[key] = previous.domainRecords[key]?.let { domain.body(target, it) }
            }
        }
        return bases
    }

    /** Saves an app record and its pending change together. A null record journals a delete. */
    fun recordDomainChange(key: String, record: JsonObject?, workspaceId: String? = null): Boolean = save({ current ->
        if (workspaceId != null && current.record?.id != workspaceId) null
        else current.copy(domainRecords = if (record == null) current.domainRecords - key else current.domainRecords + (key to record))
    }, key)

    private fun saveLocked(next: Workspace): Boolean {
        savingWorkspace = true
        return try {
            env.store.saveWorkspace(next)
            publishWorkspace(next)
            writeError.value = null
            true
        } catch (e: Exception) {
            writeError.value = e.message ?: "write failed"
            false
        } finally {
            savingWorkspace = false
        }
    }

    private fun publishWorkspace(next: Workspace) {
        if (next.domainRecords != ws.value.domainRecords) {
            whatGoesUp.deny.setValues(DomainSync.config().storedPersonalValues(next.domainRecords.values))
        }
        ws.value = next
    }

    fun savePrivate(change: (PrivateData) -> PrivateData): Boolean = synchronized(wsLock) {
        if (loadProblem.value != null) return false
        runCatching {
            val next = change(priv.value)
            env.store.savePrivate(next)
            priv.value = next
        }.isSuccess
    }

    fun replaceWorkspace(next: Workspace): Boolean = save({ next })

    internal fun clearWorkspace() = synchronized(wsLock) {
        env.store.clear()
        publishWorkspace(Workspace())
        priv.value = PrivateData()
        loadProblem.value = null
        writeError.value = null
        problemsFlow.value = emptyMap()
        conflictsFlow.value = emptySet()
        link.value = null
    }

    private val syncLock = Mutex()

    internal suspend fun <T> withAccountChange(action: suspend () -> T): T =
        syncLock.withLock { action() }

    suspend fun syncNow() = withAccountChange {
        if (!online || loadProblem.value != null) return@withAccountChange
        val signed = env.account.state.value as? SignInState.SignedIn ?: return@withAccountChange
        val owner = ws.value.ownerUid
        if (owner != null && owner != signed.uid && !parkOwner(owner)) return@withAccountChange
        if (!unparkOwner(signed.uid)) return@withAccountChange
        if (!consent.syncOn) return@withAccountChange
        if (ws.value.ownerUid == null && !save({ it.copy(ownerUid = signed.uid) })) return@withAccountChange

        val snapshot = ws.value
        val record = snapshot.record ?: return@withAccountChange
        if ("workspace" in snapshot.unsynced) syncWorkspace(signed.uid, snapshot, record)
        val current = ws.value
        if (!syncsWorkspace(signed.uid, record.id, current) || "workspace" in current.unsynced) return@withAccountChange
        if (DomainSync.config().roots().isEmpty()) return@withAccountChange
        pushDomain(signed.uid, record.id, current)
        pullDomain(signed.uid, record.id)
    }

    private fun syncsWorkspace(uid: String, id: String, current: Workspace) =
        consent.syncOn && (env.account.state.value as? SignInState.SignedIn)?.uid == uid &&
            current.ownerUid == uid && current.record?.id == id

    private suspend fun syncWorkspace(uid: String, snapshot: Workspace, sent: WorkspaceRecord) {
        when (val write = cloudRecord(uid, "workspace", snapshot)) {
            is CloudRecord.Bad -> problemsFlow.value = problemsFlow.value + ("workspace" to write.problems)
            is CloudRecord.Ok -> {
                val accepted = env.account.write(write.path, write.data)
                val remote = if (accepted) null else env.account.read(write.path)
                if (accepted || remote == write.data) {
                    synchronized(wsLock) {
                        val current = ws.value
                        val record = current.record ?: return@synchronized
                        if (record.id != sent.id || current.ownerUid != uid) return@synchronized
                        val next = if (record == sent) current.copy(unsynced = current.unsynced - "workspace")
                        else current.copy(record = record.copy(revision = maxOf(record.revision, sent.revision + 1)))
                        if (saveLocked(next)) {
                            conflictsFlow.value -= "workspace"
                            problemsFlow.value -= "workspace"
                        }
                    }
                } else if ((revisionOf(remote) ?: 0) >= sent.revision) {
                    conflictsFlow.value += "workspace"
                }
            }
            null -> Unit
        }
    }

    private suspend fun pushDomain(uid: String, id: String, snapshot: Workspace) {
        val domain = DomainSync.config()
        val root = "users/$uid/workspaces/$id"
        val held = mutableSetOf<String>()
        val keys = (snapshot.unsynced - "workspace").sortedBy { key ->
            val level = key.count { it == '/' }
            if (key in snapshot.domainRecords) level else -level
        }
        for (key in keys) {
            if (!syncsWorkspace(uid, id, ws.value)) return
            if (held.any { key.startsWith("$it/") }) continue
            val path = "$root/$key"
            val target = domain.target(path)?.takeIf { it.collection != null } ?: continue
            val sent = snapshot.domainRecords[key]
            val base = snapshot.domainBases[key]
            val revision = revisionOf(base)?.plus(1).takeIf { target.kind == "cases" }
            val write = if (sent != null && revision != null) JsonObject(sent + ("revision" to JsonPrimitive(revision))) else sent
            val after = write?.let { domain.body(target, it) }
            when (env.account.applyDomain(path, base, after)) {
                DomainWrite.ACKNOWLEDGED -> synchronized(wsLock) {
                    val current = ws.value
                    if (!syncsWorkspace(uid, id, current)) return@synchronized
                    val next = if (current.domainRecords[key] == sent) {
                        current.copy(
                            unsynced = current.unsynced - key, domainBases = current.domainBases - key,
                            domainRecords = if (write == null) current.domainRecords else current.domainRecords + (key to write),
                        )
                    } else current.copy(domainBases = current.domainBases + (key to after))
                    if (saveLocked(next)) {
                        conflictsFlow.value -= key
                        problemsFlow.value -= key
                    }
                }
                DomainWrite.CONFLICT -> {
                    held += key
                    conflictsFlow.value += key
                }
                DomainWrite.REFUSED -> problemsFlow.value = problemsFlow.value + (key to listOf("Cloud write refused"))
            }
        }
    }

    private suspend fun pullDomain(uid: String, id: String) {
        val baseline = ws.value
        val rows = env.account.readDomainChildren("users/$uid/workspaces/$id") ?: return
        if (rows.isEmpty() && env.account.isFreshEmptyMemoryRemote) return
        synchronized(wsLock) {
            val current = ws.value
            if (!syncsWorkspace(uid, id, current)) return
            val eligible = (baseline.domainRecords.keys + rows.keys).filter { key ->
                key !in baseline.unsynced && key !in current.unsynced &&
                    baseline.domainRecords[key] == current.domainRecords[key]
            }
            val incoming = rows.filterKeys { it in eligible }
            val merged = (current.domainRecords - eligible.toSet()) + incoming
            val domain = DomainSync.config()
            val filled = incoming.mapValues { (key, record) ->
                domain.fill(key, record, current.domainRecords[key], merged, env.derivedFields)
            }
            val next = current.copy(domainRecords = merged + filled)
            if (next != current) saveLocked(next)
        }
    }

    suspend fun keepMine(key: String) = withAccountChange {
        val signed = env.account.state.value as? SignInState.SignedIn ?: return@withAccountChange
        val record = ws.value.record ?: return@withAccountChange
        if (key != "workspace") {
            val path = "users/${signed.uid}/workspaces/${record.id}/$key"
            val cloud = env.account.read(path)
            if (save({ current ->
                if (!syncsWorkspace(signed.uid, record.id, current) || key !in current.unsynced) null
                else current.copy(domainBases = current.domainBases + (key to cloud))
            }, key)) conflictsFlow.value -= key
            return@withAccountChange
        }
        val path = (cloudRecord(signed.uid, key) as? CloudRecord.Ok)?.path ?: return@withAccountChange
        val cloudRevision = revisionOf(env.account.read(path)) ?: return@withAccountChange
        if (save({ w -> w.record?.takeIf { it.id == record.id }?.let {
                w.copy(record = it.copy(revision = cloudRevision + 1, updatedAt = now()))
            } }, key)) conflictsFlow.value = conflictsFlow.value - key
    }

    suspend fun takeCloud(key: String) = withAccountChange {
        val signed = env.account.state.value as? SignInState.SignedIn ?: return@withAccountChange
        val local = ws.value.record ?: return@withAccountChange
        if (key != "workspace") {
            val path = "users/${signed.uid}/workspaces/${local.id}/$key"
            val cloud = env.account.read(path) ?: return@withAccountChange
            if (save({ current ->
                if (!syncsWorkspace(signed.uid, local.id, current) || key !in current.unsynced) null
                else {
                    val rows = current.domainRecords + (key to cloud)
                    val filled = DomainSync.config().fill(key, cloud, current.domainRecords[key], rows, env.derivedFields)
                    current.copy(domainRecords = rows + (key to filled),
                        unsynced = current.unsynced - key, domainBases = current.domainBases - key)
                }
            })) conflictsFlow.value -= key
            return@withAccountChange
        }
        val path = (cloudRecord(signed.uid, key) as? CloudRecord.Ok)?.path ?: return@withAccountChange
        val record = env.account.read(path)?.let(::decodeWorkspaceRecord) ?: return@withAccountChange
        if (record.id == local.id && save({ w ->
            if (w.record?.id == local.id) w.copy(record = record, unsynced = w.unsynced - key) else null
        })) conflictsFlow.value = conflictsFlow.value - key
    }

    private fun revisionOf(o: JsonObject?): Int? = o?.get("revision")?.jsonPrimitive?.content?.toIntOrNull()

    sealed interface CloudRecord {
        data class Ok(val path: String, val data: JsonObject) : CloudRecord
        data class Bad(val problems: List<String>) : CloudRecord
    }

    fun cloudRecord(uid: String, key: String, w: Workspace = ws.value): CloudRecord? {
        val record = w.record ?: return null
        val root = "users/$uid/workspaces/${record.id}"
        val domain = DomainSync.config()
        val path = if (key == "workspace") root else "$root/$key"
        val target = domain.target(path) ?: return CloudRecord.Bad(listOf("Invalid record path"))
        if (key != "workspace") {
            val row = w.domainRecords[key] ?: return null
            val body = domain.body(target, row)
            return if (target.collection != null && domain.allows(target, body)) CloudRecord.Ok(path, body)
            else CloudRecord.Bad(listOf("Invalid app record"))
        }
        val raw = StoreJson.encodeToJsonElement(WorkspaceRecord.serializer(), record).jsonObject
        return when (val shaped = CloudShape.shape(key, domain.body(target, raw))) {
            is CloudShape.Result.Ok -> CloudRecord.Ok(path, shaped.data)
            is CloudShape.Result.Bad -> CloudRecord.Bad(shaped.problems)
        }
    }
}

fun syncChipWords(syncOn: Boolean, signedIn: Boolean, waiting: Int): String = when {
    syncOn && waiting > 0 -> com.midknightltd.delaydue.ui.S("chip.waiting", "n" to waiting)
    !syncOn || !signedIn -> com.midknightltd.delaydue.ui.S("chip.saved_here")
    else -> com.midknightltd.delaydue.ui.S("chip.synced")
}
