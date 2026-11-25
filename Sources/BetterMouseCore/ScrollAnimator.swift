import Foundation

/// Anima o destino acumulado da rolagem. Sem relógio próprio: o chamador passa o tempo.
public struct ScrollAnimator {
    private let curve: any ScrollCurve
    private let durationMs: Double
    private var segmentStart = 0.0
    private var segmentDuration = 0.0
    private var from = 0.0       // posição entregue quando o trecho começou
    private var position = 0.0   // total já entregue
    private var target = 0.0
    public private(set) var isActive = false

    public init(curve: any ScrollCurve, durationMs: Double) {
        self.curve = curve
        self.durationMs = durationMs
    }

    /// Soma ao destino e reinicia a curva a partir da posição atual.
    public mutating func addStep(pixels: Double, at timeMs: Double) {
        if !isActive { position = 0; target = 0 }
        target += pixels
        from = position
        segmentStart = timeMs
        segmentDuration = durationMs * curve.durationFactor(forDistance: target - from)
        isActive = true
    }

    /// Delta desde o último frame; 0 quando parado. O último frame fecha exatamente no destino.
    public mutating func frame(at timeMs: Double) -> Double {
        guard isActive else { return 0 }
        let elapsed = timeMs - segmentStart
        let newPosition: Double
        if segmentDuration <= 0 || elapsed >= segmentDuration {
            newPosition = target
            isActive = false
        } else {
            let p = curve.progress(at: max(elapsed, 0) / segmentDuration)
            newPosition = from + (target - from) * p
        }
        let delta = newPosition - position
        position = newPosition
        return delta
    }

    /// Descarta o resto.
    public mutating func stop() {
        isActive = false
        position = 0
        target = 0
    }
}
