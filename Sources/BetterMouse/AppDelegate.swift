import AppKit
import BetterMouseCore
import BetterMouseSystem

/// Liga as peças: ajustes gravados, motor de rolagem, tap, cursor, barra de menus e janela.
/// Toda mudança de ajuste passa por `store.onChange` e vale na hora, sem reiniciar.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store: SettingsStore
    let monitor: DeviceMonitor
    let engine: ScrollEngine
    let tap: EventTap
    private(set) var permission: AccessibilityWatcher!
    private let writer: HIDServiceWriter?
    private let pointer: PointerApplier?
    /// Prévia da janela (BETTERMOUSE_PREVIEW=1): sem tap e sem mexer no cursor.
    let preview: Bool

    private var statusItem: StatusItem?
    private var settingsWindow: SettingsWindowController?
    /// Último ajuste de cursor gravado em cada aparelho conectado (evita regravar a cada mudança de rolagem).
    private var appliedPointer: [DeviceKey: PointerSettings] = [:]
    private var connectedKeys = Set<DeviceKey>()
    private var observers: [NSObjectProtocol] = []
    private var didShutdown = false
    static let pointerOriginalsKey = "pointer.originals"

    init(defaults: UserDefaults, preview: Bool) {
        self.preview = preview
        let store = SettingsStore(defaults: defaults)
        self.store = store
        let writer = preview ? nil : HIDServiceWriter()
        self.writer = writer
        pointer = writer.map {
            PointerApplier(writer: $0, saved: defaults.data(forKey: Self.pointerOriginalsKey),
                           persist: { defaults.set($0, forKey: Self.pointerOriginalsKey) })
        }
        var onDevices: (([ConnectedDevice]) -> Void)?
        let monitor = DeviceMonitor(onChange: { onDevices?($0) })
        self.monitor = monitor
        let engine = ScrollEngine(
            settings: { store.settings },
            deviceForEvent: { monitor.lastActive },
            clock: FrameClock(),
            emitter: ScrollEmitter(post: { $0.post(tap: .cgSessionEventTap) })
        )
        self.engine = engine
        // Eventos emitidos dentro do callback (regra do clique) saem por CGEventTapPostEvent, antes do clique.
        tap = EventTap(handler: { event, postAhead in engine.handle(event, postAhead: postAhead) })
        super.init()
        permission = AccessibilityWatcher(tap: tap, beforeStop: { engine.stop() }) { [weak self] in
            self?.permissionChanged()
        }
        onDevices = { [weak self] devices in
            MainActor.assumeIsolated { self?.devicesChanged(devices) }
        }
        store.onChange = { [weak self] old, new in self?.settingsChanged(from: old, to: new) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // O serviço de ponteiro pode surgir depois do aparelho: grava de novo quando ele aparece.
        writer?.onServiceAdded = { [weak self] key in
            MainActor.assumeIsolated { self?.applyPointer(to: key, force: true) }
        }
        writer?.start()
        monitor.start()
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.monitor.retryFailedOpens()
                self?.reapplyAllPointers()
            }
        })
        watchSession()
        // Aquece a consulta do app sob o cursor (a primeira chamada é mais lenta) antes do primeiro gesto.
        _ = TargetApp.bundleID(at: .zero)
        if !preview { permission.start() }
        statusItem = StatusItem(app: self)
        NSApp.mainMenu = Self.keyMenu()
        if preview { openSettings() }
        // Sem permissão (primeira vez): abre os ajustes na página que explica e pede a permissão.
        // Sem isso, um app só de barra de menus não mostra nada e parece não ter aberto.
        if !preview && !permission.tapRunning { openSettings(page: .general) }
        if preview, let dir = ProcessInfo.processInfo.environment["BETTERMOUSE_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.settingsWindow?.snapshot(to: dir) { NSApp.terminate(nil) }
            }
        }
    }

    /// Abrir o app de novo (Finder, Spotlight) mostra os ajustes: o ícone da barra de menus pode estar escondido.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return true
    }

    private func watchSession() {
        let center = NSWorkspace.shared.notificationCenter
        func on(_ c: NotificationCenter, _ name: Notification.Name, _ run: @escaping @MainActor (AppController, String?) -> Void) {
            observers.append(c.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                MainActor.assumeIsolated { if let self { run(self, bundleID) } }
            })
        }
        // Troca rápida de usuário: o outro usuário recebe o cursor original.
        on(center, NSWorkspace.sessionDidResignActiveNotification) { app, _ in
            app.engine.stop()
            app.pointer?.restoreAll()
            app.appliedPointer.removeAll()
        }
        on(center, NSWorkspace.sessionDidBecomeActiveNotification) { app, _ in app.reapplyAllPointers() }
        // Os Ajustes do Sistema podem regravar a velocidade do cursor: ao sair deles, grava a escolhida de novo.
        on(center, NSWorkspace.didDeactivateApplicationNotification) { app, left in
            if left == "com.apple.systempreferences" { app.reapplyAllPointers() }
        }
        // Tela desligada no meio da animação: o relógio de quadros pode parar; encerra o gesto.
        on(.default, NSApplication.didChangeScreenParametersNotification) { app, _ in app.engine.stop() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        shutdown()
    }

    /// Fecha o gesto, desliga o tap e devolve o cursor original. Pode ser chamado mais de uma vez.
    func shutdown() {
        guard !didShutdown else { return }
        didShutdown = true
        permission.shutdown()
        engine.stop()
        tap.stop()
        PointerShutdown.run(applier: pointer, stopWriter: { writer?.stop() }, stopMonitor: { monitor.stop() })
    }

    /// "Sair": restaura primeiro e só depois pede o terminate.
    func quit() {
        shutdown()
        NSApp.terminate(nil)
    }

    // MARK: - Ajustes

    private func settingsChanged(from old: AppSettings, to new: AppSettings) {
        // Pausar com um gesto aberto: fecha o gesto antes (nenhum app fica com a rolagem presa).
        if new.paused && !old.paused { engine.stop() }
        for key in connectedKeys { applyPointer(to: key, force: false) }
        statusItem?.refresh()
        settingsWindow?.refresh()
    }

    /// Pausado = não mexe (o PointerApplier devolve os valores originais).
    private func pointerSettings(for key: DeviceKey) -> PointerSettings {
        store.settings.paused ? PointerSettings() : store.settings.settings(for: key).pointer
    }

    private func applyPointer(to key: DeviceKey, force: Bool) {
        let wanted = pointerSettings(for: key)
        guard force || appliedPointer[key] != wanted else { return }
        pointer?.apply(wanted, to: key)
        appliedPointer[key] = wanted
    }

    private func reapplyAllPointers() {
        for key in connectedKeys { applyPointer(to: key, force: true) }
    }

    private func devicesChanged(_ devices: [ConnectedDevice]) {
        let keys = Set(devices.map(\.key))
        let arrived = keys.subtracting(connectedKeys)
        // Ao (re)conectar o macOS volta aos padrões dele: esquecer o que foi gravado força gravar de novo.
        for key in connectedKeys.symmetricDifference(keys) { appliedPointer[key] = nil }
        connectedKeys = keys
        // Aparelho novo entra nos ajustes com os padrões e o nome dele (o onChange pode já gravar o cursor).
        for d in devices where arrived.contains(d.key) { store.registerIfNew(key: d.key, name: d.name) }
        for key in arrived { applyPointer(to: key, force: false) }
        settingsWindow?.refresh()
    }

    private func permissionChanged() {
        monitor.retryFailedOpens()
        statusItem?.refresh()
        settingsWindow?.refresh()
    }

    // MARK: - Janela

    /// App de barra de menus não mostra menu, mas os atalhos (⌘W, ⌘Q, copiar e colar no campo) precisam dele.
    private static func keyMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Sair do BetterMouse", action: #selector(AppController.quitFromMenu(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Editar")
        edit.addItem(withTitle: "Desfazer", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Recortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Colar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Selecionar tudo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Janela")
        window.addItem(withTitle: "Fechar", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)
        return main
    }

    /// Velocidade atual do aparelho (0…1), lida do macOS. Usada ao ligar "Definir a velocidade",
    /// para o cursor não mudar de repente.
    func currentSpeed(of key: DeviceKey) -> Double? {
        guard let raw = writer?.get("HIDPointerResolution", for: key), raw > 0 else { return nil }
        return PointerSpeed.speed(fromResolution: Double(raw) / 65_536)
    }

    @objc func quitFromMenu(_ sender: Any?) { quit() }

    func openSettings(page: SettingsModel.Page? = nil) {
        if settingsWindow == nil {
            let w = SettingsWindowController(app: self)
            w.window?.delegate = self
            settingsWindow = w
        }
        if let page { settingsWindow?.model.page = page }
        NSApp.activate()
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.makeKeyAndOrderFront(nil)
    }

    /// A janela é solta ao fechar: nada dela fica na memória.
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow?.window else { return }
        settingsWindow = nil
        if preview { NSApp.terminate(nil) }
    }
}
