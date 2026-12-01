import Testing
@testable import E9Kit

/// Records writes and replays scripted acknowledgements and status reports.
final class FakeTransport: HIDTransport {
    var sentFrames: [[UInt8]] = []
    var acks: [Bool]
    var statusReport: [UInt8]?

    init(acks: [Bool] = [], statusReport: [UInt8]? = nil) {
        self.acks = acks
        self.statusReport = statusReport
    }

    func sendFeatureReport(id: UInt8, payload: [UInt8]) throws {
        sentFrames.append(payload)
    }

    func receiveFeatureReport(id: UInt8, length: Int) throws -> [UInt8] {
        guard id == CommandFrame.reportID else { return Array(repeating: 0, count: length) }
        let accepted = acks.isEmpty ? true : acks.removeFirst()
        return [accepted ? 1 : 0] + Array(repeating: 0, count: length - 1)
    }

    func nextInputReport(id: UInt8, timeout: Double) throws -> [UInt8]? {
        id == E9Device.statusReportID ? statusReport : nil
    }
}

struct E9DeviceTests {
    @Test func sequenceNumbersIncreaseAndWrap() throws {
        let transport = FakeTransport()
        let device = E9Device(transport: transport, timing: .immediate, initialSequence: 0xFE)
        try device.send(Array(repeating: SettingsCommands.liftOff(millimetres: 1), count: 3))
        #expect(transport.sentFrames.map { $0[1] } == [0xFE, 0xFF, 0x00])
    }

    @Test func reportsEachAcknowledgedFrame() throws {
        let transport = FakeTransport()
        var acknowledged: [CommandFrame] = []
        try E9Device(transport: transport, timing: .immediate, initialSequence: 7)
            .send([SettingsCommands.liftOff(millimetres: 1), SettingsCommands.liftOff(millimetres: 2)]) { acknowledged.append($0) }
        #expect(acknowledged.map(\.bytes) == transport.sentFrames)
    }

    @Test func retriesUntilAcknowledged() throws {
        let transport = FakeTransport(acks: [false, true])
        try E9Device(transport: transport, timing: .immediate).send(SettingsCommands.liftOff(millimetres: 1))
        #expect(transport.sentFrames.count == 2)
        #expect(transport.sentFrames[0] == transport.sentFrames[1])
    }

    @Test func givesUpAfterThreeRejections() {
        let transport = FakeTransport(acks: [false, false, false])
        #expect(throws: E9Error.self) {
            try E9Device(transport: transport, timing: .immediate).send(SettingsCommands.liftOff(millimetres: 1))
        }
        #expect(transport.sentFrames.count == 3)
    }

    @Test func readsStatusReport() throws {
        let transport = FakeTransport(statusReport: [1, 2, 1, 80, 0, 4, 0, 8, 0x11])
        let status = try E9Device(transport: transport, timing: .immediate).status()
        #expect(status.dpiLevel == 2)
        #expect(status.pollingRate == .hz1000)
        #expect(status.maxPollingRate == 8000)
        #expect(Sensor(type: status.sensorType).dpiStep == 100)
    }

    @Test func missingStatusReportIsAnError() {
        #expect(throws: E9Error.self) { try E9Device(transport: FakeTransport(), timing: .immediate).status() }
    }

    @Test func planUsesTheMouseSensorForValidation() throws {
        // A 0x11 sensor uses 100-DPI steps, so 850 is invalid there.
        let transport = FakeTransport(statusReport: [1, 0, 1, 0, 0, 0, 0, 1, 0x11])
        let config = E9Config(dpi: DPIConfig(stages: [850], activeStage: 1))
        #expect(throws: ParseError.self) { try E9Device(transport: transport, timing: .immediate).plan(config) }
        #expect(transport.sentFrames.isEmpty)
    }
}
