import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct SourceMissingTests {
  @Test func anUnreportedAnswerMapsToTheUnknownChipWithoutDeviceSuccess() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let text = "A short answer from the model."
    let app = fixture.makeApp(steps: [.answer(text, source: .inCloud, model: "")])

    let answer = try await app.ai.tryDevice().get()
    #expect(answer.text == text)
    #expect(answer.reported == false)
    let side = try #require(AppModel.side(answer.source, reported: answer.reported))
    #expect(side == .unknown)
    #expect(S.t("chip.unknown") == "Source not reported")

    let entries = await app.ai.ledger.store.entries()
    try #require(entries.contains { $0.ok })
    #expect(!entries.contains { $0.ok && $0.source == .onDevice })
    let counts = await app.ai.ledger.counts()
    #expect(counts.values.allSatisfy { $0.device == 0 })
  }

  @Test func aReportedSideMapsToItsOwnChip() {
    #expect(AppModel.side(.onDevice, reported: true) == .device)
    #expect(AppModel.side(.inCloud, reported: true) == .cloud)
  }
}
