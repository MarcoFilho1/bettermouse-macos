import AppKit
import ApplicationServices
import BetterMouseSystem

/// Liga o event tap assim que houver permissão de Acessibilidade, sem precisar abrir o app de novo.
/// Sem permissão: tenta de novo a cada 2 s e quando o app fica ativo. Com o tap ligado, nenhum timer fica vivo.
@MainActor
final class AccessibilityWatcher {
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    private let tap: EventTap
    private let onChange: () -> Void
    private var timer: Timer?
    private var activeObserver: NSObjectProtocol?
    private(set) var tapRunning = false

    init(tap: EventTap, onChange: @escaping () -> Void) {
        self.tap = tap
        self.onChange = onChange
    }

    /// O processo tem a permissão (pode ser verdade antes de o tap ligar).
    static var isTrusted: Bool { AXIsProcessTrusted() }

    func start() {
        if tryStart() { return }
        NSLog("BetterMouse: sem permissão de Acessibilidade; tentando de novo até ela ser dada.")
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.tryStart() }
        }
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.tryStart() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let o = activeObserver { NotificationCenter.default.removeObserver(o) }
        activeObserver = nil
    }

    @discardableResult
    private func tryStart() -> Bool {
        guard !tapRunning else { return true }
        guard tap.start() else { return false }
        tapRunning = true
        stop()
        onChange()
        return true
    }

    /// Põe o BetterMouse na lista da Acessibilidade (o macOS mostra o pedido) e abre o painel certo.
    static func openSettings() {
        let prompt = "AXTrustedCheckOptionPrompt"   // kAXTrustedCheckOptionPrompt (var global, recusada pelo Swift 6)
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        NSWorkspace.shared.open(settingsURL)
    }
}
