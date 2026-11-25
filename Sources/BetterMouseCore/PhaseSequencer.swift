import Foundation

/// Fase de um gesto de rolagem, no formato de trackpad (began → changed → ended).
public enum ScrollPhase: Equatable, Sendable { case began, changed, ended }

/// Um delta de rolagem com a fase que ele tem no gesto.
public struct PhasedDelta: Equatable, Sendable {
    public var phase: ScrollPhase
    public var dx: Double
    public var dy: Double

    public init(phase: ScrollPhase, dx: Double, dy: Double) {
        self.phase = phase
        self.dx = dx
        self.dy = dy
    }
}

/// Transforma deltas por quadro em fases de gesto. Não há momentum: o gesto acaba quando a animação acaba.
public struct PhaseSequencer: Sendable {
    private var open = false

    public init() {}

    /// `true` enquanto existe um gesto aberto (já enviou `began` e ainda não enviou `ended`).
    public var gestureOpen: Bool { open }

    /// Recebe um delta da animação e devolve os deltas com fase a enviar, nesta ordem.
    public mutating func next(dx: Double, dy: Double, animatorActive: Bool) -> [PhasedDelta] {
        var out: [PhasedDelta] = []
        let moving = dx != 0 || dy != 0

        if moving {
            let phase: ScrollPhase = open ? .changed : .began
            out.append(PhasedDelta(phase: phase, dx: dx, dy: dy))
            open = true
        }
        if !animatorActive && open {
            out.append(PhasedDelta(phase: .ended, dx: 0, dy: 0))
            open = false
        }
        return out
    }

    /// Fecha o gesto aberto antes de um clique. Sem gesto aberto, não devolve nada.
    public mutating func interrupt() -> [PhasedDelta] {
        guard open else { return [] }
        open = false
        return [PhasedDelta(phase: .ended, dx: 0, dy: 0)]
    }
}
