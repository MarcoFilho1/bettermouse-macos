import AppKit
import SwiftUI

/// Janela de ajustes (SwiftUI dentro de uma NSWindow). É criada ao abrir e solta ao fechar.
@MainActor
final class SettingsWindowController: NSWindowController {
    let model: SettingsModel

    init(app: AppController) {
        model = SettingsModel(app: app)
        let host = NSHostingController(rootView: SettingsView(model: model))
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.title = "BetterMouse"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.toolbar = NSToolbar(identifier: "ajustes")
        window.setContentSize(NSSize(width: 780, height: 600))
        window.contentMinSize = NSSize(width: 720, height: 540)
        window.isReleasedWhenClosed = false   // quem solta é o AppController (settingsWindow = nil)
        window.setFrameAutosaveName("BetterMouseAjustes")
        super.init(window: window)
        if let h = ProcessInfo.processInfo.environment["BETTERMOUSE_SNAPSHOT_HEIGHT"].flatMap(Double.init) {
            window.setContentSize(NSSize(width: 780, height: h)); window.center(); return
        }
        if window.frameAutosaveName.isEmpty || !window.setFrameUsingName("BetterMouseAjustes") { window.center() }
    }

    required init?(coder: NSCoder) { fatalError("sem storyboard") }

    func refresh() { model.refresh() }

    /// Grava cada página como PNG (prévia sem captura de tela). Uma página por volta do run loop.
    func snapshot(to dir: String, done: @escaping () -> Void) {
        let pages = SettingsModel.Page.allCases
        func shoot(_ i: Int) {
            guard i < pages.count else { shootSheet(); return }
            model.page = pages[i]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                MainActor.assumeIsolated {
                    // A janela é do próprio processo: capturar não pede permissão de gravação da tela.
                    if let n = self?.window?.windowNumber,
                       let img = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(n), [.boundsIgnoreFraming]) {
                        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                            .write(to: URL(fileURLWithPath: "\(dir)/\(i)-\(pages[i].rawValue).png"))
                    }
                    shoot(i + 1)
                }
            }
        }
        func shootSheet() {
            model.page = .scroll
            model.showFineTuning = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                MainActor.assumeIsolated {
                    if let n = self?.window?.attachedSheet?.windowNumber,
                       let img = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(n), [.boundsIgnoreFraming]) {
                        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                            .write(to: URL(fileURLWithPath: "\(dir)/5-ajuste-fino.png"))
                    }
                    // Com a folha aberta o app não termina: fecha antes.
                    self?.model.showFineTuning = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { done() }
                }
            }
        }
        shoot(0)
    }
}
