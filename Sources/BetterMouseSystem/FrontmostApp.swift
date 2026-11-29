import AppKit

/// Bundle id do app da frente, guardado em cache. Atualiza só quando o macOS avisa que outro app ficou na frente,
/// para o motor não consultar o NSWorkspace a cada clique.
final class FrontmostApp {
    private(set) var bundleID: String?
    private var observer: NSObjectProtocol?

    init() {
        bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.bundleID = app?.bundleIdentifier
        }
    }

    deinit {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }
}
