import DelayLogic
import Foundation
import HybridKit
#if DEBUG
import HybridKitTesting
#endif

struct WrittenLetter {
  let draft: LetterDraft?
  var short: Bool { draft == nil }
}

func fillCaseLetter(_ row: DelayCase, _ draft: LetterDraft?) -> FilledLetter {
  let amount = CaseTables.pack.caseVerdict(row.facts).amount
  let names = (row.passengerNames ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
  let slots: [String: String?] = ["NAME": names.joined(separator: ", "),
               "BOOKING": row.bookingRef?.trimmingCharacters(in: .whitespacesAndNewlines),
               "AMOUNT": letterAmount(amount).map(VerdictWords.money),
               "SECTION": amount?.section]
  return fillLetter(draft ?? S.shortLetter, slots: slots)
}

private func letterAmount(_ amount: AmountResult?) -> Int? {
  guard let amounts = amount?.amounts, amounts.count == 1 else { return nil }
  return amounts.first
}

private func letterFacts(_ row: DelayCase) -> JSONValue {
  let pack = CaseTables.pack
  let verdict = pack.caseVerdict(row.facts)
  func clean(_ text: String) -> String {
    scrubNotice(text, bookingRef: row.bookingRef, names: row.passengerNames ?? [],
                codes: CaseTables.codes, capsWords: CaseTables.capsWords)
  }
  let quote = verdict.read.flatMap { read -> String? in
    let quote = clean(read.quote)
    guard !quote.isEmpty, pack.checkRead(readClass: read.readClass, quote: quote, noticeText: clean(row.noticeText ?? "")) == .ok
    else { return nil }
    return quote
  }
  return .object([
    "flight_no": row.flightNo.map(JSONValue.string) ?? .null, "date": row.incidentDate.map(JSONValue.string) ?? .null,
    "delay_minutes": verdict.minutes.map { .number(Double($0)) } ?? .null, "class": verdict.reason.map(JSONValue.string) ?? .null,
    "quote": quote.map(JSONValue.string) ?? .null, "amount": letterAmount(verdict.amount).map { .number(Double($0)) } ?? .null,
    "sections": .array(verdict.amount.map { [.string($0.section)] } ?? []), "pack_name": .string(pack.name),
  ])
}

extension AppModel {
  nonisolated static let letterFeature = "f6_letter"

  private static let letterPrompt = DomainFiles.loadForLaunch {
    try String(contentsOf: AppInfo.sharedURL.appending(path: "prompts/f6_letter.txt"), encoding: .utf8)
      .trimmingCharacters(in: .newlines)
  }

  func letterRequest(_ id: String) -> SendRequest? {
    guard online, flags.isCloudOn, let row = caseRow(id),
          let model = config.modelList(ModelLists.heavyKey).first else { return nil }
    let facts = letterFacts(row).serialized()
    let prompt = Self.letterPrompt.replacingOccurrences(of: "{facts}", with: facts)
      + "\nReturn one JSON object with subject and body fields."  // words-ok: model instruction or log reason, never on screen
    let request = SendRequest(feature: Self.letterFeature, title: S.t("up.feature_f6_letter"), modelName: model, text: prompt)
    return cloudBlock(text: request.text) == nil ? request : nil
  }

  func writeLetter(_ id: String, _ request: SendRequest) async -> WrittenLetter {
    let short = WrittenLetter(draft: nil)
    guard !Task.isCancelled, request.feature == Self.letterFeature, request.files.isEmpty,
          let current = letterRequest(id), current.text == request.text, current.modelName == request.modelName,
          let schema = guards["f6_letter.schema.json"], confirm(request) else { return short }
    #if DEBUG
    if ai.autoScript, let fake = ai.backend as? FakeBackend {
      let answer = #"{"subject":"Claim for {{BOOKING}}","body":"I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n$900 and section 19(1)"}"#  // words-ok: model instruction or log reason, never on screen
      fake.push(.answer(answer, source: .inCloud, model: request.modelName))
    }
    #endif
    var spec = FeatureSpec(id: Self.letterFeature, mode: .preferInCloud, allowedModes: [.preferInCloud, .onlyInCloud],
                           cloudModels: [request.modelName], cloudTimeout: .seconds(120), deviceAfterCloud: false)
    // Send approved this one cloud model. The short letter handles every fallback on the phone.
    spec.mode = .onlyInCloud
    let result = await runCloud(spec, prompt: request.text, waitID: request.id.uuidString)
    await refreshLedger()
    // Check here so a bad answer uses the short letter without sending a changed prompt on the router's retry.
    guard !Task.isCancelled, let current = letterRequest(id), current.text == request.text, current.modelName == request.modelName,
          let answer = result.answer, answer.sourceReported, answer.source == .inCloud,
          let draft = Self.checkLetter(answer.value, schema: schema) else { return short }
    return WrittenLetter(draft: draft)
  }

  private static let factName = try! NSRegularExpression(pattern: #"\b[A-Za-z]+_[A-Za-z_]+\b"#)

  private static func checkLetter(_ text: String, schema: SchemaGuard) -> LetterDraft? {
    guard let data = answerJSON(text), let json = try? JSONValue(data: data), schema.validate(json).isEmpty,
          let subject = json["subject"]?.stringValue, let body = json["body"]?.stringValue else { return nil }
    let draft = LetterDraft(subject: subject, body: body)
    guard let filledText = draft.usableTemplateText,
          Self.factName.firstMatch(in: filledText, range: NSRange(filledText.startIndex..., in: filledText)) == nil
    else { return nil }
    return draft
  }
}
