import Foundation
import ServiceManagement

/// "Abrir com o Mac" pelo SMAppService. Só funciona com o app montado (.app), não com o binário solto.
@MainActor
enum LaunchAtLogin {
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Devolve false se o macOS recusou.
    @discardableResult
    static func set(_ on: Bool) -> Bool {
        guard isAvailable else { return false }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            NSLog("BetterMouse: abrir com o Mac (%@) falhou: %@", on ? "ligar" : "desligar", "\(error)")
            return false
        }
    }
}
