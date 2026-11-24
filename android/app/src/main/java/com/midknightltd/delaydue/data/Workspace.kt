package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.logic.joinTables
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KeepGeneratedSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.elementNames
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonTransformingSerializer
import kotlinx.serialization.json.jsonObject

@OptIn(ExperimentalSerializationApi::class)
@KeepGeneratedSerializer
@Serializable(with = WorkspaceRecordSerializer::class)
data class WorkspaceRecord(
    val id: String,
    @SerialName("schema_version") val schemaVersion: Int = 1,
    val name: String,
    val revision: Int = 1,
    @SerialName("created_at") val createdAt: String,
    @SerialName("updated_at") val updatedAt: String,
    val domainFields: JsonObject = JsonObject(emptyMap()),
)

/** Keeps app fields beside shell fields in saved copies, local records and cloud data. */
@OptIn(ExperimentalSerializationApi::class)
internal object WorkspaceRecordSerializer : JsonTransformingSerializer<WorkspaceRecord>(WorkspaceRecord.generatedSerializer()) {
    private const val DOMAIN_FIELDS = "domainFields"
    val shellFields = descriptor.elementNames.toSet() - DOMAIN_FIELDS

    override fun transformSerialize(element: JsonElement): JsonElement {
        val record = element.jsonObject
        val app = record[DOMAIN_FIELDS]?.jsonObject ?: return record
        return joinTables(JsonObject(record - DOMAIN_FIELDS), app, "workspace field")
    }

    override fun transformDeserialize(element: JsonElement): JsonElement {
        val record = element.jsonObject
        val (shell, app) = record.entries.partition { it.key in shellFields }
        return JsonObject(shell.associate { it.key to it.value } +
            (DOMAIN_FIELDS to JsonObject(app.associate { it.key to it.value })))
    }
}

@Serializable
data class Workspace(
    val record: WorkspaceRecord? = null,
    val unsynced: Set<String> = emptySet(),
    val tourDone: Boolean = false,
    @SerialName("owner_uid") val ownerUid: String? = null,
    val domainRecords: Map<String, JsonObject> = emptyMap(),
    /** The cloud body each pending app edit was based on. A null body means a new record. */
    val domainBases: Map<String, JsonObject?> = emptyMap(),
)

val StoreJson = Json {
    ignoreUnknownKeys = true
    explicitNulls = true
    encodeDefaults = true
}

interface DeviceStore {
    fun loadWorkspace(): Workspace
    fun saveWorkspace(w: Workspace)
    fun loadPrivate(): PrivateData
    fun savePrivate(p: PrivateData)
    fun clear()
    /** "workspace" or "private" when that saved file exists but could not be read; null when all is well. */
    val loadProblem: String? get() = null
    /** Job payloads and archives stay on this device. */
    fun putFile(path: String, bytes: ByteArray)
    fun getFile(path: String): ByteArray?
    fun deleteFile(path: String)
    /** Older workspaces kept on this device (archive/, "Use my account"); Delete my data names and removes them. */
    fun archiveCount(): Int = archiveWorkspaces().size
    /** The older workspaces' keys (archive/<key>.json). */
    fun archiveWorkspaces(): List<String> = emptyList()
}

/** The only folders a store keeps files in. FileStore and the tests' MemoryStore both use this rule, so a test can
 *  never pass a save the phone refuses (StoreParityTest). */
private val FILE_FOLDERS = listOf("work", "archive")

/** True when [path] is a relative path inside one of [FILE_FOLDERS], with no way out of it. */
fun fileAllowed(path: String): Boolean {
    val p = runCatching { java.nio.file.Paths.get(path) }.getOrNull() ?: return false
    if (p.isAbsolute) return false
    val n = p.normalize()
    return n.nameCount >= 2 && n.getName(0).toString() in FILE_FOLDERS && n.joinToString("/") == path
}

class FileStore(private val dir: File) : DeviceStore {
    private val workspaceFile get() = File(dir, "local/workspace.json")
    private val privateFile get() = File(dir, "local/private.json")

    // A file that exists but cannot be read is never treated as empty and never written over: a copy goes beside it
    // first (<name>.damaged), the problem is reported, and every save to it is refused until a read works (the
    // Signed First data loss bug: the empty workspace replaced every record on the next save).
    private val broken = mutableSetOf<String>()
    override val loadProblem: String? get() = when {
        "workspace" in broken -> "workspace"
        "private" in broken -> "private"
        else -> null
    }

    private fun <T> load(f: File, kind: String, empty: T, decode: (String) -> T): T {
        if (!f.exists()) { broken -= kind; return empty }
        val text = read(f)
        val value = text?.let { runCatching { decode(it) }.getOrNull() }
        if (value != null) { broken -= kind; return value }
        keepCopy(f)
        broken += kind
        return empty
    }

    private fun keepCopy(f: File) {
        val first = File(f.parentFile, f.name + ".damaged")
        val to = if (!first.exists()) first else File(f.parentFile, f.name + ".damaged-" + System.currentTimeMillis())
        runCatching { f.copyTo(to, overwrite = false) }
    }

    override fun loadWorkspace(): Workspace = load(workspaceFile, "workspace", Workspace()) { StoreJson.decodeFromString(Workspace.serializer(), it) }

    override fun saveWorkspace(w: Workspace) {
        check("workspace" !in broken) { "the saved workspace could not be read; nothing is written over it" }
        write(workspaceFile, StoreJson.encodeToString(Workspace.serializer(), w))
    }

    override fun loadPrivate(): PrivateData = load(privateFile, "private", PrivateData()) { StoreJson.decodeFromString(PrivateData.serializer(), it) }

    override fun savePrivate(p: PrivateData) {
        check("private" !in broken) { "the saved settings could not be read; nothing is written over them" }
        write(privateFile, StoreJson.encodeToString(PrivateData.serializer(), p))
    }

    override fun clear() {
        // Delete my data removes everything on this device, the damaged copies too.
        broken.clear()
        File(dir, "local").listFiles()?.filter { it.name.contains(".damaged") }?.forEach { it.delete() }
        workspaceFile.delete()
        privateFile.delete()
        File(dir, "work").deleteRecursively()
        File(dir, "archive").deleteRecursively()
    }

    override fun archiveWorkspaces(): List<String> =
        File(dir, "archive").listFiles()?.filter { it.isFile && it.name.endsWith(".json") }?.map { it.name.removeSuffix(".json") }?.sorted().orEmpty()

    private fun safe(path: String): File {
        val f = File(dir, path).canonicalFile
        require(fileAllowed(path) && FILE_FOLDERS.any { f.toPath().startsWith(File(dir, it).canonicalFile.toPath()) }) { "file path outside work and archive" }
        return f
    }

    override fun putFile(path: String, bytes: ByteArray) {
        val f = safe(path)
        f.parentFile?.mkdirs()
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeBytes(bytes)
        replaceFile(tmp, f)
    }

    override fun getFile(path: String): ByteArray? = runCatching { safe(path).takeIf { it.exists() }?.readBytes() }.getOrNull()
    override fun deleteFile(path: String) { runCatching { safe(path).delete() } }

    private fun read(f: File): String? = runCatching { if (f.exists()) f.readText(Charsets.UTF_8) else null }.getOrNull()

    private fun write(f: File, text: String) {
        f.parentFile?.mkdirs()
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(text, Charsets.UTF_8)
        replaceFile(tmp, f)
    }
}

internal fun replaceFile(tmp: File, target: File) {
    Files.move(tmp.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
}

class MemoryStore(
    var workspace: Workspace = Workspace(),
    var privateData: PrivateData = PrivateData(),
    var failWrites: Boolean = false,
) : DeviceStore {
    override fun loadWorkspace(): Workspace = workspace
    /** Tests only: runs inside each workspace write, before it lands, to hold a write open. */
    var onSave: ((Workspace) -> Unit)? = null
    override fun saveWorkspace(w: Workspace) {
        check(!failWrites) { "write failed" }
        onSave?.invoke(w)
        workspace = w
    }
    override fun loadPrivate(): PrivateData = privateData
    override fun savePrivate(p: PrivateData) {
        check(!failWrites) { "write failed" }
        privateData = p
    }
    val files = mutableMapOf<String, ByteArray>()
    override fun clear() {
        workspace = Workspace()
        privateData = PrivateData()
        files.clear()
    }
    override fun putFile(path: String, bytes: ByteArray) {
        require(fileAllowed(path)) { "file path outside work and archive" }
        check(!failWrites) { "write failed" }
        files[path] = bytes
    }
    override fun getFile(path: String): ByteArray? = files[path]
    override fun deleteFile(path: String) { files.remove(path) }
    override fun archiveWorkspaces(): List<String> =
        files.keys.mapNotNull { Regex("""^archive/([^/]+)\.json$""").find(it)?.groupValues?.get(1) }.sorted()
}


@Serializable
data class Prefs(
    @SerialName("schema_version") val schemaVersion: Int = 1,
    @SerialName("device_id") val deviceId: String,
    @SerialName("tour_done") val tourDone: Boolean = false,
    @SerialName("private_device") val privateDevice: String = "unknown",
)

@Serializable
data class FileGrant(
    @SerialName("work_id") val workId: String,
    @SerialName("payload_sha256") val payloadSha256: String,
    @SerialName("prompt_version") val promptVersion: Int,
    @SerialName("granted_at") val grantedAt: String,
)

@Serializable
data class Consent(
    @SerialName("schema_version") val schemaVersion: Int = 1,
    @SerialName("owner_key") val ownerKey: String = "device",
    @SerialName("sync_on") val syncOn: Boolean = true,
    @SerialName("cloud_help_on") val cloudHelpOn: Boolean = false,
    val adult: String = "unknown",
    @SerialName("current_country") val currentCountry: String? = null,
    @SerialName("text_features") val textFeatures: List<String> = emptyList(),
    @SerialName("file_grants") val fileGrants: List<FileGrant> = emptyList(),
    @SerialName("updated_at") val updatedAt: String = "",
)

@Serializable
data class PayloadLogRec(
    val id: String,
    val feature: String,
    @SerialName("model_name") val modelName: String,
    val bytes: Long,
    val direction: String = "up",
    val at: String,
)
    
@Serializable
data class PrivateData(
    val prefs: Prefs? = null,
    val consent: Consent? = null,
    val payloads: List<PayloadLogRec> = emptyList(),
    val records: Map<String, JsonElement> = emptyMap(),
)
