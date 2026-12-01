/// The raw HID operations the E9 protocol needs. Implemented over IOKit for
/// real hardware and by fakes in tests.
public protocol HIDTransport: AnyObject {
    func sendFeatureReport(id: UInt8, payload: [UInt8]) throws
    func receiveFeatureReport(id: UInt8, length: Int) throws -> [UInt8]
    /// Waits for the next input report with the given ID, or returns nil on timeout.
    func nextInputReport(id: UInt8, timeout: Double) throws -> [UInt8]?
}

public enum TransportError: Error, CustomStringConvertible {
    case deviceNotFound
    case notPermitted
    case ioFailure(operation: String, code: Int32)

    public var description: String {
        switch self {
        case .deviceNotFound:
            return "No E9 found (looked for 04f3:026e wired and 04f3:026f 2.4G dongle)."
        case .notPermitted:
            return """
                macOS refused access to the mouse. Grant Input Monitoring to your terminal \
                in System Settings > Privacy & Security > Input Monitoring, then restart it.
                """
        case let .ioFailure(operation, code):
            return "\(operation) failed: IOReturn 0x\(String(UInt32(bitPattern: code), radix: 16))"
        }
    }
}
