import Foundation
import HybridKit
import HybridKitFirebase
#if DEBUG
import HybridKitTesting
#endif
import Observation
import os

/// The app's state and its acts. Every write goes to the local store first; "Saved here" shows only after the file
/// write commits. With sync on, each saved record then goes up to the account (AppModel+Sync.swift).
@MainActor @Observable
final class AppModel {
  static let workspaceId = "00000000-0000-4000-8000-000000000001"

  let shared: URL
  let folder: URL
  let guards: [String: SchemaGuard]
  /// The app's own collections (`tables/collections.domain.json`): their rows sync beside the workspace.
  let syncTable: SyncTable
  /// The app hook for derived fields: given a row's path, the row and every app row of the workspace, it returns the row
  /// with its derived fields worked out again. Runs after a pull and when the account copy is taken. Nil does nothing.
  @ObservationIgnored var fillDerived: ((_ path: String, _ record: JSONValue, _ rows: [String: JSONValue]) -> JSONValue)?
  let store: LocalStore
  let privateStore: LocalStore
  let defaults: UserDefaults
  /// Firestore's offline cache and this install's id; nil with no Firebase (tests, debug runs).
  @ObservationIgnored var localCache: (any LocalCache)?
  @ObservationIgnored var pathSignal: PathSignal?
  /// Files made for the share sheet ("Save a copy", and other temporary copies).
  let exportFolder: URL
  let flags: AIFlags
  let ai: AIService
  /// The kit's settings: model lists and the cloud switch from Remote Config, in app defaults until a fetch worked.
  let config: KitConfig
  let telemetry = Telemetry()
  let events: EventTable
  let jobStore: FileJobStore
  let queue: CloudQueue
  let finishedJobHandlers: [String: (CloudJob, Workspace) -> Workspace?]
  /// The kit's account sync; nil with no Firebase and no test account (most tests, debug runs).
  @ObservationIgnored var accountSync: AccountSync?
  @ObservationIgnored let syncFlag = SyncFlag()
  /// Journal writes in the order the saves were made.
  @ObservationIgnored var syncChain: Task<Void, Never>?
  @ObservationIgnored var queueChain: Task<Void, Never>?
  /// Changes not yet in the account, and the ones that wait on a problem (path: reason).
  var syncWaiting = 0
  var syncProblems: [String: String] = [:]
  /// Changes the account holds another revision of (AppModel+Conflict.swift); the sheet shows the first.
  var syncConflicts: [SyncChange] = []
  var syncJournal: (any SyncJournal)?
  var syncRemote: (any AccountRemote)?

  var workspace: Workspace?
  /// The workspace's cases (Data/Cases.swift), read again on every reload, newest first.
  var cases: [DelayCase] = []
  /// Every case's evidence events, read again on each reload so the Case page and the Evidence sheet follow saves and pulls.
  var evidenceEvents: [EvidenceEntry] = []
  var prefs: Prefs
  var consent: Consent
  var payloads: [PayloadLogRec] = []
  /// The owner store or the cloud job queue did not read: the app shows the error and Try again, and writes nothing.
  var storeUnreadable: Bool { localUnreadable || jobsUnreadable }
  var localUnreadable = false
  var jobsUnreadable = false
  var lastError: String?
  var today: () -> String = { Dates.today() }
  /// The send scan with the app's code table, read once at launch.
  var personalScan: PersonalScan
  /// The app's current personal values (names, account numbers), read again at every send check. The stored values
  /// (`storedPersonalValues()`) are checked beside them.
  var personalValues: @MainActor () -> [String] = { [] }
  /// The app's schema enum words, read once at launch: settings, never text a person typed.
  let enumWords: Set<String>

  // Environment the top bar shows.
  var online: Bool
  var gateState: ModelGate.State
  var modelDownloadPercent: Int?
  var signedIn = false
  /// S19 Link Google (AppModel+Link.swift): the Google side, and the other sign in while the person picks a workspace.
  var linker: (any GoogleLinker)?
  var linkHandle: LinkHandle?
  var accountSwitching = false
  var deletingData = false
  /// True only after a Remote Config fetch in this session (`connectCloud`); until then the cloud stays off.
  var remoteFresh = false
  /// `cloud_enabled` from the last fetch: on only in the allowed regions (condition `cloud_allow_region`).
  var remoteCloudEnabled = true

  // Cloud jobs and the ledger.
  var jobs: [CloudJob] = []
  var ledgerCounts: [String: LedgerCounts] = [:]
  var hasUnreportedLedgerAnswer = false
  var bytesUp = 0
  var credentialWaitLines: [String: String] = [:]

  init(shared: URL? = nil, folder: URL? = nil, defaults: UserDefaults = .standard, backend: (any ModelBackend)? = nil, online: Bool = true,
       account: (any AccountRemote)? = nil, now: @escaping () -> String = { Dates.today() },
       finishedJobHandlers: [String: (CloudJob, Workspace) -> Workspace?] = [:],
       credentialClock: any HybridKit.Clock = SystemClock()) {
    self.finishedJobHandlers = finishedJobHandlers
    let sharedURL = shared ?? AppInfo.sharedURL
    self.shared = sharedURL
    let base = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "local")
    self.folder = base
    exportFolder = base.appending(path: "exports")
    guards = DomainFiles.loadForLaunch { try Schemas.load(shared: sharedURL) }
    events = DomainFiles.loadForLaunch { try EventTable(url: sharedURL.appending(path: "tables/events.json")) }
    let table = DomainFiles.loadForLaunch { [guards] in try DomainFiles.syncTable(shared: sharedURL, guards: guards) }
    personalScan = DomainFiles.loadForLaunch { try PersonalScan.load(shared: sharedURL) }
    enumWords = PrivateValues.enumWords(guards.values.map(\.schema))
    syncTable = table
    store = LocalStore(file: "workspace.json", folder: base, guards: guards, schemaOf: Self.schemaOf(table))
    privateStore = LocalStore(file: "private.json", folder: base, guards: guards)
    self.defaults = defaults
    today = now
    flags = AIFlags(online: online, cloudOn: false)
    // The backend: the one passed in (tests), else the scripted one in a debug build run with `-fakeModel`, else the real one.
    // A release build has no scripted model at all.
    var picked = backend
    #if DEBUG
    var scripted = false
    if picked == nil, Launch.fakeModel {
      picked = FakeBackend([], availability: Launch.modelMissing ? .appleIntelligenceNotEnabled : (Launch.modelDownloading ? .modelNotReady : .available))
      scripted = true
    }
    #endif
    let remoteDefaults = ModelLists.remoteDefaults(shared: sharedURL)
    #if DEBUG
    let appCheck = AppCheckMode.debug
    #else
    let appCheck = AppCheckMode.appAttest
    #endif
    let chosen = picked ?? HybridStart.backend(appCheck: appCheck, remoteDefaults: remoteDefaults)
    let firebase = picked == nil && !(chosen is NoModelBackend)
    let source: any ConfigSource = firebase ? RemoteConfigSource() : DictionaryConfigSource()
    let kit = KitConfig(defaults: remoteDefaults, allowList: Set(ModelLists.allow(shared: sharedURL)), source: source, store: UserDefaultsStore(defaults))
    config = kit
    ai = AIService(backend: chosen, flags: flags, config: kit, credentialClock: credentialClock)
    #if DEBUG
    ai.autoScript = scripted
    #endif
    self.online = online
    gateState = ai.gate.state
    #if DEBUG
    modelDownloadPercent = scripted && Launch.modelDownloading ? 42 : nil
    #else
    modelDownloadPercent = nil
    #endif
    let owner = "device"
    let loadedPrefs = privateStore.get("prefs", "self", as: Prefs.self) ?? Prefs(deviceId: Dates.newId())
    prefs = loadedPrefs
    consent = privateStore.get("consent", "self", as: Consent.self) ?? Consent(ownerKey: owner, updatedAt: Dates.stamp())
    jobStore = FileJobStore(url: base.appending(path: "jobs.json"))
    queue = Self.makeQueue(store: jobStore.memory, signal: flags, cloudSwitch: flags, deviceId: loadedPrefs.deviceId,
                           models: { [kit] kind in
                             kit.modelList(kind == AppModel.tariffFeature ? ModelLists.heavyKey : ModelLists.lightKey) })
    // Account sync: the test account when one is passed, else Firestore when the app runs on Firebase.
    var remote: (any AccountRemote)? = account
    if remote == nil, firebase { remote = FirestoreAccountRemote() }
    if let remote {
      let journal = FileSyncJournal(url: base.appending(path: "sync-journal.json"))
      syncJournal = journal
      syncRemote = remote
      accountSync = AccountSync(remote: remote, journal: journal,
                                schemas: Self.syncSchemas(guards, table: table), signal: flags,
                                syncOn: { [syncFlag] in syncFlag.isOn }, table: table)
    }
    reload()
    Task { await refreshGate() }
    // Loads the jobs, then applies a result saved before the app died (row R09), signal or not. Once only: appliedJobs.
    Task { await runQueue() }
    if privateStore.get("prefs", "self", as: Prefs.self) == nil { savePrefs() }
    if privateStore.get("consent", "self", as: Consent.self) == nil { saveConsent() }
    if firebase {
      localCache = FirebaseLocalCache()
      linker = FirebaseGoogleLinker()
      // The real app follows the phone's signal (before this, it always thought it had signal).
      let path = PathSignal()
      path.onChange = { [weak self] on in Task { @MainActor in self?.setOnline(on) } }
      pathSignal = path
      Task { await connectCloud() }
    }
  }

  /// Signs in and fetches Remote Config. When the fetch worked the cloud follows the live `cloud_enabled`.
  func connectCloud() async {
    await retryInstallationDelete()
    guard await HybridStart.connect() else { return }
    config.markFetched()
    remoteCloudEnabled = config.bool(KitConfig.cloudEnabledKey)
    remoteFresh = true
    refreshCloudFlag()
    await syncAccount()
    await runQueue()
  }

  // MARK: Loading

  /// A local file could not be read (damaged or locked): the screen says so, and nothing is saved over it until
  /// Try again reads it.
  func retryLoad() {
    for s in [store, privateStore] { s.load() }
    reload()
    Task {
      await jobStore.load()
      await applyFinishedJobs()
      await refreshJobs()
    }
  }

  func reload() {
    localUnreadable = [store, privateStore].contains { $0.loadError != nil }
    workspace = store.get("workspace", Self.workspaceId, as: Workspace.self)
    cases = readCases()
    evidenceEvents = cases.flatMap { store.all("cases/\($0.id)/events", as: EvidenceEntry.self) }
    if let p = privateStore.get("prefs", "self", as: Prefs.self) { prefs = p }
    if let c = privateStore.get("consent", "self", as: Consent.self) { consent = c }
    payloads = privateStore.all("payload_log", as: PayloadLogRec.self).sorted { $0.at > $1.at }
    syncFlag.set(consent.syncOn && !accountSwitching && !deletingData)
    gateState = ai.gate.state
    refreshCloudFlag()
  }

  /// Reads the model's state again, bounded by the gate's 5 s limit (a check that does not answer shows as not ready),
  /// and shows the result. Startup and the Check button use it; until it finishes the last known state shows.
  func refreshGate() async { gateState = await ai.gate.check() }

  // MARK: Saving

  @discardableResult
  func commit(_ put: [(kind: String, id: String, value: any Encodable)] = [], remove: [(kind: String, id: String)] = []) -> Bool {
    do {
      if !put.isEmpty || !remove.isEmpty { try store.put(put, removing: remove) }
      reload()
      journalSync(put: put.map { ($0.kind, $0.id) }, remove: remove)
      return true
    } catch {
      lastError = "Not saved. \(error)"  // words-ok: for logs and tests, no screen shows it
      log("error_shown", ["code": .word("save_failed")])
      return false
    }
  }

  @discardableResult
  func commitPrivate(_ put: [(kind: String, id: String, value: any Encodable)]) -> Bool {
    do {
      try privateStore.put(put)
      reload()
      return true
    } catch {
      lastError = "Not saved. \(error)"  // words-ok: for logs and tests, no screen shows it
      return false
    }
  }

  func savePrefs() { commitPrivate([("prefs", "self", prefs)]) }

  @discardableResult
  func saveConsent() -> Bool {
    consent.updatedAt = Dates.stamp()
    if commitPrivate([("consent", "self", consent)]) { return true }
    consent = privateStore.get("consent", "self", as: Consent.self) ?? Consent(ownerKey: "device", updatedAt: Dates.stamp())
    refreshCloudFlag()
    return false
  }

  // MARK: Signal and sync words

  var signalWords: String { online ? S.t("chip.online") : S.t("chip.offline") }

  var pendingSync: Int { consent.syncOn ? syncWaiting : 0 }

  enum SyncState: Equatable { case savedHere, synced, waiting(Int) }

  /// Saved on this phone only, all synced, or some changes waiting for the cloud.
  var syncState: SyncState {
    if !consent.syncOn || !signedIn && pendingSync == 0 { return .savedHere }
    let waiting = pendingSync + jobs.filter(\.isLive).count
    return waiting == 0 ? .synced : .waiting(waiting)
  }

  /// "Saved here", "12 waiting" or "All synced". "Saved here" shows only after the local write committed.
  var syncWords: String {
    switch syncState {
    case .savedHere: S.t("chip.saved_here")
    case .synced: S.t("chip.synced")
    case let .waiting(n): S.t("chip.waiting", ["n": n])
    }
  }

  func setOnline(_ value: Bool) {
    online = value
    refreshCloudFlag()
    if value { Task { await retryInstallationDelete(); await syncAccount(); await runQueue() } }
  }

  /// A Delete my data whose Firebase install id step failed with no signal tries that step again at start and when
  /// signal returns (kit `installationsDeletePending`, kept across restarts; row 7.9).
  func retryInstallationDelete() async {
    guard localCache != nil, online, FirebaseBase.installationsDeletePending else { return }
    try? await FirebaseBase.deleteInstallation()
  }

  func refreshCloudFlag() {
    flags.set(online: online, cloudOn: cloudHelpPassesGlobal && !accountSwitching && !deletingData)
  }

  // MARK: Telemetry

  /// Spec A 16.A9, web act.ts: `<base>_start`, the action, then exactly one `<base>_end` with its result (success,
  /// failed, cancelled or blocked). The same parameters go on both.
  @discardableResult
  func act<T>(_ base: String, _ params: [String: String] = [:], _ run: () -> T, result: (T) -> String) -> T {
    let p = params.mapValues { TelemetryValue.word($0) }
    log("\(base)_start", p)
    let out = run()
    log("\(base)_end", p.merging(["result": .word(result(out))]) { $1 })
    return out
  }

  @discardableResult
  func act(_ base: String, _ params: [String: String] = [:], _ run: () -> Bool) -> Bool {
    act(base, params, run) { $0 ? "success" : "failed" }
  }

  func log(_ name: String, _ params: [String: TelemetryValue] = [:]) {
    if let reason = events.refusal(name, params, features: ai.featureIds) {
      // A refused event sends nothing. A debug build notes why here.
      #if DEBUG
      os_log("event refused: %{public}@", reason)
      #else
      _ = reason
      #endif
      return
    }
    telemetry.log(name, params)
  }
}

/// The allowed events and parameters from the shell and domain event tables. An event or parameter that is not listed is
/// rejected locally, in release builds too, with no crash.
struct EventTable {
  private let table: [String: [String: Any]]

  init(url: URL) throws {
    let any = (try? JSONSerialization.jsonObject(with: Data(contentsOf: url))) as? [String: Any] ?? [:]
    let shell = any.compactMapValues { $0 as? [String: Any] }
    let domainURL = url.deletingLastPathComponent().appending(path: "events.domain.json")
    let contents = try DomainFiles.read(domainURL) { try JSONSerialization.jsonObject(with: $0) }
    if let contents {
      guard let domain = contents as? [String: [String: Any]] else {
        throw DomainFiles.LoadError.invalid(file: domainURL.lastPathComponent, reason: "expected event parameter objects")
      }
      table = try DomainFiles.merge(shell, domain, from: domainURL)
    } else {
      table = shell
    }
  }

  var names: Set<String> { Set(table.keys) }

  /// The name is in the table.
  func knows(_ name: String) -> Bool { table[name] != nil }

  /// Why an event is refused, or nil when it may be logged. A "feature" rule takes one of the app's registered feature
  /// ids (`features`) or model_test; an "int" rule takes a whole number; a list takes one of its words.
  func refusal(_ name: String, _ params: [String: TelemetryValue], features: Set<String> = []) -> String? {
    guard let spec = table[name] else { return "\"\(name)\" is not an event" }
    for (key, value) in params.sorted(by: { $0.key < $1.key }) {
      let field = "\"\(name).\(key)\""
      guard let rule = spec[key] else { return "\(field) is not a value of this event" } // words-ok: debug log only
      switch (rule, value) {
      case let (allowed as [String], .word(w)):
        if !allowed.contains(w) { return "\(field) must be one of \(allowed.joined(separator: ", "))" }
      case let (kind as String, .number) where kind == "int":
        continue
      case let (kind as String, .word(w)) where kind == "feature":
        if w != Self.builtInFeature && !features.contains(w) { return "\(field) must be a registered feature" } // words-ok: debug log only
      default:
        return "\(field) has the wrong kind of value" // words-ok: debug log only
      }
    }
    return nil
  }

  /// The model check's feature name, allowed in every app.
  static let builtInFeature = "model_test"

  func allows(_ name: String, _ params: [String: TelemetryValue], features: Set<String> = []) -> Bool {
    refusal(name, params, features: features) == nil
  }
}
