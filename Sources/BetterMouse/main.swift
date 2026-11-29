import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// Prévia da janela de ajustes para conferir o visual: sem tap, sem mexer no cursor e com ajustes à parte.
let preview = ProcessInfo.processInfo.environment["BETTERMOUSE_PREVIEW"] == "1"
let defaults = preview ? UserDefaults(suiteName: "dev.marcofilho.bettermouse.preview")! : .standard
let controller = AppController(defaults: defaults, preview: preview)
app.delegate = controller

// SIGTERM/SIGINT/SIGHUP/SIGQUIT (kill, Ctrl-C, fim da sessão): fecham o gesto e restauram o cursor na hora,
// sem passar pelo terminate (que espera uma folha aberta fechar), e saem.
let quitSignals = [SIGTERM, SIGINT, SIGHUP, SIGQUIT]
for sig in quitSignals { signal(sig, SIG_IGN) }
let signalSources = quitSignals.map { sig in
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { MainActor.assumeIsolated { controller.shutdown(); exit(0) } }
    s.resume()
    return s
}

app.run()
