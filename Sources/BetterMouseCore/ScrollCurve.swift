import Foundation

/// Curva de progresso de um trecho de rolagem. `t` e o resultado ficam em 0…1.
public protocol ScrollCurve: Sendable {
    func progress(at t: Double) -> Double
    /// Multiplicador da duração configurada para um trecho de `distance` pixels.
    func durationFactor(forDistance distance: Double) -> Double
}

public extension ScrollCurve {
    func durationFactor(forDistance distance: Double) -> Double { 1 }
}

public struct LinearCurve: ScrollCurve {
    public init() {}
    public func progress(at t: Double) -> Double { min(max(t, 0), 1) }
}

/// Roda do mouse no Chromium (Windows): ease-in-out cubic-bezier(0.42, 0, 0.58, 1)
/// e duração "inverse delta". Ver docs/curva-chromium.md.
public struct ChromiumWindowsCurve: ScrollCurve {
    static let x1 = 0.42, y1 = 0.0, x2 = 0.58, y2 = 1.0
    // Duração em frames de 1/60 s: 12 até 120 px, cai linear até 6 em 480 px.
    static let rampStartPx = 120.0, rampEndPx = 480.0
    static let minFrames = 6.0, maxFrames = 12.0

    public init() {}

    public func progress(at t: Double) -> Double {
        if t <= 0 { return 0 }
        if t >= 1 { return 1 }
        // Resolve x(s) = t por bissecção, depois devolve y(s).
        var lo = 0.0, hi = 1.0
        for _ in 0..<50 {
            let mid = (lo + hi) / 2
            if Self.bezier(mid, Self.x1, Self.x2) < t { lo = mid } else { hi = mid }
        }
        return Self.bezier((lo + hi) / 2, Self.y1, Self.y2)
    }

    public func durationFactor(forDistance distance: Double) -> Double {
        let d = abs(distance)
        let slope = (Self.minFrames - Self.maxFrames) / (Self.rampEndPx - Self.rampStartPx)
        let offset = Self.maxFrames - Self.rampStartPx * slope
        let frames = min(max(offset + d * slope, Self.minFrames), Self.maxFrames)
        return frames / Self.maxFrames
    }

    private static func bezier(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - s
        return 3 * u * u * s * p1 + 3 * u * s * s * p2 + s * s * s
    }
}
