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

struct Posted {
    var phase: ScrollPhase; var dx: Double; var dy: Double
    var fx: Double = 0; var fy: Double = 0; var lineY: Int64 = 0
}

/// Monta o motor com relógio falso e um emissor que só grava os eventos de rolagem em `out`.
final class Rig {
    let clock = FakeClock()
    var out: [Posted] = []
    /// Eventos enviados pelo poster do callback do tap (CGEventTapPostEvent no app).
    var ahead: [Posted] = []
    /// Os testes de tempo foram escritos para a curva do Chromium (para seco em 200 ms).
    var settings: AppSettings = {
        var s = AppSettings.initial
        s.newDeviceDefaults.scroll.curve = .chromiumWindows
        return s
    }()
    var natural = false
    /// App sob o cursor que o resolvedor falso devolve, e quantas vezes ele foi chamado.
    var target: String?
    var resolves = 0
    /// App da frente que o cache falso devolve, e os gestos de voltar/avançar postados.
    var swipes: [SwipeSide] = []

    static func record(_ e: CGEvent, into list: inout [Posted]) {
        guard e.type == .scrollWheel else { return }
        let raw = e.getIntegerValueField(.scrollWheelEventScrollPhase)
        let phase: ScrollPhase = raw == Int64(CGScrollPhase.began.rawValue) ? .began
            : raw == Int64(CGScrollPhase.ended.rawValue) ? .ended : .changed
        list.append(Posted(phase: phase,
                           dx: e.getDoubleValueField(.scrollWheelEventPointDeltaAxis2),
                           dy: e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1),
                           fx: e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2),
                           fy: e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
                           lineY: e.getIntegerValueField(.scrollWheelEventDeltaAxis1)))
    }

    /// Chama o motor como o tap faz: com um poster que só vale durante o callback.
    func handleInTap(_ e: CGEvent) -> CGEvent? {
        engine.handle(e, postAhead: { [unowned self] ev in Rig.record(ev, into: &self.ahead) })
    }

    lazy var engine: ScrollEngine = {
        let emitter = ScrollEmitter(post: { [unowned self] e in Rig.record(e, into: &self.out) })
        return ScrollEngine(settings: { [unowned self] in self.settings }, deviceForEvent: { nil },
                            clock: clock, emitter: emitter, now: { [unowned self] in self.clock.time },
                            naturalScrolling: { [unowned self] in self.natural },
                            targetApp: { [unowned self] _ in self.resolves += 1; return self.target },
                            postSwipe: { [unowned self] side, _ in self.swipes.append(side) })
    }()

    var pixelsPerStep: Double { settings.newDeviceDefaults.scroll.pixelsPerStep }
    var sumY: Double { out.reduce(0) { $0 + $1.dy } }

    /// Um passo da roda para o usuário (lineDeltaY = -1), como um mouse comum envia.
    static func wheel() -> CGEvent {
        CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -1, wheel2: 0, wheel3: 0)!
    }

    static func wheel(at location: CGPoint) -> CGEvent {
        let e = wheel(); e.location = location; return e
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

    /// Curva fluida (padrão): mesma distância exata por passo, só com a cauda mais longa.
    @Test func fluidCurveDeliversSameDistance() {
        let rig = Rig()
        rig.settings.newDeviceDefaults.scroll.curve = .fluid
        #expect(rig.engine.handle(Rig.wheel()) == nil)
        rig.clock.tick(2000)
        #expect(rig.out.first?.phase == .began)
        #expect(rig.out.last?.phase == .ended)
        #expect(abs(rig.sumY - -rig.pixelsPerStep.rounded(.towardZero)) <= 1)
        #expect(!rig.clock.isRunning)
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

    @Test func disabledTapTellsOwnerToCheckPermission() {
        var checks = 0
        let tap = EventTap(handler: { $0 }, tapEnable: { _ in })
        tap.onDisabled = { checks += 1 }
        tap.handleSystemEvent(.tapDisabledByUserInput)
        tap.handleSystemEvent(.scrollWheel)
        #expect(checks == 1)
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

@Suite(.serialized) @MainActor struct ScrollEngineLineModeTests {
    private func terminalRig() -> Rig {
        let r = Rig(); r.target = "com.apple.Terminal"; return r
    }

    /// No Terminal: só linhas inteiras (14 pt cada), ponto fixo = número de linhas; 100 pt ≈ 7 linhas.
    @Test func terminalGetsWholeLineEvents() {
        let rig = terminalRig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(600)
        let moving = rig.out.filter { $0.phase != .ended }
        #expect(!moving.isEmpty)
        for p in moving {
            #expect(p.dy != 0)
            #expect(p.dy.truncatingRemainder(dividingBy: 14) == 0)
            #expect(p.fy == p.dy / 14)
            #expect(Double(p.lineY) == p.fy)
        }
        #expect(rig.sumY == -98)
        #expect(rig.out.first?.phase == .began)
        #expect(rig.out.last?.phase == .ended)
        #expect(rig.out.filter { $0.phase == .began }.count == 1)
        #expect(rig.resolves == 1)
    }

    /// Passos rápidos no mesmo gesto: o resto passa de um passo para o outro (200 pt → 14 linhas).
    @Test func remainderCarriesWithinGesture() {
        let rig = terminalRig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(40)
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(600)
        #expect(rig.sumY == -196)
        #expect(rig.resolves == 1)
    }

    /// O app alvo é resolvido uma vez por gesto: de novo só depois que o gesto fecha.
    @Test func resolvesOncePerGesture() {
        let rig = terminalRig()
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(100)
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(300)                 // ainda no tempo de gesto aberto
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(800)
        #expect(rig.resolves == 1)
        #expect(!rig.clock.isRunning)
        rig.target = "com.google.Chrome"
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(800)
        #expect(rig.resolves == 2)
    }

    /// Gesto vivo no Chrome e o cursor vai para o Terminal: o passo seguinte já sai em linhas inteiras.
    @Test func movingToAnotherAppMidGestureSwitchesMode() {
        let rig = Rig()
        rig.target = "com.google.Chrome"
        _ = rig.engine.handle(Rig.wheel(at: CGPoint(x: 100, y: 100)))
        rig.clock.tick(100)
        rig.target = "com.apple.Terminal"
        let before = rig.out.count
        _ = rig.engine.handle(Rig.wheel(at: CGPoint(x: 600, y: 100)))
        rig.clock.tick(1500)
        #expect(rig.resolves == 2)
        let after = rig.out[before...].filter { $0.phase != .ended }
        #expect(!after.isEmpty)
        for p in after where p.phase == .changed || p.phase == .began { #expect(p.fy == p.dy / 14) }
    }

    /// Cursor parado no mesmo lugar: não consulta de novo a cada passo.
    @Test func sameSpotDoesNotReResolve() {
        let rig = terminalRig()
        _ = rig.engine.handle(Rig.wheel(at: CGPoint(x: 100, y: 100)))
        rig.clock.tick(100)
        _ = rig.engine.handle(Rig.wheel(at: CGPoint(x: 110, y: 105)))
        rig.clock.tick(1500)
        #expect(rig.resolves == 1)
    }

    /// Fora do modo de linha: pixels inteiros e ponto fixo = ponto / 10.
    @Test func otherAppsKeepPixelEvents() {
        let rig = Rig(); rig.target = "com.google.Chrome"
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(600)
        for p in rig.out where p.phase != .ended { #expect(abs(p.fy - p.dy / 10) < 1e-4) }
        #expect(abs(rig.sumY + rig.pixelsPerStep) <= 1)
    }

    /// Clique no meio do gesto em modo de linha fecha o gesto antes; o próximo passo resolve o app de novo.
    @Test func clickEndsLineGestureAndNextGestureResolvesAgain() {
        let rig = terminalRig()
        _ = rig.handleInTap(Rig.wheel())
        rig.clock.tick(80)
        _ = rig.handleInTap(Rig.mouse(.leftMouseDown))
        #expect(rig.ahead.last?.phase == .ended)
        #expect(!rig.clock.isRunning)
        rig.target = nil
        _ = rig.engine.handle(Rig.wheel())
        rig.clock.tick(600)
        #expect(rig.resolves == 2)
        let last = rig.out.filter { $0.phase != .ended }.last
        #expect(last.map { abs($0.fy - $0.dy / 10) < 1e-4 } == true)   // voltou ao modo de pixel
    }

    /// No modo de linha, o eixo lateral segue em pixels (no Maestri ele move o canvas; linhas inteiras davam trancos).
    @Test func horizontalStaysInPixelsInLineMode() {
        let rig = terminalRig()
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: -1, wheel3: 0)!
        _ = rig.engine.handle(e)
        rig.clock.tick(600)
        let moving = rig.out.filter { $0.phase != .ended }
        #expect(abs(rig.out.reduce(0) { $0 + $1.dx } + rig.pixelsPerStep.rounded(.towardZero)) <= 1)
        #expect(moving.contains { abs($0.dx) < 14 })            // passos menores que uma linha
        for p in moving { #expect(abs(p.fx - p.dx / 10) < 1e-4) } // ponto fixo de pixel (ponto / 10)
    }

    // MARK: - Voltar e avançar

    static func button(_ n: Int64, down: Bool) -> CGEvent {
        let e = CGEvent(mouseEventSource: nil, mouseType: down ? .otherMouseDown : .otherMouseUp,
                        mouseCursorPosition: .zero, mouseButton: CGMouseButton(rawValue: UInt32(n))!)!
        e.setIntegerValueField(.mouseEventButtonNumber, value: n)
        return e
    }

    @Test func backInSafariBecomesSwipeAndSwallowsBothEvents() {
        let rig = Rig()
        rig.target = "com.apple.Safari"
        #expect(rig.handleInTap(Self.button(3, down: true)) == nil)
        #expect(rig.handleInTap(Self.button(3, down: false)) == nil)
        #expect(rig.swipes == [.left])
    }

    @Test func forwardInChromeKeepsTheButton() {
        let rig = Rig()
        rig.target = "com.google.Chrome"
        #expect(rig.handleInTap(Self.button(4, down: true)) != nil)
        #expect(rig.handleInTap(Self.button(4, down: false)) != nil)
        #expect(rig.swipes.isEmpty)
    }

    @Test func upAfterAppSwitchFollowsItsDown() {
        // down no Chrome (botão segue), troca para o Finder antes de soltar: o up também segue.
        let rig = Rig()
        rig.target = "com.google.Chrome"
        #expect(rig.handleInTap(Self.button(3, down: true)) != nil)
        rig.target = "com.apple.finder"
        #expect(rig.handleInTap(Self.button(3, down: false)) != nil)
    }

    @Test func backForwardOffOrPausedKeepsTheButton() {
        let rig = Rig()
        rig.target = "com.apple.Safari"
        rig.settings.newDeviceDefaults.universalBackForward = false
        #expect(rig.handleInTap(Self.button(3, down: true)) != nil)
        rig.settings.newDeviceDefaults.universalBackForward = true
        rig.settings.paused = true
        #expect(rig.handleInTap(Self.button(3, down: true)) != nil)
        #expect(rig.swipes.isEmpty)
    }

    @Test func sideButtonStillEndsOpenScrollGesture() {
        let rig = Rig()
        rig.target = "com.apple.Safari"
        _ = rig.handleInTap(Rig.wheel())
        rig.clock.tick(16)
        _ = rig.handleInTap(Self.button(3, down: true))
        #expect(rig.ahead.last?.phase == .ended)
        #expect(rig.swipes == [.left])
    }

    @Test func noAnimationDeliversTheChosenDistanceAtOnce() {
        let rig = Rig()
        rig.settings.newDeviceDefaults.scroll.animated = false
        rig.settings.newDeviceDefaults.scroll.linesPerStep = 6
        #expect(rig.engine.handle(Rig.wheel()) == nil)
        rig.clock.tick(8)
        #expect(abs(rig.sumY + rig.pixelsPerStep.rounded(.towardZero)) <= 1)
        rig.clock.tick(900)
        #expect(rig.out.last?.phase == .ended)
    }

    /// Passar o cursor para outro app no meio da cauda fecha o gesto no primeiro app.
    @Test func changingAppMidGestureEndsIt() {
        let rig = Rig()
        rig.target = "com.apple.Safari"
        _ = rig.engine.handle(Rig.wheel(at: CGPoint(x: 10, y: 10)))
        rig.clock.tick(60)
        rig.target = "com.google.Chrome"
        _ = rig.engine.handle(Rig.wheel(at: CGPoint(x: 500, y: 10)))
        #expect(rig.out.last?.phase == .ended)
        rig.clock.tick(900)
        #expect(rig.out.filter { $0.phase == .began }.count == 2)
    }

    /// `up` perdido com o tap parado: o próximo aperto, em outro app, não perde o `up`.
    @Test func lostUpDoesNotEatTheNextOne() {
        let rig = Rig()
        func side(_ t: CGEventType) -> CGEvent {
            let e = Rig.mouse(t); e.setIntegerValueField(.mouseEventButtonNumber, value: 3); return e
        }
        rig.target = "com.apple.Safari"
        #expect(rig.engine.handle(side(.otherMouseDown)) == nil)
        rig.target = "com.google.Chrome"
        #expect(rig.engine.handle(side(.otherMouseDown)) != nil)
        #expect(rig.engine.handle(side(.otherMouseUp)) != nil)
    }

    /// Passos menores que uma linha, um por gesto, somam no Terminal em vez de se perder.
    @Test func slowShortStepsAddUpInTerminal() {
        let rig = Rig()
        rig.target = "com.apple.Terminal"
        rig.settings.newDeviceDefaults.scroll.linesPerStep = 0.5
        for _ in 0..<5 { _ = rig.engine.handle(Rig.wheel()); rig.clock.tick(1500) }
        #expect(rig.sumY < -60)
    }
}
