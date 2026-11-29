import Foundation

/// Anima o destino acumulado da rolagem. Sem relógio próprio: o chamador passa o tempo.
/// Port de `ScrollOffsetAnimationCurve::UpdateTarget` do Chromium (BSD-3; ver docs/curva-chromium.md e THIRD_PARTY_NOTICES.md).
public struct ScrollAnimator {
    private let baseCurve: any ScrollCurve
    private var curve: any ScrollCurve
    private let durationMs: Double
    private var segmentStart = 0.0
    private var segmentDuration = 0.0
    private var from = 0.0       // posição (acumulada) no início do trecho
    private var position = 0.0   // total já entregue
    private var target = 0.0
    public private(set) var isActive = false

    private static let epsilon = 0.01          // px
    private static let velocityEpsilon = 1e-5  // px/ms (0,01 px/s no Chromium)

    public init(curve: any ScrollCurve, durationMs: Double) {
        self.baseCurve = curve
        self.curve = curve
        self.durationMs = durationMs
    }

    private func value(at timeMs: Double) -> Double {
        let elapsed = timeMs - segmentStart
        if segmentDuration <= 0 || elapsed >= segmentDuration { return target }
        if elapsed <= 0 { return from }
        return from + (target - from) * curve.progress(at: elapsed / segmentDuration)
    }

    /// Soma ao destino e inicia novo trecho a partir da posição atual, mantendo a velocidade.
    public mutating func addStep(pixels: Double, at timeMs: Double) {
        guard pixels != 0 else { return }
        if !isActive {
            position = 0; target = pixels; from = 0
            curve = baseCurve
            segmentStart = timeMs
            segmentDuration = durationMs * baseCurve.durationFactor(forDistance: pixels)
            isActive = true
            return
        }
        let t = max(timeMs, segmentStart)
        let current = value(at: t)
        let newTarget = target + pixels
        let newDelta = newTarget - current

        if abs(newDelta) < Self.epsilon {
            from = newTarget; target = newTarget; segmentStart = t; segmentDuration = 0
            return
        }
        if segmentDuration <= 0 {
            from = current; target = newTarget; segmentStart = t
            segmentDuration = durationMs * baseCurve.durationFactor(forDistance: newDelta)
            return
        }

        var newDuration = durationMs * baseCurve.durationFactor(forDistance: newDelta)
        var velocity = 0.0   // px/ms do trecho atual, antes de trocar a curva
        if baseCurve.preservesVelocity {
            velocity = curve.slope(at: (t - segmentStart) / segmentDuration)
                * ((target - from) / segmentDuration)
            newDuration = min(newDuration, Self.velocityBound(newDelta, velocity))
        }
        if newDuration < Self.epsilon {
            from = current; target = newTarget; segmentStart = t; segmentDuration = 0
            return
        }
        curve = baseCurve.preservesVelocity
            ? baseCurve.retargeted(initialSlope: velocity * newDuration / newDelta)
            : baseCurve
        from = current
        target = newTarget
        segmentStart = t
        segmentDuration = newDuration
    }

    /// Port de `VelocityBasedDurationBound` (ms).
    private static func velocityBound(_ newDelta: Double, _ velocity: Double) -> Double {
        if abs(velocity) < velocityEpsilon { return .greatestFiniteMagnitude }
        let bound = newDelta / velocity * 2.5
        return bound < 0 ? .greatestFiniteMagnitude : bound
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
            newPosition = value(at: timeMs)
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
        from = 0
        curve = baseCurve
    }
}
