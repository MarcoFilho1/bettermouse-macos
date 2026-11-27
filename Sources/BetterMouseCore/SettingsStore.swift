import Foundation

/// Uma parte dos ajustes de um aparelho, com o seu botão "Voltar ao padrão".
/// `.lineMode` = só a lista de apps por linha e a altura da linha (o resto da rolagem fica).
public enum SettingsSection: Sendable { case scroll, lineMode, pointer, buttons }

/// Guarda os ajustes no UserDefaults (JSON na chave "settings.v1") a cada mudança.
/// Dado ilegível → `AppSettings.initial`. Campo que falta → valor padrão (decodificação tolerante).
public final class SettingsStore {
    public static let key = "settings.v1"

    private let defaults: UserDefaults

    /// Chamado depois de cada mudança, com o valor antigo e o novo.
    public var onChange: ((AppSettings, AppSettings) -> Void)?

    public var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) {
                defaults.set(data, forKey: Self.key)
            }
            onChange?(oldValue, settings)
        }
    }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = saved
        } else {
            settings = .initial
        }
    }

    /// Padrão de fábrica do aparelho: o dele em `AppSettings.initial` ou o de aparelho novo.
    public static func factoryDefault(for key: DeviceKey?) -> DeviceSettings {
        guard let key else { return AppSettings.initial.newDeviceDefaults }
        return AppSettings.initial.devices[key] ?? AppSettings.initial.newDeviceDefaults
    }

    /// Volta uma parte ao padrão de fábrica. `key == nil` = os ajustes de aparelho novo. O nome fica.
    public func reset(_ section: SettingsSection, for key: DeviceKey?) {
        let factory = Self.factoryDefault(for: key)
        var device = key.map { settings.settings(for: $0) } ?? settings.newDeviceDefaults
        switch section {
        case .scroll: device.scroll = factory.scroll
        case .lineMode:
            device.scroll.lineModeApps = factory.scroll.lineModeApps
            device.scroll.lineModePointsPerLine = factory.scroll.lineModePointsPerLine
        case .pointer: device.pointer = factory.pointer
        case .buttons: device.universalBackForward = factory.universalBackForward
        }
        if let key { settings.devices[key] = device } else { settings.newDeviceDefaults = device }
    }

    public func resetScroll(for key: DeviceKey) { reset(.scroll, for: key) }
    public func resetPointer(for key: DeviceKey) { reset(.pointer, for: key) }
    public func resetButtons(for key: DeviceKey) { reset(.buttons, for: key) }

    /// Aparelho novo entra com `newDeviceDefaults` e o nome dele. Devolve true se entrou agora.
    @discardableResult
    public func registerIfNew(key: DeviceKey, name: String) -> Bool {
        guard settings.devices[key] == nil else { return false }
        var device = settings.newDeviceDefaults
        device.name = name
        settings.devices[key] = device
        return true
    }
}
