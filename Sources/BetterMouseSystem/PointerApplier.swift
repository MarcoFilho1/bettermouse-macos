// MIT License — adapted from LinearMouse (c) 2021-2026 LinearMouse
import Foundation
import BetterMouseCore

/// Lê e grava propriedades HID (inteiras) do serviço de ponteiro de um aparelho.
/// O real é `HIDServiceWriter`; os testes usam um falso.
public protocol HIDPropertyWriter {
    /// `nil` não grava nada e devolve false (igual ao `hidPropertyValue` do LinearMouse).
    func set(_ value: Int32?, key: String, for device: DeviceKey) -> Bool
    func get(_ key: String, for device: DeviceKey) -> Int32?
    func string(_ key: String, for device: DeviceKey) -> String?
}

/// Grava velocidade e aceleração do cursor com as mesmas chaves, a mesma conta e a mesma ordem do LinearMouse
/// (`PointerSchemeApplier.apply` + `PointerDevice.setPointerResolution`/`setPointerAcceleration`).
/// Guarda o valor original de cada chave antes da primeira gravação, para devolver ao sair ou pausar.
public final class PointerApplier {
    static let resolutionKey = "HIDPointerResolution"
    static let accelerationTypeKey = "HIDPointerAccelerationType"
    static let pointerAccelerationKey = "HIDPointerAcceleration"
    static let mouseAccelerationKey = "HIDMouseAcceleration"
    static let linearScalingKey = "HIDUseLinearScalingMouseAcceleration"

    private let writer: HIDPropertyWriter
    /// Valor de cada chave antes da primeira gravação (nil = a propriedade não existia).
    private var originals: [DeviceKey: [String: Int32?]] = [:]

    public init(writer: HIDPropertyWriter) {
        self.writer = writer
    }

    /// Aparelhos com valores gravados por este programa (ainda não restaurados).
    public var changedDevices: [DeviceKey] { Array(originals.keys) }

    /// Velocidade nil (ou não finita) = não mexe: devolve o original se este programa já tinha gravado algo.
    public func apply(_ settings: PointerSettings, to device: DeviceKey) {
        guard let speed = settings.speed, speed.isFinite,
              let resolution = PointerSpeed.ioFixed(Self.clampedResolution(fromSpeed: speed)) else {
            restoreOriginal(device)
            return
        }
        let accelerationKey = accelerationKey(for: device)

        // 1. setDisablePointerAcceleration(false): só quando o aparelho tem a propriedade (macOS 14+).
        if !settings.accelerationEnabled, writer.get(Self.linearScalingKey, for: device) != nil {
            write(0, Self.linearScalingKey, device)
        }

        // 2. setPointerResolution: grava a resolução e reaplica a aceleração atual para ela valer.
        write(resolution, Self.resolutionKey, device)
        reapplyCurrentAcceleration(accelerationKey, device, saving: true)

        // 3. setPointerAcceleration(0), ou a aceleração original do macOS quando ligada.
        if settings.accelerationEnabled {
            restore(accelerationKey, device)
            restore(Self.linearScalingKey, device)
        } else {
            write(0, accelerationKey, device)
        }
    }

    /// Regrava os valores de antes da primeira gravação, na ordem do `finishLifecycleTeardown` do LinearMouse.
    public func restoreOriginal(_ device: DeviceKey) {
        guard let saved = originals[device] else { return }
        let accelerationKey = accelerationKey(for: device)
        if let resolution = saved[Self.resolutionKey] {
            _ = writer.set(resolution, key: Self.resolutionKey, for: device)
            reapplyCurrentAcceleration(accelerationKey, device, saving: false)
        }
        for key in [accelerationKey, Self.linearScalingKey] {
            if let value = saved[key] { _ = writer.set(value, key: key, for: device) }
        }
        originals[device] = nil
    }

    /// Ao sair do app: devolve os valores originais de cada aparelho que este programa mudou.
    public func restoreAll() {
        for device in changedDevices { restoreOriginal(device) }
    }

    /// O aparelho (re)conectou: o macOS voltou aos padrões dele, então grava tudo de novo.
    public func deviceDidConnect(_ device: DeviceKey, settings: PointerSettings) {
        apply(settings, to: device)
    }

    /// O Mac acordou: grava tudo de novo em cada aparelho (como `invalidatePointerSchemes` + `updatePointerSpeed`).
    public func systemDidWake(devices: [DeviceKey], settings: (DeviceKey) -> PointerSettings) {
        var seen = Set<DeviceKey>()
        for device in devices where seen.insert(device).inserted {
            apply(settings(device), to: device)
        }
    }

    // MARK: - Igual ao LinearMouse

    /// `Device.pointerResolution(fromPointerSpeed:)` + o `clamp(10, 1995)` de `PointerDevice.setPointerResolution`.
    static func clampedResolution(fromSpeed speed: Double) -> Double {
        let resolution = PointerSpeed.resolution(fromSpeed: speed)
        guard resolution.isFinite else { return resolution }
        return min(max(resolution, 10), 1995)
    }

    /// `PointerDevice.pointerAccelerationType`: a chave do serviço, ou um palpite.
    private func accelerationKey(for device: DeviceKey) -> String {
        if let type = writer.string(Self.accelerationTypeKey, for: device) { return type }
        if writer.get(Self.pointerAccelerationKey, for: device) != nil { return Self.pointerAccelerationKey }
        return Self.mouseAccelerationKey
    }

    /// `if let acceleration = pointerAcceleration { setPointerAcceleration(acceleration) }`.
    private func reapplyCurrentAcceleration(_ key: String, _ device: DeviceKey, saving: Bool) {
        let current: Double?
        if writer.get(Self.linearScalingKey, for: device) == 1 {
            current = -1
        } else {
            current = writer.get(key, for: device).map { Double($0) / 65_536 }
        }
        guard let current else { return }
        let value = current == -1 ? current : min(max(current, 0), 40)
        guard let fixed = PointerSpeed.ioFixed(value) else { return }
        if saving { write(fixed, key, device) } else { _ = writer.set(fixed, key: key, for: device) }
    }

    /// Grava, salvando o valor original da chave (só na primeira gravação que deu certo).
    /// Se o serviço ainda não existe, a gravação falha e nada é salvo; a próxima tentativa lê o original de verdade.
    private func write(_ value: Int32, _ key: String, _ device: DeviceKey) {
        let firstTime = originals[device]?.keys.contains(key) != true
        let before = firstTime ? writer.get(key, for: device) : nil
        guard writer.set(value, key: key, for: device), firstTime else { return }
        originals[device, default: [:]][key] = .some(before)
    }

    /// Volta uma chave ao original, se este programa a mudou.
    private func restore(_ key: String, _ device: DeviceKey) {
        guard let saved = originals[device]?[key] else { return }
        if let value = saved { _ = writer.set(value, key: key, for: device) }
    }
}
