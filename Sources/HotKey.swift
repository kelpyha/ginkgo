import Carbon.HIToolbox

/// Command-G, registered only while a file is being dragged.
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onPress: () -> Void = {}

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue().onPress()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    var isEnabled: Bool = false {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled {
                let id = EventHotKeyID(signature: OSType(0x4C454146), id: 1)
                RegisterEventHotKey(UInt32(kVK_ANSI_G), UInt32(cmdKey), id, GetApplicationEventTarget(), 0, &ref)
            } else if let r = ref {
                UnregisterEventHotKey(r)
                ref = nil
            }
        }
    }
}
