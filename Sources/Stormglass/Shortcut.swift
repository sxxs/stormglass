import AppKit
import Carbon.HIToolbox

/// A key position plus modifiers, in Carbon's terms. The label follows the current keyboard layout.
struct Shortcut: Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let allModifiers = UInt32(controlKey | optionKey | shiftKey | cmdKey)

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers & Self.allModifiers
    }

    init(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        var carbon = 0
        if flags.contains(.control) { carbon |= controlKey }
        if flags.contains(.option) { carbon |= optionKey }
        if flags.contains(.shift) { carbon |= shiftKey }
        if flags.contains(.command) { carbon |= cmdKey }
        self.init(keyCode: UInt32(keyCode), modifiers: UInt32(carbon))
    }

    func has(_ modifier: Int) -> Bool { modifiers & UInt32(modifier) != 0 }

    /// The same shortcut with Shift, for three processes per row. None if Shift is already part of it.
    var withShift: Shortcut? {
        has(shiftKey) ? nil : Shortcut(keyCode: keyCode, modifiers: modifiers | UInt32(shiftKey))
    }

    /// Modifiers in the order macOS uses in menus.
    var symbols: String {
        (has(controlKey) ? "⌃" : "") + (has(optionKey) ? "⌥" : "")
            + (has(shiftKey) ? "⇧" : "") + (has(cmdKey) ? "⌘" : "")
    }

    var isFunctionKey: Bool { KeyNames.functionKeys[Int(keyCode)] != nil }

    enum Check: Equatable {
        case ok
        case warning(String)
        case rejected(String)
    }

    /// What can be judged without asking the system.
    var check: Check {
        if isFunctionKey, modifiers == 0 {
            return .warning("Other apps will no longer receive this key.")
        }
        if isFunctionKey { return .ok }
        if !has(controlKey), !has(optionKey), !has(cmdKey) {
            return .rejected("Add ⌃, ⌥ or ⌘.")
        }
        if !has(controlKey), !has(cmdKey), !KeyNames.typesNothing(Int(keyCode)) {
            return .warning("With ⌥ alone, this key can no longer type its special character.")
        }
        if modifiers == UInt32(cmdKey) {
            // ⌘Q, ⌘C, ⌘Space and the like would stop working in every app.
            return .rejected("Add ⌃, ⌥ or ⇧. With ⌘ alone, apps would lose this shortcut.")
        }
        if !has(controlKey), !has(optionKey) {
            return .warning("Many apps use ⌘ shortcuts themselves. This one will no longer reach them.")
        }
        return .ok
    }
}

@MainActor
extension Shortcut {
    /// ⌃⌥⌘M, wherever the current layout has its M.
    static var standard: Shortcut {
        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        let layout = KeyNames.currentLayout()
        let code = (0..<UInt32(128)).first { !KeyNames.isKeypad(Int($0)) && KeyNames.character($0, layout: layout) == "m" }
        return Shortcut(keyCode: code ?? UInt32(kVK_ANSI_M), modifiers: modifiers)
    }

    var keyName: String { KeyNames.name(keyCode, layout: KeyNames.currentLayout()) }

    var label: String { symbols + keyName }

    /// Whether macOS itself uses this shortcut (System Settings, Keyboard).
    var isUsedBySystem: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let entries = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains { entry in
            guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
                  let code = entry[kHISymbolicHotKeyCode] as? Int,
                  let mods = entry[kHISymbolicHotKeyModifiers] as? Int else { return false }
            return code == Int(keyCode) && UInt32(truncatingIfNeeded: mods) & Self.allModifiers == modifiers
        }
    }
}

enum KeyNames {
    static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
        kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
        kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    private static let named: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_ANSI_KeypadEnter: "⌤", kVK_Help: "Help",
    ]

    private static let keypad: Set<Int> = [
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4, kVK_ANSI_Keypad5,
        kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9, kVK_ANSI_KeypadDecimal,
        kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadMinus, kVK_ANSI_KeypadDivide, kVK_ANSI_KeypadEquals,
    ]

    static func isKeypad(_ code: Int) -> Bool { keypad.contains(code) }

    static func typesNothing(_ code: Int) -> Bool { named[code] != nil && code != kVK_Space || functionKeys[code] != nil }

    static func name(_ code: UInt32, layout: Data?) -> String {
        if let name = functionKeys[Int(code)] ?? named[Int(code)] { return name }
        guard let text = character(code, layout: layout), !text.isEmpty else { return "Key \(code)" }
        // "ß" would become "SS".
        let upper = text.uppercased()
        let shown = upper.count == text.count ? upper : text
        return isKeypad(Int(code)) ? "Keypad \(shown)" : shown
    }

    /// The unmodified character of a key.
    static func character(_ code: UInt32, layout: Data?) -> String? {
        guard let layout else { return nil }
        return layout.withUnsafeBytes { raw -> String? in
            guard let base = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var dead: UInt32 = 0, length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(base, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { return nil }
            let text = String(utf16CodeUnits: chars, count: length)
            return text.unicodeScalars.allSatisfy { $0.value > 32 && $0.value != 127 } ? text : nil
        }
    }

    /// Text Input Sources must be used on the main thread.
    @MainActor
    static func currentLayout() -> Data? {
        // Japanese or Chinese input methods have no layout data of their own, hence the second attempt.
        layoutData(TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue())
            ?? layoutData(TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue())
    }

    @MainActor
    static func layoutData(_ source: TISInputSource?) -> Data? {
        guard let source, let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    }
}
