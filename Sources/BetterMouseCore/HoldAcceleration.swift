import Foundation

/// Aceleração suave para quem segura a tecla de rolagem (ou gira sem parar).
/// Passos na mesma direção com intervalo menor que `continueMs` contam como "segurando".
/// O ganho sobe em linha reta de 1 até `maxGain` em `rampMs` e para aí (sem crescer sem fim).
/// Uma pausa, ou a troca de direção, volta o ganho para 1.
public struct HoldAcceleration: Sendable {
    public var maxGain: Double
    public var rampMs: Double
    public var continueMs: Double

    private var holdStart: Double?
    private var lastAt = -Double.infinity
    private var lastSign: Double = 0

    public init(maxGain: Double = 2, rampMs: Double = 1500, continueMs: Double = 150) {
        self.maxGain = maxGain; self.rampMs = rampMs; self.continueMs = continueMs
    }

    /// Ganho para um passo no tempo `t` (ms) com sinal `sign` (+1 ou -1).
    public mutating func gain(at t: Double, sign: Double) -> Double {
        let continuing = sign == lastSign && t - lastAt < continueMs
        if !continuing || holdStart == nil { holdStart = t }
        lastAt = t; lastSign = sign
        guard maxGain > 1, rampMs > 0, let start = holdStart else { return 1 }
        let p = min(1, max(0, (t - start) / rampMs))
        return 1 + (maxGain - 1) * p
    }

    public mutating func reset() { holdStart = nil; lastAt = -Double.infinity; lastSign = 0 }
}
