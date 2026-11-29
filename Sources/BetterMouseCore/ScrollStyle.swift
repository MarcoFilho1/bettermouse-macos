import Foundation

/// Estilos prontos de rolagem mostrados na janela. Cada um mexe só na animação;
/// distância, direção e o resto ficam como estão. Valores fora dos estilos = `.custom`.
public enum ScrollStyle: String, CaseIterable, Sendable {
    case smooth        // fluida, cauda média (padrão)
    case extraSmooth   // fluida, cauda longa
    case windows       // curva do Chrome no Windows, para seco em ~200 ms
    case instant       // sem animação
    case custom

    public static let presets: [ScrollStyle] = [.smooth, .extraSmooth, .windows, .instant]

    public func apply(to s: inout ScrollSettings) {
        switch self {
        case .smooth:
            s.animated = true; s.curve = .fluid; s.fluidAttackMs = 30; s.fluidTailMs = 130
        case .extraSmooth:
            s.animated = true; s.curve = .fluid; s.fluidAttackMs = 40; s.fluidTailMs = 260
        case .windows:
            s.animated = true; s.curve = .chromiumWindows; s.durationMs = 200
        case .instant:
            s.animated = false
        case .custom:
            break
        }
    }

    public static func detect(_ s: ScrollSettings) -> ScrollStyle {
        for p in presets {
            var probe = s
            p.apply(to: &probe)
            if probe == s { return p }
        }
        return .custom
    }
}
