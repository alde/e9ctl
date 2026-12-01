/// The mouse's self-reported state, from input report 0x04.
///
/// Byte meanings come from the vendor driver's report handler; byte 6 is unused there.
public struct DeviceStatus: Equatable, Sendable {
    public let linkStatus: UInt8
    /// Zero-based index of the active DPI stage.
    public let dpiLevel: UInt8
    public let reportRate: UInt8
    /// Battery percentage on wireless; meaningless when wired.
    public let batteryLevel: UInt8
    public let batteryStatus: UInt8
    public let lightingMode: UInt8
    public let maxReportRate: UInt8
    public let sensorType: UInt8

    private static let minimumLength = 9
    /// `maxReportRate` codes mapped to Hz, per the vendor driver's polling-rate options.
    private static let maxPollingRateByCode: [UInt8: Int] = [8: 8000, 4: 4000, 2: 2000, 1: 1000, 49: 250]
    private static let defaultMaxPollingRate = 1000

    public var maxPollingRate: Int {
        Self.maxPollingRateByCode[maxReportRate] ?? Self.defaultMaxPollingRate
    }

    public var pollingRate: PollingRate? {
        PollingRate(wireValue: reportRate)
    }

    public init?(report: [UInt8]) {
        guard report.count >= Self.minimumLength else { return nil }
        linkStatus = report[0]
        dpiLevel = report[1]
        reportRate = report[2]
        batteryLevel = report[3]
        batteryStatus = report[4]
        lightingMode = report[5]
        maxReportRate = report[7]
        sensorType = report[8]
    }
}
