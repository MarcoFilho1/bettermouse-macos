import Foundation
import Testing
@testable import BetterMouseCore

@Test func initialSettingsHaveCurrentDevices() {
    let rapoo = DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "2607-54L")
    let silakka = DeviceKey(vendorID: 0xfeed, productID: 0x0, serial: "vial:f64c2b3c")
    #expect(AppSettings.initial.settings(for: rapoo).pointer == PointerSettings(speed: 0.5105, accelerationEnabled: false))
    #expect(AppSettings.initial.settings(for: silakka).pointer == PointerSettings(speed: 0.6323, accelerationEnabled: false))
    #expect(AppSettings.initial.settings(for: rapoo).scroll.direction == .windows)
    #expect(AppSettings.initial.settings(for: rapoo).universalBackForward)
    #expect(abs(AppSettings.initial.settings(for: silakka).scroll.pixelsPerStep - 80) < 0.001)
    #expect(AppSettings.initial.settings(for: silakka).scroll.lineModePointsPerLine == 28)
    #expect(abs(AppSettings.initial.settings(for: rapoo).scroll.pixelsPerStep - 100) < 0.001)
}

@Test func unknownDeviceDoesNotTouchPointer() {
    #expect(AppSettings.initial.settings(for: DeviceKey(vendorID: 1, productID: 2, serial: nil)).pointer.speed == nil)
}

@Test func settingsRoundTripThroughJSON() throws {
    let data = try JSONEncoder().encode(AppSettings.initial)
    #expect(try JSONDecoder().decode(AppSettings.self, from: data) == AppSettings.initial)
}
