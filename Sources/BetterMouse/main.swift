import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// Prévia da janela de ajustes para conferir o visual: sem tap, sem mexer no cursor e com ajustes à parte.
let preview = ProcessInfo.processInfo.environment["BETTERMOUSE_PREVIEW"] == "1"
let defaults = preview ? UserDefaults(suiteName: "dev.marcofilho.bettermouse.preview")! : .standard
let controller = AppController(defaults: defaults, preview: preview)
app.delegate = controller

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
