#if DEBUG
import HybridKit
import HybridKitTesting
import SwiftUI

/// Launch fixtures for XCUITest. Screens and controls still use the app's views and model actions.
enum ShellTestScenario: String {
  case savedWorkspace, finishTour, cancelledLink, blockedLink, clashCard, accountWorkspace
  case unknownSource, deviceSource, cloudSource, topBars

  static var launched: Self? {
    guard Launch.fresh else { return nil }
    return Launch.value("-uiTest").flatMap(Self.init(rawValue:))
  }

  func prepare(_ app: AppModel) -> AppModel {
    switch self {
    case .savedWorkspace:
      app.startWorkspace(name: "Studio", fields: WorkspaceSample.fields)
      return AppModel(folder: app.folder, backend: app.ai.backend, online: app.online)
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
    case .finishTour, .clashCard, .topBars:
      break
    }
    return app
  }

  @ViewBuilder func root(app: AppModel) -> some View {
    switch self {
    case .clashCard:
      ClashCard(mine: 120, mineSaved: "2026-11-20T09:00:00.000Z", theirs: 4_321,
                theirSaved: "2026-11-18T14:05:00.000Z", busy: false, use: {}, keep: {})
        .padding(.horizontal, T.edge)
        .frame(width: 320, height: 568)
        .background(T.p.background)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("test.clash.viewport")
    case .topBars:
      // The header with a long app name at iPhone SE and iPhone 17 Pro widths, and each chip alone at its ideal width.
      VStack(alignment: .leading, spacing: T.gap) {
        ForEach([375, 402], id: \.self) { width in
          TopBar(title: "Count My Hours", showStatus: {}, openLedger: {})
            .frame(width: CGFloat(width))
            .clipped()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("test.bar.\(width)")
        }
        HStack(spacing: T.gap) {
          ChipView(text: app.signalWords, kind: .waiting, icon: "wifi.slash").fixedSize().accessibilityIdentifier("test.ideal.signal")
          ChipView(text: app.syncWords, kind: .plain, icon: T.icon.sync).fixedSize().accessibilityIdentifier("test.ideal.sync")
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
    default:
      RootView()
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
#endif
