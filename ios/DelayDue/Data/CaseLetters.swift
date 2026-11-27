import DelayLogic
import Foundation
import HybridKit
#if DEBUG
import HybridKitTesting
#endif

struct WrittenLetter {
  let draft: LetterDraft?
  var editedSubject: String?
  var editedBody: String?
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
  let reason = verdict.reason.map { S.t($0 == "control" ? "letter.class_control" : "verdict.class_\($0)") }
  return .object([
    "flight_no": row.flightNo.map(JSONValue.string) ?? .null, "date": row.incidentDate.map(JSONValue.string) ?? .null,
    "delay_minutes": verdict.minutes.map { .number(Double($0)) } ?? .null, "class": reason.map(JSONValue.string) ?? .null,
    "quote": quote.map(JSONValue.string) ?? .null, "amount": letterAmount(verdict.amount).map { .number(Double($0)) } ?? .null,
    "sections": .array(verdict.amount.map { [.string($0.section)] } ?? []),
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
    let prompt = Self.letterPrompt
      .replacingOccurrences(of: "{rulePackName}", with: CaseTables.pack.name)
      .replacingOccurrences(of: "{facts}", with: facts)
      + "\nReturn one JSON object with subject and body fields."  // words-ok: model instruction or log reason, never on screen
    guard !prompt.contains("{rulePackName}") else { return nil }
    let request = SendRequest(feature: Self.letterFeature, title: S.t("up.feature_f6_letter"), modelName: model, text: prompt)
    return cloudBlock(text: request.text) == nil ? request : nil
  }

  func writeLetter(_ id: String, _ request: SendRequest) async -> WrittenLetter {
    func canSendLetter() -> Bool {
      guard !Task.isCancelled, let current = letterRequest(id) else { return false }
      return current.text == request.text && current.modelName == request.modelName && confirm(request)
    }

    let short = WrittenLetter(draft: nil)
    guard request.feature == Self.letterFeature, request.files.isEmpty,
          let schema = guards["f6_letter.schema.json"], canSendLetter() else { return short }
    #if DEBUG
    if ai.autoScript, let fake = ai.backend as? FakeBackend {
      let answer = #"{"subject":"Claim for {{BOOKING}}","body":"I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n$900 and section 19(1)"}"#  // words-ok: model instruction or log reason, never on screen
      fake.push(.answer(answer, source: .inCloud, model: request.modelName))
    }
    #endif
    // Send approved this one cloud model. The short letter handles every fallback on the phone.
    let spec = FeatureSpec(id: Self.letterFeature, mode: .onlyInCloud, allowedModes: [.preferInCloud, .onlyInCloud],
                           cloudModels: [request.modelName], cloudTimeout: .seconds(120), deviceAfterCloud: false)
    // Check outside the router so a rejected draft gets one retry with the exact approved prompt.
    for _ in 0..<2 {
      let result = await runCloud(spec, prompt: request.text, waitID: request.id.uuidString)
      await refreshLedger()
      guard canSendLetter(), let answer = result.answer else { return short }
      if answer.sourceReported, answer.source == .inCloud, let draft = Self.checkLetter(answer.value, schema: schema) {
        return WrittenLetter(draft: draft)
      }
    }
    return short
  }

  // Reject a fact's own name (such as flight_no) copied into the letter.
  private static let factName = try! NSRegularExpression(pattern: #"\b[A-Za-z]+_[A-Za-z_]+\b"#)
  private static let classCode: NSRegularExpression = {
    let word = "(?:control|safety|outside)"
    let start = #"(?<![\p{L}\p{M}\p{N}_])"#
    let end = #"(?![\p{L}\p{M}\p{N}_])"#
    let forms = [
      "not_stated",
      #"\#(start)\#(word)\s+class\#(end)"#,
      #"\#(start)class(?:\s+|\s*:\s*)\#(word)\#(end)"#,
      #"\(\s*\#(word)\s*\)"#,
      #"\[\s*\#(word)\s*\]"#,
      #"\{\s*\#(word)\s*\}"#,
      #"'\s*\#(word)\s*'"#,
      #""\s*\#(word)\s*""#,
      #"‘\s*\#(word)\s*’"#,
      #"“\s*\#(word)\s*”"#,
    ]
    return try! NSRegularExpression(pattern: forms.joined(separator: "|"), options: .caseInsensitive)
  }()
  private static let knownSlot = try! NSRegularExpression(
    pattern: #"\{\{(?:NAME|BOOKING|AMOUNT|SECTION)\}\}|\{(?:NAME|BOOKING|AMOUNT|SECTION)\}|\[(?:NAME|BOOKING|AMOUNT|SECTION)\]"#,
    options: .caseInsensitive
  )
  private static let bracketedSlot = try! NSRegularExpression(pattern: #"\[[A-Z][A-Z0-9_]*\]"#)
  private static let dashCharacter = #"[\u2010-\u2015-]"#
  private static let spacedDash: NSRegularExpression = {
    let tokenEdge = #"(?:[\p{L}\p{M}\p{N}]|\{\{[A-Z]+\}\})"#
    // The web's \s adds U+0009 through U+000D and U+FEFF to \p{Z}.
    let space = #"[\p{Z}\u0009-\u000D\uFEFF]"#
    return try! NSRegularExpression(
      pattern: #"(\#(tokenEdge))(?:\#(space)+\#(dashCharacter)\#(space)*|\#(dashCharacter)\#(space)+)(?=\#(tokenEdge))"#
    )
  }()
  private static let wordOrSlot = #"\p{L}|\{\{[A-Z]+\}\}"#
  private static let wordDash = try! NSRegularExpression(pattern: #"(\#(wordOrSlot))\s*(\#(dashCharacter))\s*(?=\#(wordOrSlot))"#)

  private static func cleanLetterText(_ text: String) -> String {
    let cleaned = NSMutableString(string: plainAnswer(text))
    let delimiters = CharacterSet(charactersIn: "{}[]")
    for match in knownSlot.matches(in: cleaned as String, range: NSRange(location: 0, length: cleaned.length)).reversed() {
      let name = cleaned.substring(with: match.range).trimmingCharacters(in: delimiters).uppercased()
      cleaned.replaceCharacters(in: match.range, with: "{{\(name)}}")
    }
    spacedDash.replaceMatches(in: cleaned, range: NSRange(location: 0, length: cleaned.length), withTemplate: "$1, ")
    for match in wordDash.matches(in: cleaned as String, range: NSRange(location: 0, length: cleaned.length)).reversed() {
      let left = cleaned.substring(with: match.range(at: 1))
      let dash = cleaned.character(at: match.range(at: 2).location)
      let separator = (0x2013...0x2015).contains(dash) ? ", " : " "
      cleaned.replaceCharacters(in: match.range, with: left + separator)
    }
    return cleaned as String
  }

  private static func checkLetter(_ text: String, schema: SchemaGuard) -> LetterDraft? {
    guard let data = answerJSON(text), let json = try? JSONValue(data: data), schema.validate(json).isEmpty,
          let subject = json["subject"]?.stringValue, let body = json["body"]?.stringValue else { return nil }
    let draft = LetterDraft(subject: cleanLetterText(subject), body: cleanLetterText(body))
    guard let filled = draft.usableTemplate else { return nil }
    let filledText = filled.subject + "\n" + filled.body
    let range = NSRange(filledText.startIndex..., in: filledText)
    guard factName.firstMatch(in: filledText, range: range) == nil,
          bracketedSlot.firstMatch(in: filledText, range: range) == nil,
          ![filled.subject, filled.body].contains(where: {
            classCode.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil
          }) else { return nil }
    return draft
  }
}
