import Foundation

/// The device read against the cloud read. Only `differ` needs the person to pick.
public enum ReadComparison: Sendable, Equatable {
    case agree(Read)
    case differ(device: Read, cloud: Read)
    case pending(Read, message: String)

    public var needsPick: Bool {
        if case .differ = self { return true }
        return false
    }
}

public func compareReads(device: Read, cloud: Read?) -> ReadComparison {
    guard let cloud else { return .pending(device, message: "Second reader not run yet") }
    return device.readClass == cloud.readClass ? .agree(device) : .differ(device: device, cloud: cloud)
}
