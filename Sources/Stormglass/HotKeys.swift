import Carbon.HIToolbox
import Foundation

/// Global shortcuts through Carbon: the only API that reports press and release without
/// asking for Accessibility or Input Monitoring.
@MainActor
final class HotKeys {
    enum Key: UInt32 { case main = 1, expanded, escape }

    var onPress: (Key, TimeInterval) -> Void = { _, _ in }
    var onRelease: (Key, TimeInterval) -> Void = { _, _ in }

    private static let signature: OSType = 0x5374_726D // "Strm"
    private var refs: [Key: EventHotKeyRef] = [:]

    init() {
        var specs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        // Never removed: the one instance lives as long as the process.
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.signature == HotKeys.signature, let key = Key(rawValue: id.id) else { return OSStatus(eventNotHandledErr) }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            // The event's own time, so a busy main thread cannot turn a tap into a hold.
            let time = GetEventTime(event)
            let address = UInt(bitPattern: context)
            MainActor.assumeIsolated {
                let me = Unmanaged<HotKeys>.fromOpaque(UnsafeRawPointer(bitPattern: address)!).takeUnretainedValue()
                pressed ? me.onPress(key, time) : me.onRelease(key, time)
            }
            return noErr
        }, specs.count, &specs, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    @discardableResult
    func register(_ key: Key, _ shortcut: Shortcut) -> Bool {
        unregister(key)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: key.rawValue),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[key] = ref
        return true
    }

    func unregister(_ key: Key) {
        if let ref = refs.removeValue(forKey: key) { UnregisterEventHotKey(ref) }
    }

    /// False only if another app holds the shortcut exclusively. True proves nothing: ordinary registrations,
    /// like the ones above, are invisible here, and so are apps that watch the keyboard in other ways.
    static func seemsFree(_ shortcut: Shortcut) -> Bool {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: signature, id: 99),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        if let ref { UnregisterEventHotKey(ref) }
        return status == noErr
    }
}
