import Testing
@testable import E9Kit

/// Golden frames computed by hand from the vendor driver's JavaScript.
struct WireFormatTests {
    private func frame(_ command: Command, sequence: UInt8) -> [UInt8] {
        CommandFrame(opcode: command.opcode, sequence: sequence, arguments: command.arguments, padding: command.padding).bytes
    }

    private func padded(_ prefix: [UInt8], with pad: UInt8) -> [UInt8] {
        prefix + Array(repeating: pad, count: CommandFrame.length - prefix.count)
    }

    @Test func factoryResetMatchesVendorFrame() {
        // (6 + 0x0F + 2 + 1 + 0xFF) & 0xFF = 0x17
        #expect(frame(E9Device.factoryResetCommand, sequence: 2) == padded([0x0F, 0x02, 0x01, 0x17, 0xFF], with: 0))
    }

    @Test func zeroPaddedCommandChecksumsOnlyItsBytes() {
        // (6 + 4 + 5 + 1 + 1) = 0x11
        #expect(frame(SettingsCommands.pollingRate(.hz1000), sequence: 5) == padded([0x04, 0x05, 0x01, 0x11, 0x01], with: 0))
    }

    @Test func ffPaddingCountsTowardsTheChecksum() {
        // (6 + 5 + 3 + 1 + 2 + 26 * 0xFF) & 0xFF = 0xF7
        #expect(frame(SettingsCommands.liftOff(millimetres: 2), sequence: 3) == padded([0x05, 0x03, 0x01, 0xF7, 0x02], with: 0xFF))
    }

    @Test func dpiStagesUseFiftyStepsOnThePAW3395() {
        let commands = SettingsCommands.dpi(stages: [800, 1600], active: 1, sensor: Sensor(type: 0x95))
        let unused = Array(repeating: UInt8(0xFF), count: 12)
        #expect(commands.map(\.arguments) == [
            [0x02, 0x01, 0x03, 0x0F, 0x00, 0x1F, 0x00] + unused,
            [0x12, 0x01, 0x03, 0x0F, 0x00, 0x1F, 0x00] + unused,
        ])
    }

    @Test func dpiStagesUseHundredStepsOnOtherSensors() {
        let commands = SettingsCommands.dpi(stages: [25600], active: 0, sensor: Sensor(type: 0x11))
        // 25600 / 100 - 1 = 255 = 0x00FF, little-endian
        #expect(Array(commands[0].arguments.prefix(5)) == [0x02, 0x00, 0x01, 0xFF, 0x00])
    }

    @Test func lightingSendsModeWithNoExtras() {
        #expect(SettingsCommands.lighting(.breathing).arguments == [0x01, 0xFF, 0x04, 0x00, 0x00])
    }

    @Test func powerAndTuningEncodeFlagsAsBytes() {
        #expect(SettingsCommands.power(sleepMinutes: 10, wakeOnMove: true, lightsOffWhileMoving: false).arguments == [1, 10, 1, 0])
        #expect(SettingsCommands.sensorTuning(angleSnap: false, motionSync: true, rippleControl: true).arguments == [1, 0, 1, 1])
    }
}
