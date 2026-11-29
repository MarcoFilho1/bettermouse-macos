// MIT License — adapted from LinearMouse (c) 2021-2026 LinearMouse
import Foundation

public enum PointerSpeed {
    /// Velocidade 0…1 → HIDPointerResolution (ponto fixo 16.16 ainda em Double).
    public static func resolution(fromSpeed v: Double) -> Double {
        1 / (1.0 / 1200 + v * (1.0 / 40 - 1.0 / 1200))
    }

    /// Trunca, como IOFixed(x * 65536).
    public static func ioFixed(_ value: Double) -> Int32 {
        Int32(truncatingIfNeeded: Int64(value * 65536))
    }

    /// Inversa de `resolution(fromSpeed:)`, limitada a 0…1.
    public static func speed(fromResolution r: Double) -> Double {
        let v = (1 / r - 1.0 / 1200) / (1.0 / 40 - 1.0 / 1200)
        return min(1, max(0, v))
    }
}
