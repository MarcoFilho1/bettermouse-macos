// Adapted from LinearMouse (MIT, (c) 2021-2024 LinearMouse). Full license: THIRD_PARTY_NOTICES.md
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
    private var keyCache: [UInt64: DeviceKey] = [:]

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
            self.onServiceAdded?(self.key(of: service))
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
        return Self.writeAll(services(for: device)) {
            IOHIDServiceClientSetProperty($0, key as CFString, NSNumber(value: value))
        }
    }

    /// Grava em todos os alvos (sem parar no primeiro) e dá certo se pelo menos um aceitou.
    static func writeAll<T>(_ targets: [T], _ write: (T) -> Bool) -> Bool {
        var any = false
        for target in targets where write(target) { any = true }
        return any
    }

    public func systemValue(_ key: String) -> Int32? {
        (IOHIDEventSystemClientCopyProperty(client, key as CFString) as? NSNumber)?.int32Value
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
        return all.filter { key(of: $0) == device }
    }

    /// Como `PointerDevice.getStaticProperty`: lê do IOHIDDevice pai primeiro e, se faltar, do serviço.
    /// A chave de cada serviço fica guardada pelo RegistryID (as propriedades estáticas não mudam).
    private func key(of service: IOHIDServiceClient) -> DeviceKey {
        let registryID = IOHIDServiceClientGetRegistryID(service) as? UInt64
        if let registryID, let cached = keyCache[registryID] { return cached }
        let device = registryID.flatMap(Self.hidDeviceEntry(registryID:))
        defer { if let device { IOObjectRelease(device) } }
        func property<T>(_ name: String) -> T? {
            if let device, let value = IORegistryEntryCreateCFProperty(device, name as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? T {
                return value
            }
            return IOHIDServiceClientCopyProperty(service, name as CFString) as? T
        }
        let key = DeviceMonitor.key(vendorID: property(kIOHIDVendorIDKey),
                                    productID: property(kIOHIDProductIDKey),
                                    serial: property(kIOHIDSerialNumberKey))
        if let registryID { keyCache[registryID] = key }
        return key
    }

    /// `IOHIDServiceClient.getService` do LinearMouse: o próprio serviço, se for IOHIDDevice, ou o primeiro pai que for.
    private static func hidDeviceEntry(registryID: UInt64) -> io_registry_entry_t? {
        guard let matching = IORegistryEntryIDMatching(registryID) else { return nil }
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard entry != 0 else { return nil }
        if IOObjectConformsTo(entry, "IOHIDDevice") != 0 { return entry }
        var iterator = io_iterator_t()
        guard IORegistryEntryCreateIterator(entry, kIOServicePlane,
                                            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents),
                                            &iterator) == KERN_SUCCESS else {
            IOObjectRelease(entry)
            return nil
        }
        defer { IOObjectRelease(iterator) }
        while true {
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
            guard entry != 0 else { return nil }
            if IOObjectConformsTo(entry, "IOHIDDevice") != 0 { return entry }
        }
    }
}
