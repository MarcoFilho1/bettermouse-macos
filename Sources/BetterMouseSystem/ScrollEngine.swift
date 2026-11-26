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
    private var lineX = LineQuantizer(pointsPerLine: 14)

    public convenience init(settings: @escaping () -> AppSettings, deviceForEvent: @escaping () -> DeviceKey?,
                            clock: FrameClockProtocol, emitter: ScrollEmitter) {
        let natural = NaturalScrolling()
        self.init(settings: settings, deviceForEvent: deviceForEvent, clock: clock, emitter: emitter,
                  now: { CACurrentMediaTime() * 1000 }, naturalScrolling: { natural.isOn },
                  targetApp: { TargetApp.bundleID(at: $0.location) })
    }

    /// `now` dá o tempo em ms na mesma base dos quadros do relógio (os testes passam o tempo do relógio falso).
    init(settings: @escaping () -> AppSettings, deviceForEvent: @escaping () -> DeviceKey?,
         clock: FrameClockProtocol, emitter: ScrollEmitter, now: @escaping () -> Double,
         naturalScrolling: @escaping () -> Bool = { false },
         targetApp: @escaping (CGEvent) -> String? = { _ in nil }) {
        self.naturalScrolling = naturalScrolling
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
        let curve: CurveKind, durationMs: Double, attackMs: Double, tailMs: Double
        init(_ s: ScrollSettings) {
            curve = s.curve; durationMs = s.durationMs; attackMs = s.fluidAttackMs; tailMs = s.fluidTailMs
        }
    }

    private static func makeAnimator(_ s: ScrollSettings) -> any StepAnimator {
        switch s.curve {
        case .fluid: return FluidAnimator(attackMs: s.fluidAttackMs, tailMs: s.fluidTailMs)
        case .linear: return ScrollAnimator(curve: LinearCurve(), durationMs: s.durationMs)
        case .chromiumWindows: return ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: s.durationMs)
        }
    }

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
            return event
        case .scrollWheel:
            return handleScroll(event)
        default:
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
        // Relógio parado = gesto novo: decide aqui, uma só vez, se o app alvo usa o modo de linha.
        if !clock.isRunning {
            linePoints = s.lineModePoints(forBundleID: targetApp(event))
            if let lp = linePoints { lineY.reset(pointsPerLine: lp); lineX.reset(pointsPerLine: lp) }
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
        var dx = horizontal.frame(at: t)
        if dx != 0 || dy != 0 || animating { lastMoveAt = t }
        // Modo de linha: só linhas inteiras saem; quadros abaixo de uma linha não enviam nada.
        if linePoints != nil {
            dy = lineY.take(dy)
            dx = lineX.take(dx)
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
