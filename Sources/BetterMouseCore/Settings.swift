import Foundation

public enum ScrollDirection: String, Codable, Sendable { case windows, natural }
public enum CurveKind: String, Codable, Sendable { case chromiumWindows, linear }

public struct DeviceKey: Codable, Hashable, Sendable {
    public var vendorID: Int
    public var productID: Int
    public var serial: String?

    public init(vendorID: Int, productID: Int, serial: String? = nil) {
        self.vendorID = vendorID
        self.productID = productID
        self.serial = serial
    }
}

public struct ScrollSettings: Codable, Equatable, Sendable {
    public var direction: ScrollDirection = .windows
    public var linesPerStep: Double = 3
    public var pixelsPerLine: Double = 100.0 / 3   // Chromium Windows: 100 px por 3 linhas
    public var animated: Bool = true
    public var durationMs: Double = 200            // Chromium: 12 frames a 60 Hz (distância curta)
    public var curve: CurveKind = .chromiumWindows
    public var shiftMakesHorizontal: Bool = true
    public var modifiersSkipAnimation: Bool = true
    /// Tempo (ms) que o gesto fica aberto depois de a animação parar. Passos dentro desse tempo
    /// continuam o mesmo gesto, sem um novo `began` (menos "trancos" nos apps). O clique fecha na hora.
    public var gestureHoldMs: Double = 250

    public var pixelsPerStep: Double { linesPerStep * pixelsPerLine }

    public init() {}
}

public struct PointerSettings: Codable, Equatable, Sendable {
    public var speed: Double?                      // nil = não mexe no aparelho
    public var accelerationEnabled: Bool = false

    public init(speed: Double? = nil, accelerationEnabled: Bool = false) {
        self.speed = speed
        self.accelerationEnabled = accelerationEnabled
    }
}

public struct DeviceSettings: Codable, Equatable, Sendable {
    public var name: String
    public var scroll: ScrollSettings
    public var pointer: PointerSettings
    public var universalBackForward: Bool = true

    public init(name: String, scroll: ScrollSettings = ScrollSettings(),
                pointer: PointerSettings = PointerSettings(), universalBackForward: Bool = true) {
        self.name = name
        self.scroll = scroll
        self.pointer = pointer
        self.universalBackForward = universalBackForward
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var devices: [DeviceKey: DeviceSettings]
    public var newDeviceDefaults: DeviceSettings   // pointer.speed = nil
    public var launchAtLogin: Bool = true
    public var paused: Bool = false

    public init(devices: [DeviceKey: DeviceSettings], newDeviceDefaults: DeviceSettings,
                launchAtLogin: Bool = true, paused: Bool = false) {
        self.devices = devices
        self.newDeviceDefaults = newDeviceDefaults
        self.launchAtLogin = launchAtLogin
        self.paused = paused
    }

    public static let initial = AppSettings(
        devices: [
            DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "2607-54L"):
                DeviceSettings(name: "Rapoo", pointer: PointerSettings(speed: 0.5105)),
            DeviceKey(vendorID: 0xfeed, productID: 0x0, serial: "vial:f64c2b3c"):
                DeviceSettings(name: "silakka54", pointer: PointerSettings(speed: 0.6323)),
        ],
        newDeviceDefaults: DeviceSettings(name: "Novo aparelho")
    )

    /// Aparelho desconhecido → `newDeviceDefaults`.
    public func settings(for key: DeviceKey) -> DeviceSettings {
        devices[key] ?? newDeviceDefaults
    }
}
