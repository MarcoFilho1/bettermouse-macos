import CoreGraphics
import Foundation

/// Event tap de sessão, inserido no início, no run loop principal.
/// Religa sozinho quando o macOS o desliga por demora ou por entrada do usuário.
public final class EventTap {
    /// Recebe o evento e um poster que envia logo depois deste tap e antes do evento devolvido
    /// (CGEventTapPostEvent). O poster só vale durante a chamada.
    public typealias Handler = (CGEvent, _ postAhead: @escaping (CGEvent) -> Void) -> CGEvent?

    private final class PortBox { var port: CFMachPort? }

    private let handler: Handler
    private let box = PortBox()
    private var source: CFRunLoopSource?
    private let tapEnable: (Bool) -> Void
    /// Chamado quando o macOS desliga o tap (depois de religar). Quem usa confere se a permissão ainda existe.
    public var onDisabled: (() -> Void)?

    static let mask: CGEventMask = [CGEventType.scrollWheel, .leftMouseDown, .rightMouseDown,
                                    .otherMouseDown, .otherMouseUp]
        .reduce(0) { $0 | (CGEventMask(1) << $1.rawValue) }

    public convenience init(handler: @escaping (CGEvent) -> CGEvent?) {
        self.init(handler: { event, _ in handler(event) })
    }

    public convenience init(handler: @escaping Handler) {
        self.init(handler: handler, tapEnable: nil)
    }

    /// `tapEnable` substitui `CGEvent.tapEnable` nos testes.
    init(handler: @escaping Handler, tapEnable: ((Bool) -> Void)?) {
        self.handler = handler
        let box = self.box
        self.tapEnable = tapEnable ?? { on in
            if let p = box.port { CGEvent.tapEnable(tap: p, enable: on) }
        }
    }

    convenience init(handler: @escaping (CGEvent) -> CGEvent?, tapEnable: ((Bool) -> Void)?) {
        self.init(handler: { event, _ in handler(event) }, tapEnable: tapEnable)
    }

    /// O callback guarda `self` sem retenção: desligar o tap antes de liberar a memória.
    deinit { stop() }

    /// false sem a permissão de Acessibilidade.
    public func start() -> Bool {
        if box.port != nil { return true }
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let p = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                        options: .defaultTap, eventsOfInterest: Self.mask,
                                        callback: eventTapCallback, userInfo: info) else { return false }
        box.port = p
        let s = CFMachPortCreateRunLoopSource(nil, p, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes)
        source = s
        CGEvent.tapEnable(tap: p, enable: true)
        return true
    }

    public func stop() {
        if let p = box.port { CGEvent.tapEnable(tap: p, enable: false); CFMachPortInvalidate(p) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        box.port = nil
        source = nil
    }

    func handleSystemEvent(_ type: CGEventType) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            tapEnable(true)
            onDisabled?()
        }
    }

    fileprivate func process(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            handleSystemEvent(type)
            return Unmanaged.passUnretained(event)
        }
        guard let out = handler(event, { $0.tapPostEvent(proxy) }) else { return nil }
        return out === event ? Unmanaged.passUnretained(event) : Unmanaged.passRetained(out)
    }
}

private func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    return Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue().process(proxy, type, event)
}
