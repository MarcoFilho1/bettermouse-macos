import Testing
import BetterMouseCore
@testable import BetterMouseSystem

/// Mesma regra de `Device.inputValueCallback` do LinearMouse, mais a roda (o teclado só manda roda).
@Test func activityRuleMatchesLinearMouse() {
    #expect(DeviceMonitor.isActivity(usagePage: 0x01, usage: 0x30, value: 3))    // X
    #expect(DeviceMonitor.isActivity(usagePage: 0x01, usage: 0x31, value: -1))   // Y
    #expect(DeviceMonitor.isActivity(usagePage: 0x01, usage: 0x32, value: 1))    // Z
    #expect(DeviceMonitor.isActivity(usagePage: 0x01, usage: 0x38, value: -1))   // roda
    #expect(DeviceMonitor.isActivity(usagePage: 0x0C, usage: 0x238, value: 1))   // AC Pan
    #expect(DeviceMonitor.isActivity(usagePage: 0x09, usage: 0x01, value: 0))    // botão (qualquer valor)
    #expect(!DeviceMonitor.isActivity(usagePage: 0x01, usage: 0x30, value: 0))
    #expect(!DeviceMonitor.isActivity(usagePage: 0x01, usage: 0x38, value: 0))
    #expect(!DeviceMonitor.isActivity(usagePage: 0x07, usage: 0x04, value: 1))   // tecla: ignora
    #expect(!DeviceMonitor.isActivity(usagePage: 0xFF00, usage: 0x01, value: 1))
}

@Test func deviceKeyFromHIDProperties() {
    #expect(DeviceMonitor.key(vendorID: 0x24ae, productID: 0x1416, serial: "TEST-MOUSE-1")
            == DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "TEST-MOUSE-1"))
    #expect(DeviceMonitor.key(vendorID: nil, productID: nil, serial: "")
            == DeviceKey(vendorID: 0, productID: 0, serial: nil))
}
