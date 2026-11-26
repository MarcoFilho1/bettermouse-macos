import AppKit
import BetterMouseCore

/// App dono da janela sob o cursor. O motor chama uma vez por gesto (no primeiro passo), nunca por quadro.
/// Usa a lista de janelas do sistema (dono, posição e alpha não pedem permissão de Gravação de Tela),
/// como o LinearMouse. O campo eventTargetUnixProcessID do evento de rolagem não serve: no tap de sessão
/// ele não aponta de forma confiável para o app sob o cursor.
public enum TargetApp {
    private static let ownPID = ProcessInfo.processInfo.processIdentifier

    /// Bundle id do app sob `point` (coordenadas globais do CGEvent), ou nil.
    public static func bundleID(at point: CGPoint) -> String? {
        guard let pid = ownerPID(at: point) else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }

    static func ownerPID(at point: CGPoint) -> pid_t? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return nil }
        // Só a primeira janela que acerta o ponto interessa: lê a lista em ordem e para ao achar.
        for info in list {
            guard let pid = info[kCGWindowOwnerPID as String] as? Int32,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { continue }
            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
            let w = WindowSnapshot(ownerPID: pid, bounds: rect, alpha: alpha)
            if WindowHit.hits(w, point, excluding: ownPID) { return pid }
        }
        return nil
    }
}
