// Adapted from LinearMouse (MIT, (c) 2021-2024 LinearMouse). Full license: THIRD_PARTY_NOTICES.md
import Foundation
import BetterMouseCore

/// Lê e grava propriedades HID (inteiras) do serviço de ponteiro de um aparelho.
/// O real é `HIDServiceWriter`; os testes usam um falso.
public protocol HIDPropertyWriter {
    /// `nil` não grava nada e devolve false (igual ao `hidPropertyValue` do LinearMouse).
    func set(_ value: Int32?, key: String, for device: DeviceKey) -> Bool
    func get(_ key: String, for device: DeviceKey) -> Int32?
    func string(_ key: String, for device: DeviceKey) -> String?
    /// Valor do sistema inteiro (`IOHIDEventSystemClientCopyProperty`), como `DeviceManager.getSystemProperty`.
    func systemValue(_ key: String) -> Int32?
}

/// Sequência de saída: devolve os originais com o writer ainda vivo, e só depois para writer e monitor.
/// (Parar o IOHIDEventSystemClient antes pode fazer as gravações de restauração falharem em silêncio.)
public enum PointerShutdown {
    public static func run(applier: PointerApplier?, stopWriter: () -> Void, stopMonitor: () -> Void) {
        applier?.restoreAll()
        stopWriter()
        stopMonitor()
    }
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
    /// Fica gravado em disco a cada mudança: se o app morrer sem restaurar (crash, SIGKILL),
    /// a próxima execução ainda sabe o valor de verdade e não salva o valor deste app como "original".
    private var originals: [DeviceKey: [String: Int32?]] = [:] {
        didSet { if originals != oldValue { persist?(Self.encode(originals)) } }
    }
    private let persist: ((Data) -> Void)?

    /// `saved` = originais deixados por uma execução anterior que não restaurou; `persist` grava os atuais.
    public init(writer: HIDPropertyWriter, saved: Data? = nil, persist: ((Data) -> Void)? = nil) {
        self.writer = writer
        self.persist = persist
        // (didSet não roda dentro do init: carregar aqui não grava de novo.)
        if let saved, let decoded = try? JSONDecoder().decode([DeviceKey: [String: Int32?]].self, from: saved) {
            originals = decoded
        }
    }

    static func encode(_ o: [DeviceKey: [String: Int32?]]) -> Data {
        (try? JSONEncoder().encode(o)) ?? Data()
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
            restoreAcceleration(accelerationKey, device)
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
            // Aparelho ausente (desconectado): a gravação falha; guarda os originais para a próxima vez.
            if let resolution, !writer.set(resolution, key: Self.resolutionKey, for: device) { return }
            reapplyCurrentAcceleration(accelerationKey, device, saving: false)
        }
        if let value = saved[accelerationKey] {
            _ = writer.set(systemAcceleration(accelerationKey) ?? value, key: accelerationKey, for: device)
        }
        if let value = saved[Self.linearScalingKey] {
            _ = writer.set(value, key: Self.linearScalingKey, for: device)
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

    /// `Device.restorePointerAcceleration`: o valor do sistema (Ajustes do macOS) vale mais que o salvo.
    /// O salvo pode ser 0 se o LinearMouse estava ligado ou se uma execução anterior morreu sem restaurar.
    private func systemAcceleration(_ key: String) -> Int32? {
        writer.systemValue(key)
    }

    private func restoreAcceleration(_ key: String, _ device: DeviceKey) {
        guard let saved = originals[device]?[key] else { return }
        if let value = systemAcceleration(key) ?? saved { _ = writer.set(value, key: key, for: device) }
    }

    /// Volta uma chave ao original, se este programa a mudou.
    private func restore(_ key: String, _ device: DeviceKey) {
        guard let saved = originals[device]?[key] else { return }
        if let value = saved { _ = writer.set(value, key: key, for: device) }
    }
}
