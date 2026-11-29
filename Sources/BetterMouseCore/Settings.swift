import Foundation

public enum ScrollDirection: String, Codable, Sendable { case windows, natural }
public enum CurveKind: String, Codable, Sendable { case chromiumWindows, linear, fluid }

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
    /// Fluido (padrão desde 26/11): subida rápida e cauda longa, como a inércia do LinearMouse.
    /// O Windows (Chromium) para seco em ~200 ms e o Marco achou "robótico".
    public var curve: CurveKind = .fluid
    /// Modo fluido: tempo (ms) da subida e da cauda. Cauda maior = rolagem mais "solta".
    public var fluidAttackMs: Double = 30
    public var fluidTailMs: Double = 130
    public var shiftMakesHorizontal: Bool = true
    public var modifiersSkipAnimation: Bool = true
    /// Tempo (ms) que o gesto fica aberto depois de a animação parar. Passos dentro desse tempo
    /// continuam o mesmo gesto, sem um novo `began` (menos "trancos" nos apps). O clique fecha na hora.
    public var gestureHoldMs: Double = 250
    /// Apps (bundle id) que rolam por linha inteira e ignoram o delta em pontos (o Terminal rola
    /// max(1, |ponto fixo|) linhas por evento). Nesses apps o motor anima igual, mas só envia eventos
    /// de linhas inteiras.
    public var lineModeApps: [String] = ["com.apple.Terminal", "com.evercraftlabs.Maestro"]
    /// Pontos por linha no modo de linha: 100 pt por passo ≈ 7 linhas ≈ a mesma distância dos outros apps.
    public var lineModePointsPerLine: Double = 14

    /// Aceleração ao segurar: ganho máximo (1 = desligada) e tempo até chegar nele.
    /// Mouse: desligada (Windows não acelera a roda). Teclado: até 2x em 1,5 s.
    public var holdMaxGain: Double = 1
    public var holdRampMs: Double = 1500

    public var pixelsPerStep: Double { linesPerStep * pixelsPerLine }

    /// Teclado com teclas de rolagem (QMK): um toque manda 2 eventos e segurar manda ~12 por segundo.
    /// Teste real (26/11): 40 pt ficou bom no Terminal e lento no Chrome. Por isso o teclado anda
    /// 80 pt por evento nos apps comuns e, no modo de linha, 28 pt por linha (~2,9 linhas por evento,
    /// igual ao que ficou bom no Terminal).
    public static var keyboardDefault: ScrollSettings {
        var s = ScrollSettings()
        s.linesPerStep = 2.4
        s.lineModePointsPerLine = 28
        s.holdMaxGain = 2
        return s
    }

    /// Pontos por linha para o app alvo, ou nil quando o app não usa o modo de linha.
    public func lineModePoints(forBundleID bundleID: String?) -> Double? {
        guard let bundleID, lineModePointsPerLine > 0, lineModeApps.contains(bundleID) else { return nil }
        return lineModePointsPerLine
    }

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case direction, linesPerStep, pixelsPerLine, animated, durationMs, curve, shiftMakesHorizontal,
             modifiersSkipAnimation, gestureHoldMs, lineModeApps, lineModePointsPerLine,
             holdMaxGain, holdRampMs, fluidAttackMs, fluidTailMs
    }

    /// Campo que falta no JSON (ajustes gravados por uma versão mais antiga) fica com o valor padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ScrollSettings()
        direction = try c.decodeIfPresent(ScrollDirection.self, forKey: .direction) ?? d.direction
        linesPerStep = try c.decodeIfPresent(Double.self, forKey: .linesPerStep) ?? d.linesPerStep
        pixelsPerLine = try c.decodeIfPresent(Double.self, forKey: .pixelsPerLine) ?? d.pixelsPerLine
        animated = try c.decodeIfPresent(Bool.self, forKey: .animated) ?? d.animated
        durationMs = try c.decodeIfPresent(Double.self, forKey: .durationMs) ?? d.durationMs
        curve = try c.decodeIfPresent(CurveKind.self, forKey: .curve) ?? d.curve
        shiftMakesHorizontal = try c.decodeIfPresent(Bool.self, forKey: .shiftMakesHorizontal) ?? d.shiftMakesHorizontal
        modifiersSkipAnimation = try c.decodeIfPresent(Bool.self, forKey: .modifiersSkipAnimation) ?? d.modifiersSkipAnimation
        gestureHoldMs = try c.decodeIfPresent(Double.self, forKey: .gestureHoldMs) ?? d.gestureHoldMs
        lineModeApps = try c.decodeIfPresent([String].self, forKey: .lineModeApps) ?? d.lineModeApps
        lineModePointsPerLine = try c.decodeIfPresent(Double.self, forKey: .lineModePointsPerLine) ?? d.lineModePointsPerLine
        holdMaxGain = try c.decodeIfPresent(Double.self, forKey: .holdMaxGain) ?? d.holdMaxGain
        holdRampMs = try c.decodeIfPresent(Double.self, forKey: .holdRampMs) ?? d.holdRampMs
        fluidAttackMs = try c.decodeIfPresent(Double.self, forKey: .fluidAttackMs) ?? d.fluidAttackMs
        fluidTailMs = try c.decodeIfPresent(Double.self, forKey: .fluidTailMs) ?? d.fluidTailMs
    }
}

public struct PointerSettings: Codable, Equatable, Sendable {
    public var speed: Double?                      // nil = não mexe no aparelho
    public var accelerationEnabled: Bool = false

    public init(speed: Double? = nil, accelerationEnabled: Bool = false) {
        self.speed = speed
        self.accelerationEnabled = accelerationEnabled
    }

    private enum CodingKeys: String, CodingKey { case speed, accelerationEnabled }

    /// Campo que falta no JSON fica com o valor padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        speed = try c.decodeIfPresent(Double.self, forKey: .speed)
        accelerationEnabled = try c.decodeIfPresent(Bool.self, forKey: .accelerationEnabled) ?? false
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

    private enum CodingKeys: String, CodingKey { case name, scroll, pointer, universalBackForward }

    /// Campo que falta no JSON fica com o valor padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Aparelho"
        scroll = try c.decodeIfPresent(ScrollSettings.self, forKey: .scroll) ?? ScrollSettings()
        pointer = try c.decodeIfPresent(PointerSettings.self, forKey: .pointer) ?? PointerSettings()
        universalBackForward = try c.decodeIfPresent(Bool.self, forKey: .universalBackForward) ?? true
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

    private enum CodingKeys: String, CodingKey { case devices, newDeviceDefaults, launchAtLogin, paused }

    /// Campo que falta no JSON fica com o valor padrão (o de `initial`).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        devices = try c.decodeIfPresent([DeviceKey: DeviceSettings].self, forKey: .devices) ?? AppSettings.initial.devices
        newDeviceDefaults = try c.decodeIfPresent(DeviceSettings.self, forKey: .newDeviceDefaults)
            ?? AppSettings.initial.newDeviceDefaults
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        paused = try c.decodeIfPresent(Bool.self, forKey: .paused) ?? false
    }

    public static let initial = AppSettings(
        devices: [
            DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "2607-54L"):
                DeviceSettings(name: "Rapoo", pointer: PointerSettings(speed: 0.5105)),
            DeviceKey(vendorID: 0xfeed, productID: 0x0, serial: "vial:f64c2b3c"):
                DeviceSettings(name: "silakka54", scroll: .keyboardDefault, pointer: PointerSettings(speed: 0.6323)),
        ],
        newDeviceDefaults: DeviceSettings(name: "Novo aparelho")
    )

    /// Aparelho desconhecido → `newDeviceDefaults`.
    public func settings(for key: DeviceKey) -> DeviceSettings {
        devices[key] ?? newDeviceDefaults
    }
}
