import AppKit
import BetterMouseCore
import Observation
import SwiftUI

/// Estado da janela de ajustes. Lê e grava direto no `SettingsStore` do app;
/// `refresh()` (chamado pelo AppController a cada mudança) faz as vistas lerem de novo.
@MainActor
@Observable
final class SettingsModel {
    enum Page: String, CaseIterable, Identifiable {
        case scroll, lineMode, pointer, buttons, general
        var id: String { rawValue }

        var title: String {
            switch self {
            case .scroll: "Rolagem"
            case .lineMode: "Terminais"
            case .pointer: "Cursor"
            case .buttons: "Botões"
            case .general: "Geral"
            }
        }

        var symbol: String {
            switch self {
            case .scroll: "arrow.up.and.down"
            case .lineMode: "terminal.fill"
            case .pointer: "cursorarrow"
            case .buttons: "arrow.left.arrow.right"
            case .general: "gearshape.fill"
            }
        }

        var tint: Color {
            switch self {
            case .scroll: Color(red: 0.11, green: 0.66, blue: 0.47)
            case .lineMode: Color(white: 0.28)
            case .pointer: .blue
            case .buttons: .orange
            case .general: .gray
            }
        }

        /// Páginas que valem para o aparelho escolhido.
        var perDevice: Bool { self != .general }
    }

    struct DeviceEntry: Identifiable, Hashable {
        let key: DeviceKey?
        let name: String
        let connected: Bool
        let symbol: String
        var id: String { key.map { "\($0.vendorID)-\($0.productID)-\($0.serial ?? "")" } ?? "novos" }
    }

    @ObservationIgnored private unowned let app: AppController
    var page: Page = .scroll
    var selection: DeviceKey?
    var showFineTuning = false
    var confirmForget = false
    private var revision = 0

    init(app: AppController) {
        self.app = app
        selection = Self.initialSelection(app)
    }

    func refresh() {
        revision += 1
        if let sel = selection, app.store.settings.devices[sel] == nil { selection = Self.initialSelection(app) }
    }

    private static func initialSelection(_ app: AppController) -> DeviceKey? {
        let devices = app.store.settings.devices
        // Primeiro um aparelho conectado que o BetterMouse ajusta (com velocidade definida), depois o último usado.
        if let k = app.monitor.connected.first(where: { devices[$0.key]?.pointer.speed != nil })?.key { return k }
        if let k = app.monitor.lastActive, devices[k] != nil { return k }
        if let k = app.monitor.connected.first(where: { devices[$0.key] != nil })?.key { return k }
        if let k = devices.keys.sorted(by: { devices[$0]!.name < devices[$1]!.name })
            .first(where: { devices[$0]!.pointer.speed != nil }) { return k }
        return devices.keys.sorted { devices[$0]!.name < devices[$1]!.name }.first
    }

    // MARK: - Leitura

    var settings: AppSettings { _ = revision; return app.store.settings }

    var device: DeviceSettings {
        guard let key = selection else { return settings.newDeviceDefaults }
        return settings.settings(for: key)
    }

    var scroll: ScrollSettings { device.scroll }
    var style: ScrollStyle { ScrollStyle.detect(scroll) }

    var devices: [DeviceEntry] {
        _ = revision
        let s = settings
        let connected = Set(app.monitor.connected.map(\.key))
        let keys = s.devices.keys.sorted {
            let a = connected.contains($0), b = connected.contains($1)
            if a != b { return a }
            return s.devices[$0]!.name.localizedCaseInsensitiveCompare(s.devices[$1]!.name) == .orderedAscending
        }
        var list = keys.map { k in
            DeviceEntry(key: k, name: Self.displayName(s.devices[k]!.name), connected: connected.contains(k),
                        symbol: Self.symbol(for: k, s.devices[k]!))
        }
        list.append(DeviceEntry(key: nil, name: "Aparelhos novos", connected: false, symbol: "plus.circle"))
        return list
    }

    var selectedEntry: DeviceEntry {
        devices.first { $0.key == selection } ?? devices.last!
    }

    /// Nomes do macOS que não dizem nada para quem lê.
    static func displayName(_ raw: String) -> String {
        if raw.localizedCaseInsensitiveContains("Apple Internal") { return "Trackpad do Mac" }
        return raw
    }

    private static func symbol(for key: DeviceKey, _ d: DeviceSettings) -> String {
        let name = d.name.lowercased()
        if name.contains("trackpad") || name.contains("internal") { return "laptopcomputer" }
        if d.isKeyboard { return "keyboard" }
        return "computermouse"
    }

    var permissionOK: Bool { _ = revision; return app.preview || app.permission.tapRunning }
    var permissionTrusted: Bool { AccessibilityWatcher.isTrusted }
    var isPreview: Bool { app.preview }
    var paused: Bool { settings.paused }

    // MARK: - Escrita

    func edit(_ change: (inout DeviceSettings) -> Void) {
        var s = app.store.settings
        if let key = selection {
            var d = s.settings(for: key)
            change(&d)
            s.devices[key] = d
        } else {
            change(&s.newDeviceDefaults)
        }
        app.store.settings = s
    }

    func scroll<T>(_ path: WritableKeyPath<ScrollSettings, T>) -> Binding<T> {
        Binding(get: { self.scroll[keyPath: path] },
                set: { v in self.edit { $0.scroll[keyPath: path] = v } })
    }

    func pointer<T>(_ path: WritableKeyPath<PointerSettings, T>) -> Binding<T> {
        Binding(get: { self.device.pointer[keyPath: path] },
                set: { v in self.edit { $0.pointer[keyPath: path] = v } })
    }

    var backForward: Binding<Bool> {
        Binding(get: { self.device.universalBackForward },
                set: { v in self.edit { $0.universalBackForward = v } })
    }

    /// Liga a velocidade fixa sem mudar nada no cursor: começa da velocidade que o aparelho já tem
    /// e mantém a aceleração do macOS ligada. Só o controle deslizante (ou a aceleração) muda o cursor depois.
    func setFixedSpeed(_ on: Bool) {
        guard on else { edit { $0.pointer.speed = nil }; return }
        if let saved = device.pointer.speed { edit { $0.pointer.speed = saved }; return }
        let start = selection.flatMap { app.currentSpeed(of: $0) } ?? 0.5
        edit {
            $0.pointer.speed = start
            $0.pointer.accelerationEnabled = true
        }
    }

    /// Aparelho escolhido está conectado (só os desconectados podem ser esquecidos).
    var selectionConnected: Bool { selectedEntry.connected }

    /// Esquece o aparelho escolhido e volta para o primeiro da lista.
    func forgetSelected() {
        guard let key = selection, !selectionConnected else { return }
        app.store.forget(key)
        selection = Self.initialSelection(app)
    }

    /// Trackpad e Magic Mouse rolam com fases próprias: o BetterMouse deixa a rolagem deles como está.
    var selectionIsContinuous: Bool {
        guard let key = selection else { return false }
        let name = device.name.lowercased()
        return name.contains("trackpad") || name.contains("internal") || name.contains("magic mouse")
            || key.vendorID == 0x05ac && name.contains("mouse")
    }

    func apply(_ style: ScrollStyle) { edit { style.apply(to: &$0.scroll) } }

    func reset(_ section: SettingsSection) { app.store.reset(section, for: selection) }

    func setPaused(_ on: Bool) { app.store.settings.paused = on }

    func setLaunchAtLogin(_ on: Bool) {
        LaunchAtLogin.set(on)
        refresh()
    }

    func openAccessibility() { AccessibilityWatcher.openSettings() }

    // MARK: - Apps por linha

    func addLineApp(_ bundleID: String) {
        guard !bundleID.isEmpty, !scroll.lineModeApps.contains(bundleID) else { return }
        edit { $0.scroll.lineModeApps.append(bundleID) }
    }

    func removeLineApp(_ bundleID: String) {
        edit { $0.scroll.lineModeApps.removeAll { $0 == bundleID } }
    }

    /// Nome e ícone de um app pelo bundle id (o nome cai no próprio id se o app não estiver instalado).
    static func appInfo(_ bundleID: String) -> (name: String, icon: NSImage?) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return (bundleID, nil)
        }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        return (name, NSWorkspace.shared.icon(forFile: url.path))
    }

    /// Apps abertos que ainda não estão na lista.
    var runningAppsToAdd: [(id: String, name: String, icon: NSImage?)] {
        let current = Set(scroll.lineModeApps)
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { a -> (String, String, NSImage?)? in
                guard let id = a.bundleIdentifier, !current.contains(id), seen.insert(id).inserted else { return nil }
                return (id, a.localizedName ?? id, a.icon)
            }
            .sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
            .map { (id: $0.0, name: $0.1, icon: $0.2) }
    }

    /// Escolhe um .app no Finder e devolve o bundle id dele.
    func pickAppFromFinder() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Adicionar"
        panel.message = "Escolha o app que rola por linhas inteiras (por exemplo, um terminal)."
        if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier {
            addLineApp(id)
        }
    }
}
