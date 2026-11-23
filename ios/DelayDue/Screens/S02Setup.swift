import SwiftUI

/// S02: the Canada rule pack and CAD are fixed (each case stores its own pack); Start saves the one workspace.
struct SetupScreen: View {
  @Environment(AppModel.self) private var app
  var done: () -> Void
  @State private var saveFailed = false

  var body: some View {
    ScreenFrame(title: S.t("delay_setup.title"), close: nil) {
      FieldBox(label: S.t("delay_setup.pack")) {
        Text(S.t("delay_setup.canada"))
      }
      Text(S.t("delay_setup.pack_name")).font(T.small).foregroundStyle(T.p.secondText)
        .frame(maxWidth: .infinity, alignment: .leading)
      FieldBox(label: S.t("delay_setup.currency")) {
        Text(S.t("delay_setup.cad")).font(T.money())
      }
      if saveFailed { ErrorLine(text: S.t("setup.save_failed")) }
      MainButton(title: S.t("delay_setup.start"), id: "setup.start") {
        if app.startDelaySetup() { done() } else { saveFailed = true }
      }
    }
  }
}
