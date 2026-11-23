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
    #expect(await rig.app.queueSecond(id, request), "offline, the read waits in the queue")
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
    #expect(await rig.app.queueSecond(id, request))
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
    #expect(await rig.app.queueSecond(id, request))
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(rig.app.store.records["cases/\(id)"]?["cloud_read"]?["class"] == .string("safety"))
    #expect(rig.app.verdict(id)?.comparison?.needsPick == true)
    #expect(rig.app.verdict(id)?.amount == nil)
    #expect(rig.app.chooseClass(id, "control"))
    #expect(rig.app.verdict(id)?.amount?.amounts == [700])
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
    #expect(await rig.app.queueSecond(id, try #require(rig.app.secondRequest(id))))
    rig.app.setOnline(true)
    await rig.app.runQueue()
    #expect(rig.backend.requests.count == 1, "only the device read ran")
    #expect(rig.app.store.records["cases/\(id)"]?["cloud_read"] == .null)
  }
}
