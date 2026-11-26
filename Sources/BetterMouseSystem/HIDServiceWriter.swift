// MIT License — adapted from LinearMouse (c) 2021-2026 LinearMouse
import Foundation
import IOKit
import IOKit.hid
import BetterMouseCore
import BetterMouseSPI

/// O `HIDPropertyWriter` real: o mesmo caminho do `PointerDevice.setDynamicProperty` do LinearMouse.
/// Um `IOHIDEventSystemClient` casa só com os serviços GenericDesktop/Mouse e GenericDesktop/Pointer
/// (o mesmo filtro do `PointerDeviceManager`), então a interface de teclado do aparelho nunca é tocada.
/// Grava em cada serviço casado cujo VendorID/ProductID/SerialNumber dá o `DeviceKey` pedido.
public final class HIDServiceWriter: HIDPropertyWriter {
    private let client: IOHIDEventSystemClient
    private var started = false

    /// Chamado (na fila principal) quando aparece um serviço de ponteiro: é aí que dá para gravar.
    public var onServiceAdded: ((DeviceKey) -> Void)?

    public init?() {
        guard let client = IOHIDEventSystemClientCreate(kCFAllocatorDefault) else { return nil }
        self.client = client
        let matches = [
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse],
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Pointer],
        ] as CFArray
        IOHIDEventSystemClientSetMatchingMultiple(client, matches)
    }

    /// Começa a avisar `onServiceAdded` quando um serviço de ponteiro aparece (aparelho reconectado).
    public func start() {
        guard !started else { return }
        started = true
        IOHIDEventSystemClientRegisterDeviceMatchingBlock(client, { [weak self] _, _, service in
            guard let self, let service else { return }
            self.onServiceAdded?(Self.key(of: service))
        }, nil, nil)
        IOHIDEventSystemClientScheduleWithDispatchQueue(client, DispatchQueue.main)
    }

    public func stop() {
        guard started else { return }
        started = false
        IOHIDEventSystemClientUnregisterDeviceMatchingBlock(client)
        IOHIDEventSystemClientUnscheduleFromDispatchQueue(client, DispatchQueue.main)
    }

    public func set(_ value: Int32?, key: String, for device: DeviceKey) -> Bool {
        guard let value else { return false }
        let targets = services(for: device)
        guard !targets.isEmpty else { return false }
        var ok = true
        for service in targets where !IOHIDServiceClientSetProperty(service, key as CFString, NSNumber(value: value)) {
            ok = false
        }
        return ok
    }

    public func get(_ key: String, for device: DeviceKey) -> Int32? {
        for service in services(for: device) {
            if let number = IOHIDServiceClientCopyProperty(service, key as CFString) as? NSNumber {
                return number.int32Value
            }
        }
        return nil
    }

    public func string(_ key: String, for device: DeviceKey) -> String? {
        for service in services(for: device) {
            if let text = IOHIDServiceClientCopyProperty(service, key as CFString) as? String { return text }
        }
        return nil
    }

    private func services(for device: DeviceKey) -> [IOHIDServiceClient] {
        let all = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        return all.filter { Self.key(of: $0) == device }
    }

    private static func key(of service: IOHIDServiceClient) -> DeviceKey {
        DeviceMonitor.key(
            vendorID: IOHIDServiceClientCopyProperty(service, kIOHIDVendorIDKey as CFString) as? Int,
            productID: IOHIDServiceClientCopyProperty(service, kIOHIDProductIDKey as CFString) as? Int,
            serial: IOHIDServiceClientCopyProperty(service, kIOHIDSerialNumberKey as CFString) as? String)
    }
}
