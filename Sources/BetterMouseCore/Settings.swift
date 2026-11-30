import Foundation

extension KeyedDecodingContainer {
    /// Lê um campo sem nunca falhar: campo que falta, de tipo errado ou com valor desconhecido
    /// (por exemplo, uma curva nova de uma versão mais recente) fica com o padrão.
    func value<T: Decodable>(_ key: Key, or fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }

    /// Número finito dentro dos limites da janela de ajustes; fora disso, o padrão.
    func number(_ key: Key, in range: ClosedRange<Double>, or fallback: Double) -> Double {
        let v = value(key, or: fallback)
        return v.isFinite ? min(max(v, range.lowerBound), range.upperBound) : fallback
    }
}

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
    /// O Windows (Chromium) para seco em ~200 ms, o que parece "robótico" com um mouse comum.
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
    public var lineModeApps: [String] = ["com.apple.Terminal"]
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

    /// Campo que falta, ilegível ou fora dos limites (ajustes de outra versão ou editados à mão) fica com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ScrollSettings()
        direction = c.value(.direction, or: d.direction)
        linesPerStep = c.number(.linesPerStep, in: 0.5...8, or: d.linesPerStep)
        pixelsPerLine = c.number(.pixelsPerLine, in: 1...200, or: d.pixelsPerLine)
        animated = c.value(.animated, or: d.animated)
        durationMs = c.number(.durationMs, in: 80...500, or: d.durationMs)
        curve = c.value(.curve, or: d.curve)
        shiftMakesHorizontal = c.value(.shiftMakesHorizontal, or: d.shiftMakesHorizontal)
        modifiersSkipAnimation = c.value(.modifiersSkipAnimation, or: d.modifiersSkipAnimation)
        gestureHoldMs = c.number(.gestureHoldMs, in: 0...600, or: d.gestureHoldMs)
        lineModeApps = c.value(.lineModeApps, or: d.lineModeApps)
        lineModePointsPerLine = c.number(.lineModePointsPerLine, in: 6...40, or: d.lineModePointsPerLine)
        holdMaxGain = c.number(.holdMaxGain, in: 1...4, or: d.holdMaxGain)
        holdRampMs = c.number(.holdRampMs, in: 300...4000, or: d.holdRampMs)
        fluidAttackMs = c.number(.fluidAttackMs, in: 10...120, or: d.fluidAttackMs)
        fluidTailMs = c.number(.fluidTailMs, in: 40...400, or: d.fluidTailMs)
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
        let raw: Double? = c.value(.speed, or: nil)
        speed = raw.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        accelerationEnabled = c.value(.accelerationEnabled, or: false)
    }
}

public struct DeviceSettings: Codable, Equatable, Sendable {
    public var name: String
    public var scroll: ScrollSettings
    public var pointer: PointerSettings
    public var universalBackForward: Bool = true
    /// Teclado com teclas de rolagem (padrões de teclado ao restaurar). Decidido quando o aparelho entra,
    /// e não pelos valores atuais, para "restaurar" nunca trocar mouse por teclado.
    public var isKeyboard: Bool = false

    public init(name: String, scroll: ScrollSettings = ScrollSettings(),
                pointer: PointerSettings = PointerSettings(), universalBackForward: Bool = true,
                isKeyboard: Bool = false) {
        self.name = name
        self.scroll = scroll
        self.pointer = pointer
        self.universalBackForward = universalBackForward
        self.isKeyboard = isKeyboard
    }

    /// Nome que indica um teclado (as teclas de rolagem chegam pela interface de mouse dele).
    public static func looksLikeKeyboard(_ name: String) -> Bool {
        let n = name.lowercased()
        // Receptor de kit ("Keyboard & Mouse"): quem rola é o mouse.
        if n.contains("mouse") { return false }
        return ["keyboard", "teclado", "kbd"].contains { n.contains($0) }
    }

    private enum CodingKeys: String, CodingKey { case name, scroll, pointer, universalBackForward, isKeyboard }

    /// Campo que falta no JSON fica com o valor padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.value(.name, or: "Aparelho")
        scroll = c.value(.scroll, or: ScrollSettings())
        pointer = c.value(.pointer, or: PointerSettings())
        universalBackForward = c.value(.universalBackForward, or: true)
        // Ajustes de antes deste campo: o padrão de teclado era o único com aceleração ao segurar.
        isKeyboard = c.value(.isKeyboard, or: scroll.holdMaxGain > 1 || Self.looksLikeKeyboard(name))
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var devices: [DeviceKey: DeviceSettings]
    public var newDeviceDefaults: DeviceSettings   // pointer.speed = nil
    public var paused: Bool = false

    public init(devices: [DeviceKey: DeviceSettings], newDeviceDefaults: DeviceSettings, paused: Bool = false) {
        self.devices = devices
        self.newDeviceDefaults = newDeviceDefaults
        self.paused = paused
    }

    private enum CodingKeys: String, CodingKey { case devices, newDeviceDefaults, paused }

    /// Um aparelho ilegível some sozinho; os outros ficam. O JSON guarda o dicionário como
    /// [chave, valor, chave, valor…] (chave que não é texto), então a leitura vai par a par.
    private struct LossyDevices: Decodable {
        var items: [DeviceKey: DeviceSettings] = [:]
        /// Consome um valor qualquer sem ler nada (o contêiner só avança quando a leitura dá certo).
        private struct Skip: Decodable { init(from decoder: Decoder) throws {} }
        init() {}
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            while !c.isAtEnd {
                let key = try? c.decode(DeviceKey.self)
                if key == nil { _ = try? c.decode(Skip.self) }
                guard !c.isAtEnd else { break }
                if let key, let value = try? c.decode(DeviceSettings.self) {
                    items[key] = value
                } else {
                    _ = try? c.decode(Skip.self)
                }
            }
        }
    }

    /// Campo que falta ou ilegível fica com o padrão; um aparelho ruim não apaga os outros.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        devices = c.value(.devices, or: LossyDevices()).items
        newDeviceDefaults = c.value(.newDeviceDefaults, or: AppSettings.initial.newDeviceDefaults)
        paused = c.value(.paused, or: false)
    }

    /// Primeira execução: nenhum aparelho conhecido. Cada um entra com os padrões quando conecta,
    /// sem mexer na velocidade do cursor até a pessoa pedir.
    public static let initial = AppSettings(devices: [:], newDeviceDefaults: DeviceSettings(name: "Novo aparelho"))

    /// Aparelho desconhecido → `newDeviceDefaults`.
    public func settings(for key: DeviceKey) -> DeviceSettings {
        devices[key] ?? newDeviceDefaults
    }
}
