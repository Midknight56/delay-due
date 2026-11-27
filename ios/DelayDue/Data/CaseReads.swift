import DelayLogic
import Foundation
import HybridKit
#if DEBUG
import HybridKitTesting
#endif

/// One reader's answer as the case stores it (shared/schemas/domain_enums.json `read`).
nonisolated struct CaseRead: Codable, Equatable, Sendable {
  var readClass: String
  var quote: String
  var side: String
  var model: String
  var at: String

  enum CodingKeys: String, CodingKey {
    case quote, side, model, at
    case readClass = "class"
  }

  var read: Read { Read(readClass: readClass, quote: quote) }

  var json: JSONValue {
    .object(["class": .string(readClass), "quote": .string(quote), "side": .string(side), "model": .string(model),
             "at": .string(at)])
  }
}

/// The rule pack and the personal code table, read once at launch (a missing or broken file stops the start).
nonisolated enum CaseTables {
  static let pack = DomainFiles.loadForLaunch { try ApprPack(shared: AppInfo.sharedURL) }
  static let codes = DomainFiles.loadForLaunch { try PersonalCode.load(shared: AppInfo.sharedURL) }
  static let capsWords = DomainFiles.loadForLaunch { try PersonalCode.capsWords(shared: AppInfo.sharedURL) }
  static let reasonPrompt = DomainFiles.loadForLaunch {
    try String(contentsOf: AppInfo.sharedURL.appending(path: "prompts/f1b_reason.txt"), encoding: .utf8)
  }
}

/// The Flight sheet's fields as typed. Arrivals are a local time and a UTC offset, joined on save.
struct FlightForm: Equatable {
  var number = ""
  var date = ""
  var schedLocal = ""
  var schedOffset = ""
  var actualLocal = ""
  var actualOffset = ""
  var type = "delay"
  var size = "unsure"
  var told = "unsure"
  var refund = false
  var booking = ""
  var names = ""

  init() {}

  init(_ record: DelayCase) {
    number = record.flightNo ?? ""
    date = record.incidentDate ?? ""
    (schedLocal, schedOffset) = Self.split(record.schedArrival)
    (actualLocal, actualOffset) = Self.split(record.actualArrival)
    type = record.incidentType ?? "delay"
    size = record.carrierSize ?? "unsure"
    told = record.toldDaysBefore ?? "unsure"
    refund = record.choseRefund ?? false
    booking = record.bookingRef ?? ""
    names = (record.passengerNames ?? []).joined(separator: "\n")
  }

  /// 2026-11-23T11:00:00-05:00 as its local part and its offset.
  static func split(_ value: String?) -> (String, String) {
    guard let value, let match = value.range(of: #"(Z|[+-]\d{2}:\d{2})$"#, options: [.regularExpression, .caseInsensitive])
    else { return ("", "") }
    return (String(value[..<match.lowerBound]), String(value[match]))
  }

  /// nil when both parts are blank, "" when only one is (an error), else the joined time.
  static func join(_ local: String, _ offset: String) -> String? {
    let local = local.trimmingCharacters(in: .whitespaces)
    let offset = offset.trimmingCharacters(in: .whitespaces)
    if local.isEmpty && offset.isEmpty { return nil }
    guard !local.isEmpty, !offset.isEmpty else { return "" }
    return local + (local.count == 16 ? ":00" : "") + offset.uppercased()
  }

  static func validTime(_ value: String) -> Bool { delayMinutes(sched: value, actual: value) == 0 }
}

/// Fields a pasted booking may fill (shared/schemas/ai/f2_booking.schema.json).
nonisolated struct BookingRead: Decodable, Equatable, Sendable {
  var flightNo: String?
  var date: String?
  var schedArrival: String?
  var bookingRef: String?
  var names: [String]?

  enum CodingKeys: String, CodingKey {
    case date, names
    case flightNo = "flight_no"
    case schedArrival = "sched_arrival"
    case bookingRef = "booking_ref"
  }
}

private enum BookingPassengers {
  private static let nameShape = #"\A[\p{L}\p{M}][\p{L}\p{M}.'\u2019 -]*\p{L}\z"#
  private static let buyerRole = #"(?:buyer|booker|purchaser|payer)"#
  private static let buyerLabel =
    #"(?<![a-z0-9_])(?:(?:booked|bought|purchased|paid(?:[ \t]+for)?)[ \t]+by|\#(buyerRole)(?:['\u2019]s)?(?:[ \t]+name)?)(?![a-z0-9_])"#
    + #"(?:[ \t]+(?:is|was)(?![a-z0-9_]))?(?:[ \t\r\n]+|[ \t]*[:=\u2013\u2014-][ \t\r\n]*)["'\u2018\u2019\u201C\u201D]?"#
  private static let buyerDescription =
    #"(?:[ \t]+(?:is|was)[ \t]+(?:the[ \t]+)?\#(buyerRole)(?![a-z0-9_])|[ \t]*\([ \t]*\#(buyerRole)[ \t]*\)|"#
    + #"[ \t]+(?:booked|bought|purchased|paid[ \t]+for)[ \t]+(?:the|this|a|an|their)[ \t]+(?:booking|ticket|flight|trip|fare|reservation)(?![a-z0-9_]))"#
  private static let noTravel =
    #"(?:(?:(?:is|are|was|were)[ \t]+)?not[ \t]+(?:travell?ing|flying|(?:a[ \t]+)?(?:travell?er|passenger))|"#
    + #"(?:not|(?:do|does|did|will)[ \t]+not|(?:don|doesn|didn|won)['\u2019]t)[ \t]+(?:travel|fly)|"#
    + #"no[ \t]+(?:viaja(?:n|r[\u00E1n]?)?|vuelan?|volar[\u00E1]?)|ne[ \t]+voyage(?:nt|ra)?[ \t]+pas)"#

  static func copiedNames(_ names: [String], from source: String) -> [String]? {
    let copied = names.filter { name in
      let literal = NSRegularExpression.escapedPattern(for: name)
      guard name.range(of: nameShape, options: .regularExpression) != nil,
            source.range(of: #"(?<![\p{L}\p{N}])\#(literal)(?![\p{L}\p{N}])"#, options: .regularExpression) != nil
      else { return false }

      // Consume one scalar at a time in the case-insensitive match, as the web pattern does.
      let writtenName = name.unicodeScalars.map { scalar in
        let codePoint = String(scalar.value, radix: 16)
        return #"(?![^\x{\#(codePoint)}])[\s\S]"#
      }.joined()
      return !namedAsBuyer(source, writtenName) && !namedAsNotTravelling(source, writtenName)
    }
    return copied.isEmpty ? nil : copied
  }

  private static func namedAsBuyer(_ source: String, _ name: String) -> Bool {
    let pattern = #"\#(buyerLabel)\#(name)(?![\p{L}\p{N}])|(?<![\p{L}\p{N}])\#(name)\#(buyerDescription)"#
    return source.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
  }

  private static func namedAsNotTravelling(_ source: String, _ name: String) -> Bool {
    // Match a predicate attached to this name, or a label that starts a clause.
    let afterName = #"(?<![\p{L}\p{M}\p{N}])\#(name)["'\u2019\u201D]?(?:[ \t]+|[ \t]*[,;:(\u2013\u2014-][ \t]*|[ \t]*\r?\n[ \t]*)"#
      + #"(?:(?:he|she|they|il|elle|[\u00E9]l|ella)[ \t]+)?\#(noTravel)(?![\p{L}\p{M}\p{N}]|[ \t]*:)"#
    let label = #"(?:^|[.!?;|\r\n])[ \t]*\#(noTravel)[ \t]*:[ \t]*["'\u2018\u201C]?\#(name)(?![\p{L}\p{M}\p{N}])"#
    return source.range(of: afterName + "|" + label, options: [.regularExpression, .caseInsensitive]) != nil
  }
}

nonisolated private struct ReasonAnswer: Decodable, Sendable {
  let readClass: String
  let quote: String
  enum CodingKeys: String, CodingKey { case quote, readClass = "class" }

  // Match the web's multiline anchors and unchecked markers.
  private static let uncheckedLine = try! NSRegularExpression(
    pattern: #"(?:\A|(?<=[\n\r\u2028\u2029]))[\t\p{Zs}]*(?:\[[\t\p{Zs}]*\]|[\u2610\u25A1])[^\n]*"#
  )

  func stated(in text: String) -> ReasonAnswer {
    guard !quote.isEmpty else { return self }
    let notice = text as NSString
    let lines = Self.uncheckedLine.matches(in: text, range: NSRange(location: 0, length: notice.length))
    // Search each span separately so a quote cannot bridge an unchecked line.
    var start = 0
    for line in lines {
      let span = NSRange(location: start, length: line.range.location - start)
      if notice.range(of: quote, options: .literal, range: span).location != NSNotFound { return self }
      start = NSMaxRange(line.range)
    }
    let tail = NSRange(location: start, length: notice.length - start)
    if notice.range(of: quote, options: .literal, range: tail).location != NSNotFound { return self }
    return ReasonAnswer(readClass: "not_stated", quote: "")
  }
}

nonisolated private struct SecondPayload: Codable, Sendable {
  let id: String
  let text: String
}

extension AppModel {
  static let secondReader = "second_reader"

  func caseRow(_ id: String) -> DelayCase? { cases.first { $0.id == id } }
  func missingFields(_ id: String) -> [String]? { caseRow(id)?.missing }
  func verdict(_ id: String) -> CaseVerdict? { caseRow(id).map { CaseTables.pack.caseVerdict($0.facts) } }

  /// Saves one case after `change`: the notice is cleaned again, a read whose quote is no longer in it is dropped, and
  /// the revision and time move on. False when the case is gone, `change` refuses, or the save fails.
  @discardableResult
  func updateCase(_ id: String, _ change: (inout [String: JSONValue]) -> Bool) -> Bool {
    guard var record = store.records["cases/\(id)"]?.objectValue, change(&record) else { return false }
    Self.cleanNotice(&record)
    record["revision"] = .number((record["revision"]?.numberValue ?? 1) + 1)
    record["updated_at"] = .string(Dates.stamp())
    return commit([("cases", id, RawJSON(.object(record)))])
  }

  /// web `cleanCaseNotice`: checked again on every save.
  static func cleanNotice(_ record: inout [String: JSONValue]) {
    let before = record["notice_text"]?.stringValue ?? ""
    let names = record["passenger_names"]?.arrayValue?.compactMap(\.stringValue) ?? []
    let booking = record["booking_ref"]?.stringValue
    let clean = { (text: String) in scrubNotice(text, bookingRef: booking, names: names, codes: CaseTables.codes,
                            capsWords: CaseTables.capsWords) }
    let notice = clean(before)
    record["notice_text"] = .string(notice)
    for key in ["device_read", "cloud_read"] {
      guard let read = record[key], let quote = read["quote"]?.stringValue else { continue }
      let kept = clean(quote) == quote.trimmingCharacters(in: .whitespacesAndNewlines)
        && CaseTables.pack.checkRead(readClass: read["class"]?.stringValue, quote: quote, noticeText: notice) == .ok
      if !kept { record[key] = .null }
    }
    if notice != before { record["chosen_class"] = .null }
  }

  /// S05 Save flight: nil when saved, else the strings key of the line to show.
  func saveFlight(_ id: String, _ form: FlightForm) -> String? {
    guard let row = caseRow(id) else { return "cases.save_failed" }
    let number = form.number.trimmingCharacters(in: .whitespaces).uppercased()
    let date = form.date.trimmingCharacters(in: .whitespaces)
    let scheduled = FlightForm.join(form.schedLocal, form.schedOffset)
    let actual = FlightForm.join(form.actualLocal, form.actualOffset)
    let people = form.names.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    let booking = form.booking.trimmingCharacters(in: .whitespaces)
    let required = row.state == "sent" || row.state == "answered"
    if (required || !number.isEmpty) && number.range(of: #"^[A-Z0-9]{2,8}$"#, options: .regularExpression) == nil {
      return "flight.invalid_number"
    }
    if (required || !date.isEmpty) && CalendarDay.parse(date) == nil { return "flight.invalid_date" }
    if scheduled.map({ !FlightForm.validTime($0) }) == true || actual.map({ !FlightForm.validTime($0) }) == true
      || (required && (scheduled == nil || (form.type == "delay" && actual == nil))) {
      return required ? "flight.invalid_time" : "flight.invalid_draft_time"
    }
    if people.count > 9 || people.contains(where: { $0.count > 80 }) { return "flight.invalid_names" }
    if booking.count > 12 { return "flight.booking_limit" }
    let saved = updateCase(id) { r in
      r["flight_no"] = number.isEmpty ? .null : .string(number)
      r["incident_date"] = date.isEmpty ? .null : .string(date)
      r["incident_type"] = .string(form.type)
      r["sched_arrival"] = scheduled.map(JSONValue.string) ?? .null
      r["actual_arrival"] = actual.map(JSONValue.string) ?? .null
      r["carrier_size"] = .string(form.size)
      r["told_days_before"] = .string(form.told)
      r["chose_refund"] = .bool(form.refund)
      r["booking_ref"] = booking.isEmpty ? .null : .string(booking)
      r["passenger_names"] = people.isEmpty ? .null : .array(people.map(JSONValue.string))
      return true
    }
    return saved ? nil : "cases.save_failed"
  }

  /// S07 pick: the person's class, kept only while the notice is the one they read.
  @discardableResult
  func chooseClass(_ id: String, _ value: String) -> Bool {
    let notice = caseRow(id)?.noticeText
    return updateCase(id) { r in
      guard r["notice_text"]?.stringValue == notice else { return false }
      r["chosen_class"] = .string(value)
      return true
    }
  }

  /// The cleaned notice (at most 2000 characters, or less by `notice_max_chars`) and the reason prompt around it.
  func reasonInput(_ row: DelayCase) -> (text: String, prompt: String) {
    let limit = config.number("notice_max_chars").map { Int($0) }.flatMap { $0 > 0 ? $0 : nil } ?? 2000
    let clean = scrubNotice(row.noticeText ?? "", bookingRef: row.bookingRef, names: row.passengerNames ?? [],
                            codes: CaseTables.codes,
                            capsWords: CaseTables.capsWords)
    let text = String(clean.prefix(min(2000, limit))).trimmingCharacters(in: .whitespacesAndNewlines)
    let pack = CaseTables.pack
    let filled = CaseTables.reasonPrompt
      .replacingOccurrences(of: "{pack.control_examples}", with: pack.controlExamples)
      .replacingOccurrences(of: "{pack.safety_examples}", with: pack.safetyExamples)
      .replacingOccurrences(of: "{pack.outside_examples}", with: pack.outsideExamples)
      .replacingOccurrences(of: "{notice_text}", with: text)
    return (text, "Answer with a JSON object with class and quote fields.\n\n" + filled)  // words-ok: model instruction or log reason, never on screen
  }

  /// The plain check on a reader's answer: the schema, then the quote copied exactly from the cleaned notice.
  nonisolated static func reasonCheck(_ text: String) -> @Sendable (String) -> CheckResult {
    { answer in
      guard let data = answerJSON(answer), let read = try? JSONDecoder().decode(ReasonAnswer.self, from: data),
            ["control", "safety", "outside", "not_stated"].contains(read.readClass) else {
        return .reject(reason: "schema", rule: "Return a JSON object with class and quote fields.")  // words-ok: model instruction or log reason, never on screen
      }
      guard read.quote.isEmpty || text.range(of: read.quote, options: .literal) != nil,
            CaseTables.pack.checkRead(readClass: read.readClass, quote: read.quote, noticeText: text) == .ok else {
        return .reject(reason: "quote", rule: "Quote was not copied exactly.")  // words-ok: model instruction or log reason, never on screen
      }
      return .pass
    }
  }

  nonisolated static func answerJSON(_ value: String) -> Data? {
    var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.hasPrefix("```"), let first = text.firstIndex(of: "\n"), text.hasSuffix("```") {
      text = String(text[text.index(after: first)..<text.index(text.endIndex, offsetBy: -3)])
    }
    return text.hasPrefix("{") ? Data(text.utf8) : nil
  }

  /// S06 Confirm and read: saves the cleaned words (clearing both reads and the choice), then reads the reason on this
  /// device only, once the flight fields are filled. False only when the save failed.
  func confirmNotice(_ id: String, _ raw: String) async -> Bool {
    let saved = updateCase(id) { r in
      r["notice_text"] = .string(String(raw.prefix(4000)))
      r["device_read"] = .null
      r["cloud_read"] = .null
      r["chosen_class"] = .null
      return true
    }
    guard saved, let row = caseRow(id), row.missing.isEmpty else { return saved }
    let input = reasonInput(row)
    guard !input.text.isEmpty else { return true }
    #if DEBUG
    if ai.autoScript, let fake = ai.backend as? FakeBackend {
      let line = input.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
      fake.push(.answer(#"{"class":"control","quote":"\#(line)"}"#, source: .onDevice))
    }
    #endif
    let spec = FeatureSpec(id: "notice_reason", mode: .onlyOnDevice, deviceAnswerTokens: 256)
    let result = await ai.router.run(spec, prompt: input.prompt, check: Self.reasonCheck(input.text))
    await refreshLedger()
    guard let answer = result.answer, answer.sourceReported, answer.source == .onDevice,
          let data = Self.answerJSON(answer.value), let decoded = try? JSONDecoder().decode(ReasonAnswer.self, from: data)
    else { return true }
    let value = decoded.stated(in: input.text)
    let read = CaseRead(readClass: value.readClass, quote: value.quote, side: "device",
                        model: answer.modelName ?? "device", at: Dates.stamp())
    let notice = row.noticeText
    updateCase(id) { r in
      guard r["notice_text"]?.stringValue == notice, r["device_read"] == .null,
            let latest = try? JSONDecoder().decode(DelayCase.self, from: Data(JSONValue.object(r).serialized().utf8)),
            latest.missing.isEmpty else { return false }
      r["device_read"] = read.json
      return true
    }
    return true
  }

  /// S05 Paste booking: the fields the device model finds in the pasted text. Never the cloud.
  func readBooking(_ text: String) async -> BookingRead? {
    let source = String(text.prefix(2000))
    let prompt = "Copy only fields present as JSON: flight_no, date (YYYY-MM-DD), sched_arrival (with offset), "  // words-ok: model instruction or log reason, never on screen
      + "booking_ref, names (an array of strings). Leave missing fields empty.\n\n" + source  // words-ok: model instruction or log reason, never on screen
    #if DEBUG
    if ai.autoScript, let fake = ai.backend as? FakeBackend {
      fake.push(.answer(#"{"flight_no":"AC123","date":"2026-10-04","sched_arrival":"2026-10-04T18:00:00-04:00","booking_ref":"Q4H7T2"}"#,
                        source: .onDevice))
    }
    #endif
    let spec = FeatureSpec(id: "booking_paste", mode: .onlyOnDevice, deviceAnswerTokens: 256)
    let result = await ai.router.run(spec, prompt: prompt) { answer in
      Self.answerJSON(answer).flatMap { try? JSONDecoder().decode(BookingRead.self, from: $0) } == nil
        ? .reject(reason: "schema", rule: "Expected booking fields.") : .pass  // words-ok: model instruction or log reason, never on screen
    }
    await refreshLedger()
    guard let answer = result.answer, answer.sourceReported, answer.source == .onDevice,
          let data = Self.answerJSON(answer.value),
          var read = try? JSONDecoder().decode(BookingRead.self, from: data) else { return nil }
    (read.date, read.schedArrival) = BookingDates.read(source, reportedDay: read.date, reportedArrival: read.schedArrival)
    read.names = BookingPassengers.copiedNames(read.names ?? [], from: source)
    return read
  }

  var secondReaderEnabled: Bool { config.string("second_reader_enabled") != "false" }

  /// S07 Second reader: the exact request the send sheet shows, or nil when there is nothing to send.
  func secondRequest(_ id: String) -> SendRequest? {
    guard secondReaderEnabled, let row = caseRow(id), row.missing.isEmpty, row.cloudRead == nil,
          !secondWaiting(id) else { return nil }
    let input = reasonInput(row)
    guard !input.text.isEmpty else { return nil }
    return SendRequest(feature: Self.secondReader, title: S.t("up.feature_second_reader"),
                       modelName: config.modelList(ModelLists.lightKey).first ?? "", text: input.prompt)
  }

  /// After Send on the sheet: the read waits in the queue (offline or over a limit) and runs when it can.
  func queueSecondReader(_ id: String, _ request: SendRequest) async -> Bool {
    guard let row = caseRow(id), reasonInput(row).prompt == request.text,
          let payload = CaseJSON.text(SecondPayload(id: id, text: reasonInput(row).text)) else { return false }
    do {
      try await enqueue(kind: Self.secondReader, feature: Self.secondReader, payload: payload)
    } catch {
      lastError = String(describing: error)
      return false
    }
    await runQueue()
    return jobs.contains { secondCase($0) == id }
  }

  func secondWaiting(_ id: String) -> Bool {
    jobs.contains { secondCase($0) == id && [.waiting, .waitingQuota, .running, .blocked].contains($0.status) }
  }

  func secondCredentialWaitLine(_ id: String) -> String? {
    for job in jobs {
      if let line = credentialWaitLines[job.id], secondCase(job) == id { return line }
    }
    return nil
  }

  func secondFailed(_ id: String) -> Bool {
    jobs.last { secondCase($0) == id }?.status == .failed && caseRow(id)?.cloudRead == nil
  }

  private func secondCase(_ job: CloudJob) -> String? {
    guard job.kind == Self.secondReader else { return nil }
    return (try? JSONDecoder().decode(SecondPayload.self, from: Data(job.payload.utf8)))?.id
  }

  /// Send on the sheet logged this exact text. A queued read checks the log again when it runs.
  func confirm(_ request: SendRequest) -> Bool {
    let sha = Self.sha(request.text)
    return payloads.contains {
      $0.feature == request.feature && $0.payloadSha256 == sha
        && (request.feature != Self.letterFeature || $0.attemptId == request.id.uuidString.lowercased())
    }
  }

  func registerCaseJobs() async {
    ai.register(features: [Self.letterFeature])
    await registerJob(kind: Self.secondReader) { [weak self] job, model in
      guard let self else { throw HybridError(.cloudOff) }
      return try await self.runSecond(job, model: model)
    }
  }

  /// The queued second read: the same cleaned text the person approved, read in the cloud, its quote checked.
  func runSecond(_ job: CloudJob, model: String) async throws -> String {
    guard let payload = try? JSONDecoder().decode(SecondPayload.self, from: Data(job.payload.utf8)),
          let row = caseRow(payload.id), row.missing.isEmpty, reasonInput(row).text == payload.text else {
      throw HybridError(.badRequest, "The review is no longer available.")  // words-ok: model instruction or log reason, never on screen
    }
    let input = reasonInput(row)
    let sent = SendRequest(feature: Self.secondReader, title: S.t("up.feature_second_reader"), modelName: model,
                           text: input.prompt)
    guard job.isApproved, confirm(sent) else { throw HybridError(.cloudOff) }
    #if DEBUG
    if ai.autoScript, let fake = ai.backend as? FakeBackend {
      let line = input.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
      fake.push(.answer(#"{"class":"outside","quote":"\#(line)"}"#, source: .inCloud, model: model))
    }
    #endif
    let spec = FeatureSpec(id: Self.secondReader, mode: .onlyInCloud, cloudModels: [model])
    let result = await runCloud(spec, prompt: input.prompt, waitID: job.id, check: Self.reasonCheck(input.text))
    await refreshLedger()
    switch result {
    case let .failed(kind, detail):
      throw HybridError(kind, detail)
    case let .answer(answer):
      guard answer.sourceReported, answer.source == .inCloud, let data = Self.answerJSON(answer.value),
            let decoded = try? JSONDecoder().decode(ReasonAnswer.self, from: data) else {
        throw HybridError(.badRequest, "The second reader could not quote the notice.")  // words-ok: model instruction or log reason, never on screen
      }
      let value = decoded.stated(in: input.text)
      let read = CaseRead(readClass: value.readClass, quote: value.quote, side: "cloud",
                          model: answer.modelName ?? model, at: Dates.stamp())
      updateCase(payload.id) { r in
        guard r["notice_text"]?.stringValue == row.noticeText else { return false }
        let device = r["device_read"]?["class"]?.stringValue
        if r["cloud_read"] == .null, let device, device != read.readClass { r["chosen_class"] = .null }
        r["cloud_read"] = read.json
        return true
      }
      return answer.value
    }
  }
}

/// Sorted JSON text for a queued payload, so its consent hash is stable.
nonisolated enum CaseJSON {
  static func text(_ value: some Encodable) -> String? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) }
  }
}
