// Adapted from LinearMouse (MIT, (c) 2021-2024 LinearMouse). Full license: THIRD_PARTY_NOTICES.md
import CoreGraphics
import BetterMouseCore

/// Valor em `eventSourceUserData` de todo evento criado por este app.
public let ownEventMarker: Int64 = 0x424D

/// Tipo de evento NSEventTypeGesture.
let gestureEventType = CGEventType(rawValue: 29)!

/// - SeeAlso: WebKit CoreGraphicsTestSPI.h
extension CGEventField {
    static let gestureHIDType = Self(rawValue: 110)!
    static let gestureSwipeValue = Self(rawValue: 115)!
    static let gestureStartEndSeriesType = Self(rawValue: 117)!
    static let gestureScrollX = Self(rawValue: 118)!
    static let gestureScrollY = Self(rawValue: 119)!
    static let gesturePhase = Self(rawValue: 132)!
    static let scrollGestureFlagBits = Self(rawValue: 135)!
}

enum CGSGesturePhase: UInt8 {
    case none = 0, began = 1, changed = 2, ended = 4, cancelled = 8, mayBegin = 128
}

enum IOHIDEventType: UInt32 {
    case scroll = 6
    case navigationSwipe = 16
    case gestureStarted = 61
    case gestureEnded = 62
}

enum IOHIDSwipeMask: UInt32 {
    case swipeLeft = 0x04
    case swipeRight = 0x08
}

enum GestureEvents {
    private static func base(flags: CGEventFlags, hid: Int64) -> CGEvent? {
        guard let e = CGEvent(source: nil) else { return nil }
        e.type = gestureEventType
        e.flags = flags
        e.setIntegerValueField(.eventSourceUserData, value: ownEventMarker)
        e.setIntegerValueField(.gestureHIDType, value: hid)
        return e
    }

    /// Gesto de rolagem de uma fase, com os deltas.
    static func scroll(phase: CGSGesturePhase, dx: Double, dy: Double, flags: CGEventFlags) -> CGEvent? {
        guard let e = base(flags: flags, hid: Int64(IOHIDEventType.scroll.rawValue)) else { return nil }
        e.setIntegerValueField(.gesturePhase, value: Int64(phase.rawValue))
        e.setIntegerValueField(.scrollGestureFlagBits, value: 1)
        e.setDoubleValueField(.gestureScrollX, value: dx)
        e.setDoubleValueField(.gestureScrollY, value: dy)
        return e
    }

    /// Marca o início ou o fim da série de gestos de rolagem.
    static func scrollSeries(started: Bool, flags: CGEventFlags) -> CGEvent? {
        let hid = started ? IOHIDEventType.gestureStarted : .gestureEnded
        guard let e = base(flags: flags, hid: Int64(hid.rawValue)) else { return nil }
        e.setIntegerValueField(.gestureStartEndSeriesType, value: Int64(IOHIDEventType.scroll.rawValue))
        return e
    }

    /// Par de eventos began/ended de um gesto de navegação.
    static func navigationSwipe(direction: IOHIDSwipeMask) -> [CGEvent] {
        guard let began = base(flags: [], hid: Int64(IOHIDEventType.navigationSwipe.rawValue)),
              let ended = base(flags: [], hid: Int64(IOHIDEventType.navigationSwipe.rawValue)) else { return [] }
        began.setIntegerValueField(.gesturePhase, value: Int64(CGSGesturePhase.began.rawValue))
        began.setIntegerValueField(.gestureSwipeValue, value: Int64(direction.rawValue))
        ended.setIntegerValueField(.gesturePhase, value: Int64(CGSGesturePhase.ended.rawValue))
        return [began, ended]
    }
}

public enum NavigationSwipe {
    public static func post(_ side: SwipeSide, using post: (CGEvent) -> Void) {
        let mask: IOHIDSwipeMask = side == .left ? .swipeLeft : .swipeRight
        for e in GestureEvents.navigationSwipe(direction: mask) { post(e) }
    }
}
