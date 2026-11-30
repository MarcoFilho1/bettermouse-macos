/// O que fazer com um botão lateral do mouse (voltar/avançar).
public enum BackForwardAction: Equatable, Sendable { case passThrough, swipe(SwipeSide), swallow }

/// Voltar e avançar em todo app. O Chrome e a maioria dos apps entendem os botões 3 e 4 sozinhos;
/// os apps da Apple (Safari, Finder…) e alguns outros só entendem o gesto de deslizar do trackpad.
/// Nesses, o botão vira o gesto. Mesma lista do LinearMouse.
public enum BackForward {
    public static let gestureApps = ["com.apple.*", "com.binarynights.ForkLift*", "org.mozilla.firefox", "com.operasoftware.Opera"]

    /// Começam com com.apple. mas repassam os botões do mouse (tela remota): o botão segue.
    static let exceptions: Set<String> = ["com.apple.ScreenSharing"]

    /// Botão 3 = voltar, botão 4 = avançar (números do CGEvent, a partir de 0).
    /// No `down` o botão vira o gesto; o `up` do mesmo botão some, para o app não receber um botão solto.
    public static func decide(button: Int, isDown: Bool, targetBundleID: String?, enabled: Bool) -> BackForwardAction {
        guard enabled, button == 3 || button == 4,
              let id = targetBundleID, usesGesture(id) else { return .passThrough }
        guard isDown else { return .swallow }
        return .swipe(button == 3 ? .left : .right)
    }

    static func usesGesture(_ bundleID: String) -> Bool {
        !exceptions.contains(bundleID) && gestureApps.contains { p in
            p.hasSuffix("*") ? bundleID.hasPrefix(String(p.dropLast())) : bundleID == p
        }
    }
}
