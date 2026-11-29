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

    /// Cópia do JSON que não deu para ler, guardada antes de qualquer gravação por cima.
    public static let unreadableBackupKey = "settings.v1.unreadable"

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: Self.key) else { settings = .initial; return }
        if let saved = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = saved
        } else {
            defaults.set(data, forKey: Self.unreadableBackupKey)
            settings = .initial
        }
    }

    /// Padrão de fábrica de uma parte: o de aparelho novo, ou o de teclado para um teclado.
    public static func factoryDefault(for current: DeviceSettings) -> DeviceSettings {
        var d = AppSettings.initial.newDeviceDefaults
        if current.isKeyboard { d.scroll = .keyboardDefault; d.isKeyboard = true }
        return d
    }

    /// Volta uma parte ao padrão de fábrica. `key == nil` = os ajustes de aparelho novo. O nome fica.
    public func reset(_ section: SettingsSection, for key: DeviceKey?) {
        var device = key.map { settings.settings(for: $0) } ?? settings.newDeviceDefaults
        let factory = Self.factoryDefault(for: device)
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

    /// Esquece um aparelho (só os desconectados aparecem com essa opção). Se ele voltar, entra como novo.
    public func forget(_ key: DeviceKey) {
        settings.devices[key] = nil
    }

    /// Aparelho novo entra com `newDeviceDefaults` e o nome dele. Devolve true se entrou agora.
    @discardableResult
    public func registerIfNew(key: DeviceKey, name: String) -> Bool {
        guard settings.devices[key] == nil else { return false }
        var device = settings.newDeviceDefaults
        device.name = name
        if DeviceSettings.looksLikeKeyboard(name) {
            device.isKeyboard = true
            device.scroll = .keyboardDefault
        }
        settings.devices[key] = device
        return true
    }
}
