import AppKit
import BetterMouseCore
import BetterMouseSystem

/// Fecha o gesto aberto antes de o app sair, para nenhum app ficar com a rolagem presa.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine: ScrollEngine
    let tap: EventTap

    init(engine: ScrollEngine, tap: EventTap) {
        self.engine = engine
        self.tap = tap
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
        tap.stop()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let settings = AppSettings.initial
let engine = ScrollEngine(
    settings: { settings },
    deviceForEvent: { nil },   // Tarefa 7 identifica o aparelho
    clock: FrameClock(),
    emitter: ScrollEmitter(post: { $0.post(tap: .cgSessionEventTap) })
)
// Eventos emitidos dentro do callback (regra do clique) saem por CGEventTapPostEvent, antes do clique.
let tap = EventTap(handler: { event, postAhead in engine.handle(event, postAhead: postAhead) })
let delegate = AppDelegate(engine: engine, tap: tap)
app.delegate = delegate

if !tap.start() {
    print("BetterMouse: sem permissão de Acessibilidade. Ligue o BetterMouse em Ajustes do Sistema → Privacidade e Segurança → Acessibilidade e abra o app de novo.")
}

// Ícone mínimo com "Sair" (a Tarefa 9 faz o menu completo).
let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
statusItem.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "BetterMouse")
let menu = NSMenu()
menu.addItem(NSMenuItem(title: "Sair do BetterMouse", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
statusItem.menu = menu

// SIGTERM/SIGINT (kill, Ctrl-C) também fecham o gesto antes de sair.
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
let signalSources = [SIGTERM, SIGINT].map { sig in
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { MainActor.assumeIsolated { app.terminate(nil) } }
    s.resume()
    return s
}

app.run()
