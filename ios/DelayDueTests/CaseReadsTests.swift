import DelayLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import DelayDue

/// DD-SCREENS-2: the Flight save, the airline's words read on the device, and the second reader in the cloud.
@MainActor
struct CaseReadsTests {
  static let quote = "Crew scheduling error"
  static let notice = "Sample Person\nQ4H7T2\nBooking code ABCDEF\n\(quote)"
  static let read = #"{"class":"control","quote":"Crew scheduling error"}"#
  static let claim = #"{"subject":"Claim for {{BOOKING}}","body":"I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}\n$900 and section 19(1)"}"#

  static func flight(_ type: String = "delay", actual: String = "17:20") -> FlightForm {
    var form = FlightForm()
    form.number = "zz123"
    form.date = "2026-11-23"
    form.schedLocal = "2026-11-23T11:00"
    form.schedOffset = "-05:00"
    form.actualLocal = actual.isEmpty ? "" : "2026-11-23T\(actual)"
    form.actualOffset = actual.isEmpty ? "" : "-05:00"
    form.type = type
    form.size = "large"
    form.told = "14_or_less"
    form.booking = "Q4H7T2"
    form.names = "Sample Person\n"
    return form
  }

  func enableCloud(_ app: AppModel) {
    app.answerEligibility(adult: true, country: "CA")
    app.remoteFresh = true
    app.setCloudHelp(true)
  }

  static func letterFlight() -> FlightForm {
    var form = flight()
    form.booking = "QXBRTM"
    form.names = "Ada Renter"
    return form
  }

  func filledCase(_ rig: Rig) throws -> String {
    let id = try #require(rig.app.newCase())
    #expect(rig.app.saveFlight(id, Self.flight()) == nil)
    return id
  }

  @Test func theFlightSavesWithOffsetsAndKeepsTheBookingOnThePhone() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try filledCase(rig)
    let stored = try #require(rig.app.store.records["cases/\(id)"])
    #expect(stored["flight_no"] == .string("ZZ123"))
    #expect(stored["sched_arrival"] == .string("2026-11-23T11:00:00-05:00"))
    #expect(stored["actual_arrival"] == .string("2026-11-23T17:20:00-05:00"))
    #expect(stored["booking_ref"] == .string("Q4H7T2"))
    #expect(stored["passenger_names"] == .array([.string("Sample Person")]))
    #expect(stored["revision"] == .number(2))
    let shaped = rig.app.cloudShape(kind: "cases", stored)
    #expect(shaped["booking_ref"] == nil && shaped["passenger_names"] == nil)
    let row = try #require(rig.app.cases.first)
    #expect(row.flight == "ZZ123" && row.day == "2026-11-23")
  }

  @Test func onlyACancellationMayLeaveTheActualArrivalBlank() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    #expect(rig.app.saveFlight(id, Self.flight("cancellation", actual: "")) == nil)
    #expect(rig.app.store.records["cases/\(id)"]?["actual_arrival"] == .null)
    #expect(rig.app.missingFields(id) == [])
    #expect(rig.app.saveFlight(id, Self.flight("delay", actual: "")) == nil, "a draft may keep it blank")
    #expect(rig.app.missingFields(id) == ["actual_arrival"])
  }

  @Test func aBadNumberDateOrTimeIsRefusedWithItsLine() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    var form = Self.flight()
    form.number = "Z"
    #expect(rig.app.saveFlight(id, form) == "flight.invalid_number")
    form = Self.flight()
    form.date = "2026-02-30"
    #expect(rig.app.saveFlight(id, form) == "flight.invalid_date")
    form = Self.flight()
    form.schedOffset = "-5"
    #expect(rig.app.saveFlight(id, form) == "flight.invalid_draft_time")
    form = Self.flight()
    form.names = (1...10).map { "Person \($0)" }.joined(separator: "\n")
    #expect(rig.app.saveFlight(id, form) == "flight.invalid_names")
    #expect(rig.app.store.records["cases/\(id)"]?["flight_no"] == .null, "nothing saved")
  }

  @Test func bookingPasteKeepsThePassengerAndDropsTheBuyer() async throws {
    // Phone replay bank booking_paste-new-06.
    let source = "Can you read this? dep 19.02.2030 — flight CP632 — 1 h 45 min flight — booked by Varo Lint for Ora Tern."
    let raw = """
      ```json
      {
        "flight_no": "CP632",
        "date": "2030-02-19",
        "sched_arrival": null,
        "booking_ref": null,
        "names": [
          "Varo Lint",
          "Ora Tern"
        ]
      }
      ```
      """
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let booking = try #require(await rig.app.readBooking(source))
    #expect(booking.names == ["Ora Tern"])
  }

  @Test func bookingPasteDropsTheNamedPersonWhoWillNotTravel() async throws {
    // Phone replay bank booking_paste-new-08.
    let source = "salida 27 de agosto de 2029 / vuelo VL240 / reserva Q6TR2W. Titular: Zena Wisp; no viaja."
    let raw = """
      ```json
      {
        "flight_no": "VL240",
        "date": "2029-08-27",
        "sched_arrival": null,
        "booking_ref": "Q6TR2W",
        "names": [
          "Zena Wisp"
        ]
      }
      ```
      """
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let booking = try #require(await rig.app.readBooking(source))
    #expect(booking.names == nil)
  }

  @Test func bookingPasteMatchesSharedPassengerCases() async throws {
    let file = Rig.sharedURL.appending(path: "fixtures/messy-reads.json")
    let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
    let fixtures = try #require(rows as? [[String: Any]])
    for fixture in fixtures {
      let id = try #require(fixture["id"] as? String)
      guard id.hasPrefix("booking_paste-buyer-") || id.hasPrefix("booking_non_traveller-") else { continue }
      let raw = try #require(fixture["raw"] as? String, "\(id)")
      let input = try #require(fixture["input"] as? String, "\(id)")
      let expected = try #require(fixture["expected"] as? [String: Any], "\(id)")
      let rig = Rig(steps: [.answer(raw, source: .onDevice)])
      defer { rig.fixture.cleanUp() }
      let booking = try #require(await rig.app.readBooking(input), "\(id)")
      #expect(booking.names == expected["names"] as? [String], "\(id)")
    }
  }

  @Test(arguments: [
    "booking_paste-new-02", "booking_paste-new-08",
    "booking_wording-french-accented-month", "booking_wording-french-plain-month",
    "booking_wording-spanish-arrival", "booking_wording-localized-ambiguous",
    "booking_wording-localized-mismatch", "booking_wording-localized-impossible",
  ])
  func bookingPasteMatchesSharedWrittenDates(_ id: String) async throws {
    let file = Rig.sharedURL.appending(path: "fixtures/messy-reads.json")
    let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
    let fixtures = try #require(rows as? [[String: Any]])
    let fixture = try #require(fixtures.first { $0["id"] as? String == id })
    let raw = try #require(fixture["raw"] as? String)
    let input = try #require(fixture["input"] as? String)
    let expected = fixture["expected"] as? [String: Any]
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let booking = await rig.app.readBooking(input)
    #expect(booking?.date == expected?["date"] as? String, "\(id)")
    #expect(booking?.schedArrival == expected?["sched_arrival"] as? String, "\(id)")
  }

  @Test(arguments: [
    "Flight VL240. Passenger: Miro Brusk. Zena Wisp did not travel.",
    "Flight VL240. Passenger: Miro Brusk. Zena Wisp didn’t fly in the end.",
    "Flight VL240. Zena Wisp was not travelling; Miro Brusk was.",
    "Flight VL240. Passenger: Miro Brusk. Zena Wisp didn't fly.",
    "Flight VL240. Passenger: Miro Brusk. Zena Wisp; they were not flying.",
  ])
  func bookingPasteDropsPeopleWhoDidNotTravel(_ source: String) async throws {
    let raw = #"{"flight_no":"VL240","names":["Zena Wisp","Miro Brusk"]}"#
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let booking = try #require(await rig.app.readBooking(source))
    #expect(booking.names == ["Miro Brusk"])
  }

  @Test func confirmingTheWordsDropsPersonalLinesAndSavesTheDeviceRead() async throws {
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.notice))
    let stored = try #require(rig.app.store.records["cases/\(id)"])
    #expect(stored["notice_text"] == .string(Self.quote))
    #expect(stored["device_read"]?["class"] == .string("control"))
    #expect(stored["device_read"]?["side"] == .string("device"))
    let sent = try #require(rig.backend.requests.last?.prompt)
    #expect(!sent.contains("Q4H7T2") && !sent.contains("Sample Person") && !sent.contains("ABCDEF"))
    #expect(rig.app.verdict(id)?.amount?.amounts == [700], "the 6 h 20 min case pays 700")
    #expect(rig.app.verdict(id)?.deadline?.date == "2027-11-22")
  }

  @Test func anAnswerThatDoesNotCopyTheQuoteIsAskedOnceMoreThenDropped() async throws {
    let wrong = #"{"class":"control","quote":"Crew problem"}"#
    let rig = Rig(steps: [.answer(wrong, source: .onDevice), .answer(wrong, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.quote))
    #expect(rig.backend.requests.count == 2, "one retry")
    #expect(rig.app.store.records["cases/\(id)"]?["device_read"] == .null)

    let second = Rig(steps: [.answer(wrong, source: .onDevice), .answer(Self.read, source: .onDevice)])
    defer { second.fixture.cleanUp() }
    let other = try filledCase(second)
    #expect(await second.app.confirmNotice(other, Self.quote))
    #expect(second.app.store.records["cases/\(other)"]?["device_read"]?["quote"] == .string(Self.quote))
  }

  @Test func aQuoteNeverJoinsWordsFromBothSidesOfACut() {
    let text = scrubNotice("Practice delay notice Mira Venn Q4H7T2 " + Self.quote,
                           bookingRef: "Q4H7T2", names: ["Mira Venn"], codes: CaseTables.codes,
                           capsWords: CaseTables.capsWords)
    let check = AppModel.reasonCheck(text)
    #expect(check(Self.read) == .pass)
    #expect(check(#"{"class":"control","quote":"notice Crew scheduling error"}"#)
      == .reject(reason: "quote", rule: "Quote was not copied exactly."))

    let decomposed = AppModel.reasonCheck("Cafe\u{301} closed the runway")
    #expect(decomposed(#"{"class":"control","quote":"Café closed the runway"}"#)
      == .reject(reason: "quote", rule: "Quote was not copied exactly."))
  }

  @Test func blankFlightFieldsHoldTheReadAndTheVerdict() async throws {
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let id = try #require(rig.app.newCase())
    #expect(await rig.app.confirmNotice(id, Self.quote))
    #expect(rig.backend.requests.isEmpty, "no read while the flight is blank")
    #expect(rig.app.missingFields(id) == ["flight_no", "incident_date", "sched_arrival", "actual_arrival"])
    #expect(rig.app.verdict(id)?.amount == nil)
  }

  @Test func theSecondReaderPreviewAndItsPayloadHoldNoPersonalDetails() async throws {
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice)], online: false)
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.notice))
    let request = try #require(rig.app.secondRequest(id))
    for secret in ["Q4H7T2", "Sample Person", "ABCDEF"] { #expect(!request.text.contains(secret), "\(secret)") }
    #expect(request.text.contains(Self.quote))
    #expect(await rig.app.queueSecondReader(id, request), "offline, the read waits in the queue")
    let job = try #require(rig.app.jobs.first)
    #expect(job.kind == "second_reader" && job.isApproved)
    for secret in ["Q4H7T2", "Sample Person", "ABCDEF"] { #expect(!job.payload.contains(secret), "\(secret)") }
    #expect(rig.app.secondWaiting(id))
  }

  @Test func aRateLimitKeepsTheFirstAnswer() async throws {
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice), .fail(.rateLimited), .fail(.rateLimited),
                          .fail(.rateLimited), .fail(.rateLimited)], online: false)
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    await rig.app.registerCaseJobs()
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.quote))
    let request = try #require(rig.app.secondRequest(id))
    #expect(rig.app.recordSend(request), "Send on the sheet logs the exact text")
    #expect(await rig.app.queueSecondReader(id, request))
    rig.app.setOnline(true)
    await rig.app.runQueue()
    let stored = try #require(rig.app.store.records["cases/\(id)"])
    #expect(stored["device_read"]?["class"] == .string("control"))
    #expect(stored["cloud_read"] == .null)
    #expect(rig.app.secondWaiting(id), "the read waits for a later try")
    #expect(rig.app.verdict(id)?.amount?.amounts == [700])
  }

  @Test func aDifferingSecondReadAsksForAChoice() async throws {
    let safety = #"{"class":"safety","quote":"Crew scheduling error"}"#
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice), .answer(safety, source: .inCloud, model: "gemini-3.8-flash")],
                  online: false)
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    await rig.app.registerCaseJobs()
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.quote))
    let request = try #require(rig.app.secondRequest(id))
    #expect(rig.app.recordSend(request), "Send on the sheet logs the exact text")
    #expect(await rig.app.queueSecondReader(id, request))
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(rig.app.store.records["cases/\(id)"]?["cloud_read"]?["class"] == .string("safety"))
    #expect(rig.app.verdict(id)?.comparison?.needsPick == true)
    #expect(rig.app.verdict(id)?.amount == nil)
    #expect(rig.app.chooseClass(id, "control"))
    #expect(rig.app.verdict(id)?.amount?.amounts == [700])
  }

  @Test(arguments: [
    "Delay reason (tick one)\n[ ] issue with the crew\n[ ] ice on the runway\n[ ] urgent repair\nSelection pending.",
    "Delay reason (tick one)\n□ issue with the crew\n☐ issue with the crew\n☐ urgent repair\nSelection pending.",
    "Delay reason (tick one)\n\u{00A0}[\t] issue with the crew",
    "Delay reason (tick one)\n[ ] issue with the crew\n[x] issue with the crew\n[ ] ice on the runway\n[ ] urgent repair",
    "Delay reason (tick one)\n☐ issue with the crew\n✓ issue with the crew\n☐ ice on the runway\n☐ urgent repair",
  ], [false, true])
  func checklistReasonsRequireATickedOrStatedQuote(_ notice: String, _ cloud: Bool) async throws {
    let quote = "issue with the crew"
    let raw = #"{"class":"control","quote":"issue with the crew"}"#
    let hasCheckedReason = notice.contains("[x]") || notice.contains("✓")
    let rig = Rig(steps: [.answer(raw, source: .onDevice)], online: false)
    defer { rig.fixture.cleanUp() }
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, notice))
    if cloud {
      enableCloud(rig.app)
      await rig.app.registerCaseJobs()
      let request = try #require(rig.app.secondRequest(id))
      rig.backend.push(.answer(raw, source: .inCloud, model: request.modelName))
      #expect(rig.app.recordSend(request))
      #expect(await rig.app.queueSecondReader(id, request))
      rig.app.setOnline(true)
      await rig.app.runQueue()
    }
    let key = cloud ? "cloud_read" : "device_read"
    let read = try #require(rig.app.store.records["cases/\(id)"]?[key])
    #expect(read["class"] == .string(hasCheckedReason ? "control" : "not_stated"))
    #expect(read["quote"] == .string(hasCheckedReason ? quote : ""))
  }

  @Test(arguments: [
    "s3-notice_reason-10", "s3-notice_reason-10-checked",
    "s3-notice_reason-10-check-mark", "s3-notice_reason-10-empty-box",
  ])
  func checklistReasonsMatchPhoneReplayBank(_ id: String) async throws {
    let file = Rig.sharedURL.appending(path: "fixtures/phone-replay-bank.json")
    let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
    let fixtures = try #require(rows as? [[String: Any]])
    let fixture = try #require(fixtures.first { $0["id"] as? String == id })
    let raw = try #require(fixture["raw"] as? String)
    let notice = try #require(fixture["input"] as? String)
    let shown = try #require(fixture["shown"] as? [String: [String: Any]])
    let expected = try #require(shown["web"]?["reason"] as? [String: String])
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let caseID = try filledCase(rig)
    #expect(await rig.app.confirmNotice(caseID, notice))
    let stored = try #require(rig.app.store.records["cases/\(caseID)"])
    #expect(stored["notice_text"]?.stringValue == shown["web"]?["notice"] as? String)
    #expect(stored["device_read"]?["class"]?.stringValue == expected["class"])
    #expect(stored["device_read"]?["quote"]?.stringValue == expected["quote"])
  }

  @Test func aQueuedReadWithNoLoggedSendNeverReachesTheCloud() async throws {
    let safety = #"{"class":"safety","quote":"Crew scheduling error"}"#
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice), .answer(safety, source: .inCloud, model: "gemini-3.8-flash")],
                  online: false)
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    await rig.app.registerCaseJobs()
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.quote))
    #expect(await rig.app.queueSecondReader(id, try #require(rig.app.secondRequest(id))))
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(rig.backend.requests.count == 1, "only the device read ran")
    #expect(rig.app.store.records["cases/\(id)"]?["cloud_read"] == .null)
  }

  @Test func theLetterSendsOnlyItsReviewedFactsAndFillsOnThePhone() async throws {
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try #require(rig.app.newCase())
    #expect(rig.app.saveFlight(id, Self.letterFlight()) == nil)
    #expect(await rig.app.confirmNotice(id, Self.quote + "\nBoarding started later."))
    let row = try #require(rig.app.caseRow(id))
    let request = try #require(rig.app.letterRequest(id))
    let facts: JSONValue = .object([
      "flight_no": .string("ZZ123"), "date": .string("2026-11-23"), "delay_minutes": .number(380),
      "class": .string("within the airline's control and not required for safety"),
      "quote": .string(Self.quote), "amount": .number(700),
      "sections": .array([.string("19(1)")]),
    ])
    let template = try String(contentsOf: Rig.sharedURL.appending(path: "prompts/f6_letter.txt"), encoding: .utf8)
    let expectedPrompt = template.trimmingCharacters(in: .newlines)
      .replacingOccurrences(of: "{rulePackName}", with: "Canada Air Passenger Protection Regulations")
      .replacingOccurrences(of: "{facts}", with: facts.serialized())
    #expect(request.text == expectedPrompt + "\nReturn one JSON object with subject and body fields.")
    #expect(request.feature == "f6_letter" && request.title == "Claim letter")
    #expect(request.modelName == rig.app.config.modelList(ModelLists.heavyKey).first)
    #expect((await rig.app.writeLetter(id, request)).short)
    #expect(rig.backend.requests.count == 1)

    rig.backend.push(.answer(Self.claim, source: .inCloud, model: request.modelName))
    #expect(rig.app.recordSend(request))
    let written = await rig.app.writeLetter(id, request)
    let sent = try #require(rig.backend.requests.last)
    #expect(sent.prompt == request.text && sent.files.isEmpty)
    #expect(sent.prompt.contains("The rules are the Canada Air Passenger Protection Regulations."))
    #expect(!sent.prompt.contains("{rulePackName}"))
    #expect(sent.prompt.contains(facts.serialized()))
    #expect(sent.route.cloudModel == request.modelName)
    for personal in ["Ada Renter", "QXBRTM", "Boarding started later."] {
      #expect(!sent.prompt.contains(personal))
    }
    #expect(rig.app.payloads.first?.displayText == sent.prompt)
    #expect(!written.short)
    let letter = fillCaseLetter(row, try #require(written.draft))
    #expect(letter.canExport && letter.subject == "Claim for QXBRTM")
    #expect(letter.body.contains("I request $700 under section 19(1).\nAda Renter"))
    #expect(letter.body.components(separatedBy: "19(1)").count == 2)
    #expect(!letter.body.contains("$900"))
    let another = try #require(rig.app.letterRequest(id))
    #expect((await rig.app.writeLetter(id, another)).short)
    #expect(rig.backend.requests.count == 2, "another preview needs its own Send")
  }

  @Test func letterFactsOmitThePackName() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    #expect(!request.text.contains(#""pack_name":"#))
  }

  @Test func sendsPlainWordsForEachDelayClass() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    #expect(request.text.contains(#""class":null"#))
    let words = [
      "control": "within the airline's control and not required for safety",
      "safety": "within the airline's control but required for safety",
      "outside": "outside the airline's control",
      "not_stated": "no reason stated",
    ]
    for (reason, wording) in words.sorted(by: { $0.key < $1.key }) {
      #expect(rig.app.chooseClass(id, reason))
      let request = try #require(rig.app.letterRequest(id))
      #expect(request.text.contains(#""class":"\#(wording)""#), "Delay class: \(reason)")
    }
  }

  @Test(arguments: [false, true])
  func aLetterShowsTheCredentialWaitUntilItsCallFinishes(_ signedIn: Bool) async throws {
    let (refreshGate, releaseRefresh) = AsyncStream<Void>.makeStream()
    defer { releaseRefresh.finish() }
    let retry: FakeBackend.Step = signedIn ? .fail(.appCheck) : .answer(Self.claim, source: .inCloud)
    let backend = FakeBackend([.fail(.appCheck), retry], refresh: {
      for await _ in refreshGate {}
    })
    let clock = FakeClock()
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(backend: backend, credentialClock: clock)
    let linker = WorkspaceLinker()
    linker.currentUID = signedIn ? "test-user" : nil
    app.linker = linker
    #expect(app.startTestWorkspace(name: "Studio"))
    enableCloud(app)
    let id = try #require(app.newCase())
    let request = try #require(app.letterRequest(id))
    #expect(app.recordSend(request))
    let waitID = request.id.uuidString
    #expect(app.credentialWaitLines[waitID] == nil)

    let call = Task { await app.writeLetter(id, request) }
    let deadline = ContinuousClock.now + .seconds(2)
    while app.credentialWaitLines[waitID] == nil, ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(app.credentialWaitLines[waitID] == (signedIn ? "Waiting for the cloud." : "Still waiting for sign in."))
    #expect(clock.sleeps == [.seconds(8)])

    releaseRefresh.finish()
    #expect((await call.value).short == signedIn)
    #expect(backend.refreshCount == 1)
    #expect(backend.requests.count == 2)
    #expect(app.credentialWaitLines[waitID] == nil)
  }

  @Test func invalidLetterAnswersAndLossOfSignalUseTheShortLetter() async throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let invalid = [
      #"{"subject":"Claim for {{BOOKING}}","body":"{{NAME}} {{AMOUNT}} {{SECTION}}","extra":true}"#,
      #"{"subject":"Claim for {{BOOKING}}","body":"{{NAME}}"}"#,
      #"{"subject":"Claim for {{BOOKING}}","body":"{{NAME}} {{AMOUNT}} {{SECTION}} [RULE]"}"#,
      "I cannot write this letter.",
    ]
    for answer in invalid {
      let request = try #require(rig.app.letterRequest(id))
      let reply = FakeBackend.Step.answer(answer, source: .inCloud, model: request.modelName)
      rig.backend.push(reply, reply)
      #expect(rig.app.recordSend(request))
      #expect((await rig.app.writeLetter(id, request)).short)
      #expect(rig.backend.requests.last?.prompt == request.text)
    }
    let request = try #require(rig.app.letterRequest(id))
    #expect(rig.app.recordSend(request))
    rig.app.setOnline(false)
    #expect(rig.app.letterRequest(id) == nil)
    #expect((await rig.app.writeLetter(id, request)).short)
    #expect(rig.backend.requests.count == invalid.count * 2)
  }

  private static func modelLetter(opening: String = "My flight arrived late.", section: String = "{{SECTION}}",
                                  subject: String = "Claim for booking {{BOOKING}}", amount: String = "{{AMOUNT}}") -> String {
    JSONValue.object([
      "subject": .string(subject),
      "body": .string("Hello,\n\n\(opening) I request \(amount) under section \(section).\n\nThank you,\n{{NAME}}"),
    ]).serialized()
  }

  @Test(arguments: [
    ("This is a follow-up about my on-time arrival.", "{{SECTION}}", "This is a follow up about my on time arrival."),
    ("My flight arrived late—please review my claim.", "{{SECTION}}", "My flight arrived late, please review my claim."),
    ("My flight arrived late – please review my claim.", "{{SECTION}}", "My flight arrived late, please review my claim."),
    ("My flight arrived late.", "{{Section}}", "My flight arrived late."),
    ("My flight arrived late.", "{SECTION}", "My flight arrived late."),
    ("My flight arrived late.", "[SECTION]", "My flight arrived late."),
    ("The delay was within the airline's control.", "{{SECTION}}", "The delay was within the airline's control."),
    ("The delay was within the airline's control but required for safety.", "{{SECTION}}",
     "The delay was within the airline's control but required for safety."),
    ("The delay was outside the airline's control.", "{{SECTION}}", "The delay was outside the airline's control."),
  ])
  func cleansThePCDraftsOnTheFirstTry(_ opening: String, _ section: String, _ cleaned: String) async throws {
    let rig = Rig(steps: [.answer(Self.read, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    #expect(await rig.app.confirmNotice(id, Self.quote))
    let row = try #require(rig.app.caseRow(id))
    let request = try #require(rig.app.letterRequest(id))
    rig.backend.push(.answer(Self.modelLetter(opening: opening, section: section), source: .inCloud))
    #expect(rig.app.recordSend(request))

    let written = await rig.app.writeLetter(id, request)

    let draft = try #require(written.draft)
    let letter = fillCaseLetter(row, draft)
    #expect(letter.canExport)
    #expect(letter.body.contains("\(cleaned) I request $700 under section 19(1)."))
    #expect(rig.backend.requests.dropFirst().map(\.prompt) == [request.text])
  }

  @Test(arguments: ["-", "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}"])
  func cleansSpacedDashesInTheSubjectAndBody(_ dash: String) async throws {
    let answer = Self.modelLetter(
      opening: "The flight was on 2026-11-23 \(dash)Booking {{BOOKING}}\(dash) with code Q4H7T2."
        + " Gate 12 \(dash) 14. Flight ZZ-123.",
      subject: "Compensation Claim for Flight ZZ123 on 2026-11-23 \(dash) Booking Reference {{BOOKING}}"
    )
    let rig = Rig(steps: [.answer(answer, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    #expect(rig.app.recordSend(request))

    let draft = try #require((await rig.app.writeLetter(id, request)).draft)
    #expect(draft.subject == "Compensation Claim for Flight ZZ123 on 2026-11-23, Booking Reference {{BOOKING}}")
    #expect(draft.body.contains("The flight was on 2026-11-23, Booking {{BOOKING}}, with code Q4H7T2. Gate 12, 14. Flight ZZ-123."))
    #expect(rig.backend.requests.map(\.prompt) == [request.text])
  }

  @Test(arguments: ["\t", "\u{00A0}", "\u{FEFF}"])
  func cleansSpacedDashesAtMarksAndSlots(_ space: String) async throws {
    let answer = Self.modelLetter(subject: "Cafe\u{0301}\(space)-{{BOOKING}}-\(space)12")
    let rig = Rig(steps: [.answer(answer, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    #expect(rig.app.recordSend(request))

    let draft = try #require((await rig.app.writeLetter(id, request)).draft)
    #expect(draft.subject == "Cafe\u{0301}, {{BOOKING}}, 12")
  }

  @Test(arguments: ["unknown slot", "missing slot", "bare amount", "stray brace", "blank subject", "extra square slot"])
  func retriesARejectedLetterWithTheSameApproval(_ rejection: String) async throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    let rejected = switch rejection {
    case "unknown slot": Self.modelLetter(section: "{{RULE}}")
    case "missing slot": Self.modelLetter(section: "the regulations")
    case "bare amount": Self.modelLetter(amount: "700")
    case "stray brace": Self.modelLetter(opening: "My flight arrived late}.")
    case "blank subject": Self.modelLetter(opening: "My flight arrived late. {{BOOKING}}", subject: "   ")
    default: Self.modelLetter(opening: "My flight arrived late. [RULE]")
    }
    let accepted = Self.modelLetter(opening: "Please review the delay on my flight.")
    rig.backend.push(.answer(rejected, source: .inCloud), .answer(accepted, source: .inCloud))
    #expect((await rig.app.writeLetter(id, request)).short)
    #expect(rig.backend.requests.isEmpty)
    #expect(rig.app.recordSend(request))

    let draft = try #require((await rig.app.writeLetter(id, request)).draft)
    #expect(draft.body.contains("Please review the delay on my flight."))
    #expect(rig.backend.requests.map(\.prompt) == [request.text, request.text])
    #expect(rig.backend.requests.map(\.route.cloudModel) == [request.modelName, request.modelName])
    #expect(rig.app.payloads.map(\.attemptId) == [request.id.uuidString.lowercased()])
  }

  @Test(arguments: [
    ("control class", false), ("SAFETY class", true), ("outside class", false), ("not_stated", true),
    ("class control", false), ("class: control", false), ("(control)", false), ("[control]", false),
    ("{control}", false), ("'safety'", false), ("\"outside\"", false), ("‘safety’", false), ("“outside”", false),
  ])
  func retriesADraftThatUsesADelayCode(_ phrase: String, _ inSubject: Bool) async throws {
    let rejected = inSubject ? Self.modelLetter(subject: "Claim for {{BOOKING}}: \(phrase)")
      : Self.modelLetter(opening: "The report said \(phrase).")
    let accepted = Self.modelLetter(opening: "Please review my claim.")
    let rig = Rig(steps: [.answer(rejected, source: .inCloud), .answer(accepted, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    #expect(rig.app.recordSend(request))

    let written = await rig.app.writeLetter(id, request)
    #expect(written.draft?.body.contains("Please review my claim.") == true)
    #expect(rig.backend.requests.map(\.prompt) == [request.text, request.text])
  }

  @Test func twoDraftsWithDelayCodesUseTheBuiltInLetter() async throws {
    let rig = Rig(steps: [
      .answer(Self.modelLetter(opening: "The delay was in the control class."), source: .inCloud),
      .answer(Self.modelLetter(opening: "The report said class: safety."), source: .inCloud),
      .answer(Self.claim, source: .inCloud),
    ])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try #require(rig.app.newCase())
    #expect(rig.app.saveFlight(id, Self.letterFlight()) == nil)
    #expect(rig.app.chooseClass(id, "control"))
    let row = try #require(rig.app.caseRow(id))
    let request = try #require(rig.app.letterRequest(id))
    #expect(rig.app.recordSend(request))

    let written = await rig.app.writeLetter(id, request)
    #expect(written.short)
    #expect(rig.backend.requests.map(\.prompt) == [request.text, request.text])
    let letter = fillCaseLetter(row, written.draft)
    #expect(letter.canExport && letter.subject == "Compensation request for booking QXBRTM")
  }

  @Test func stopsAfterTwoRejectedLetters() async throws {
    let rig = Rig(steps: [
      .answer(Self.modelLetter(section: "{RULE}"), source: .inCloud),
      .answer(Self.modelLetter(section: "[RULE]"), source: .inCloud),
      .answer(Self.claim, source: .inCloud),
    ])
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    #expect(rig.app.recordSend(request))

    #expect((await rig.app.writeLetter(id, request)).short)
    #expect(rig.backend.requests.map(\.prompt) == [request.text, request.text])
    #expect(rig.app.payloads.count == 1)
  }

  @Test func claimLetterThatCopiesAFactNameUsesTheShortLetter() async throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    enableCloud(rig.app)
    let id = try filledCase(rig)
    let request = try #require(rig.app.letterRequest(id))
    let answer = Self.modelLetter(opening: "My flight_no was ZZ123.")
    let reply = FakeBackend.Step.answer(answer, source: .inCloud, model: request.modelName)
    rig.backend.push(reply, reply)
    #expect(rig.app.recordSend(request))
    let written = await rig.app.writeLetter(id, request)
    #expect(written.short)
    #expect(rig.backend.requests.map(\.prompt) == [request.text, request.text])
  }
}
