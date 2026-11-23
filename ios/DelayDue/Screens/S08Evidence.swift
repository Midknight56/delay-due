import PhotosUI
import SwiftUI
import UIKit

struct EvidenceSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    CaseSheetFrame(section: .evidence) {
      if let id = nav.caseId, app.caseRow(id) != nil {
        EvidenceForm(caseId: id, day: app.today()).id(id)
      } else {
        Text(S.t("case.missing")).font(T.body).foregroundStyle(T.p.text)
      }
    }
  }
}

private struct EvidenceForm: View {
  @Environment(AppModel.self) private var app
  let caseId: String
  @State var day: String
  @State private var note = ""
  @State private var selection: PhotosPickerItem?
  @State private var photo: Data?
  @State private var loading = false
  @State private var error: String?

  private var noteReady: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      ReminderDayPicker(label: S.t("evidence.date"), day: $day)
      FieldBox(label: S.t("evidence.note")) {
        TextEditor(text: $note)
          .frame(minHeight: T.size.touch * 2)
          .scrollContentBackground(.hidden)
          .accessibilityLabel(S.t("evidence.note"))
          .onChange(of: note) { _, value in
            if value.unicodeScalars.count > 2000 { note = String(value.unicodeScalars.prefix(2000)) }
          }
      }
      MainButton(title: S.t("evidence.add_note"), id: "evidence.add_note",
                 held: loading || photo != nil || !noteReady) { save(nil) }
      PhotosPicker(selection: $selection, matching: .images) {
        Text(S.t("evidence.add_photo"))
      }
      .buttonStyle(.sandbagSecond)
      .onChange(of: selection) { _, item in
        loading = item != nil
        photo = nil
        error = nil
      }
      if let photo, let image = UIImage(data: photo) {
        evidenceImage(image)
        MainButton(title: S.t("evidence.save_photo"), id: "evidence.save_photo") { save(photo) }
        Button(S.t("common.cancel")) { selection = nil }.buttonStyle(QuietButtonStyle())
      }
      if let error { ErrorLine(text: S.t(error)) }
      let entries = app.evidence(caseId)
      if entries.isEmpty {
        Text(S.t("evidence.empty")).font(T.small).foregroundStyle(T.p.secondText)
      }
      ForEach(entries) { entry in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.tight) {
            Text(Dates.medium(entry.day)).font(T.small)
            if !entry.text.isEmpty { Text(entry.text).font(T.body) }
            if entry.kind == "photo" {
              if let data = app.evidencePhoto(entry), let image = UIImage(data: data) {
                evidenceImage(image)
              } else {
                Text(S.t("evidence.other_device")).font(T.small)
              }
            }
          }
          .foregroundStyle(T.p.text)
        }
      }
    }
    .task(id: selection) { await loadPhoto(selection) }
  }

  private func evidenceImage(_ image: UIImage) -> some View {
    Image(uiImage: image).resizable().scaledToFit()
      .frame(maxWidth: .infinity, maxHeight: 320)
      .accessibilityLabel(S.t("evidence.photo"))
  }

  private func loadPhoto(_ item: PhotosPickerItem?) async {
    guard let item else { return }
    let data = try? await item.loadTransferable(type: Data.self)
    guard !Task.isCancelled, selection == item else { return }
    loading = false
    guard let data, data.count <= EvidenceEntry.photoLimit, UIImage(data: data) != nil else {
      error = "evidence.photo_failed"
      return
    }
    photo = data
  }

  private func save(_ image: Data?) {
    if app.addEvidence(caseId, day: day, note: note, photo: image) {
      note = ""
      photo = nil
      selection = nil
      error = nil
    } else {
      error = "evidence.save_failed"
    }
  }
}
