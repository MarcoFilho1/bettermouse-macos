import CoreGraphics
import Testing
import BetterMouseCore
@testable import BetterMouseSystem

/// Relógio falso: o teste avança o tempo à mão e entrega um quadro a cada 8 ms enquanto ele está ligado.
final class FakeClock: FrameClockProtocol {
    var onFrame: ((Double) -> Void)?
    private(set) var isRunning = false
    var time = 1000.0

    func start() { isRunning = true }
    func stop() { isRunning = false }

    func tick(_ ms: Double) {
        let end = time + ms
        while time < end {
            time = min(time + 8, end)
            if isRunning { onFrame?(time) }
        }
    }
}

struct Posted { var phase: ScrollPhase; var dx: Double; var dy: Double }

/// Monta o motor com relógio falso e um emissor que só grava os eventos de rolagem em `out`.
final class Rig {
    let clock = FakeClock()
    var out: [Posted] = []
    /// Eventos enviados pelo poster do callback do tap (CGEventTapPostEvent no app).
    var ahead: [Posted] = []
    var settings = AppSettings.initial
    var natural = false

    static func record(_ e: CGEvent, into list: inout [Posted]) {
        guard e.type == .scrollWheel else { return }
        let raw = e.getIntegerValueField(.scrollWheelEventScrollPhase)
        let phase: ScrollPhase = raw == Int64(CGScrollPhase.began.rawValue) ? .began
            : raw == Int64(CGScrollPhase.ended.rawValue) ? .ended : .changed
        list.append(Posted(phase: phase,
                           dx: e.getDoubleValueField(.scrollWheelEventPointDeltaAxis2),
                           dy: e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)))
    }

    /// Chama o motor como o tap faz: com um poster que só vale durante o callback.
    func handleInTap(_ e: CGEvent) -> CGEvent? {
        engine.handle(e, postAhead: { [unowned self] ev in Rig.record(ev, into: &self.ahead) })
    }

    lazy var engine: ScrollEngine = {
        let emitter = ScrollEmitter(post: { [unowned self] e in Rig.record(e, into: &self.out) })
        return ScrollEngine(settings: { [unowned self] in self.settings }, deviceForEvent: { nil },
                            clock: clock, emitter: emitter, now: { [unowned self] in self.clock.time },
                            naturalScrolling: { [unowned self] in self.natural })
    }()

    var pixelsPerStep: Double { settings.newDeviceDefaults.scroll.pixelsPerStep }
    var sumY: Double { out.reduce(0) { $0 + $1.dy } }

    /// Um passo da roda para o usuário (lineDeltaY = -1), como um mouse comum envia.
    static func wheel() -> CGEvent {
        CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -1, wheel2: 0, wheel3: 0)!
    }

    static func mouse(_ type: CGEventType) -> CGEvent {
        let button: CGMouseButton = type == .rightMouseDown ? .right : (type == .leftMouseDown ? .left : .center)
        return CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: button)!
    }
}

// Na thread principal e em série: o motor lê NSEvent(cgEvent:), que não é seguro entre threads (no app ele roda só na main).
@Suite(.serialized) @MainActor struct ScrollEngineTests {
    @Test func wheelStepIsSwallowedAndAnimated() {
        let rig = Rig()
        #expect(rig.engine.handle(Rig.wheel()) == nil)
        #expect(rig.clock.isRunning)
        rig.clock.tick(600)   // animação + gesto aberto (gestureHoldMs)
        #expect(rig.out.first?.phase == .began)
        #expect(rig.out.last?.phase == .ended)
        #expect(rig.out.filter { $0.phase == .began }.count == 1)
        // Roda para o usuário, direção Windows → a vista desce → delta negativo no CGEvent.
        #expect(abs(rig.sumY - -rig.pixelsPerStep.rounded(.towardZero)) <= 1)
    }

    @Test func clickMidAnimationEndsGestureFirst() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(40)
        let before = rig.out.count
        let r = rig.engine.handle(Rig.mouse(.leftMouseDown))
        #expect(r != nil)
        #expect(rig.out.count == before + 1)
        #expect(rig.out.last?.phase == .ended)
        #expect(!rig.clock.isRunning)
        rig.clock.tick(300)
        #expect(rig.out.count == before + 1)   // nada depois do clique
    }

    @Test func otherAndRightMouseDownAlsoEndGesture() {
        for type in [CGEventType.rightMouseDown, .otherMouseDown] {
            let rig = Rig()
            _ = rig.engine.handle(Rig.wheel())
            rig.clock.tick(40)
            #expect(rig.engine.handle(Rig.mouse(type)) != nil)
            #expect(rig.out.last?.phase == .ended)
            #expect(!rig.clock.isRunning)
        }
    }

    @Test func clickWithoutGestureDoesNothingExtra() {
        let rig = Rig()
        #expect(rig.engine.handle(Rig.mouse(.leftMouseDown)) != nil)
        #expect(rig.out.isEmpty)
        #expect(!rig.clock.isRunning)
    }

    @Test func scrollDuringDragStillWorks() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.mouse(.leftMouseDown))
        #expect(rig.engine.handle(Rig.wheel()) == nil)
        rig.clock.tick(600)
        #expect(rig.out.first?.phase == .began)
        #expect(rig.out.last?.phase == .ended)
        #expect(abs(rig.sumY - -rig.pixelsPerStep.rounded(.towardZero)) <= 1)
    }

    @Test func fastNotchesSumInOneGesture() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(40)
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(500)
        #expect(rig.out.filter { $0.phase == .began }.count == 1)
        #expect(abs(rig.sumY - -2 * rig.pixelsPerStep) <= 1)
    }

    @Test func stopEndsOpenGesture() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(40)
        rig.engine.stop()
        #expect(rig.out.last?.phase == .ended)
        #expect(!rig.clock.isRunning)
    }

    @Test func clockStopsWhenIdle() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(600)
        #expect(!rig.clock.isRunning)
    }

    @Test func pausedPassesWheelThrough() {
        let rig = Rig()
        rig.settings.paused = true
        let e = Rig.wheel()
        #expect(rig.engine.handle(e) === e)
        #expect(!rig.clock.isRunning)
    }

    @Test func ownEventsPassThrough() {
        let rig = Rig()
        let e = ScrollEmitter(post: { _ in }).makeScrollEvent(.init(phase: .began, dx: 0, dy: 5), flags: [])
        #expect(rig.engine.handle(e) === e)
    }

    @Test func clickBeforeFirstFrameCancelsAnimation() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.wheel())
        #expect(rig.engine.handle(Rig.mouse(.leftMouseDown)) != nil)
        #expect(!rig.clock.isRunning)
        rig.clock.tick(300)
        #expect(rig.out.isEmpty)
        #expect(!rig.clock.isRunning)
    }

    @Test func clickRuleUsesCallbackPoster() {
        let rig = Rig()
        _ = rig.handleInTap(Rig.wheel())
        rig.clock.tick(40)
        let before = rig.out.count
        let r = rig.handleInTap(Rig.mouse(.leftMouseDown))
        #expect(r != nil)
        #expect(rig.ahead.last?.phase == .ended)   // ended foi pelo poster do callback
        #expect(rig.out.count == before)           // e não pelo post normal
    }

    @Test func framesUseNormalPost() {
        let rig = Rig()
        _ = rig.handleInTap(Rig.wheel())
        rig.clock.tick(600)
        #expect(rig.ahead.isEmpty)
        #expect(rig.out.last?.phase == .ended)
    }

    /// Com a rolagem natural ligada, o macOS entrega o passo para o usuário com sinal positivo.
    /// O modo Windows tem de descer a página (pixels negativos), como no caso do Marco.
    @Test func naturalScrollingOnStillScrollsDownInWindowsMode() {
        let r = Rig(); r.natural = true
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0)!
        #expect(r.engine.handle(e) == nil)
        r.clock.tick(400)
        #expect(abs(r.sumY + r.pixelsPerStep) < 0.5)
    }

    /// Passos separados por uma pausa curta seguem no mesmo gesto: um só `began`, um só `ended`.
    @Test func stepsWithinHoldShareOneGesture() {
        let rig = Rig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(300)                       // animação acabou, gesto ainda aberto
        #expect(rig.out.last?.phase != .ended)
        #expect(rig.engine.handle(Rig.wheel()) == nil)
        rig.clock.tick(600)
        #expect(rig.out.filter { $0.phase == .began }.count == 1)
        #expect(rig.out.filter { $0.phase == .ended }.count == 1)
        #expect(rig.out.last?.phase == .ended)
        #expect(!rig.clock.isRunning)
    }

    /// Clique durante o gesto aberto (animação já parada) fecha o gesto antes do clique.
    @Test func clickDuringHoldEndsGestureFirst() {
        let rig = Rig()
        _ = rig.handleInTap(Rig.wheel())
        rig.clock.tick(300)
        #expect(rig.out.last?.phase != .ended)
        _ = rig.handleInTap(Rig.mouse(.leftMouseDown))
        #expect(rig.ahead.last?.phase == .ended)
        #expect(!rig.clock.isRunning)
    }

    @Test func reenablesTapAfterTimeout() {
        var calls: [Bool] = []
        let tap = EventTap(handler: { $0 }, tapEnable: { calls.append($0) })
        tap.handleSystemEvent(.tapDisabledByTimeout)
        #expect(calls == [true])
        tap.handleSystemEvent(.tapDisabledByUserInput)
        #expect(calls == [true, true])
        tap.handleSystemEvent(.scrollWheel)
        #expect(calls == [true, true])
    }
}

@Suite(.serialized) @MainActor struct ScrollEngineHorizontalTests {
    /// Passo horizontal (eixo 2) é engolido e animado no eixo X; direção Windows: -1 = para a direita.
    @Test func horizontalLineEventIsAnimated() {
        let rig = Rig()
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: -1, wheel3: 0)!
        #expect(rig.engine.handle(e) == nil)
        rig.clock.tick(600)
        let sumX = rig.out.reduce(0) { $0 + $1.dx }
        #expect(abs(sumX + rig.pixelsPerStep) <= 1)
        #expect(rig.sumY == 0)
        #expect(rig.out.first?.phase == .began)
        #expect(rig.out.last?.phase == .ended)
    }

    /// `.flipOnly` (com Command) inverte o eixo horizontal também.
    @Test func horizontalFlipOnlyFlipsAxis2() {
        let rig = Rig(); rig.natural = true
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 1, wheel3: 0)!
        e.flags = .maskCommand
        let r = rig.engine.handle(e)
        #expect(r === e)
        #expect(r?.getIntegerValueField(.scrollWheelEventDeltaAxis2) == -1)
        #expect(!rig.clock.isRunning)
    }
}
