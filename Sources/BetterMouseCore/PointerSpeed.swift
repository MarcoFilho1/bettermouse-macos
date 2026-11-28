// Adapted from LinearMouse (MIT, (c) 2021-2024 LinearMouse). Full license: THIRD_PARTY_NOTICES.md
import Foundation

public enum PointerSpeed {
    /// Velocidade 0…1 → HIDPointerResolution (ponto fixo 16.16 ainda em Double).
    public static func resolution(fromSpeed v: Double) -> Double {
        1 / (1.0 / 1200 + v * (1.0 / 40 - 1.0 / 1200))
    }

    /// Trunca para zero, como IOFixed(x * 65536) no LinearMouse.
    /// Valor não finito ou fora de Int32 → nil (o chamador não grava nada).
    public static func ioFixed(_ value: Double) -> Int32? {
        let scaled = value * 65536
        guard scaled.isFinite, let fixed = Int32(exactly: scaled.rounded(.towardZero)) else { return nil }
        return fixed
    }

    /// Inversa de `resolution(fromSpeed:)`, limitada a 0…1.
    public static func speed(fromResolution r: Double) -> Double {
        let v = (1 / r - 1.0 / 1200) / (1.0 / 40 - 1.0 / 1200)
        return min(1, max(0, v))
    }
}
