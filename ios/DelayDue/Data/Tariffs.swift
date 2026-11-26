import DelayLogic
import Foundation
import HybridKit
import PDFKit
import UniformTypeIdentifiers

nonisolated struct TariffFile: Codable, Sendable {
  let text: String
  let sourceName: String
  let paged: Bool

  enum Problem: Error { case badFile }

  private static let byteLimit = 15 * 1024 * 1024
  private static let textLimit = 256 * 1024

  var usable: Bool {
    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !text.contains("\0")
      && text.utf16.count <= Self.textLimit && (1...120).contains(sourceName.unicodeScalars.count)
      && (!paged || text.components(separatedBy: "\u{c}").count <= 10_000)
  }

  static func read(_ url: URL) throws -> TariffFile {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey, .isRegularFileKey])
    guard values.isRegularFile == true, let size = values.fileSize, size <= byteLimit else { throw Problem.badFile }
    let ext = url.pathExtension.lowercased()
    let paged = ext == "pdf" || values.contentType == .pdf
    guard paged || ext == "txt" || values.contentType == .plainText else { throw Problem.badFile }
    let data = try Data(contentsOf: url)
    guard data.count <= byteLimit else { throw Problem.badFile }
    let text: String
    if paged {
      guard let pdf = PDFDocument(data: data), !pdf.isLocked, (1...10_000).contains(pdf.pageCount) else { throw Problem.badFile }
      var pages: [String] = []
      var length = 0
      for index in 0..<pdf.pageCount {
        try Task.checkCancellation()
        guard let page = pdf.page(at: index) else { throw Problem.badFile }
        let line = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        length += line.utf16.count + 20
        guard length <= textLimit else { throw Problem.badFile }
        pages.append(line)
      }
      text = pages.joined(separator: "\u{c}")
    } else {
      guard let plain = String(data: data, encoding: .utf8) else { throw Problem.badFile }
      text = plain.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let name = String(url.lastPathComponent.unicodeScalars.prefix(120))
    let file = TariffFile(text: text, sourceName: name, paged: paged)
    guard file.usable else { throw Problem.badFile }
    return file
  }

  func prompt(_ template: String) -> String {
    let source = paged ? text.components(separatedBy: "\u{c}").enumerated()
      .map { "[\(S.t("card.page", ["page": $0.offset + 1]))]\n\($0.element)" }.joined(separator: "\n\n") : text
    return template.trimmingCharacters(in: .newlines).replacingOccurrences(of: "{text}", with: source)
  }
}

nonisolated struct StoredTariffCard: Decodable, Identifiable {
  let id: String
  let topic: String
  let quote: String
  let page: Int?
  let sourceName: String

  enum CodingKeys: String, CodingKey {
    case id, topic, quote, page
    case sourceName = "source_name"
  }
}

nonisolated struct TariffResult: Codable {
  let kept: Int
  let dropped: Int
}

nonisolated private struct TariffPayload: Codable {
  let file: TariffFile
  let workspace: String
  let workspaceCreatedAt: String
  let owner: String?
  let promptSHA: String
}

nonisolated private struct TariffAnswer: Decodable {
  let cards: [TariffQuote]
}

extension AppModel {
  nonisolated static let tariffFeature = "f5_cards"

  struct TariffReview: Identifiable {
    let request: SendRequest
    fileprivate let payload: TariffPayload

    var id: UUID { request.id }
  }

  private static let tariffPrompt = DomainFiles.loadForLaunch {
    try String(contentsOf: AppInfo.sharedURL.appending(path: "prompts/f5_cards.txt"), encoding: .utf8)
  }

  var tariffCards: [StoredTariffCard] {
    guard workspace != nil else { return [] }
    return store.all("cards", as: StoredTariffCard.self).sorted { $0.id < $1.id }
  }

  var tariffJob: CloudJob? {
    jobs.filter { $0.kind == Self.tariffFeature && $0.status != .removed }.max { $0.createdAt < $1.createdAt }
  }

  var tariffResult: TariffResult? {
    guard let job = tariffJob, job.status == .done, let result = job.result else { return nil }
    return try? JSONDecoder().decode(TariffResult.self, from: Data(result.utf8))
  }

  func tariffReview(_ file: TariffFile) -> TariffReview? {
    guard let workspace, !deletingData, !accountSwitching, file.usable else { return nil }
    let prompt = file.prompt(Self.tariffPrompt)
    let payload = TariffPayload(file: file, workspace: workspace.id, workspaceCreatedAt: workspace.createdAt,
                                owner: defaults.string(forKey: Self.ownerKey), promptSHA: Self.sha(prompt))
    let request = SendRequest(feature: Self.tariffFeature, title: S.t("up.feature_f5_cards"),
                              modelName: config.modelList(ModelLists.heavyKey).first ?? "", text: prompt)
    return TariffReview(request: request, payload: payload)
  }

  func tariffBlock(_ review: TariffReview) -> String? {
    guard tariffWorkspaceMatches(review.payload) else { return S.t("pack.failed") }
    let text = review.request.text
    if !online, !remoteFresh, consent.cloudHelpOn, consent.adult == "yes",
       let country = consent.currentCountry, cloudCountries.contains(country), !personalScan.hit(text, values: personalValues()) {
      return nil
    }
    return cloudBlock(text: text)
  }

  func recordTariffSend(_ review: TariffReview) -> Bool {
    guard tariffBlock(review) == nil else { return false }
    let request = review.request
    let limit = Int(guards["payload_log.schema.json"]?.schema["properties"]?["display_text"]?["maxLength"]?.numberValue
                    ?? 200_000)
    guard request.text.unicodeScalars.count > limit else { return recordSend(request) }
    // The preview and hash take the full prompt. The ledger's display field has a smaller schema limit.
    let record = PayloadLogRec(attemptId: Dates.newId(), feature: request.feature, at: Dates.stamp(),
                               payloadSha256: Self.sha(request.text), contentBytes: request.text.utf8.count,
                               displayText: String(request.text.unicodeScalars.prefix(limit)))
    guard commitPrivate([("payload_log", record.id, record)]) else { return false }
    try? privateStore.remove(payloads.dropFirst(Self.payloadLimit).map { ("payload_log", $0.id) })
    reload()
    return true
  }

  func queueTariff(_ review: TariffReview) async -> Bool {
    let request = review.request
    guard tariffBlock(review) == nil,
          payloads.contains(where: { $0.feature == request.feature && $0.payloadSha256 == Self.sha(request.text) }),
          let payload = CaseJSON.text(review.payload) else { return false }
    let previous = Set(jobs.map(\.id))
    do {
      try await enqueue(kind: Self.tariffFeature, feature: Self.tariffFeature, payload: payload)
    } catch {
      lastError = String(describing: error)
      return false
    }
    guard jobs.contains(where: { $0.kind == Self.tariffFeature && $0.payload == payload && !previous.contains($0.id) }) else {
      return false
    }
    if online { Task { await runQueue() } }
    return true
  }

  func registerTariffJobs() async {
    ai.register(features: [Self.tariffFeature])
    await queue.register(kind: Self.tariffFeature) { [weak self] job, model in
      guard let self else { throw HybridError(.cloudOff) }
      return try await self.runTariff(job, model: model)
    }
  }

  private func tariffWorkspaceMatches(_ payload: TariffPayload) -> Bool {
    !deletingData && !accountSwitching && payload.workspace == workspace?.id
      && payload.workspaceCreatedAt == workspace?.createdAt && payload.owner == defaults.string(forKey: Self.ownerKey)
  }

  private func tariffCurrent(_ payload: TariffPayload, job: CloudJob, prompt: String) -> Bool {
    job.isApproved && tariffWorkspaceMatches(payload)
      && flags.isCloudOn && cloudBlock(text: prompt) == nil
      && consent.fileGrants.contains { $0.workId == job.id && $0.payloadSha256 == Self.sha(job.payload) }
  }

  private func runTariff(_ job: CloudJob, model: String) async throws -> String {
    guard let payload = try? JSONDecoder().decode(TariffPayload.self, from: Data(job.payload.utf8)),
          payload.file.usable,
          let schema = guards["f5_cards.schema.json"] else { throw HybridError(.badRequest) }
    let prompt = payload.file.prompt(Self.tariffPrompt)
    guard Self.sha(prompt) == payload.promptSHA else { throw HybridError(.badRequest) }
    // Check what goes up and the bound grant before and after making the running state durable.
    guard tariffCurrent(payload, job: job, prompt: prompt) else { throw HybridError(.cloudOff) }
    try await jobStore.persist()
    guard tariffCurrent(payload, job: job, prompt: prompt) else { throw HybridError(.cloudOff) }
    let spec = FeatureSpec(id: Self.tariffFeature, mode: .onlyInCloud, cloudModels: [model], cloudTimeout: .seconds(120))
    let outcome = await runCloud(spec, prompt: prompt, waitID: job.id) { text in
      guard let data = Self.answerJSON(text), let value = try? JSONValue(data: data), schema.validate(value).isEmpty else {
        return .reject(reason: "schema", rule: "Return a JSON object with a cards array.")  // words-ok: model instruction or log reason, never on screen
      }
      return .pass
    }
    await refreshLedger()
    guard tariffCurrent(payload, job: job, prompt: prompt) else { throw HybridError(.cloudOff) }
    switch outcome {
    case let .failed(kind, detail): throw HybridError(kind, detail)
    case let .answer(answer):
      guard answer.source == .inCloud, answer.sourceReported, let data = Self.answerJSON(answer.value),
            let value = try? JSONDecoder().decode(TariffAnswer.self, from: data) else { throw HybridError(.badOutput) }
      let checked = checkTariffQuotes(payload.file.text, value.cards, paged: payload.file.paged)
      let rows = checked.cards.enumerated().compactMap { index, card -> (String, String, RawJSON)? in
        let id = "\(job.id)-\(index)"
        guard store.records["cards/\(id)"] == nil else { return nil }
        return ("cards", id, RawJSON(.object([
          "id": .string(id), "topic": .string(card.topic), "quote": .string(card.quote),
          "page": card.page.map { .number(Double($0)) } ?? .null, "source_name": .string(payload.file.sourceName),
        ])))
      }
      guard let result = CaseJSON.text(TariffResult(kept: checked.cards.count, dropped: checked.dropped)),
            rows.isEmpty || commit(rows) else { throw HybridError(.other) }
      return result
    }
  }
}
