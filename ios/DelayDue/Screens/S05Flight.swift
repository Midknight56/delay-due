import DelayLogic
import SwiftUI

/// S05 Flight: Paste booking (read on this device only), then every flight field. Fields a paste filled say so until
/// edited. Save checks the number, date, times and names and closes; a bad field keeps the sheet open with its line.
struct FlightSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var form = FlightForm()
  @State private var loaded = false
  @State private var paste: String?
  @State private var fromPaste: Set<String> = []
  @State private var busy = false
  @State private var error: String?
  /// Paste booking was tapped with no on device model: the paste is read only here, so the screen says why.
  @State private var noModel = false

  private var caseId: String? { nav.caseId }

  var body: some View {
    CaseSheetFrame(section: .flight) {
      Button(S.t("flight.paste")) {
        Task {
          await app.refreshGate()
          noModel = app.gateState != .ready
          if !noModel { paste = paste == nil ? "" : nil }
        }
      }
      .buttonStyle(.sandbagSecond).disabled(busy).accessibilityIdentifier("flight.paste")
      if noModel {
        Text(S.t("flight.no_model")).font(T.small).accessibilityIdentifier("flight.no_model")
      }
      if let text = paste {
        FieldBox(label: S.t("flight.paste_label")) {
          TextEditor(text: Binding(get: { text }, set: { paste = String($0.prefix(2000)) }))
            .frame(minHeight: T.size.field * 2).scrollContentBackground(.hidden)
            .accessibilityIdentifier("flight.paste_text")
        }
        Button(S.t("flight.read_paste")) { Task { await usePaste() } }
          .buttonStyle(.sandbagSecond)
          .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .accessibilityIdentifier("flight.read_paste")
        if busy { ReadingMark() }
      }
      field("number", S.t("flight.number"), \.number, keyboard: .asciiCapable, caps: .characters)
      DayField(label: S.t("flight.date"), hint: hint("date"), value: edit("date", \.date))
      ChoiceRow(label: S.t("flight.type"), options: [("delay", S.t("flight.delay")), ("cancellation", S.t("flight.cancellation"))],
                selection: choice(\.type))
      Text(S.t("flight.destination_time")).font(T.small).foregroundStyle(T.p.secondText)
      ArrivalFields(key: "sched_arrival", hint: hint("sched_arrival"), local: edit("sched_arrival", \.schedLocal),
                    offset: edit("sched_arrival", \.schedOffset), day: form.date)
      ArrivalFields(key: "actual_arrival", hint: hint("actual_arrival"), local: edit("actual_arrival", \.actualLocal),
                    offset: edit("actual_arrival", \.actualOffset), day: form.date)
      ChoiceRow(label: S.t("flight.size"), options: ["unsure", "large", "small"].map { ($0, S.t("flight.\($0)")) },
                selection: choice(\.size))
      ChoiceRow(label: S.t("flight.told"), options: ["unsure", "14_or_less", "over_14"].map { ($0, S.t("flight.\($0)")) },
                selection: choice(\.told))
      Toggle(S.t("flight.refund"), isOn: $form.refund).font(T.body).foregroundStyle(T.p.text)
        .accessibilityIdentifier("flight.refund")
      field("booking", S.t("flight.booking"), \.booking, hint: hint("booking") ?? S.t("flight.private"),
            keyboard: .asciiCapable, caps: .characters)
      FieldBox(label: S.t("flight.names")) {
        TextEditor(text: edit("names", \.names)).frame(minHeight: T.size.field * 2).scrollContentBackground(.hidden)
          .textInputAutocapitalization(.words).accessibilityIdentifier("flight.names")
      }
      Text(hint("names") ?? S.t("flight.names_hint")).font(T.small).foregroundStyle(T.p.secondText)
      if let error { ErrorLine(text: S.t(error)).accessibilityIdentifier("flight.error") }
      MainButton(title: S.t("flight.save"), id: "flight.save", held: busy) { save() }
    }
    .onAppear {
      guard !loaded, let id = caseId, let row = app.caseRow(id) else { return }
      loaded = true
      form = FlightForm(row)
    }
  }

  private func hint(_ field: String) -> String? { fromPaste.contains(field) ? S.t("flight.paste_source") : nil }

  /// A binding that drops the field's "Read from your paste" line once the person edits it.
  private func edit(_ field: String, _ path: WritableKeyPath<FlightForm, String>) -> Binding<String> {
    Binding(get: { form[keyPath: path] }, set: { value in
      fromPaste.remove(field)
      form[keyPath: path] = value
    })
  }

  private func choice(_ path: WritableKeyPath<FlightForm, String>) -> Binding<String?> {
    Binding(get: { form[keyPath: path] }, set: { if let value = $0 { form[keyPath: path] = value } })
  }

  private func field(_ name: String, _ label: String, _ path: WritableKeyPath<FlightForm, String>, hint: String? = nil,
                     keyboard: UIKeyboardType, caps: TextInputAutocapitalization) -> some View {
    VStack(alignment: .leading, spacing: T.space.snug) {
      HintField(label: label, hint: "", text: edit(name, path), keyboard: keyboard, capitalization: caps)
        .autocorrectionDisabled().accessibilityIdentifier("flight.\(name)")
      if let line = hint ?? self.hint(name) { Text(line).font(T.small).foregroundStyle(T.p.secondText) }
    }
  }

  private func usePaste() async {
    busy = true
    defer { busy = false; paste = nil }
    guard let value = await app.readBooking(paste ?? "") else { return }
    var filled: [String] = []
    if let number = value.flightNo, number.range(of: #"^[A-Z0-9]{2,8}$"#, options: .regularExpression) != nil {
      form.number = number
      filled.append("number")
    }
    if let date = value.date, CalendarDay.parse(date) != nil {
      form.date = date
      filled.append("date")
    }
    if let scheduled = value.schedArrival, FlightForm.validTime(scheduled) {
      (form.schedLocal, form.schedOffset) = FlightForm.split(scheduled)
      filled.append("sched_arrival")
    }
    if let booking = value.bookingRef?.trimmingCharacters(in: .whitespaces), !booking.isEmpty {
      form.booking = booking
      filled.append("booking")
    }
    if let names = value.names, !names.isEmpty {
      form.names = names.joined(separator: "\n")
      filled.append("names")
    }
    fromPaste.formUnion(filled)
  }

  private func save() {
    guard let id = caseId else { return }
    error = app.saveFlight(id, form)
    if error == nil { nav.close() }
  }
}

/// A date field: a Pick date button while blank, then the system date picker. The value is YYYY-MM-DD.
struct DayField: View {
  let label: String
  let hint: String?
  @Binding var value: String

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.snug) {
      Text(label).font(T.smallBold).foregroundStyle(T.p.secondText)
      if let date = WallClock.date(value, "yyyy-MM-dd") {
        DatePicker(label, selection: Binding(get: { date }, set: { value = WallClock.text($0, "yyyy-MM-dd") }),
                   displayedComponents: .date)
          .labelsHidden().environment(\.timeZone, WallClock.zone).accessibilityIdentifier("flight.date")
      } else {
        Button(S.t("flight.pick_date")) { value = Dates.today() }
          .buttonStyle(QuietButtonStyle()).accessibilityIdentifier("flight.date")
      }
      if let hint { Text(hint).font(T.small).foregroundStyle(T.p.secondText) }
    }
  }
}

/// One arrival: the local date and time at the destination, and its UTC offset typed beside it.
struct ArrivalFields: View {
  let key: String
  let hint: String?
  @Binding var local: String
  @Binding var offset: String
  /// The incident date, used as the first day a blank time opens on.
  let day: String

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.snug) {
      Text(S.t("flight.\(key)")).font(T.smallBold).foregroundStyle(T.p.secondText)
      if let date = WallClock.date(String(local.prefix(16)), "yyyy-MM-dd'T'HH:mm") {
        DatePicker(S.t("flight.\(key)"), selection: Binding(get: { date },
                                                         set: { local = WallClock.text($0, "yyyy-MM-dd'T'HH:mm") }))
          .labelsHidden().environment(\.timeZone, WallClock.zone).accessibilityIdentifier("flight.\(key)")
      } else {
        Button(S.t("flight.pick_time")) {
          let start = WallClock.date(day, "yyyy-MM-dd") ?? WallClock.date(Dates.today(), "yyyy-MM-dd") ?? .now
          local = WallClock.text(start, "yyyy-MM-dd'T'HH:mm")
        }
        .buttonStyle(QuietButtonStyle()).accessibilityIdentifier("flight.\(key)")
      }
      HintField(label: S.t("flight.\(key)_offset"), hint: "", text: $offset, keyboard: .numbersAndPunctuation,
                capitalization: .never)
        .autocorrectionDisabled().accessibilityIdentifier("flight.\(key)_offset")
      if let hint { Text(hint).font(T.small).foregroundStyle(T.p.secondText) }
    }
  }
}

/// Dates and times as typed wall clock text, read and written in one fixed zone so no offset or summer time moves them.
enum WallClock {
  static let zone = TimeZone(identifier: "UTC") ?? .gmt

  static func formatter(_ format: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = zone
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = format
    return formatter
  }

  static func date(_ text: String, _ format: String) -> Date? { text.isEmpty ? nil : formatter(format).date(from: text) }
  static func text(_ date: Date, _ format: String) -> String { formatter(format).string(from: date) }
}
