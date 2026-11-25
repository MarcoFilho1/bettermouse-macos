import Foundation

/// Curva de progresso de um trecho de rolagem. `t` e o resultado ficam em 0…1.
public protocol ScrollCurve: Sendable {
    func progress(at t: Double) -> Double
    /// Multiplicador da duração configurada para um trecho de `distance` pixels.
    func durationFactor(forDistance distance: Double) -> Double
    /// Derivada do progresso em `t` (unidades de progresso por unidade de `t`).
    func slope(at t: Double) -> Double
    /// Curva para o próximo trecho, que começa com a inclinação `initialSlope`.
    /// Curvas que não preservam velocidade devolvem a si mesmas.
    func retargeted(initialSlope: Double) -> any ScrollCurve
    /// Se `true`, o animador preserva a velocidade ao receber um passo no meio da animação.
    var preservesVelocity: Bool { get }
}

public extension ScrollCurve {
    func durationFactor(forDistance distance: Double) -> Double { 1 }
    func slope(at t: Double) -> Double {
        let h = 1e-4
        return (progress(at: min(t + h, 1)) - progress(at: max(t - h, 0))) / (min(t + h, 1) - max(t - h, 0))
    }
    func retargeted(initialSlope: Double) -> any ScrollCurve { self }
    var preservesVelocity: Bool { false }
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

    private let controlY1: Double

    public init() { controlY1 = Self.y1 }

    /// Port de `EaseInOutWithInitialSlope`: o primeiro ponto vira (x1, x1 * slope), slope em ±1000.
    private init(initialSlope: Double) {
        controlY1 = Self.x1 * min(max(initialSlope, -1000), 1000)
    }

    public var preservesVelocity: Bool { true }

    public func retargeted(initialSlope: Double) -> any ScrollCurve {
        ChromiumWindowsCurve(initialSlope: initialSlope)
    }

    private func solve(_ t: Double) -> Double {
        // Resolve x(s) = t por bissecção.
        var lo = 0.0, hi = 1.0
        for _ in 0..<50 {
            let mid = (lo + hi) / 2
            if Self.bezier(mid, Self.x1, Self.x2) < t { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }

    public func progress(at t: Double) -> Double {
        if t <= 0 { return 0 }
        if t >= 1 { return 1 }
        return Self.bezier(solve(t), controlY1, Self.y2)
    }

    public func slope(at t: Double) -> Double {
        let s = solve(min(max(t, 0), 1))
        let dx = Self.derivative(s, Self.x1, Self.x2)
        guard abs(dx) > 1e-9 else { return 0 }
        return Self.derivative(s, controlY1, Self.y2) / dx
    }

    public func durationFactor(forDistance distance: Double) -> Double {
        let d = abs(distance)
        let slope = (Self.minFrames - Self.maxFrames) / (Self.rampEndPx - Self.rampStartPx)
        let offset = Self.maxFrames - Self.rampStartPx * slope
        let frames = min(max(offset + d * slope, Self.minFrames), Self.maxFrames)
        return frames / Self.maxFrames
    }

    private static func derivative(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - s
        return 3 * u * u * p1 + 6 * u * s * (p2 - p1) + 3 * s * s * (1 - p2)
    }

    private static func bezier(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - s
        return 3 * u * u * s * p1 + 3 * u * s * s * p2 + s * s * s
    }
}
