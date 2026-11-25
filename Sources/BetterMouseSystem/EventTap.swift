import CoreGraphics
import Foundation

/// Event tap de sessão, inserido no início, no run loop principal.
/// Religa sozinho quando o macOS o desliga por demora ou por entrada do usuário.
public final class EventTap {
    private let handler: (CGEvent) -> CGEvent?
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var tapEnable: ((Bool) -> Void)!

    static let mask: CGEventMask = [CGEventType.scrollWheel, .leftMouseDown, .rightMouseDown,
                                    .otherMouseDown, .otherMouseUp]
        .reduce(0) { $0 | (CGEventMask(1) << $1.rawValue) }

    public convenience init(handler: @escaping (CGEvent) -> CGEvent?) {
        self.init(handler: handler, tapEnable: nil)
    }

    /// `tapEnable` substitui `CGEvent.tapEnable` nos testes.
    init(handler: @escaping (CGEvent) -> CGEvent?, tapEnable: ((Bool) -> Void)?) {
        self.handler = handler
        self.tapEnable = tapEnable ?? { [weak self] on in
            if let p = self?.port { CGEvent.tapEnable(tap: p, enable: on) }
        }
    }

    /// false sem a permissão de Acessibilidade.
    public func start() -> Bool {
        if port != nil { return true }
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let p = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                        options: .defaultTap, eventsOfInterest: Self.mask,
                                        callback: eventTapCallback, userInfo: info) else { return false }
        port = p
        let s = CFMachPortCreateRunLoopSource(nil, p, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes)
        source = s
        CGEvent.tapEnable(tap: p, enable: true)
        return true
    }

    public func stop() {
        if let p = port { CGEvent.tapEnable(tap: p, enable: false); CFMachPortInvalidate(p) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        port = nil
        source = nil
    }

    func handleSystemEvent(_ type: CGEventType) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            tapEnable(true)
        }
    }

    fileprivate func process(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            handleSystemEvent(type)
            return Unmanaged.passUnretained(event)
        }
        guard let out = handler(event) else { return nil }
        return out === event ? Unmanaged.passUnretained(event) : Unmanaged.passRetained(out)
    }
}

private func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    return Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue().process(type, event)
}
