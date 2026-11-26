import Foundation
import HybridKit

/// Keeps the kit's queue state on disk. A retry can only go to the cloud after the running state is durable.
actor FileJobStore {
  enum StoreError: Error { case unreadable(String) }

  private let url: URL
  nonisolated let memory: MemoryJobStore
  private(set) var loadError: String?

  init(url: URL) {
    self.url = url
    let (jobs, error) = Self.read(url)
    memory = MemoryJobStore(jobs)
    loadError = error
  }

  func load() async {
    let (jobs, error) = Self.read(url)
    loadError = error
    try? await (memory as any JobStore).clearLocal()
    for job in jobs { await memory.save(job) }
  }

  private static func read(_ url: URL) -> ([CloudJob], String?) {
    guard FileManager.default.fileExists(atPath: url.path) else { return ([], nil) }
    do {
      let decoder = JSONDecoder()
      decoder.dateDecodingStrategy = .iso8601
      return (try decoder.decode([CloudJob].self, from: Data(contentsOf: url)), nil)
    } catch {
      let copy = url.appendingPathExtension("damaged")
      if !FileManager.default.fileExists(atPath: copy.path) { try? FileManager.default.copyItem(at: url, to: copy) }
      return ([], String(describing: error))
    }
  }

  func all() async -> [CloudJob] { await memory.all() }

  func save(_ job: CloudJob) async throws {
    let jobs = await memory.all().filter { $0.id != job.id } + [job]
    try write(jobs)
    await memory.save(job)
  }

  func persist() async throws {
    let jobs = await memory.all()
    try write(jobs)
  }

  func clearLocal() async {
    try? await (memory as any JobStore).clearLocal()
    loadError = nil
    try? FileManager.default.removeItem(at: url)
    try? FileManager.default.removeItem(at: url.appendingPathExtension("damaged"))
  }

  private func write(_ jobs: [CloudJob]) throws {
    if let loadError { throw StoreError.unreadable(loadError) }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try encoder.encode(jobs).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
}

extension AppModel {
  nonisolated static func makeQueue(store: any JobStore, clock: any HybridKit.Clock = SystemClock(),
                                    signal: any SignalSource, cloudSwitch: any CloudSwitch, deviceId: String,
                                    models: @escaping @Sendable (String) -> [String],
                                    random: @escaping @Sendable () -> Double = { Double.random(in: 0...1) }) -> CloudQueue {
    let make = CloudQueue.init
    return make(store, .lossList, clock, signal, cloudSwitch, deviceId, models, { _ in false }, random,
                { UUID().uuidString.lowercased() }, {}, nil)
  }

  func refreshJobs() async {
    jobsUnreadable = await jobStore.loadError != nil
    jobs = await jobStore.all().filter { $0.status != .removed }
    await refreshLedger()
  }

  /// Applies a saved result and its marker in a single write. A feature supplies its own result handler.
  func applyFinishedJobs() async {
    for job in await jobStore.all() where job.status == .done {
      guard let workspace, let apply = finishedJobHandlers[job.kind], job.result != nil,
            store.records["applied_job/\(job.id)"] == nil,
            let result = apply(job, workspace), result.id == workspace.id else { continue }
      var updated = result
      updated.revision = workspace.revision + 1
      updated.updatedAt = Dates.stamp()
      commit([("workspace", updated.id, updated), ("applied_job", job.id, AppliedJob(id: job.id))])
    }
  }

  func runQueue() async {
    await performQueueAction { [queue] in _ = try await queue.runDue() }
  }

  func tryNow(_ id: String) async {
    await performQueueAction { [queue] in try await queue.runNow(id: id) }
  }

  func cancelJob(_ id: String) async {
    await performQueueAction { [queue] in try await queue.remove(id: id) }
  }

  private func performQueueAction(_ action: @escaping () async throws -> Void) async {
    guard !accountSwitching, !deletingData else { return }
    let previous = queueChain
    let run = Task {
      await previous?.value
      guard !accountSwitching, !deletingData else { return }
      if await jobStore.loadError == nil {
        let before = await jobStore.all()
        do {
          try await action()
          if await jobStore.all() != before { try await jobStore.persist() }
          if !deletingData && !accountSwitching { await applyFinishedJobs() }
        } catch {
          lastError = String(describing: error)
        }
      }
      await refreshJobs()
    }
    queueChain = run
    await run.value
  }

  func jobState(_ job: CloudJob) -> String {
    if job.deviceId != prefs.deviceId { return S.t("ledger.on_phone") }
    if let line = credentialWaitLines[job.id] { return line }
    return switch job.status {
    case .waiting: online ? S.t("ledger.waiting") : S.t("wait.signal")
    case .running: S.t("common.reading")
    case .waitingQuota: S.t("wait.cloud", ["time": Dates.clock(job.nextTryAt)])
    case .done, .superseded: S.t("common.done")
    case .failed: S.t("ledger.failed")
    case .removed: S.t("ledger.cancelled")
    case .blocked: S.t("ledger.blocked")
    }
  }

  func canTryNow(_ job: CloudJob) -> Bool { job.isLive || job.status == .blocked || jobNote(job) != nil }

  func jobNote(_ job: CloudJob) -> String? {
    job.status == .failed && job.uncertain == true ? S.t("job.uncertain") : nil
  }
}
