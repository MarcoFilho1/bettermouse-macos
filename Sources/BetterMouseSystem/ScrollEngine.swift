import AppKit
import QuartzCore
import BetterMouseCore

/// Motor de rolagem: classifica cada evento do tap, anima os passos da roda e aplica a regra do clique.
/// Tudo roda na thread principal (o tap e o relógio estão no run loop principal).
public final class ScrollEngine {
    private let settings: () -> AppSettings
    private let deviceForEvent: () -> DeviceKey?
    private let clock: FrameClockProtocol
    private let emitter: ScrollEmitter
    private let now: () -> Double

    private var vertical: any StepAnimator
    private var horizontal: any StepAnimator
    private var animatorConfig: AnimatorConfig
    private var sequencer = PhaseSequencer()
    private var flags: CGEventFlags = []
    private var lastMoveAt = -Double.infinity
    private var holdMs: Double = 0
    private var holdAccelY = HoldAcceleration()
    private var holdAccelX = HoldAcceleration()
    private let naturalScrolling: () -> Bool
    /// Bundle id do app sob o cursor do evento. Chamado só no primeiro passo de cada gesto.
    private let targetApp: (CGEvent) -> String?
    /// Modo de linha do gesto atual (pontos por linha) ou nil. Decidido no início do gesto.
    private var linePoints: Double?
    private var lineY = LineQuantizer(pointsPerLine: 14)
    /// Onde o cursor estava na última consulta do app alvo.
    private var resolvedAt = CGPoint(x: CGFloat.infinity, y: CGFloat.infinity)
    /// App alvo do gesto atual (bundle id).
    private var gestureApp: String?
    /// App e pontos por linha do resto guardado em `lineY`.
    private var lineApp: String?
    /// Posta o gesto de voltar/avançar. O segundo argumento é o poster do callback do tap, quando existe.
    private let postSwipe: (SwipeSide, ((CGEvent) -> Void)?) -> Void
    /// Botões laterais cujo `down` virou gesto: o `up` deles também some.
    private var swallowedButtons = Set<Int64>()

    public convenience init(settings: @escaping () -> AppSettings, deviceForEvent: @escaping () -> DeviceKey?,
                            clock: FrameClockProtocol, emitter: ScrollEmitter) {
        let natural = NaturalScrolling()
        self.init(settings: settings, deviceForEvent: deviceForEvent, clock: clock, emitter: emitter,
                  now: { CACurrentMediaTime() * 1000 }, naturalScrolling: { natural.isOn },
                  targetApp: { TargetApp.bundleID(at: $0.location) },
                  postSwipe: { side, ahead in
                      NavigationSwipe.post(side) { e in
                          if let ahead { ahead(e) } else { e.post(tap: .cgSessionEventTap) }
                      }
                  })
    }

    /// `now` dá o tempo em ms na mesma base dos quadros do relógio (os testes passam o tempo do relógio falso).
    init(settings: @escaping () -> AppSettings, deviceForEvent: @escaping () -> DeviceKey?,
         clock: FrameClockProtocol, emitter: ScrollEmitter, now: @escaping () -> Double,
         naturalScrolling: @escaping () -> Bool = { false },
         targetApp: @escaping (CGEvent) -> String? = { _ in nil },
         postSwipe: @escaping (SwipeSide, ((CGEvent) -> Void)?) -> Void = { _, _ in }) {
        self.naturalScrolling = naturalScrolling
        self.postSwipe = postSwipe
        self.targetApp = targetApp
        self.settings = settings
        self.deviceForEvent = deviceForEvent
        self.clock = clock
        self.emitter = emitter
        self.now = now
        let s = settings().newDeviceDefaults.scroll
        animatorConfig = AnimatorConfig(s)
        vertical = Self.makeAnimator(s)
        horizontal = Self.makeAnimator(s)
        clock.onFrame = { [weak self] t in self?.frame(at: t) }
    }

    private struct AnimatorConfig: Equatable {
        let animated: Bool, curve: CurveKind, durationMs: Double, attackMs: Double, tailMs: Double
        init(_ s: ScrollSettings) {
            animated = s.animated; curve = s.curve; durationMs = s.durationMs; attackMs = s.fluidAttackMs; tailMs = s.fluidTailMs
        }
    }

    private static func makeAnimator(_ s: ScrollSettings) -> any StepAnimator { s.makeAnimator() }

    private var animating: Bool { vertical.isActive || horizontal.isActive }

    /// nil = evento engolido. Os outros casos devolvem o evento (o mesmo objeto, às vezes com a direção trocada).
    public func handle(_ event: CGEvent) -> CGEvent? {
        handle(event, postAhead: nil)
    }

    /// Versão chamada pelo tap. `postAhead` envia um evento logo depois do tap e antes do evento devolvido
    /// (CGEventTapPostEvent); só vale durante o callback. Os eventos emitidos aqui saem por ele.
    public func handle(_ event: CGEvent, postAhead: ((CGEvent) -> Void)?) -> CGEvent? {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            // Regra do clique: com gesto aberto ou animação viva, para tudo e fecha o gesto antes de o clique seguir.
            // Sem gesto aberto, interrupt() não emite nada; só os animadores e o relógio param.
            if sequencer.gestureOpen || animating { endGesture(via: postAhead) }
            if event.type == .otherMouseDown { return backForward(event, isDown: true, postAhead: postAhead) }
            return event
        case .otherMouseUp:
            return backForward(event, isDown: false, postAhead: postAhead)
        case .scrollWheel:
            return handleScroll(event)
        default:
            return event
        }
    }

    /// Botões laterais: nos apps que só entendem o gesto do trackpad, o botão vira o gesto de deslizar.
    private func backForward(_ event: CGEvent, isDown: Bool, postAhead: ((CGEvent) -> Void)?) -> CGEvent? {
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        if !isDown {
            return swallowedButtons.remove(button) != nil ? nil : event
        }
        swallowedButtons.remove(button)   // um `up` perdido não pode engolir o `up` deste aperto
        guard button == 3 || button == 4 else { return event }
        let app = settings()
        let device = deviceForEvent().map { app.settings(for: $0) } ?? app.newDeviceDefaults
        let action = BackForward.decide(button: Int(button), isDown: true, targetBundleID: targetApp(event),
                                        enabled: device.universalBackForward && !app.paused)
        switch action {
        case .swipe(let side):
            swallowedButtons.insert(button)
            postSwipe(side, postAhead)
            return nil
        case .swallow:
            swallowedButtons.insert(button)
            return nil
        case .passThrough:
            return event
        }
    }

    /// Fecha o gesto aberto (envia `ended`) e para o relógio. Chamar ao sair ou ao pausar.
    public func stop() {
        endGesture(via: nil)
    }

    private func endGesture(via post: ((CGEvent) -> Void)?) {
        vertical.stop()
        horizontal.stop()
        for d in sequencer.interrupt() { emitter.emit(d, flags: flags, linePoints: linePoints, via: post) }
        lastMoveAt = -Double.infinity
        clock.stop()
        linePoints = nil
    }

    private func handleScroll(_ event: CGEvent) -> CGEvent? {
        let app = settings()
        let device = deviceForEvent().map { app.settings(for: $0) } ?? app.newDeviceDefaults
        let s = device.scroll
        let action = ScrollClassifier.classify(Self.input(from: event, naturalScrolling: naturalScrolling()), settings: s, paused: app.paused)
        switch action {
        case .passThrough:
            return event
        case .flipOnly:
            return emitter.flip(event)
        case .smooth(let steps, let axis):
            startStep(event, s)
            addStep(steps, axis: axis, s)
        case .diagonal(let v, let h):
            startStep(event, s)
            addStep(v, axis: .vertical, s)
            addStep(h, axis: .horizontal, s)
        }
        if !clock.isRunning { clock.start() }
        return nil
    }

    /// Preparação comum a cada passo: animadores, flags e (em gesto novo) o modo de linha do app alvo.
    private func startStep(_ event: CGEvent, _ s: ScrollSettings) {
        if !animating && animatorConfig != AnimatorConfig(s) {
            animatorConfig = AnimatorConfig(s)
            vertical = Self.makeAnimator(s)
            horizontal = Self.makeAnimator(s)
        }
        flags = event.flags
        holdMs = s.gestureHoldMs
        // Relógio parado = gesto novo: decide aqui se o app alvo usa o modo de linha.
        // Com o gesto ainda vivo (cauda + tempo de juntar passos, ~1 s), o cursor pode ter ido para outro app:
        // se ele andou, consulta de novo; se o app mudou, fecha o gesto e começa outro com o modo certo.
        // Sem isso, rolar no Chrome e logo depois no Terminal deixava o Terminal em pixels (forte demais).
        let location = event.location
        if !clock.isRunning {
            setTarget(targetApp(event), s, at: location)
        } else if hypot(location.x - resolvedAt.x, location.y - resolvedAt.y) > Self.reResolveDistance {
            let id = targetApp(event)
            resolvedAt = location
            if id != gestureApp {
                endGesture(via: nil)
                setTarget(id, s, at: location)
            }
        }
    }

    private static let reResolveDistance: CGFloat = 24

    private func setTarget(_ id: String?, _ s: ScrollSettings, at location: CGPoint) {
        gestureApp = id
        linePoints = s.lineModePoints(forBundleID: id)
        resolvedAt = location
        // No mesmo app o resto de linha fica para o próximo gesto: passos curtos e lentos também somam linhas.
        if let lp = linePoints, lineApp != id || lineY.pointsPerLine != lp {
            lineY.reset(pointsPerLine: lp)
            lineApp = id
        }
    }

    /// Convenção de pixel do CGEvent: valor positivo move a vista para cima / para a esquerda.
    /// Cada eixo tem a sua aceleração de "segurar", para a diagonal não zerar o ganho do outro eixo.
    private func addStep(_ steps: Double, axis: ScrollAction.Axis, _ s: ScrollSettings) {
        let t = now()
        let sign: Double = steps > 0 ? 1 : -1
        switch axis {
        case .vertical:
            holdAccelY.maxGain = s.holdMaxGain; holdAccelY.rampMs = s.holdRampMs
            vertical.addStep(pixels: -steps * s.pixelsPerStep * holdAccelY.gain(at: t, sign: sign), at: t)
        case .horizontal:
            holdAccelX.maxGain = s.holdMaxGain; holdAccelX.rampMs = s.holdRampMs
            horizontal.addStep(pixels: -steps * s.pixelsPerStep * holdAccelX.gain(at: t, sign: sign), at: t)
        }
    }

    private func frame(at t: Double) {
        var dy = vertical.frame(at: t)
        let dx = horizontal.frame(at: t)
        if dx != 0 || dy != 0 || animating { lastMoveAt = t }
        // Modo de linha: no eixo vertical só linhas inteiras saem; o lateral segue em pixels.
        if linePoints != nil {
            dy = lineY.take(dy)
        }
        // O gesto segue aberto por `holdMs` depois do último movimento.
        let active = animating || t - lastMoveAt < holdMs
        for d in sequencer.next(dx: dx, dy: dy, animatorActive: active) {
            emitter.emit(d, flags: flags, linePoints: linePoints)
        }
        if !active {
            clock.stop()
            linePoints = nil
        }
    }

    static func input(from event: CGEvent, naturalScrolling: Bool) -> ScrollInput {
        let f = event.flags
        let continuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        // O ajuste do sistema vale para a roda discreta; o evento contínuo (trackpad) passa direto.
        let inverted = continuous ? false : naturalScrolling
        return ScrollInput(
            isContinuous: continuous,
            hasPhase: event.getIntegerValueField(.scrollWheelEventScrollPhase) != 0,
            hasMomentum: event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0,
            isOwnEvent: event.getIntegerValueField(.eventSourceUserData) == ownEventMarker,
            lineDeltaY: Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis1)),
            lineDeltaX: Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis2)),
            invertedFromDevice: inverted,
            shift: f.contains(.maskShift), command: f.contains(.maskCommand),
            control: f.contains(.maskControl), option: f.contains(.maskAlternate))
    }
}
