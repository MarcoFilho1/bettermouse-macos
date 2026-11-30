import Foundation

/// Interface comum aos animadores de rolagem. Sem relógio próprio: o chamador passa o tempo (ms).
public protocol StepAnimator {
    var isActive: Bool { get }
    mutating func addStep(pixels: Double, at timeMs: Double)
    /// Delta desde o último quadro; o último quadro fecha exatamente no destino.
    mutating func frame(at timeMs: Double) -> Double
    mutating func stop()
}

extension ScrollAnimator: StepAnimator {}

/// "Sem animação": o passo inteiro sai no próximo quadro.
public struct InstantAnimator: StepAnimator {
    private var pending = 0.0
    public init() {}
    public var isActive: Bool { pending != 0 }
    public mutating func addStep(pixels: Double, at timeMs: Double) { pending += pixels }
    public mutating func frame(at timeMs: Double) -> Double { defer { pending = 0 }; return pending }
    public mutating func stop() { pending = 0 }
}

/// Rolagem "fluida": dois filtros exponenciais em série seguem o destino.
/// O primeiro (`attackMs`, curto) dá a subida rápida; o segundo (`tailMs`) dá a cauda longa,
/// parecida com a inércia do LinearMouse. A distância total é exata: a posição converge para o destino.
/// A velocidade não salta quando chega outro passo, por isso segurar a tecla não dá trancos.
public struct FluidAnimator: StepAnimator {
    public let attackMs: Double
    public let tailMs: Double
    private var target = 0.0
    private var mid = 0.0
    private var position = 0.0
    private var delivered = 0.0
    private var lastT = 0.0
    public private(set) var isActive = false

    private static let maxSubstepMs = 4.0
    private static let settleEpsilon = 0.2   // px: abaixo disso o último quadro fecha no destino

    public init(attackMs: Double = 30, tailMs: Double = 130) {
        self.attackMs = max(attackMs, 1)
        self.tailMs = max(tailMs, 1)
    }

    public mutating func addStep(pixels: Double, at timeMs: Double) {
        guard pixels != 0 else { return }
        if !isActive {
            target = 0; mid = 0; position = 0; delivered = 0
            lastT = timeMs
            isActive = true
        } else {
            integrate(to: timeMs)
        }
        let remaining = target - position
        if remaining != 0, (remaining > 0) != (pixels > 0) {
            // Direção contrária: freia na hora (descarta o resto) e parte da posição atual.
            target = position
            mid = position
        }
        target += pixels
    }

    public mutating func frame(at timeMs: Double) -> Double {
        guard isActive else { return 0 }
        integrate(to: timeMs)
        if abs(target - position) < Self.settleEpsilon && abs(target - mid) < Self.settleEpsilon {
            position = target
            isActive = false
        }
        let delta = position - delivered
        delivered = position
        return delta
    }

    public mutating func stop() {
        isActive = false
        target = 0; mid = 0; position = 0; delivered = 0
    }

    private mutating func integrate(to timeMs: Double) {
        var remainingMs = timeMs - lastT
        guard remainingMs > 0 else { return }
        lastT = timeMs
        while remainingMs > 0 {
            let dt = min(remainingMs, Self.maxSubstepMs)
            remainingMs -= dt
            mid += (target - mid) * (1 - exp(-dt / attackMs))
            position += (mid - position) * (1 - exp(-dt / tailMs))
        }
    }
}

public extension ScrollSettings {
    /// Animador da curva escolhida (o motor e a prévia da janela usam o mesmo).
    func makeAnimator() -> any StepAnimator {
        guard animated else { return InstantAnimator() }
        switch curve {
        case .fluid: return FluidAnimator(attackMs: fluidAttackMs, tailMs: fluidTailMs)
        case .linear: return ScrollAnimator(curve: LinearCurve(), durationMs: durationMs)
        case .chromiumWindows: return ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: durationMs)
        }
    }

    /// Posição (px, acumulada) a cada `stepMs` para passos dados nos tempos `stepTimes` (ms).
    /// Sem animação, cada passo pula na hora. Usado pela prévia da janela.
    func trajectory(stepTimes: [Double], durationMs total: Double, stepMs: Double = 4) -> [Double] {
        var a = makeAnimator()
        var out: [Double] = []
        var pos = 0.0, t = 0.0, next = 0
        while t <= total {
            while next < stepTimes.count, stepTimes[next] <= t {
                a.addStep(pixels: pixelsPerStep, at: stepTimes[next])
                next += 1
            }
            pos += a.frame(at: t)
            out.append(pos)
            t += stepMs
        }
        return out
    }
}
