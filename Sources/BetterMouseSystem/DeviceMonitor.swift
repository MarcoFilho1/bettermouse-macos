// Adapted from LinearMouse (MIT, (c) 2021-2024 LinearMouse). Full license: THIRD_PARTY_NOTICES.md
import Foundation
import IOKit
import IOKit.hid
import BetterMouseCore

public struct ConnectedDevice: Sendable, Equatable {
    public var key: DeviceKey
    public var name: String

    public init(key: DeviceKey, name: String) {
        self.key = key
        self.name = name
    }
}

/// Lista os aparelhos de ponteiro conectados e lembra qual deles mexeu por último.
/// O `IOHIDManager` casa só com GenericDesktop/Mouse e GenericDesktop/Pointer (nunca com a interface de teclado),
/// e abre cada aparelho como o `PointerDevice` do LinearMouse, sem pedir "Monitoramento de Entrada".
/// Roda na thread principal.
public final class DeviceMonitor {
    private let onChange: ([ConnectedDevice]) -> Void
    private var manager: IOHIDManager?
    private var devices: [IOHIDDevice: ConnectedDevice] = [:]
    private var order: [IOHIDDevice] = []
    /// Aparelhos que o IOKit ainda não deixou abrir (acontece logo depois de acordar ou sem permissão).
    private var notOpened = Set<IOHIDDevice>()

    public private(set) var lastActive: DeviceKey?

    public var connected: [ConnectedDevice] { order.compactMap { devices[$0] } }

    public init(onChange: @escaping ([ConnectedDevice]) -> Void) {
        self.onChange = onChange
    }

    deinit { stop() }

    public func start() {
        guard manager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager
        let matches = [
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse],
            [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Pointer],
        ] as CFArray
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.matched, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.removed, context)
        // Não chama IOHIDManagerOpen: cada aparelho é aberto sozinho em `add`, como no LinearMouse.
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    public func stop() {
        guard let manager else { return }
        for device in order { close(device) }
        devices.removeAll()
        order.removeAll()
        notOpened.removeAll()
        lastActive = nil
        IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        self.manager = nil
    }

    // MARK: - Regras (testadas)

    /// `Device.inputValueCallback` do LinearMouse: X/Y/Z diferente de zero ou qualquer botão.
    /// Mais a roda e o AC Pan diferentes de zero, porque o teclado (mouse keys do QMK) às vezes só rola.
    static func isActivity(usagePage: Int, usage: Int, value: Int) -> Bool {
        switch usagePage {
        case kHIDPage_GenericDesktop:
            switch usage {
            case kHIDUsage_GD_X, kHIDUsage_GD_Y, kHIDUsage_GD_Z, kHIDUsage_GD_Wheel: return value != 0
            default: return false
            }
        case kHIDPage_Consumer:
            return usage == kHIDUsage_Csmr_ACPan && value != 0
        case kHIDPage_Button:
            return true
        default:
            return false
        }
    }

    static func key(vendorID: Int?, productID: Int?, serial: String?) -> DeviceKey {
        DeviceKey(vendorID: vendorID ?? 0, productID: productID ?? 0,
                  serial: serial.flatMap { $0.isEmpty ? nil : $0 })
    }

    static func key(of device: IOHIDDevice) -> DeviceKey {
        key(vendorID: IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int,
            productID: IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int,
            serial: IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String)
    }

    // MARK: - Callbacks do IOKit

    private static let matched: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue().add(device)
    }

    private static let removed: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue().remove(device)
    }

    private static let inputValue: IOHIDValueCallback = { context, _, _, value in
        guard let context else { return }
        Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue().input(value)
    }

    /// Só o que `isActivity` usa. Alguns teclados juntam mouse e teclas na mesma interface:
    /// sem este filtro, o IOKit entregaria as teclas também.
    static let inputMatches: [[String: Int]] = [
        [kIOHIDElementUsagePageKey: kHIDPage_GenericDesktop, kIOHIDElementUsageKey: kHIDUsage_GD_X],
        [kIOHIDElementUsagePageKey: kHIDPage_GenericDesktop, kIOHIDElementUsageKey: kHIDUsage_GD_Y],
        [kIOHIDElementUsagePageKey: kHIDPage_GenericDesktop, kIOHIDElementUsageKey: kHIDUsage_GD_Z],
        [kIOHIDElementUsagePageKey: kHIDPage_GenericDesktop, kIOHIDElementUsageKey: kHIDUsage_GD_Wheel],
        [kIOHIDElementUsagePageKey: kHIDPage_Consumer, kIOHIDElementUsageKey: kHIDUsage_Csmr_ACPan],
        [kIOHIDElementUsagePageKey: kHIDPage_Button],
    ]

    private func add(_ device: IOHIDDevice) {
        // As duas regras (Mouse e Pointer) casam com o mesmo aparelho: entra uma vez só.
        guard devices[device] == nil else { return }
        let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "(sem nome)"
        devices[device] = ConnectedDevice(key: Self.key(of: device), name: name)
        order.append(device)

        // Como `PointerDevice.init`: abre sem exclusividade e ouve os valores de entrada.
        IOHIDDeviceSetInputValueMatchingMultiple(device, Self.inputMatches as CFArray)
        IOHIDDeviceRegisterInputValueCallback(device, Self.inputValue, Unmanaged.passUnretained(self).toOpaque())
        if !open(device, name: name) {
            for delay in [1.0, 3.0, 10.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.retryFailedOpens() }
            }
        }
        onChange(connected)
    }

    /// Tenta abrir de novo o que falhou. Chamado com atraso, ao acordar e quando a permissão chega.
    public func retryFailedOpens() {
        for device in notOpened { open(device, name: devices[device]?.name ?? "") }
    }

    @discardableResult
    private func open(_ device: IOHIDDevice, name: String) -> Bool {
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        if result == kIOReturnSuccess { notOpened.remove(device); return true }
        notOpened.insert(device)
        NSLog("BetterMouse: IOHIDDeviceOpen falhou para %@ (0x%08x); vou tentar de novo.",
              name, UInt32(bitPattern: result))
        return false
    }

    private func remove(_ device: IOHIDDevice) {
        guard let gone = devices.removeValue(forKey: device) else { return }
        order.removeAll { $0 == device }
        notOpened.remove(device)
        close(device)
        if lastActive == gone.key, !devices.values.contains(where: { $0.key == gone.key }) {
            lastActive = nil
        }
        onChange(connected)
    }

    private func close(_ device: IOHIDDevice) {
        IOHIDDeviceRegisterInputValueCallback(device, nil, nil)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func input(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let device = IOHIDElementGetDevice(element)
        guard let key = devices[device]?.key, key != lastActive else { return }
        guard Self.isActivity(usagePage: Int(IOHIDElementGetUsagePage(element)),
                              usage: Int(IOHIDElementGetUsage(element)),
                              value: IOHIDValueGetIntegerValue(value)) else { return }
        lastActive = key
    }
}
