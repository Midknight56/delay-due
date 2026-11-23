import SwiftUI

struct SetupScreen: View {
  @Environment(AppModel.self) private var app
  var done: () -> Void
  @State private var name = ""
  @State private var saveFailed = false

  var body: some View {
    ScreenFrame(title: S.t("setup.title"), close: nil) {
      HintField(label: S.t("setup.name"), hint: S.nameHint, text: $name, error: tooLong)
        .accessibilityIdentifier("setup.name")
        .accessibilityHint(tooLong ?? "")
        .pointTarget("setup.name")
      if saveFailed { ErrorLine(text: S.t("setup.save_failed")) }
      // A name that is too long shows its error under the field, so the button is only greyed (held).
      MainButton(title: S.t("setup.start"), id: "setup.start", why: missing, held: tooLong != nil) {
        if app.startWorkspace(name: name) { done() } else { saveFailed = true }
      }
    }
  }

  /// The same limit as maxLength on the name in shared/schemas/workspace.schema.json.
  static let nameLimit = 60

  private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var missing: String? { trimmed.isEmpty ? S.t("setup.name_required") : nil }
  private var tooLong: String? { trimmed.count > Self.nameLimit ? S.t("setup.name_too_long") : nil }
}
