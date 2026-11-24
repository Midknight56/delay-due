import HybridKit
import SwiftUI

/// S20 On device model: say plainly whether this device has a model, and get it if it can. "Try it" runs a full sentence
/// through the router on this device.
struct GateScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var result: String?
  @State private var ms: Int?
  @State private var model: String?
  @State private var side: SourceChip.Side?
  @State private var busy = false
  @State private var error: String?
  /// Check again was pressed and there is still no model: the line under the button says so, and VoiceOver reads it.
  @State private var stillNone = false
  @Environment(\.openURL) private var openURL

  var body: some View {
    ScreenFrame(title: S.t("more.model"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      CardBox {
        VStack(alignment: .leading, spacing: T.pad) {
          HStack {
            Image(systemName: app.gateState == .ready ? T.icon.ready : T.icon.notReady).font(T.glyph.status).foregroundStyle(app.gateState == .ready ? T.p.text : T.p.secondText)
            Text(ModelGate.defaultSentence(app.gateState)).font(T.bodyBold).foregroundStyle(T.p.text)
          }
          if let p = app.modelDownloadPercent { Text(S.t("gate.bar", ["pct": p])).font(T.moneySmall).foregroundStyle(T.p.secondText) }
        }
      }
      if ModelGate.canOpenSettings(app.gateState) {
        Button(S.t("gate.settings")) { if let u = URL(string: "App-prefs:") ?? URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(.sandbag)
      }
      Button(S.t("gate.check")) {
        stillNone = false
        Task {
          await app.refreshGate()
          stillNone = app.gateState != .ready
          if stillNone { UIAccessibility.post(notification: .announcement, argument: S.t("gate.still_none")) }
        }
      }.buttonStyle(.sandbagSecond)
      if stillNone && app.gateState != .ready {
        Text(S.t("gate.still_none")).font(T.small).foregroundStyle(T.p.secondText).accessibilityIdentifier("gate.still_none")
      }
      SectionTitle(S.t("gate.try"))
      MainButton(title: S.t("gate.try"), id: "gate.try", why: app.gateState == .ready ? nil : ModelGate.defaultSentence(app.gateState),
                 busy: busy ? S.t("common.reading") : nil) { tryIt() }
      if let error { ErrorLine(text: error) }
      if let result {
        CardBox(raised: true) {
          VStack(alignment: .leading, spacing: T.pad) {
            HStack {
              if let side { SourceChip(side: side) }
              if let ms { Text("\(ms) ms").font(T.moneyNote).foregroundStyle(T.p.secondText) }
              if let model { Text(model).font(T.moneyNote).foregroundStyle(T.p.secondText).accessibilityIdentifier("gate.result_model") }
            }
            Text(result).font(T.body).foregroundStyle(T.p.text).accessibilityIdentifier("gate.result")
          }
        }
      }
    }
    .task { await app.refreshGate(); app.log("model_state", ["platform": .word("ios"), "state": .word(app.gateState == .ready ? "available" : "unavailable")]) }
  }

  private func tryIt() {
    busy = true
    error = nil
    Task {
      let r = await app.ai.tryDevice()
      busy = false
      switch r {
      case let .success(v): result = v.text; ms = v.ms; side = AppModel.side(v.source, reported: v.reported); model = v.model
      case .failure: error = S.t("gate.no_answer")
      }
      await app.refreshLedger()
    }
  }
}
