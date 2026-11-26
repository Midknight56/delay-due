import Foundation
import HybridKit
#if DEBUG
import HybridKitTesting
#endif

nonisolated final class AIFlags: SignalSource, CloudSwitch, @unchecked Sendable {
  private let lock = NSLock()
  private var onlineValue: Bool
  private var cloudValue: Bool

  init(online: Bool = true, cloudOn: Bool = false) {
    onlineValue = online
    cloudValue = cloudOn
  }

  var isOnline: Bool { lock.withLock { onlineValue } }
  var isCloudOn: Bool { lock.withLock { cloudValue } }

  func set(online: Bool, cloudOn: Bool) {
    lock.withLock {
      onlineValue = online
      cloudValue = cloudOn
    }
  }
}

@MainActor
final class AIService {
  static let probe = "model_probe"
  // The router is shared. Task-local state keeps the wait on the send that triggered it.
  @TaskLocal static var reportCredentialWait: (@MainActor @Sendable () -> Void)?

  let backend: any ModelBackend
  let ledger = Ledger()
  let config: KitConfig
  let router: HybridRouter
  #if DEBUG
  var autoScript = false
  #endif

  init(backend: any ModelBackend, flags: AIFlags, config: KitConfig, credentialClock: any HybridKit.Clock = SystemClock()) {
    self.backend = backend
    self.config = config
    router = HybridRouter(backend: backend, signal: flags, cloudSwitch: flags, ledger: ledger,
                          credentialClock: credentialClock, onCredentialWait: { _ in await Self.reportCredentialWait?() })
  }

  /// The app's feature ids. An event's "feature" value may name one of these (or model_test). An app registers its ids
  /// at launch; an id registered later counts from then on.
  private(set) var featureIds: Set<String> = []
  func register(features ids: [String]) { featureIds.formUnion(ids) }

  var gate: ModelGate { router.gate }

  var modelNames: [String] {
    var seen = Set<String>()
    return (config.modelList(ModelLists.lightKey) + config.modelList(ModelLists.heavyKey)).filter { seen.insert($0).inserted }
  }

  struct AIFailure: Error {
    let kind: FailureKind
  }

  func tryDevice() async -> Result<(text: String, ms: Int, source: AnswerSource, model: String?, reported: Bool), AIFailure> {
    #if DEBUG
    if autoScript, let fake = backend as? FakeBackend {
      fake.push(.answer(S.t("gate.debug_answer"), source: .onDevice))
    }
    #endif
    switch await router.run(FeatureSpec(id: Self.probe, mode: .onlyOnDevice), prompt: S.t("gate.test_prompt")) {
    case let .answer(answer):
      return .success((answer.value, answer.milliseconds, answer.source, answer.modelName, answer.sourceReported))
    case let .failed(kind, _):
      return .failure(AIFailure(kind: kind))
    }
  }
}
