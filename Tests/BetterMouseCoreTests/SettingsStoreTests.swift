import Foundation
import Testing
@testable import BetterMouseCore

private let rapoo = DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "TEST-MOUSE-1")
private let silakka = DeviceKey(vendorID: 0xfeed, productID: 0x0, serial: "TEST-KEYB-1")

/// Cada teste usa uma suíte própria do UserDefaults, vazia no começo.
private func freshSuite() -> UserDefaults {
    let name = "bettermouse.tests.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
}

/// Ajustes com um mouse e um teclado conhecidos (o padrão de fábrica não tem nenhum aparelho).
private let sample = AppSettings(
    devices: [rapoo: DeviceSettings(name: "Rapoo", pointer: PointerSettings(speed: 0.5105)),
              silakka: DeviceSettings(name: "silakka54", scroll: .keyboardDefault, pointer: PointerSettings(speed: 0.6323),
                                      isKeyboard: true)],
    newDeviceDefaults: AppSettings.initial.newDeviceDefaults)

private func seeded(_ d: UserDefaults = freshSuite()) -> SettingsStore {
    let a = SettingsStore(defaults: d)
    a.settings = sample
    return a
}

@Test func firstLaunchUsesInitial() {
    #expect(SettingsStore(defaults: freshSuite()).settings == .initial)
}

@Test func changesPersist() {
    let d = freshSuite()
    let a = seeded(d)
    a.settings.devices[rapoo]!.scroll.linesPerStep = 5
    #expect(SettingsStore(defaults: d).settings.devices[rapoo]!.scroll.linesPerStep == 5)
}

@Test func storesJSONUnderVersionedKey() throws {
    let d = freshSuite()
    let a = SettingsStore(defaults: d)
    a.settings.paused = true
    let data = try #require(d.data(forKey: "settings.v1"))
    #expect(try JSONDecoder().decode(AppSettings.self, from: data).paused)
}

@Test func resetScrollKeepsPointer() {
    let a = seeded()
    a.settings.devices[rapoo]!.scroll.linesPerStep = 7
    a.settings.devices[rapoo]!.scroll.fluidTailMs = 300
    a.settings.devices[rapoo]!.pointer.speed = 0.9
    a.resetScroll(for: rapoo)
    #expect(a.settings.devices[rapoo]!.scroll == ScrollSettings())
    #expect(a.settings.devices[rapoo]!.pointer.speed == 0.9)
}

@Test func resetScrollOfKeyboardRestoresKeyboardDefault() {
    let a = seeded()
    a.settings.devices[silakka]!.scroll.linesPerStep = 6
    a.settings.devices[silakka]!.scroll.fluidTailMs = 300
    a.resetScroll(for: silakka)
    #expect(a.settings.devices[silakka]!.scroll == .keyboardDefault)
}

@Test func resetPointerAndButtonsKeepScroll() {
    let a = seeded()
    a.settings.devices[rapoo]!.scroll.linesPerStep = 7
    a.settings.devices[rapoo]!.pointer = PointerSettings(speed: nil, accelerationEnabled: true)
    a.settings.devices[rapoo]!.universalBackForward = false
    a.resetPointer(for: rapoo)
    a.resetButtons(for: rapoo)
    #expect(a.settings.devices[rapoo]!.pointer == PointerSettings())
    #expect(a.settings.devices[rapoo]!.universalBackForward)
    #expect(a.settings.devices[rapoo]!.scroll.linesPerStep == 7)
}

@Test func resetOfUnknownDeviceUsesFactoryNewDeviceDefaults() {
    let a = SettingsStore(defaults: freshSuite())
    let x = DeviceKey(vendorID: 1, productID: 2, serial: "x")
    a.registerIfNew(key: x, name: "Novo")
    a.settings.devices[x]!.scroll.linesPerStep = 9
    a.settings.devices[x]!.pointer.speed = 0.3
    a.resetScroll(for: x)
    a.resetPointer(for: x)
    #expect(a.settings.devices[x]!.scroll == AppSettings.initial.newDeviceDefaults.scroll)
    #expect(a.settings.devices[x]!.pointer.speed == nil)
    #expect(a.settings.devices[x]!.name == "Novo")
}

@Test func resetNewDeviceDefaultsEntry() {
    let a = SettingsStore(defaults: freshSuite())
    a.settings.newDeviceDefaults.scroll.linesPerStep = 9
    a.reset(.scroll, for: nil)
    #expect(a.settings.newDeviceDefaults == AppSettings.initial.newDeviceDefaults)
}

@Test func newDeviceRegisteredWithDefaults() {
    let a = SettingsStore(defaults: freshSuite())
    let x = DeviceKey(vendorID: 1, productID: 2, serial: nil)
    #expect(a.registerIfNew(key: x, name: "Novo"))
    #expect(a.settings.settings(for: x).name == "Novo")
    #expect(a.settings.settings(for: x).pointer.speed == nil)
}

@Test func newDeviceUsesCurrentNewDeviceDefaults() {
    let a = SettingsStore(defaults: freshSuite())
    a.settings.newDeviceDefaults.scroll.fluidTailMs = 222
    let x = DeviceKey(vendorID: 1, productID: 2, serial: nil)
    a.registerIfNew(key: x, name: "Novo")
    #expect(a.settings.devices[x]!.scroll.fluidTailMs == 222)
}

@Test func registerKnownDeviceChangesNothing() {
    let a = seeded()
    a.settings.devices[rapoo]!.scroll.linesPerStep = 6
    #expect(!a.registerIfNew(key: rapoo, name: "Outro nome"))
    #expect(a.settings.devices[rapoo]!.name == "Rapoo")
    #expect(a.settings.devices[rapoo]!.scroll.linesPerStep == 6)
}

@Test func corruptStoredDataFallsBackToInitial() {
    let d = freshSuite()
    d.set(Data("lixo".utf8), forKey: "settings.v1")
    #expect(SettingsStore(defaults: d).settings == .initial)
}

@Test func changeCallbackGetsOldAndNew() {
    let a = SettingsStore(defaults: freshSuite())
    var seen: [(Bool, Bool)] = []
    a.onChange = { old, new in seen.append((old.paused, new.paused)) }
    a.settings.paused = true
    #expect(seen.count == 1)
    #expect(seen.first! == (false, true))
}

@Test func oldJSONWithoutFluidFieldsDecodesWithDefaults() throws {
    // Ajustes gravados antes da curva fluida, do modo de linha e da aceleração ao segurar.
    let old = """
    {"direction":"natural","linesPerStep":4,"pixelsPerLine":33.333333333333336,"animated":true,
     "durationMs":250,"curve":"chromiumWindows","shiftMakesHorizontal":false,"modifiersSkipAnimation":true}
    """
    let s = try JSONDecoder().decode(ScrollSettings.self, from: Data(old.utf8))
    let d = ScrollSettings()
    #expect(s.direction == .natural)
    #expect(s.linesPerStep == 4)
    #expect(s.durationMs == 250)
    #expect(s.curve == .chromiumWindows)
    #expect(!s.shiftMakesHorizontal)
    #expect(s.fluidAttackMs == d.fluidAttackMs)
    #expect(s.fluidTailMs == d.fluidTailMs)
    #expect(s.gestureHoldMs == d.gestureHoldMs)
    #expect(s.lineModeApps == d.lineModeApps)
    #expect(s.lineModePointsPerLine == d.lineModePointsPerLine)
    #expect(s.holdMaxGain == d.holdMaxGain)
    #expect(s.holdRampMs == d.holdRampMs)
}

@Test func oldAppSettingsJSONWithMissingTopLevelFieldsDecodes() throws {
    // Sem paused, com aparelho sem universalBackForward e com o antigo launchAtLogin (ignorado).
    var json = String(data: try JSONEncoder().encode(sample), encoding: .utf8)!
    json = json.replacingOccurrences(of: "{\"devices\"", with: "{\"launchAtLogin\":true,\"devices\"")
        .replacingOccurrences(of: ",\"paused\":false", with: "")
        .replacingOccurrences(of: "\"paused\":false,", with: "")
        .replacingOccurrences(of: ",\"universalBackForward\":true", with: "")
        .replacingOccurrences(of: "\"universalBackForward\":true,", with: "")
    #expect(!json.contains("paused"))
    #expect(!json.contains("universalBackForward"))
    let d = UserDefaults(suiteName: "bettermouse.tests.\(UUID().uuidString)")!
    d.set(Data(json.utf8), forKey: "settings.v1")
    let s = SettingsStore(defaults: d).settings
    #expect(!s.paused)
    #expect(s.devices[rapoo]!.universalBackForward)
    #expect(s.devices[rapoo]!.pointer.speed == 0.5105)
}

@Suite struct LineModeResetTests {
    @Test func resetLineModeKeepsOtherScroll() {
        let d = UserDefaults(suiteName: "lm-reset-\(UUID().uuidString)")!
        let store = seeded(d)
        let k = DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "TEST-MOUSE-1")
        store.settings.devices[k]!.scroll.lineModeApps = []
        store.settings.devices[k]!.scroll.lineModePointsPerLine = 30
        store.settings.devices[k]!.scroll.fluidTailMs = 250
        store.reset(.lineMode, for: k)
        let s = store.settings.devices[k]!.scroll
        #expect(s.lineModeApps == ScrollSettings().lineModeApps)
        #expect(s.lineModePointsPerLine == 14)
        #expect(s.fluidTailMs == 250)
    }
}

@Suite struct TolerantDecodingTests {
    @Test func unknownCurveKeepsEveryDevice() throws {
        // Uma versão mais nova gravou uma curva que esta não conhece: só esse campo volta ao padrão.
        let json = String(data: try JSONEncoder().encode(sample), encoding: .utf8)!
            .replacingOccurrences(of: "\"curve\":\"fluid\"", with: "\"curve\":\"futura\"")
        #expect(json.contains("futura"))
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(s.devices.count == 2)
        #expect(s.devices[rapoo]!.scroll.curve == .fluid)
        #expect(s.devices[silakka]!.pointer.speed == 0.6323)
    }

    @Test func outOfRangeValuesAreClamped() throws {
        let json = #"{"linesPerStep":-5,"durationMs":0,"fluidTailMs":1e9,"holdMaxGain":"x"}"#
        let s = try JSONDecoder().decode(ScrollSettings.self, from: Data(json.utf8))
        #expect(s.linesPerStep == 0.5)
        #expect(s.durationMs == 80)
        #expect(s.fluidTailMs == 400)
        #expect(s.holdMaxGain == ScrollSettings().holdMaxGain)
        let p = try JSONDecoder().decode(PointerSettings.self, from: Data(#"{"speed":7}"#.utf8))
        #expect(p.speed == 1)
    }

    @Test func unreadableDataIsKeptBeforeOverwrite() {
        let d = freshSuite()
        d.set(Data("lixo".utf8), forKey: SettingsStore.key)
        let a = SettingsStore(defaults: d)
        a.settings.paused = true
        #expect(d.data(forKey: SettingsStore.unreadableBackupKey) == Data("lixo".utf8))
    }

    @Test func forgetRemovesOnlyThatDevice() {
        let a = seeded()
        a.forget(rapoo)
        #expect(a.settings.devices[rapoo] == nil)
        #expect(a.settings.devices[silakka] != nil)
    }
}

@Suite struct DeviceKindTests {
    @Test func mouseWithHoldAccelerationResetsToMouseDefaults() {
        let a = seeded()
        a.settings.devices[rapoo]!.scroll.holdMaxGain = 2
        a.resetScroll(for: rapoo)
        #expect(a.settings.devices[rapoo]!.scroll == ScrollSettings())
        #expect(!a.settings.devices[rapoo]!.isKeyboard)
    }

    @Test func keyboardWithoutHoldAccelerationStillResetsToKeyboard() {
        let a = seeded()
        a.settings.devices[silakka]!.scroll.holdMaxGain = 1
        a.resetScroll(for: silakka)
        #expect(a.settings.devices[silakka]!.scroll == .keyboardDefault)
    }

    @Test func oldJSONInfersKeyboardFromHoldAcceleration() throws {
        let json = String(data: try JSONEncoder().encode(sample), encoding: .utf8)!
            .replacingOccurrences(of: ",\"isKeyboard\":true", with: "")
            .replacingOccurrences(of: "\"isKeyboard\":true,", with: "")
            .replacingOccurrences(of: ",\"isKeyboard\":false", with: "")
            .replacingOccurrences(of: "\"isKeyboard\":false,", with: "")
        #expect(!json.contains("isKeyboard"))
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(s.devices[silakka]!.isKeyboard)
        #expect(!s.devices[rapoo]!.isKeyboard)
    }

    @Test func newKeyboardByNameGetsKeyboardDefaults() {
        let a = SettingsStore(defaults: freshSuite())
        let k = DeviceKey(vendorID: 9, productID: 9, serial: nil)
        a.registerIfNew(key: k, name: "Acme Mechanical Keyboard")
        #expect(a.settings.devices[k]!.isKeyboard)
        #expect(a.settings.devices[k]!.scroll == .keyboardDefault)
    }
}

@Test func comboReceiverIsAMouse() {
    #expect(!DeviceSettings.looksLikeKeyboard("USB Keyboard & Mouse Receiver"))
    #expect(DeviceSettings.looksLikeKeyboard("Wireless Keyboard"))
}
