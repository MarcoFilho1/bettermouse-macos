import Foundation
import Testing
@testable import BetterMouseCore

@Test func firstRunKnowsNoDeviceAndTouchesNoCursor() {
    #expect(AppSettings.initial.devices.isEmpty)
    #expect(AppSettings.initial.newDeviceDefaults.pointer.speed == nil)
    #expect(AppSettings.initial.newDeviceDefaults.scroll.direction == .windows)
    #expect(AppSettings.initial.newDeviceDefaults.universalBackForward)
    #expect(abs(AppSettings.initial.newDeviceDefaults.scroll.pixelsPerStep - 100) < 0.001)
}

@Test func keyboardDefaultValues() {
    #expect(abs(ScrollSettings.keyboardDefault.pixelsPerStep - 80) < 0.001)
    #expect(ScrollSettings.keyboardDefault.lineModePointsPerLine == 28)
}

@Test func unknownDeviceDoesNotTouchPointer() {
    #expect(AppSettings.initial.settings(for: DeviceKey(vendorID: 1, productID: 2, serial: nil)).pointer.speed == nil)
}

@Test func settingsRoundTripThroughJSON() throws {
    let data = try JSONEncoder().encode(AppSettings.initial)
    #expect(try JSONDecoder().decode(AppSettings.self, from: data) == AppSettings.initial)
}
