import AppKit
import QuartzCore

/// Relógio de quadros. `onFrame` recebe o tempo do quadro em milissegundos (base de `CACurrentMediaTime`).
public protocol FrameClockProtocol: AnyObject {
    var onFrame: ((Double) -> Void)? { get set }
    func start()
    func stop()
    var isRunning: Bool { get }
}

/// Relógio ligado à tela (CADisplayLink do NSScreen, macOS 14+). O link existe só entre `start` e `stop`;
/// parado, não há timer vivo. Os quadros chegam no run loop principal. Use só na thread principal.
public final class FrameClock: FrameClockProtocol {
    public var onFrame: ((Double) -> Void)?
    private var link: CADisplayLink?
    private var timer: Timer?

    public init() {}

    public var isRunning: Bool { link != nil || timer != nil }

    public func start() {
        guard !isRunning else { return }
        let screen = Self.screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first
        if let screen {
            let target = Target(self)
            let l = screen.displayLink(target: target, selector: #selector(Target.frame(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        } else {
            // Sem tela (caso raro): timer de 120 Hz, também só enquanto anima.
            let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
                self?.onFrame?(CACurrentMediaTime() * 1000)
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    public func stop() {
        link?.invalidate()
        link = nil
        timer?.invalidate()
        timer = nil
    }

    fileprivate func deliver(_ link: CADisplayLink) {
        onFrame?(link.targetTimestamp * 1000)
    }

    private static func screenUnderMouse() -> NSScreen? {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) }
    }

    /// Alvo do seletor do CADisplayLink. Guarda o relógio fraco: o link retém o alvo, não o relógio.
    private final class Target: NSObject {
        weak var clock: FrameClock?
        init(_ clock: FrameClock) { self.clock = clock }
        @objc func frame(_ link: CADisplayLink) { clock?.deliver(link) }
    }
}
