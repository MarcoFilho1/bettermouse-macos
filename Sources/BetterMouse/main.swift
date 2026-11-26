import AppKit
import BetterMouseCore
import BetterMouseSystem

/// Ao sair: fecha o gesto aberto (nenhum app fica com a rolagem presa) e devolve o cursor de cada aparelho
/// aos valores de antes, para o macOS (ou o LinearMouse) voltar limpo.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine: ScrollEngine
    let tap: EventTap
    let monitor: DeviceMonitor
    let pointer: PointerApplier?
    let writer: HIDServiceWriter?

    init(engine: ScrollEngine, tap: EventTap, monitor: DeviceMonitor, pointer: PointerApplier?, writer: HIDServiceWriter?) {
        self.engine = engine
        self.tap = tap
        self.monitor = monitor
        self.pointer = pointer
        self.writer = writer
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
        tap.stop()
        PointerShutdown.run(applier: pointer, stopWriter: { writer?.stop() }, stopMonitor: { monitor.stop() })
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let settings = AppSettings.initial

/// Ajuste do cursor de um aparelho. Pausado = não mexe (o PointerApplier devolve os originais).
func pointerSettings(for key: DeviceKey) -> PointerSettings {
    settings.paused ? PointerSettings() : settings.settings(for: key).pointer
}

// Cursor: grava velocidade/aceleração iguais às do LinearMouse ao conectar, ao reconectar e ao acordar.
let writer = HIDServiceWriter()
let pointer = writer.map { PointerApplier(writer: $0) }
var knownDevices = Set<DeviceKey>()
let monitor = DeviceMonitor(onChange: { devices in
    let keys = Set(devices.map(\.key))
    for key in keys.subtracting(knownDevices) {
        pointer?.deviceDidConnect(key, settings: pointerSettings(for: key))
    }
    knownDevices = keys
})
// O serviço de ponteiro pode surgir depois do aparelho: grava de novo quando ele aparece.
writer?.onServiceAdded = { key in pointer?.deviceDidConnect(key, settings: pointerSettings(for: key)) }
writer?.start()
monitor.start()

let wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
    forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
) { _ in
    MainActor.assumeIsolated {
        pointer?.systemDidWake(devices: monitor.connected.map(\.key), settings: pointerSettings(for:))
    }
}

let engine = ScrollEngine(
    settings: { settings },
    deviceForEvent: { monitor.lastActive },
    clock: FrameClock(),
    emitter: ScrollEmitter(post: { $0.post(tap: .cgSessionEventTap) })
)
// Aquece a consulta do app sob o cursor (a primeira chamada é mais lenta) antes do primeiro gesto.
_ = TargetApp.bundleID(at: .zero)
// Eventos emitidos dentro do callback (regra do clique) saem por CGEventTapPostEvent, antes do clique.
let tap = EventTap(handler: { event, postAhead in engine.handle(event, postAhead: postAhead) })
let delegate = AppDelegate(engine: engine, tap: tap, monitor: monitor, pointer: pointer, writer: writer)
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

// SIGTERM/SIGINT (kill, Ctrl-C) passam pelo mesmo applicationWillTerminate: fecham o gesto e restauram o cursor.
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
let signalSources = [SIGTERM, SIGINT].map { sig in
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { MainActor.assumeIsolated { app.terminate(nil) } }
    s.resume()
    return s
}

app.run()
