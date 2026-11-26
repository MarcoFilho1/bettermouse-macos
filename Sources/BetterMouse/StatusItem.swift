import AppKit

/// Ícone da barra de menus. O menu é montado na hora de abrir, sempre com o estado atual.
@MainActor
final class StatusItem: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private unowned let app: AppController

    init(app: AppController) {
        self.app = app
        super.init()
        item.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "BetterMouse")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    /// Pausado ou sem permissão: o ícone fica apagado.
    func refresh() {
        item.button?.appearsDisabled = app.store.settings.paused || !app.permission.tapRunning
        item.button?.toolTip = app.store.settings.paused ? "BetterMouse pausado"
            : (app.permission.tapRunning ? "BetterMouse" : "BetterMouse: falta a permissão de Acessibilidade")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !app.permission.tapRunning {
            let warn = NSMenuItem(title: "Falta a permissão de Acessibilidade", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
            menu.addItem(entry("Dar permissão…", #selector(givePermission)))
            menu.addItem(.separator())
        }
        menu.addItem(entry("Abrir ajustes…", #selector(openSettings), key: ","))
        menu.addItem(entry(app.store.settings.paused ? "Retomar" : "Pausar", #selector(togglePause)))
        menu.addItem(.separator())
        menu.addItem(entry("Sair", #selector(quit), key: "q"))
    }

    private func entry(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func givePermission() { AccessibilityWatcher.openSettings() }
    @objc private func openSettings() { app.openSettings() }
    @objc private func togglePause() { app.store.settings.paused.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
}
