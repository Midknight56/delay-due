import SwiftUI
import UIKit

/// S06 Words: Paste or Type the airline's notice, review it, then Confirm and read. Personal lines leave it on save and
/// the reason is read on this device only. A confirmed read opens the Verdict sheet.
struct WordsSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var words = ""
  @State private var loaded = false
  @State private var busy = false
  @State private var message: String?
  @FocusState private var typing: Bool

  private var saved: String { nav.caseId.flatMap { app.caseRow($0)?.noticeText } ?? "" }

  var body: some View {
    CaseSheetFrame(section: .words) {
      Text(S.t("words.no_photo")).font(T.small).foregroundStyle(T.p.secondText)
      HStack(spacing: T.gap) {
        Button(S.t("words.paste")) {
          typing = true
          if let text = UIPasteboard.general.string, !text.isEmpty { words = String(text.prefix(4000)) }
          else { message = S.t("words.paste_hint") }
        }
        .buttonStyle(.sandbagSecond).accessibilityIdentifier("words.paste")
        Button(S.t("words.type")) { typing = true }
          .buttonStyle(.sandbagSecond).accessibilityIdentifier("words.type")
      }
      .disabled(busy)
      FieldBox(label: S.t("words.text")) {
        TextEditor(text: Binding(get: { words }, set: { words = String($0.prefix(4000)) }))
          .focused($typing).frame(minHeight: T.size.field * 4).scrollContentBackground(.hidden).disabled(busy)
          .accessibilityIdentifier("words.text")
      }
      Text(S.t("words.review")).font(T.small).foregroundStyle(T.p.secondText)
      if let message { Text(message).font(T.small).foregroundStyle(T.p.secondText).accessibilityIdentifier("words.message") }
      if busy { ReadingMark() }
      MainButton(title: S.t("words.confirm"), id: "words.confirm",
                 held: busy || (words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && saved.isEmpty)) {
        Task { await confirm() }
      }
    }
    .onAppear {
      guard !loaded else { return }
      loaded = true
      words = saved
    }
  }

  private func confirm() async {
    guard let id = nav.caseId else { return }
    typing = false
    busy = true
    defer { busy = false }
    if await app.confirmNotice(id, words) { nav.sheet = .verdict } else { message = S.t("cases.save_failed") }
  }
}
