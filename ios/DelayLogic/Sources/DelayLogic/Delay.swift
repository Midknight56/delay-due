import Foundation

private let arrivalPattern = try! NSRegularExpression(
    pattern: #"^([0-9]{4}-[0-9]{2}-[0-9]{2})[Tt]([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9])(?:\.([0-9]+))?([Zz]|([+-])([01][0-9]|2[0-3]):([0-5][0-9]))$"#
)

private func instant(_ text: String) -> (seconds: Int, fraction: String)? {
    let ns = text as NSString
    guard let match = arrivalPattern.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
    func group(_ index: Int) -> String? {
        let range = match.range(at: index)
        return range.location == NSNotFound ? nil : ns.substring(with: range)
    }
    guard let day = CalendarDay.parse(group(1)!) else { return nil }
    var offset = 0
    if let sign = group(7) {
        offset = (sign == "-" ? -1 : 1) * (Int(group(8)!)! * 60 + Int(group(9)!)!)
    }
    let local = Int(group(2)!)! * 60 + Int(group(3)!)!
    var fraction = group(5) ?? ""
    while fraction.hasSuffix("0") { fraction.removeLast() }
    return (day.number * 86_400 + (local - offset) * 60 + Int(group(4)!)!, fraction)
}

/// Signed whole minutes from the original ticket's scheduled arrival to the actual arrival (on a replacement booking
/// too), rounded down. Nil when either time is not a full date and time with an offset.
public func delayMinutes(sched: String, actual: String) -> Int? {
    guard let start = instant(sched), let end = instant(actual) else { return nil }
    // Trimmed decimal strings sort in numerical order. Borrow a second if the end fraction is smaller.
    let seconds = end.seconds - start.seconds - (end.fraction < start.fraction ? 1 : 0)
    return Int((Double(seconds) / 60).rounded(.down))
}
