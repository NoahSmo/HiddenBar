import Carbon.HIToolbox

/// Raccourci global ⌃⌥⌘H. L'API Carbon ne demande aucune autorisation,
/// contrairement à un moniteur clavier global (Accessibilité).
@MainActor
final class HotKey {
    static let label = "⌃⌥⌘H"

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: @MainActor () -> Void

    init(action: @escaping @MainActor () -> Void) {
        self.action = action
    }

    /// Renvoie `false` si le raccourci n'a pas pu être enregistré.
    func setEnabled(_ enabled: Bool) -> Bool {
        guard enabled else {
            if let hotKey { UnregisterEventHotKey(hotKey) }
            hotKey = nil
            return true
        }
        guard hotKey == nil else { return true }
        installHandler()
        let id = EventHotKeyID(signature: 0x4844_4252, id: 1) // "HDBR"
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey | cmdKey),
            id, GetApplicationEventTarget(), 0, &hotKey
        )
        return status == noErr
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // L'instance vit aussi longtemps que l'app : pointeur non retenu sans risque.
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { hotKey.action() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
