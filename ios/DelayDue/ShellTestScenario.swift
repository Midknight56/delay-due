#if DEBUG
import DelayLogic
import HybridKit
import HybridKitTesting
import SwiftUI

/// Launch fixtures for XCUITest. Screens and controls still use the app's views and model actions.
enum ShellTestScenario: String {
  case savedWorkspace, finishTour, cancelledLink, blockedLink, clashCard, accountWorkspace
  case unknownSource, deviceSource, cloudSource, markedAnswer, topBars, imageSend, tabLayout, letterCase
  /// The letter case with its reason picked, for the redesign pictures of Verdict and Letter.
  case pictureCase, narrowLetter
  /// The letter case with the airline's words read on the device, for the Verdict picture on the reader path.
  case readerCase, offlineReader, ledgerWords

  static var launched: Self? {
    guard Launch.fresh else { return nil }
    return Launch.value("-uiTest").flatMap(Self.init(rawValue:))
  }

  func prepare(_ app: AppModel) -> AppModel {
    switch self {
    case .savedWorkspace:
      app.startWorkspace(name: "Studio", fields: WorkspaceSample.fields)
      return AppModel(folder: app.folder, backend: app.ai.backend, online: app.online)
    case .tabLayout:
      app.startWorkspace(name: S.nameHint, fields: WorkspaceSample.fields)
    case .cancelledLink:
      app.linker = TestGoogleLinker(result: .cancelled)
    case .blockedLink:
      app.linker = TestGoogleLinker(result: .blocked)
    case .accountWorkspace:
      app.startWorkspace(name: "This device's studio", fields: WorkspaceSample.fields)
      app.linker = TestGoogleLinker(result: .inUse(LinkHandle("ui-test")))
    case .unknownSource, .deviceSource, .cloudSource:
      app.ai.autoScript = false
      let backend = app.ai.backend as? FakeBackend
      backend?.push(.answer("A short answer from the model.",
                            source: self == .deviceSource ? .onDevice : .inCloud,
                            model: self == .unknownSource ? "" : nil))
    case .markedAnswer:
      app.ai.autoScript = false
      (app.ai.backend as? FakeBackend)?.push(.answer("1. **Circle**", source: .onDevice))
    case .imageSend:
      // Cloud help on, so the image tick is the only thing that holds Send.
      app.setSync(true)
      app.remoteFresh = true
      app.answerEligibility(adult: true, country: app.cloudCountries.first)
      app.setCloudHelp(true)
    case .letterCase, .pictureCase, .readerCase, .narrowLetter, .offlineReader:
      guard let id = app.newCase() else { break }
      var flight = FlightForm()
      flight.number = "ZZ123"
      flight.date = "2026-11-23"
      flight.schedLocal = "2026-11-23T11:00"
      flight.actualLocal = "2026-11-23T17:20"
      flight.schedOffset = "-05:00"
      flight.actualOffset = "-05:00"
      flight.size = "large"
      flight.told = "14_or_less"
      flight.booking = "QXBRTM"
      flight.names = "Ada Renter"
      _ = app.saveFlight(id, flight)
      if self == .pictureCase || self == .narrowLetter { _ = app.chooseClass(id, "control"); break }
      if self == .readerCase { app.seedReaderRead(id, words: "Crew scheduling error"); break }
      if self == .offlineReader { app.seedReaderRead(id, words: "Crew scheduling error") }
      if (app.online || self == .offlineReader) && app.ai.autoScript {
        app.remoteFresh = true
        app.answerEligibility(adult: true, country: "CA")
        app.setCloudHelp(true)
      }
    case .ledgerWords:
      for feature in ["second_reader", "f6_letter", "f5_cards"] {
        _ = app.recordSend(.init(feature: feature, title: "", modelName: "", text: "Crew scheduling error"))
      }
      Task {
        for feature in ["second_reader", "f6_letter", "f5_cards", "booking_paste", "notice_reason"] {
          await app.ai.ledger.record(.init(feature: feature, source: .onDevice, ok: true, at: .now))
        }
        for (feature, failure) in [("second_reader", FailureKind.rateLimited), ("f5_cards", .serverBusy)] {
          var job = CloudJob(id: feature, kind: feature, feature: feature, payload: "{}", deviceId: app.prefs.deviceId, now: .now)
          job.status = .failed
          job.lastError = failure
          try? await app.jobStore.save(job)
        }
        await app.refreshJobs()
      }
    case .finishTour, .clashCard, .topBars:
      break
    }
    return app
  }

  @ViewBuilder func root(app: AppModel) -> some View {
    switch self {
    case .imageSend:
      // A send with one picture: the sheet must show it and hold Send until the image tick.
      SendSheet(request: AppModel.SendRequest(feature: "f_test", title: "Read a label", modelName: "test-model-with-a-long-name",
                                              text: S.t("up.exact_picture"), files: [Self.testPicture]),
                onSend: {}, onNotNow: {})
    case .clashCard:
      // The card sits in a scroll, as on More: at accessibility text sizes it is taller than a 568 point screen.
      ScrollView {
        ClashCard(mine: 120, mineSaved: "2026-11-20T09:00:00.000Z", theirs: 4_321,
                  theirSaved: "2026-11-18T14:05:00.000Z", busy: false, use: {}, keep: {})
          .padding(.horizontal, T.edge)
      }
        .frame(width: 320, height: 568)
        .background(T.p.background)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("test.clash.viewport")
    case .topBars:
      // The header with a long app name at 360 pt (a small Android width), iPhone SE and iPhone 17 Pro widths, a title
      // too long for any row at 360 pt, and each chip alone at its ideal width.
      VStack(alignment: .leading, spacing: T.gap) {
        ForEach([360, 375, 402], id: \.self) { width in
          TopBar(title: "Delay Due", showStatus: {}, openLedger: {})
            .frame(width: CGFloat(width))
            .clipped()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("test.bar.\(width)")
        }
        TopBar(title: "Delay Due for the Night Shift Team", showStatus: {}, openLedger: {})
          .frame(width: 360)
          .clipped()
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("test.bar.longTitle")
        HStack(spacing: T.gap) {
          StatusChips.signal(app).accessibilityIdentifier("test.ideal.signal")
          StatusChips.sync(app).accessibilityIdentifier("test.ideal.sync")
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(T.p.background)
    case .finishTour:
      RootView().safeAreaInset(edge: .bottom) {
        if !app.prefs.tourDone {
          Button("Finish tour as workspace arrives") {
            // Deliver both model events in one turn, before SwiftUI removes the tour.
            guard app.startWorkspace(name: "Studio", fields: WorkspaceSample.fields) else { return }
            app.finishTour()
          }
          .accessibilityIdentifier("test.finish-tour")
        }
      }
    case .tabLayout:
      RootView()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("test.tabs.viewport")
    case .offlineReader:
      VerdictSheet().safeAreaInset(edge: .top) {
        if !app.online { Button("Reconnect") { app.setOnline(true) }.accessibilityIdentifier("test.reconnect") }
      }
    case .narrowLetter:
      let paragraph = "I am writing about the delay on my flight and would appreciate a reply. "
      let draft = LetterDraft(subject: "Compensation request for the disruption to booking {{BOOKING}}",
                              body: String(repeating: paragraph, count: 10) + "I request {{AMOUNT}} under section {{SECTION}}.\n{{NAME}}")
      LetterSheet(written: .constant(WrittenLetter(draft: draft)))
        .frame(width: 320)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("test.letter.viewport")
    default:
      RootView()
    }
  }
}

/// A long form in the Home scroll view that can keep the keyboard up while its last button is used.
struct TabLayoutForm: View {
  @State private var name = ""
  @State private var on = false
  @FocusState private var editing: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      TextField(S.t("setup.name"), text: $name)
        .textFieldStyle(.roundedBorder)
        .font(T.body)
        .focused($editing)
        .submitLabel(.done)
        .onSubmit { editing = false }
        .accessibilityIdentifier("test.tabs.name")
      ForEach(0..<6) { _ in
        Text(S.t("privacy.local")).font(T.body).foregroundStyle(T.p.secondText)
      }
      Button(S.t("common.next")) { on.toggle() }
        .buttonStyle(.sandbag)
        .accessibilityValue(S.t(on ? "common.on" : "common.off"))
        .accessibilityIdentifier("test.tabs.last")
    }
  }
}

private final class TestGoogleLinker: GoogleLinker {
  let result: LinkOut
  private(set) var isGoogle = false

  init(result: LinkOut) { self.result = result }

  func link() async -> LinkOut { result }

  func peekWorkspace(_ handle: LinkHandle, workspacePath: String) async -> OtherWorkspace? {
    OtherWorkspace(count: 1, savedAt: "2026-11-18T14:05:00.000Z")
  }

  func useAccount(_ handle: LinkHandle) async -> Bool {
    isGoogle = true
    return true
  }

  func readWorkspace(workspacePath: String) async -> JSONValue? {
    let stamp = "2026-11-18T14:05:00.000Z"
    return WorkspaceSample.record([
      "id": .string(AppModel.workspaceId), "name": .string("Account studio"),
      "created_at": .string(stamp), "updated_at": .string(stamp),
      "schema_version": .number(1), "revision": .number(1),
    ])
  }

  func signOut() async { isGoogle = false }
}

extension ShellTestScenario {
  /// A 120 x 80 PNG for the image send test.
  static var testPicture: FilePart {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 80), format: {
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      return format
    }()).image { context in
      UIColor.systemTeal.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
    }
    return FilePart(mimeType: "image/png", data: image.pngData() ?? Data())
  }
}
#endif
