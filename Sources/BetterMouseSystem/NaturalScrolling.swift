import Foundation

/// Lê o ajuste "Rolagem natural" do macOS (com.apple.swipescrolldirection).
/// O NSEvent criado dentro do tap não traz isDirectionInvertedFromDevice confiável (vem false),
/// por isso o motor usa este ajuste. O valor fica em cache e muda quando o sistema avisa.
/// Uso só na thread principal.
public final class NaturalScrolling {
    public private(set) var isOn: Bool
    private var observer: NSObjectProtocol?

    public init() {
        isOn = Self.read()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("SwipeScrollDirectionDidChangeNotification"),
            object: nil, queue: .main
        ) { [weak self] _ in self?.isOn = Self.read() }
    }

    deinit {
        if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
    }

    private static func read() -> Bool {
        let key = "com.apple.swipescrolldirection" as CFString
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        // Sem valor gravado, o padrão do macOS é rolagem natural ligada.
        guard let v = CFPreferencesCopyAppValue(key, kCFPreferencesAnyApplication) else { return true }
        return (v as? Bool) ?? ((v as? NSNumber)?.boolValue ?? true)
    }
}
