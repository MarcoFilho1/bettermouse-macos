import AppKit
import ApplicationServices
import BetterMouseSystem

/// Liga o event tap assim que houver permissão de Acessibilidade, sem precisar abrir o app de novo.
/// Sem permissão: tenta de novo a cada 2 s e quando o app fica ativo. Com o tap ligado, nenhum timer fica vivo:
/// só escuta o aviso do macOS de que a lista da Acessibilidade mudou. Se a permissão sair, desliga o tap
/// (um tap sem permissão pode travar a entrada) e volta a esperar.
@MainActor
final class AccessibilityWatcher {
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    private let tap: EventTap
    private let onChange: () -> Void
    /// Chamado antes de desligar o tap por falta de permissão (fecha um gesto aberto enquanto ainda dá).
    private let beforeStop: () -> Void
    private var timer: Timer?
    private var activeObserver: NSObjectProtocol?
    private var revokeObserver: NSObjectProtocol?
    private(set) var tapRunning = false

    init(tap: EventTap, beforeStop: @escaping () -> Void = {}, onChange: @escaping () -> Void) {
        self.tap = tap
        self.beforeStop = beforeStop
        self.onChange = onChange
        tap.onDisabled = { [weak self] in MainActor.assumeIsolated { self?.checkStillTrusted() } }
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

    /// Para tudo, inclusive a escuta de permissão retirada (ao sair do app).
    func shutdown() {
        stop()
        if let o = revokeObserver { DistributedNotificationCenter.default().removeObserver(o) }
        revokeObserver = nil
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
        watchForRevoke()
        onChange()
        return true
    }

    /// O macOS avisa (com.apple.accessibility.api) quando a lista da Acessibilidade muda.
    /// O valor de AXIsProcessTrusted atualiza um pouco depois do aviso.
    private func watchForRevoke() {
        guard revokeObserver == nil else { return }
        revokeObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            // O valor demora a mudar e não há aviso de quando: confere algumas vezes.
            for delay in [0.5, 1.5, 3.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    MainActor.assumeIsolated { self?.checkStillTrusted() }
                }
            }
        }
    }

    private func checkStillTrusted() {
        guard tapRunning, !Self.isTrusted else { return }
        NSLog("BetterMouse: a permissão de Acessibilidade saiu; tap desligado até ela voltar.")
        beforeStop()
        tap.stop()
        tapRunning = false
        onChange()
        start()
    }

    /// Põe o BetterMouse na lista da Acessibilidade (o macOS mostra o pedido) e abre o painel certo.
    static func openSettings() {
        let prompt = "AXTrustedCheckOptionPrompt"   // kAXTrustedCheckOptionPrompt (var global, recusada pelo Swift 6)
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        NSWorkspace.shared.open(settingsURL)
    }
}
