import Foundation

public struct ScrollInput: Sendable {
    public var isContinuous: Bool
    public var hasPhase: Bool
    public var hasMomentum: Bool
    public var isOwnEvent: Bool          // marca 0x424D
    public var lineDeltaY: Int
    public var lineDeltaX: Int
    /// NSEvent.isDirectionInvertedFromDevice (true com a rolagem natural ligada).
    public var invertedFromDevice: Bool
    public var shift: Bool
    public var command: Bool
    public var control: Bool
    public var option: Bool

    public init(isContinuous: Bool, hasPhase: Bool, hasMomentum: Bool, isOwnEvent: Bool,
                lineDeltaY: Int, lineDeltaX: Int, invertedFromDevice: Bool,
                shift: Bool, command: Bool, control: Bool, option: Bool) {
        self.isContinuous = isContinuous; self.hasPhase = hasPhase
        self.hasMomentum = hasMomentum; self.isOwnEvent = isOwnEvent
        self.lineDeltaY = lineDeltaY; self.lineDeltaX = lineDeltaX
        self.invertedFromDevice = invertedFromDevice
        self.shift = shift; self.command = command; self.control = control; self.option = option
    }
}

/// Convenção de `steps`: valor > 0 move a vista para o conteúdo seguinte
/// (para baixo no eixo vertical, para a direita no horizontal).
/// A magnitude é sempre 1 por evento; o motor converte em pixels.
public enum ScrollAction: Equatable, Sendable {
    case passThrough
    case flipOnly                        // mesma forma, só a direção ajustada
    case smooth(steps: Double, axis: Axis)
    /// Os dois eixos no mesmo evento (teclado com cima + lado apertados): um passo em cada eixo.
    case diagonal(vertical: Double, horizontal: Double)
    public enum Axis: Sendable { case vertical, horizontal }
}

public enum ScrollClassifier {
    public static func classify(_ input: ScrollInput, settings: ScrollSettings, paused: Bool) -> ScrollAction {
        if paused || input.isOwnEvent || input.isContinuous || input.hasPhase || input.hasMomentum {
            return .passThrough
        }
        let horizontal: Bool
        let raw: Int
        let diagonal = !input.shift && input.lineDeltaY != 0 && input.lineDeltaX != 0
        if input.shift && settings.shiftMakesHorizontal && (input.lineDeltaY != 0 || input.lineDeltaX != 0) {
            horizontal = true
            raw = input.lineDeltaY != 0 ? input.lineDeltaY : input.lineDeltaX
        } else if input.lineDeltaY != 0 {
            horizontal = false
            raw = input.lineDeltaY
        } else if input.lineDeltaX != 0 {
            // Roda inclinada ou rolagem horizontal do teclado (QMK manda linhas no eixo 2).
            // Mesma convenção do vertical: valor positivo move a vista para trás (para a esquerda).
            horizontal = true
            raw = input.lineDeltaX
        } else {
            return .passThrough   // delta zero
        }
        if !settings.animated || (settings.modifiersSkipAnimation && (input.command || input.control || input.option)) {
            // Só troca o sinal quando a direção do sistema difere da escolhida.
            let needsFlip = (settings.direction == .windows) == input.invertedFromDevice
            return needsFlip ? .flipOnly : .passThrough
        }
        // Convenção do aparelho (macOS sem rolagem natural): -1 = roda para o usuário.
        func steps(_ raw: Int) -> Double {
            let device = input.invertedFromDevice ? -raw : raw
            let sign: Double = device > 0 ? 1 : -1
            return settings.direction == .windows ? -sign : sign
        }
        if diagonal {
            return .diagonal(vertical: steps(input.lineDeltaY), horizontal: steps(input.lineDeltaX))
        }
        return .smooth(steps: steps(raw), axis: horizontal ? .horizontal : .vertical)
    }
}
