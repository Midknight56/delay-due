import CoreText
import DelayLogic
import HybridKit
import SwiftUI
import UIKit

struct LetterSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @Binding var written: WrittenLetter?

  var body: some View {
    if let id = nav.caseId, let row = app.caseRow(id) {
      LetterForm(row: row, written: $written).id(id)
    } else {
      CaseSheetFrame(section: .letter) {
        Text(S.t("case.missing")).font(T.body).foregroundStyle(T.p.text)
      }
    }
  }
}

private struct LetterForm: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @Environment(\.dynamicTypeSize) private var textSize
  let row: DelayCase
  @Binding var written: WrittenLetter?
  @State private var preview: AppModel.SendRequest?
  @State private var approved: AppModel.SendRequest?
  @State private var editedSubject: String?
  @State private var editedBody: String?
  @State private var editing = false
  @State private var copied = false
  @State private var error: String?
  @State private var share: LetterShare?
  @State private var pdf: URL?

  private static let missingKeys = [
    "NAME": "letter.missing_name", "BOOKING": "letter.missing_booking",
    "AMOUNT": "letter.missing_amount", "SECTION": "letter.missing_section",
  ]

  /// The original filled draft and the letter with any user edits applied.
  private var current: (filled: FilledLetter, letter: LetterDraft)? {
    guard let written else { return nil }
    let filled = fillCaseLetter(row, written.draft)
    let subject = editing ? editedSubject : written.editedSubject
    let body = editing ? editedBody : written.editedBody
    return (filled, LetterDraft(subject: subject ?? filled.subject, body: body ?? filled.body))
  }

  var body: some View {
    CaseSheetFrame(section: .letter) {
      let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.gap))
        : AnyLayout(HStackLayout(spacing: T.gap))
      layout {
        MainButton(title: S.t("letter.write"), id: "letter.write", held: approved != nil, kind: .second, icon: T.icon.write) {
          write()
        }
        .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
        if let approved {
          ReadingMark(word: app.credentialWaitLines[approved.id.uuidString] ?? S.t("letter.writing"))
        } else if written?.short == true {
          Text(S.t("letter.short")).font(T.small).foregroundStyle(T.p.secondText)
        }
      }
      if let current {
        if current.filled.canExport { fields(current.filled) }
        fixes(current.filled, current.letter)
        actions(current.filled, current.letter)
          .disabled(approved != nil)
      }
      if copied { Text(S.t("letter.copied")).font(T.small) }
      if let sent = row.sentLine {
        ReminderSentLine(state: row.state, sent: sent)
      } else if !row.done && row.missing.isEmpty {
        ReminderDateAction(label: S.t("reminders.sent_on"), action: "reminders.mark_sent", day: app.today(), kind: .second) { day in
          error = app.saveReminder(row.id, .sent, day: day) ? nil : "reminders.save_failed"
        }
      }
      if let error { ErrorLine(text: S.t(error)) }
    } pinned: {
      if let current {
        let letter = current.letter
        Button {
          copied = false
          error = nil
          share = LetterShare(item: exportText(letter), failure: "letter.share_failed")
        } label: {
          HStack(spacing: T.space.snug) { SymbolIcon(T.icon.share); Text(S.t("letter.share")) }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.sandbag)
        .accessibilityIdentifier("letter.share")
        .disabled(approved != nil || !current.filled.canExport || !letter.canExport)
      }
    }
    .foregroundStyle(T.p.text)
    .sheet(item: $preview) { request in
      SendSheet(request: request, onSend: {
        preview = nil
        approved = request
      }, onNotNow: {
        preview = nil
        finish(WrittenLetter(draft: nil))
      })
      .environment(app)
    }
    .sheet(item: $share, onDismiss: discardPDF) { share in
      LetterActivity(item: share.item) { failed in
        if failed { error = share.failure }
        self.share = nil
      }
    }
    .onChange(of: app.online) {
      if !app.online && (preview != nil || approved != nil) {
        preview = nil
        approved = nil
        finish(WrittenLetter(draft: nil))
      }
    }
    #if DEBUG
    .onAppear { if Launch.autoWrite && written == nil { write() } }
    #endif
    .task(id: approved?.id) {
      guard let approved else { return }
      let letter = await app.writeLetter(row.id, approved)
      guard !Task.isCancelled else { return }
      finish(letter)
      self.approved = nil
    }
  }

  @ViewBuilder private func fields(_ filled: FilledLetter) -> some View {
    let generated = written?.draft != nil
    let shownSubject = generated ? plainAnswer(filled.subject) : filled.subject
    let shownBody = generated ? plainAnswer(filled.body) : filled.body
    let subject = S.t("letter.subject")
    let body = S.t("letter.body")
    FieldBox(label: subject) {
      if editing {
        TextField(subject, text: Binding(get: { editedSubject ?? shownSubject }, set: {
          editedSubject = $0 == shownSubject ? nil : $0
        }), axis: .vertical)
        .accessibilityIdentifier("letter.subject")
      } else {
        Text(written?.editedSubject ?? shownSubject)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.vertical, T.space.snug)
          .accessibilityIdentifier("letter.subject")
      }
    }
    FieldBox(label: body) {
      if editing {
        TextEditor(text: Binding(get: { editedBody ?? shownBody }, set: {
          editedBody = $0 == shownBody ? nil : $0
        }))
        .frame(minHeight: T.size.field * 4)
        .scrollContentBackground(.hidden)
        .accessibilityLabel(body)
        .accessibilityIdentifier("letter.body")
      } else {
        Text(written?.editedBody ?? shownBody)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.vertical, T.space.snug)
          .accessibilityIdentifier("letter.body")
      }
    }
  }

  @ViewBuilder private func fixes(_ filled: FilledLetter, _ letter: LetterDraft) -> some View {
    let slots = filled.unfilledSlots
    let keys = Set(slots.map { Self.missingKeys[$0] ?? "letter.missing_other" })
    ForEach(keys.sorted(), id: \.self) { key in
      Text(S.t(key)).font(T.small)
    }
    if slots.isEmpty && letter.hasSlots { Text(S.t("letter.missing_other")).font(T.small) }
    if slots.contains("NAME") || slots.contains("BOOKING") {
      action("letter.open_flight") { nav.sheet = .flight }
    }
    if slots.contains("AMOUNT") || slots.contains("SECTION") {
      action("letter.open_verdict") { nav.sheet = .verdict }
    }
  }

  @ViewBuilder private func actions(_ filled: FilledLetter, _ letter: LetterDraft) -> some View {
    let stacked = VStack(spacing: T.gap) { actionButtons(filled, letter) }
    if textSize.isAccessibilitySize {
      stacked
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: T.space.snug) { actionButtons(filled, letter) }
        stacked
      }
    }
  }

  @ViewBuilder private func actionButtons(_ filled: FilledLetter, _ letter: LetterDraft) -> some View {
    Button {
      if editing, var saved = written {
        saved.editedSubject = editedSubject
        saved.editedBody = editedBody
        written = saved
      } else {
        editedSubject = written?.editedSubject
        editedBody = written?.editedBody
      }
      editing.toggle()
    } label: {
      HStack(spacing: T.space.snug) {
        SymbolIcon(editing ? T.icon.check : T.icon.edit)
        Text(S.t(editing ? "common.done" : "letter.edit"))
      }
      .accessibilityElement(children: .combine)
    }
    .buttonStyle(.sandbagSecond)
    .accessibilityIdentifier("letter.edit")
    .disabled(!filled.canExport)
    Group {
      action("letter.copy", icon: T.icon.copy) {
        UIPasteboard.general.string = exportText(letter)
        copied = true
      }
      action("letter.pdf", icon: T.icon.pdf) {
        do {
          let url = try LetterPDF.write(letter)
          pdf = url
          share = LetterShare(item: url, failure: "letter.share_failed")
        } catch {
          self.error = "letter.pdf_failed"
        }
      }
    }
    .disabled(!filled.canExport || !letter.canExport)
  }

  private func action(_ key: String, icon: String? = nil, perform: @escaping () -> Void) -> some View {
    Button {
      copied = false
      error = nil
      perform()
    } label: {
      HStack(spacing: T.space.snug) {
        if let icon { SymbolIcon(icon) }
        Text(S.t(key))
      }
      .accessibilityElement(children: .combine)
    }
    .buttonStyle(.sandbagSecond)
    .accessibilityIdentifier(key)
  }

  private func exportText(_ letter: LetterDraft) -> String { letter.subject + "\n\n" + letter.body }

  private func write() {
    editing = false
    copied = false
    error = nil
    if let request = app.letterRequest(row.id) {
      preview = request
    } else {
      finish(WrittenLetter(draft: nil))
    }
  }

  private func finish(_ letter: WrittenLetter) {
    editedSubject = nil
    editedBody = nil
    written = letter
  }

  private func discardPDF() {
    guard let pdf else { return }
    try? FileManager.default.removeItem(at: pdf.deletingLastPathComponent())
    self.pdf = nil
  }
}

private struct LetterShare: Identifiable {
  let id = UUID()
  let item: Any
  let failure: String
}

private struct LetterActivity: UIViewControllerRepresentable {
  let item: Any
  let onComplete: (Bool) -> Void

  func makeUIViewController(context: Context) -> UIActivityViewController {
    let controller = UIActivityViewController(activityItems: [item], applicationActivities: nil)
    controller.completionWithItemsHandler = { _, _, _, error in
      onComplete(error != nil)
    }
    return controller
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private enum LetterPDF {
  static func write(_ letter: LetterDraft) throws -> URL {
    let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
    let text = NSMutableAttributedString(string: letter.subject + "\n\n", attributes: [
      .font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.black,
    ])
    text.append(NSAttributedString(string: letter.body, attributes: [
      .font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black,
    ]))
    let frames = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
    let path = CGPath(rect: bounds.insetBy(dx: 48, dy: 48), transform: nil)
    var offset = 0
    let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { renderer in
      while offset < text.length {
        let frame = CTFramesetterCreateFrame(frames, CFRange(location: offset, length: 0), path, nil)
        let visible = CTFrameGetVisibleStringRange(frame)
        guard visible.length > 0 else { break }
        renderer.beginPage()
        let context = renderer.cgContext
        context.saveGState()
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
        context.restoreGState()
        offset = visible.location + visible.length
      }
    }
    guard offset == text.length, offset > 0 else { throw CocoaError(.fileWriteUnknown) }
    let files = FileManager.default
    let directory = files.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let url = directory.appending(path: S.t("up.feature_f6_letter") + ".pdf")
    try files.createDirectory(at: directory, withIntermediateDirectories: false)
    do {
      try data.write(to: url, options: .atomic)
      return url
    } catch {
      try? files.removeItem(at: directory)
      throw error
    }
  }
}
