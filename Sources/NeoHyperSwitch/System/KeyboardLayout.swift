import Carbon.HIToolbox

/// Translates key codes to letters.
@MainActor
enum KeyboardLayout {
    /// What a key types by itself, whatever other modifiers are held and
    /// whichever input method is active: the switcher is used with ⌘ or ⌥
    /// down, and Chinese and Japanese are typed in Latin letters.
    static func text(for keyCode: Int64, shift: Bool) -> String {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "" }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return "" }

        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            UCKeyTranslate(
                layout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDown),
                shift ? UInt32(shiftKey >> 8) : 0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask),
                &deadKeys,
                characters.count,
                &length,
                &characters
            )
        }
        guard status == noErr else { return "" }
        return String(utf16CodeUnits: characters, count: length)
    }
}
