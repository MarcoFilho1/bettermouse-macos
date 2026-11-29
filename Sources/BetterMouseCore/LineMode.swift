import Foundation

/// Modo de linha: junta os pixels da animação e só solta linhas inteiras.
/// `take` devolve os pontos a enviar (linhas × pontos por linha, sinal mantido) ou 0 abaixo de uma linha.
/// O resto fica guardado até o fim do gesto (`reset`).
public struct LineQuantizer: Sendable {
    public private(set) var pointsPerLine: Double
    private var acc = 0.0
    /// Folga para erro de ponto flutuante (700 px somados em quadros podem dar 699,9999999).
    private static let slack = 1e-6

    public init(pointsPerLine: Double) { self.pointsPerLine = pointsPerLine }

    public mutating func take(_ pixels: Double) -> Double {
        acc += pixels
        let slack = acc < 0 ? -Self.slack : Self.slack
        let lines = ((acc + slack) / pointsPerLine).rounded(.towardZero)
        guard lines != 0 else { return 0 }
        let out = lines * pointsPerLine
        acc -= out
        return out
    }

    /// Novo gesto: descarta o resto e, se mudou, troca os pontos por linha.
    public mutating func reset(pointsPerLine: Double? = nil) {
        acc = 0
        if let pointsPerLine { self.pointsPerLine = pointsPerLine }
    }
}

/// Uma janela da lista do sistema, na ordem de cima para baixo (coordenadas globais do CGEvent).
public struct WindowSnapshot: Sendable {
    public var ownerPID: Int32
    public var bounds: CGRect
    public var alpha: Double

    public init(ownerPID: Int32, bounds: CGRect, alpha: Double) {
        self.ownerPID = ownerPID; self.bounds = bounds; self.alpha = alpha
    }
}

public enum WindowHit {
    /// Dono da janela visível mais alta sob o ponto (mesma regra do LinearMouse: alpha > 0).
    /// `excluding` ignora as janelas do próprio app.
    public static func ownerPID(at point: CGPoint, in windows: [WindowSnapshot], excluding: Int32? = nil) -> Int32? {
        for w in windows where hits(w, point, excluding: excluding) { return w.ownerPID }
        return nil
    }

    /// A janela é visível, não é do app excluído e contém o ponto.
    public static func hits(_ w: WindowSnapshot, _ point: CGPoint, excluding: Int32? = nil) -> Bool {
        w.alpha > 0 && w.ownerPID != excluding && contains(w.bounds, point)
    }

    /// Mesma regra de CGRect.contains (borda de baixo/direita fora), sem depender do CoreGraphics.
    static func contains(_ r: CGRect, _ p: CGPoint) -> Bool {
        p.x >= r.origin.x && p.x < r.origin.x + r.size.width
            && p.y >= r.origin.y && p.y < r.origin.y + r.size.height
    }
}
