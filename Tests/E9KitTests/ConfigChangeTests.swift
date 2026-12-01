import Testing
@testable import E9Kit

struct ConfigChangeTests {
    private let saved = E9Config(
        buttons: ["1": "key:f13"],
        macros: ["m": MacroConfig(steps: ["tap:a"])],
        pollingRate: 500,
        power: PowerConfig(sleepMinutes: 5, wakeOnMove: false, lightsOffWhileMoving: false))

    @Test func buttonChangeKeepsTheOtherSavedButtonsAndMacros() {
        let patch = SettingChange.button(3, function: "macro:m").patch(over: saved)
        #expect(patch.buttons == ["1": "key:f13", "3": "macro:m"])
        #expect(patch.macros == saved.macros)
        #expect(patch.pollingRate == nil)
    }

    @Test func buttonChangeWithNothingSavedStartsFromFactoryDefaults() {
        let patch = SettingChange.button(1, function: "key:f13").patch(over: E9Config())
        #expect(patch.buttons?["1"] == "key:f13")
        #expect(patch.buttons?["2"] == "key:1")
        #expect(patch.buttons?.count == 17)
    }

    @Test func powerChangeKeepsTheOtherPowerValues() {
        let patch = SettingChange.wakeOnMove(true).patch(over: saved)
        #expect(patch.power == PowerConfig(sleepMinutes: 5, wakeOnMove: true, lightsOffWhileMoving: false))
        #expect(patch.buttons == nil)
    }

    @Test func sensorChangeStartsFromFactoryDefaultsWhenUnsaved() {
        let patch = SettingChange.angleSnap(true).patch(over: saved)
        #expect(patch.sensor == SensorTuningConfig(angleSnap: true, motionSync: true, rippleControl: false))
    }

    @Test func singleValueChangesTouchOnlyTheirSection() {
        #expect(SettingChange.lighting("wave").patch(over: saved) == E9Config(lighting: "wave"))
        #expect(SettingChange.dpi(stages: [800], activeStage: 1).patch(over: saved)
                == E9Config(dpi: DPIConfig(stages: [800], activeStage: 1)))
    }

    @Test func mergingReplacesWrittenSectionsWhole() {
        let written = E9Config(buttons: ["2": "left"], lighting: "off")
        let merged = saved.merging(written)
        #expect(merged.buttons == ["2": "left"])
        #expect(merged.macros == nil)
        #expect(merged.lighting == "off")
        #expect(merged.pollingRate == 500)
        #expect(merged.power == saved.power)
    }

    @Test func restrictingKeepsOnlySectionsThatReachedTheMouse() {
        let config = E9Config.vendorDefaults.restricted(to: [.buttons, .lighting])
        #expect(config.buttons != nil)
        #expect(config.macros != nil)
        #expect(config.lighting != nil)
        #expect(config.dpi == nil)
        #expect(config.power == nil)
    }
}
