// Adapted from LinearMouse (MIT, (c) 2021-2024 LinearMouse). Full license: THIRD_PARTY_NOTICES.md
import CoreGraphics
import BetterMouseCore

/// Cria e envia eventos de rolagem contínua em pixels com fases, mais os eventos de gesto que um trackpad envia.
/// Não muda sinais: os deltas já chegam na convenção de pixel do CGEvent.
public struct ScrollEmitter {
    /// Pontos por unidade do campo de ponto fixo. Aparelho real: ponto fixo ≈ ponto / 10
    /// (medido: pt 11 → fx 1,06; pt 44 → fx 4,3). O Terminal rola max(1, |ponto fixo|) linhas por evento.
    static let pointsPerFixedUnit = 10.0

    private final class State {
        var seriesActive = false
        var remX = 0.0
        var remY = 0.0
    }

    private let post: (CGEvent) -> Void
    private let state = State()

    public init(post: @escaping (CGEvent) -> Void) { self.post = post }

    /// Passo inteiro de pixels: soma o resto anterior e guarda o novo resto, para a soma bater com a distância real.
    private func whole(_ value: Double, remainder: inout Double) -> Double {
        let total = value + remainder
        let w = total.rounded(.towardZero)
        remainder = total - w
        return w
    }

    /// Campo inteiro de linha a partir do ponto fixo: sinal mantido e no mínimo 1 quando há movimento
    /// (mesma regra do LinearMouse: `signum * max(1, |pt| / 10)`). Assim nenhum evento com movimento
    /// chega com linha 0 a um app que só lê esse campo.
    static func lineField(fixed: Double) -> Int64 {
        guard fixed != 0 else { return 0 }
        let n = max(1, abs(fixed).rounded(.towardZero))
        return Int64(fixed < 0 ? -n : n)
    }

    /// `linePoints` = modo de linha: os deltas já chegam em linhas inteiras (linhas × `linePoints`).
    /// O ponto fixo vira o número de linhas e não há arredondamento de pixel.
    /// Sem ele: pixels inteiros (com resto guardado) e ponto fixo = ponto / 10, como um aparelho real.
    public func makeScrollEvent(_ d: PhasedDelta, flags: CGEventFlags, linePoints: Double? = nil) -> CGEvent {
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0)!
        let isEnd = d.phase == .ended
        let px: Double, py: Double, fx: Double, fy: Double
        if let lp = linePoints, lp > 0 {
            // Só o eixo vertical rola por linha (terminal). O lateral segue em pixels: em apps com terminal
            // dentro de um canvas, ele move o canvas, e em linhas inteiras dava trancos de 28 pt ao segurar a tecla.
            px = isEnd ? 0 : whole(d.dx, remainder: &state.remX)
            py = isEnd ? 0 : d.dy
            fx = px / Self.pointsPerFixedUnit
            fy = (py / lp).rounded()
        } else {
            px = isEnd ? 0 : whole(d.dx, remainder: &state.remX)
            py = isEnd ? 0 : whole(d.dy, remainder: &state.remY)
            fx = px / Self.pointsPerFixedUnit
            fy = py / Self.pointsPerFixedUnit
        }
        if isEnd { state.remX = 0; state.remY = 0 }
        e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        // Ordem: linha primeiro, depois ponto e ponto fixo (os campos são acoplados no CGEvent).
        e.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Self.lineField(fixed: fy))
        e.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: Self.lineField(fixed: fx))
        e.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: py)
        e.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: px)
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fy)
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: fx)
        let phase: CGScrollPhase
        switch d.phase {
        case .began: phase = .began
        case .changed: phase = .changed
        case .ended: phase = .ended
        }
        e.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
        e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: 0)
        e.setIntegerValueField(.eventSourceUserData, value: ownEventMarker)
        e.flags = flags
        return e
    }

    /// Envia os eventos de gesto e depois a rolagem. Imita o trackpad: began → mayBegin + série iniciada.
    /// `via` troca o envio só nesta chamada (o motor passa o CGEventTapPostEvent do callback do tap).
    /// `linePoints`: ver `makeScrollEvent` (modo de linha do app alvo; nil = pixels).
    public func emit(_ d: PhasedDelta, flags: CGEventFlags, linePoints: Double? = nil,
                     via: ((CGEvent) -> Void)? = nil) {
        let post = via ?? self.post
        var d = d
        // changed sem began aberto vira began; ended sem gesto aberto é ignorado.
        if d.phase == .changed, !state.seriesActive { d.phase = .began }
        if d.phase == .ended, !state.seriesActive { return }

        let event = makeScrollEvent(d, flags: flags, linePoints: linePoints)
        let px = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let py = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)

        if d.phase == .began, !state.seriesActive {
            GestureEvents.scroll(phase: .mayBegin, dx: 0, dy: 0, flags: flags).map(post)
            GestureEvents.scrollSeries(started: true, flags: flags).map(post)
            state.seriesActive = true
        }
        let gp: CGSGesturePhase = d.phase == .began ? .began : (d.phase == .changed ? .changed : .ended)
        GestureEvents.scroll(phase: gp, dx: px, dy: py, flags: flags).map(post)
        if d.phase == .ended {
            GestureEvents.scrollSeries(started: false, flags: flags).map(post)
            state.seriesActive = false
        }
        post(event)
    }

    /// `.flipOnly`: inverte os dois eixos nos campos de linha, ponto e pixel (ponto fixo).
    public func flip(_ event: CGEvent) -> CGEvent {
        let ints: [CGEventField] = [.scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2]
        let doubles: [CGEventField] = [
            .scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2,
            .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2,
        ]
        // Os campos são acoplados no CGEvent: ler tudo antes e escrever linha primeiro, depois ponto e pixel.
        let iv = ints.map { event.getIntegerValueField($0) }
        let dv = doubles.map { event.getDoubleValueField($0) }
        for (f, v) in zip(ints, iv) { event.setIntegerValueField(f, value: -v) }
        for (f, v) in zip(doubles, dv) { event.setDoubleValueField(f, value: -v) }
        return event
    }
}
