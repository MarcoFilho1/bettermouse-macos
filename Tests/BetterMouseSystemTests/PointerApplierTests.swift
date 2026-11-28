import Foundation
import Testing
import BetterMouseCore
@testable import BetterMouseSystem

/// Writer falso: guarda os valores atuais de cada aparelho e grava cada chamada `set`, em ordem.
final class FakeWriter: HIDPropertyWriter {
    var values: [DeviceKey: [String: Int32]] = [:]
    var strings: [DeviceKey: [String: String]] = [:]
    private(set) var sets: [(device: DeviceKey, key: String, value: Int32?)] = []
    /// Simula o aparelho cujo serviço de ponteiro ainda não apareceu: nada lê, nada grava.
    var offline = false
    /// Valores do sistema inteiro (IOHIDEventSystemClientCopyProperty).
    var system: [String: Int32] = [:]
    /// Writer parado (IOHIDEventSystemClient desagendado): as gravações falham.
    var stopped = false

    func set(_ value: Int32?, key: String, for device: DeviceKey) -> Bool {
        sets.append((device, key, value))
        guard let value, !offline, !stopped else { return false }   // como o LinearMouse: nil não grava nada
        values[device, default: [:]][key] = value
        return true
    }

    func get(_ key: String, for device: DeviceKey) -> Int32? { offline ? nil : values[device]?[key] }
    func string(_ key: String, for device: DeviceKey) -> String? { strings[device]?[key] }
    func systemValue(_ key: String) -> Int32? { system[key] }

    func reset() { sets.removeAll() }
}

private let rapoo = DeviceKey(vendorID: 0x24ae, productID: 0x1416, serial: "TEST-MOUSE-1")
private let silakka = DeviceKey(vendorID: 0xfeed, productID: 0x0, serial: "TEST-KEYB-1")

/// Estado do macOS antes de qualquer programa mexer (valores típicos de um mouse de 400 DPI).
private func macDefaults(_ w: FakeWriter, _ device: DeviceKey) {
    w.values[device] = [
        "HIDPointerResolution": 26_214_400,      // 400 DPI
        "HIDMouseAcceleration": 196_608,          // 3.0
        "HIDPointerAcceleration": 45_056,
        "HIDUseLinearScalingMouseAcceleration": 0,
    ]
    w.strings[device] = ["HIDPointerAccelerationType": "HIDMouseAcceleration"]
}

private let rapooSettings = PointerSettings(speed: 0.5105, accelerationEnabled: false)
private let silakkaSettings = PointerSettings(speed: 0.6323, accelerationEnabled: false)

@Test func appliesRapooValues() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 0)
}

@Test func appliesSilakkaValues() {
    let w = FakeWriter(); macDefaults(w, silakka)
    let applier = PointerApplier(writer: w)
    applier.apply(silakkaSettings, to: silakka)
    #expect(w.values[silakka]?["HIDPointerResolution"] == 4_067_043)
    #expect(w.values[silakka]?["HIDMouseAcceleration"] == 0)
}

/// Mesma ordem de gravação do LinearMouse (PointerSchemeApplier + PointerDevice.setPointerResolution).
@Test func writesInLinearMouseOrder() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    PointerApplier(writer: w).apply(rapooSettings, to: rapoo)
    let calls = w.sets.map { "\($0.key)=\($0.value.map(String.init) ?? "nil")" }
    #expect(calls == [
        "HIDUseLinearScalingMouseAcceleration=0",   // setDisablePointerAcceleration(false)
        "HIDPointerResolution=4976000",             // setPointerResolution
        "HIDMouseAcceleration=196608",              // reaplica a aceleração atual
        "HIDMouseAcceleration=0",                   // setPointerAcceleration(0)
    ])
    #expect(w.sets.allSatisfy { $0.device == rapoo })
}

@Test func noLinearScalingWriteWhenPropertyMissing() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    w.values[rapoo]?["HIDUseLinearScalingMouseAcceleration"] = nil
    PointerApplier(writer: w).apply(rapooSettings, to: rapoo)
    #expect(!w.sets.contains { $0.key == "HIDUseLinearScalingMouseAcceleration" })
}

/// Sem HIDPointerAccelerationType, o LinearMouse adivinha: HIDPointerAcceleration se existir.
@Test func guessesAccelerationKeyLikeLinearMouse() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    w.strings[rapoo] = [:]
    PointerApplier(writer: w).apply(rapooSettings, to: rapoo)
    #expect(w.values[rapoo]?["HIDPointerAcceleration"] == 0)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)

    let w2 = FakeWriter()
    w2.values[rapoo] = ["HIDPointerResolution": 26_214_400]
    PointerApplier(writer: w2).apply(rapooSettings, to: rapoo)
    #expect(w2.values[rapoo]?["HIDMouseAcceleration"] == 0)
}

@Test func nilSpeedWritesNothing() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    PointerApplier(writer: w).apply(PointerSettings(speed: nil), to: rapoo)
    #expect(w.sets.isEmpty)
}

@Test func nonFiniteSpeedWritesNothing() {
    for speed in [Double.nan, .infinity, -.infinity] {
        let w = FakeWriter(); macDefaults(w, rapoo)
        PointerApplier(writer: w).apply(PointerSettings(speed: speed), to: rapoo)
        #expect(w.sets.isEmpty)
    }
}

/// Como o LinearMouse, a resolução fica entre 10 e 1995 (velocidade fora de 0…1 não estoura).
@Test func resolutionIsClampedLikeLinearMouse() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.apply(PointerSettings(speed: 5), to: rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == Int32(10 * 65_536))
    applier.apply(PointerSettings(speed: -0.03), to: rapoo)   // resolução ~9230
    #expect(w.values[rapoo]?["HIDPointerResolution"] == Int32(1995 * 65_536))
}

@Test func savesOriginalBeforeFirstWriteAndRestores() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    w.values[rapoo]?["HIDPointerResolution"] = 3_000_000
    w.values[rapoo]?["HIDMouseAcceleration"] = 196_608
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    applier.apply(rapooSettings, to: rapoo)   // a segunda vez não pode salvar os valores dela como originais
    applier.restoreOriginal(rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 3_000_000)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
    #expect(w.values[rapoo]?["HIDUseLinearScalingMouseAcceleration"] == 0)
}

@Test func restoreWithoutChangesWritesNothing() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    PointerApplier(writer: w).restoreOriginal(rapoo)
    #expect(w.sets.isEmpty)
}

@Test func restoreAllRestoresEveryChangedDevice() {
    let w = FakeWriter(); macDefaults(w, rapoo); macDefaults(w, silakka)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    applier.apply(silakkaSettings, to: silakka)
    applier.restoreAll()
    for d in [rapoo, silakka] {
        #expect(w.values[d]?["HIDPointerResolution"] == 26_214_400)
        #expect(w.values[d]?["HIDMouseAcceleration"] == 196_608)
    }
    w.reset()
    applier.restoreAll()          // já restaurado: nada a fazer
    #expect(w.sets.isEmpty)
}

/// Aceleração ligada: a resolução segue a velocidade e a aceleração volta ao valor original do macOS.
@Test func accelerationEnabledKeepsOriginalAcceleration() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    applier.apply(PointerSettings(speed: 0.5105, accelerationEnabled: true), to: rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
}

@Test func reappliesOnReconnect() {          // Foco da revisão 1
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    // O mouse reconecta: o macOS volta aos padrões dele.
    macDefaults(w, rapoo)
    w.reset()
    applier.deviceDidConnect(rapoo, settings: rapooSettings)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 0)
    #expect(!w.sets.isEmpty)
    // Os originais continuam os de antes da primeira gravação.
    applier.restoreOriginal(rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 26_214_400)
}

@Test func reappliesOnWake() {
    let w = FakeWriter(); macDefaults(w, rapoo); macDefaults(w, silakka)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    applier.apply(silakkaSettings, to: silakka)
    macDefaults(w, rapoo); macDefaults(w, silakka)
    w.reset()
    applier.systemDidWake(devices: [rapoo, silakka]) { $0 == rapoo ? rapooSettings : silakkaSettings }
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    #expect(w.values[silakka]?["HIDPointerResolution"] == 4_067_043)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 0)
    #expect(w.values[silakka]?["HIDMouseAcceleration"] == 0)
}

@Test func wakeAppliesEachDeviceOnce() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.systemDidWake(devices: [rapoo, rapoo]) { _ in rapooSettings }
    #expect(w.sets.filter { $0.key == "HIDPointerResolution" }.count == 1)
}

/// O aparelho aparece antes do serviço de ponteiro: a primeira tentativa falha e não pode salvar
/// "nada" como original, senão sair do app não devolveria os padrões do macOS.
@Test func failedWriteDoesNotRecordOriginal() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    w.offline = true
    applier.apply(rapooSettings, to: rapoo)
    #expect(applier.changedDevices.isEmpty)
    w.offline = false
    applier.deviceDidConnect(rapoo, settings: rapooSettings)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    applier.restoreOriginal(rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 26_214_400)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
}

/// Como `restorePointerAcceleration` do LinearMouse: ao restaurar, vale o valor do sistema, não o salvo.
@Test func restorePrefersSystemAcceleration() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    w.values[rapoo]?["HIDMouseAcceleration"] = 0     // o LinearMouse estava ligado: o serviço já tinha 0
    w.system["HIDMouseAcceleration"] = 196_608       // com.apple.mouse.scaling = 3
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    applier.restoreOriginal(rapoo)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)

    // Aceleração ligada também usa o valor do sistema.
    applier.apply(rapooSettings, to: rapoo)
    applier.apply(PointerSettings(speed: 0.5105, accelerationEnabled: true), to: rapoo)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
}

@Test func restoreFallsBackToSavedWithoutSystemValue() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    applier.restoreOriginal(rapoo)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
}

/// Saída: restaura com o writer vivo, e só depois para writer e monitor.
@Test func shutdownRestoresBeforeStoppingWriter() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    let applier = PointerApplier(writer: w)
    applier.apply(rapooSettings, to: rapoo)
    var steps: [String] = []
    PointerShutdown.run(applier: applier,
                        stopWriter: { w.stopped = true; steps.append("writer") },
                        stopMonitor: { steps.append("monitor") })
    #expect(steps == ["writer", "monitor"])
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 26_214_400)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
    #expect(applier.changedDevices.isEmpty)
}

/// Vários serviços para o mesmo aparelho: basta um aceitar para a gravação contar (e o original ser salvo).
@Test func anyServiceSuccessCounts() {
    var tried: [Int] = []
    #expect(HIDServiceWriter.writeAll([1, 2, 3]) { tried.append($0); return $0 == 2 })
    #expect(tried == [1, 2, 3])     // grava em todos, sem parar no primeiro
    #expect(!HIDServiceWriter.writeAll([1, 2]) { _ in false })
    #expect(!HIDServiceWriter.writeAll([Int]()) { _ in true })
}

// MARK: - Originais em disco (o app morreu sem restaurar)

@Test func crashedRunRestoresTrueOriginalOnNextLaunch() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    var disk: Data?
    let first = PointerApplier(writer: w, persist: { disk = $0 })
    first.apply(rapooSettings, to: rapoo)
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 4_976_000)
    // Crash: sem restoreAll. A próxima execução lê o disco e aplica de novo.
    let second = PointerApplier(writer: w, saved: disk, persist: { disk = $0 })
    second.apply(rapooSettings, to: rapoo)
    second.restoreAll()
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 26_214_400)
    #expect(w.values[rapoo]?["HIDMouseAcceleration"] == 196_608)
    #expect(second.changedDevices.isEmpty)
}

@Test func restoreOfAbsentDeviceKeepsOriginalsForLater() {
    let w = FakeWriter(); macDefaults(w, rapoo)
    var disk: Data?
    let a = PointerApplier(writer: w, persist: { disk = $0 })
    a.apply(rapooSettings, to: rapoo)
    w.offline = true
    a.restoreAll()
    #expect(a.changedDevices == [rapoo])
    w.offline = false
    let next = PointerApplier(writer: w, saved: disk)
    next.restoreAll()
    #expect(w.values[rapoo]?["HIDPointerResolution"] == 26_214_400)
}
