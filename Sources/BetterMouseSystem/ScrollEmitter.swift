// MIT License — adapted from LinearMouse (c) 2021-2026 LinearMouse
import CoreGraphics
import BetterMouseCore

/// Cria e envia eventos de rolagem contínua em pixels com fases, mais os eventos de gesto que um trackpad envia.
/// Não muda sinais: os deltas já chegam na convenção de pixel do CGEvent.
public struct ScrollEmitter {
    /// Linha = 10 pixels (valor usado pelo LinearMouse para o campo de linha).
    static let pixelsPerLine = 10.0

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

    public func makeScrollEvent(_ d: PhasedDelta, flags: CGEventFlags) -> CGEvent {
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: 0, wheel3: 0)!
        let isEnd = d.phase == .ended
        let px = isEnd ? 0 : whole(d.dx, remainder: &state.remX)
        let py = isEnd ? 0 : whole(d.dy, remainder: &state.remY)
        if isEnd { state.remX = 0; state.remY = 0 }
        e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        e.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64((py / Self.pixelsPerLine).rounded(.towardZero)))
        e.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: Int64((px / Self.pixelsPerLine).rounded(.towardZero)))
        e.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: py)
        e.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: px)
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: py)
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: px)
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
    public func emit(_ d: PhasedDelta, flags: CGEventFlags, via: ((CGEvent) -> Void)? = nil) {
        let post = via ?? self.post
        var d = d
        // changed sem began aberto vira began; ended sem gesto aberto é ignorado.
        if d.phase == .changed, !state.seriesActive { d.phase = .began }
        if d.phase == .ended, !state.seriesActive { return }

        let event = makeScrollEvent(d, flags: flags)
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
