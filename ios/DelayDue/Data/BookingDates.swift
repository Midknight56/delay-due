import DelayLogic
import Foundation

enum BookingDates {
  private static let englishMonths = [
    "jan(?:uary)?", "feb(?:ruary)?", "mar(?:ch)?", "apr(?:il)?", "may", "jun(?:e)?",
    "jul(?:y)?", "aug(?:ust)?", "sep(?:t(?:ember)?)?", "oct(?:ober)?", "nov(?:ember)?", "dec(?:ember)?",
  ]
  private static let spanishMonths = [
    "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
    "septiembre|setiembre", "octubre", "noviembre", "diciembre",
  ]
  private static let frenchMonths = [
    "janvier", "f[eé]vrier", "mars", "avril", "mai", "juin", "juillet",
    "ao[uû]t", "septembre", "octobre", "novembre", "d[eé]cembre",
  ]
  private static let englishMonth = "(?:" + englishMonths.joined(separator: "|") + ")"
  private static let namedDay = #"(?:\#(englishMonth)\.?[ \t]+[0-9]{1,2}|[0-9]{1,2}[ \t]+\#(englishMonth)\.?)"#
  private static let spanishDay = #"[0-9]{1,2}[ \t]+de[ \t]+(?:\#(spanishMonths.joined(separator: "|")))[ \t]+de[ \t]+[0-9]{4}"#
  private static let frenchDay = #"[0-9]{1,2}[ \t]+(?:\#(frenchMonths.joined(separator: "|")))[ \t]+[0-9]{4}"#
  private static let yearMonthDay = #"[0-9]{4}年[0-9]{1,2}月[0-9]{1,2}日"#
  private static let dateToken =
    #"(?<![\w/.-])(?:[0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}|[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4}|\#(yearMonthDay)|\#(spanishDay)|\#(frenchDay)|\#(namedDay)(?:,?[ \t]+[0-9]{4})?)(?=T[0-9]{2}:|[^\w/]|\z)"#
  private static let clockTime = #"[0-9]{1,2}(?:[:.][0-9]{2}(?::[0-9]{2})?)?[ \t]*[ap]m|[0-9]{1,2}[:.][0-9]{2}(?::[0-9]{2})?"#
  private static let otherEventLabel = #"(?:booked|issued|sent|printed|dated)(?:[ \t]+on)?|(?:booking|issue|sent|print|printed)[ \t]+date|date[ \t]+(?:of[ \t]+(?:booking|issue|sending|printing)|booked|issued|sent|printed)"#
  private static let weekday = #"(?:Mon(?:day)?|Tue(?:s(?:day)?)?|Wed(?:s|nesday)?|Thu(?:r(?:s(?:day)?)?)?|Fri(?:day)?|Sat(?:urday)?|Sun(?:day)?)\.?"#
  private static let otherEventDetails = #"(?:(?:on|\#(weekday)|(?:at[ \t]+)?(?:\#(clockTime)))(?:[ \t]*,[ \t]*|[ \t]+)){0,3}"#
  private static let otherEventDate = regex(
    #"(\b(?:\#(otherEventLabel))\b[ \t]*(?:[:–—-][ \t]*)?(?:(?:\r\n?|\n)[ \t]*)?)\#(otherEventDetails)\#(dateToken)"#
  )
  private static let localArrival = "arriv[eé]e|llegada"
  private static let event = regex(
    #"\b(?:(dep(?:art(?:ure|s|ing|ed)?)?|départ|leav(?:e|es|ing)|takeoff)|(?:(?:actual|scheduled|planned|estimated)\s+)?(?:\#(localArrival)|arr(?:ive[sd]?|ival|iving)?|lands?|landed|landing|ETA))\b"#
  )
  private static let unrelatedDate = regex(
    #"\b(?:ticket sold|booking window|travel window|(?:actual )?arr(?:ival|ive[sd]?|iving)?|landing|landed|lands?|ETA|\#(localArrival))\b"#  // words-ok: matching pasted text
  )
  private static let windowLabel = regex(#"\b(?:booking|travel)[ \t]+window[ \t:]+(\#(dateToken))[ \t]+to[ \t]+(\#(dateToken))"#)
  private static let timestampDay = regex(#"\b[0-9]{4}-[0-9]{2}-[0-9]{2}T(?=[0-9]{2}:[0-9]{2})"#)
  private static let sentenceBreak = regex(#"[;|\r\n]|[.!?](?=[ \t]+[A-Z])"#)
  private static let clock = regex(
    #"(?:(?<=[0-9])T|(?<![\w.:/]))(\#(clockTime))[ \t]*(?:local[ \t]*)?\(?[ \t]*(?:(?:UTC|GMT)[ \t]*)?([+-][0-9]{2}:[0-9]{2}|Z|UTC|GMT)(?![\w:+-])"#
  )
  private static let dates = regex(dateToken)
  private static let actual = regex(#"\bactual\b"#)
  private static let sectionBreaks = CharacterSet(charactersIn: ";|\r\n")

  private struct Section {
    let isDeparture: Bool
    let isActual: Bool
    let text: String
  }

  static func read(_ paste: String, reportedDay: String?, reportedArrival: String?) -> (String?, String?) {
    let source = replacing(otherEventDate, in: paste, with: "$1 ")
    let written = source as NSString
    let markers = matches(event, in: source)
    let sections = markers.enumerated().map { index, marker in
      let start = NSMaxRange(marker.range)
      let end = index + 1 < markers.count ? markers[index + 1].range.location : written.length
      let tail = written.substring(with: NSRange(location: start, length: end - start))
      let text = tail.components(separatedBy: sectionBreaks)[0].trimmingCharacters(in: .whitespacesAndNewlines)
      let label = written.substring(with: marker.range)
      return Section(isDeparture: marker.range(at: 1).location != NSNotFound,
                     isActual: !matches(actual, in: label).isEmpty, text: text)
    }
    let departures = sections.filter(\.isDeparture)
    let arrivals = sections.filter { !$0.isDeparture && !$0.isActual }
    let arrivalSection = arrivals.count == 1 ? arrivals[0].text : nil

    // A booking window supplies a missing year only within its written bounds.
    let window = matches(windowLabel, in: source).first.map { match in
      (written.substring(with: match.range(at: 1)), written.substring(with: match.range(at: 2)))
    }
    let windowEnd = window.flatMap { day($0.1) }
    let windowStart = window.flatMap { day($0.0, impliedYear: windowEnd?.year) }
    func withinWindow(_ section: String) -> CalendarDay? {
      guard let windowStart, let windowEnd, windowStart <= windowEnd,
            let candidate = sectionDay(section, impliedYear: windowEnd.year),
            (windowStart...windowEnd).contains(candidate) else { return nil }
      return candidate
    }

    let arrivalDay = arrivalSection.flatMap { sectionDay($0) ?? withinWindow($0) }
    var departureDay: CalendarDay?
    if departures.count == 1 {
      let section = departures[0].text
      departureDay = sectionDay(section) ?? withinWindow(section)
      // Adjacent travel dates can share a year when they fall in that same year.
      if departureDay == nil, let arrivalDay, let candidate = sectionDay(section, impliedYear: arrivalDay.year),
         (candidate...candidate.adding(days: 2)).contains(arrivalDay) {
        departureDay = candidate
      }
    } else if departures.isEmpty, let reportedDay, let reported = day(reportedDay) {
      let parts = replacing(sentenceBreak, in: source, with: "\n").components(separatedBy: "\n")
      let tokens = parts.filter { matches(unrelatedDate, in: $0).isEmpty }
        .flatMap { dateTokens(replacing(timestampDay, in: $0, with: " ")) }
      if let writtenDay = unique(tokens).flatMap({ day($0) }), writtenDay == reported {
        departureDay = writtenDay
      }
    }

    var arrival = arrivalSection.flatMap { section in arrivalDay.flatMap { arrivalStamp($0, in: section) } }
    // A plain row can supply one standalone timestamp alongside the separate flight date.
    if sections.isEmpty, departureDay != nil, let reportedArrival, matches(actual, in: source).isEmpty {
      let timestamps = source.components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { delayMinutes(sched: $0, actual: $0) == 0 }
      if let stamp = unique(timestamps), stamp == reportedArrival.trimmingCharacters(in: .whitespacesAndNewlines) {
        arrival = stamp
      }
    }
    return (departureDay?.text, arrival)
  }

  private static func sectionDay(_ section: String, impliedYear: Int? = nil) -> CalendarDay? {
    unique(dateTokens(section)).flatMap { day($0, impliedYear: impliedYear) }
  }

  private static func day(_ value: String, impliedYear: Int? = nil) -> CalendarDay? {
    let parts = value.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    let numbers = value.split { !$0.isNumber }
    if numbers.count == 3, let first = Int(numbers[0]), let second = Int(numbers[1]), let third = Int(numbers[2]) {
      if numbers[0].count == 4 { return checkedDay(first, second, third) }
      guard numbers[2].count == 4 else { return nil }
      if first > 12 { return checkedDay(third, second, first) }
      if second > 12 { return checkedDay(third, first, second) }
      return nil
    }

    if parts.count == 5, parts[1] == "de", parts[3] == "de", let day = Int(parts[0]), let year = Int(parts[4]),
       let month = monthNumber(parts[2], in: spanishMonths) {
      return checkedDay(year, month, day)
    }
    guard (2...3).contains(parts.count) else { return nil }
    let year = parts.count == 3 && parts[2].count == 4 ? Int(parts[2]) : parts.count == 2 ? impliedYear : nil
    let dayFirst = Int(parts[0]) != nil
    let monthText = parts[dayFirst ? 1 : 0]
    let month = monthNumber(monthText, in: englishMonths)
      ?? (dayFirst && parts.count == 3 ? monthNumber(monthText, in: frenchMonths) : nil)
    guard let year, let day = Int(parts[dayFirst ? 0 : 1]), let month else { return nil }
    return checkedDay(year, month, day)
  }

  private static func monthNumber(_ value: String, in patterns: [String]) -> Int? {
    patterns.firstIndex { value.range(of: #"\A(?:\#($0))\z"#, options: .regularExpression) != nil }.map { $0 + 1 }
  }

  private static func checkedDay(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay? {
    CalendarDay.parse(String(format: "%04d-%02d-%02d", year, month, day))
  }

  private static func arrivalStamp(_ day: CalendarDay, in section: String) -> String? {
    let found = matches(clock, in: section)
    guard found.count == 1, let match = found.first else { return nil }
    let source = section as NSString
    let time = source.substring(with: match.range(at: 1)).lowercased()
    let zone = source.substring(with: match.range(at: 2)).uppercased()
    let parts = time.split { !$0.isNumber }
    guard let first = parts.first, let hour = Int(first) else { return nil }
    let minute = parts.count > 1 ? String(parts[1]) : "00"
    let second = parts.count > 2 ? String(parts[2]) : "00"
    var localHour = hour
    if time.hasSuffix("am") || time.hasSuffix("pm") {
      guard (1...12).contains(hour) else { return nil }
      localHour = hour % 12 + (time.hasSuffix("pm") ? 12 : 0)
    }
    let offset = ["Z", "UTC", "GMT"].contains(zone) ? "Z" : zone
    let stamp = "\(day.text)T\(String(format: "%02d", localHour)):\(minute):\(second)\(offset)"
    return delayMinutes(sched: stamp, actual: stamp) == 0 ? stamp : nil
  }

  private static func dateTokens(_ text: String) -> [String] {
    let source = text as NSString
    return matches(dates, in: text).map { source.substring(with: $0.range) }
  }

  private static func unique(_ values: [String]) -> String? {
    let distinct = Set(values)
    return distinct.count == 1 ? distinct.first : nil
  }

  private static func regex(_ pattern: String) -> NSRegularExpression {
    try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
  }

  private static func matches(_ regex: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
    regex.matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
  }

  private static func replacing(_ regex: NSRegularExpression, in text: String, with replacement: String) -> String {
    regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: replacement)
  }
}
