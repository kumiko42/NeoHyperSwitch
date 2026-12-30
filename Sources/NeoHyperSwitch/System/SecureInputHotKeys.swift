import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Darwin

/// Keeps ⌘Tab working while some process holds Secure Event Input.
///
/// Why: while Secure Input is on (a focused password field, the lock screen,
/// or an app that forgot to release it — Chrome is a frequent offender after
/// waking from sleep), macOS stops delivering key events to every event tap.
/// `HotKeyTap` then sees nothing and ⌘Tab falls through to the system
/// switcher. Carbon hot keys are still delivered under Secure Input, so while
/// it is on this class:
///  - disables the system ⌘Tab / ⌘⇧Tab / ⌘` symbolic hot keys, which would
///    otherwise win over a registered hot key;
///  - registers the configured switcher shortcuts as Carbon hot keys;
///  - while the switcher is open, also registers modifier + Esc / Return /
///    arrows so the session can still be navigated without the tap.
/// Releasing the modifier is picked up by `SwitcherController`'s flag-state
/// poll, so "hold ⌘, tap Tab, release ⌘" behaves as usual.
///
/// Everything is undone as soon as Secure Input is released, on quit, and on
/// SIGTERM / SIGINT / SIGHUP. Symbolic hot-key state lives only in
/// WindowServer memory, so a hard crash is cleared by the next launch (which
/// re-enables the keys) or by logging out.
@MainActor
final class SecureInputHotKeys {
    var onHotKey: ((_ shift: Bool, _ currentApp: Bool) -> Void)?
    var onKeyDown: ((KeyEventData) -> Void)?

    private(set) var isActive = false

    private var configuration = HotKeyConfiguration.default
    private var switcherOpen = false
    private var pollTimer: Timer?
    private var handlerRef: EventHandlerRef?
    private var baseHotKeys: [EventHotKeyRef] = []
    private var sessionHotKeys: [EventHotKeyRef] = []
    private var disabledSymbolicHotKeys: [Int32] = []
    private var signalSources: [DispatchSourceSignal] = []
    private var lastLoggedHolder: pid_t = 0

    private static let signature: OSType = 0x4E48_5357 // 'NHSW'

    private enum HotKeyID: UInt32 {
        case allWindows = 1
        case allWindowsBackwards
        case currentApp
        case currentAppBackwards
        case escape = 10
        case returnKey
        case leftArrow
        case rightArrow
        case upArrow
        case downArrow

        var sessionKeyCode: Int64? {
            switch self {
            case .escape: return KeyCode.escape
            case .returnKey: return KeyCode.returnKey
            case .leftArrow: return KeyCode.leftArrow
            case .rightArrow: return KeyCode.rightArrow
            case .upArrow: return KeyCode.upArrow
            case .downArrow: return KeyCode.downArrow
            default: return nil
            }
        }

        static let sessionKeys: [HotKeyID] = [.escape, .returnKey, .leftArrow, .rightArrow, .upArrow, .downArrow]
    }

    func start() {
        guard pollTimer == nil else { return }
        // A previous run may have crashed while the fallback was active and
        // left the system shortcuts off for this login session.
        SymbolicHotKeys.setEnabled(true, for: SymbolicHotKeys.all)
        installHandler()
        installSignalHandlers()

        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluate()
            }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
        evaluate()
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        deactivate()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }

    func configure(_ configuration: HotKeyConfiguration) {
        self.configuration = configuration
        guard isActive else { return }
        deactivate()
        activate()
    }

    func setSwitcherOpen(_ open: Bool) {
        guard switcherOpen != open else { return }
        switcherOpen = open
        guard isActive else { return }
        if open {
            registerSessionHotKeys()
        } else {
            unregister(&sessionHotKeys)
        }
    }

    // MARK: - State

    private func evaluate() {
        let secure = IsSecureEventInputEnabled()
        if secure, !isActive {
            let holder = Self.secureInputHolder()
            if holder != lastLoggedHolder {
                lastLoggedHolder = holder
                Log.info("Secure Input enabled by \(Self.describe(pid: holder)); using hot-key fallback for the switcher")
            }
            activate()
        } else if !secure, isActive {
            Log.info("Secure Input released; event tap handles the switcher again")
            lastLoggedHolder = 0
            deactivate()
        }
    }

    private func activate() {
        guard !isActive else { return }
        isActive = true

        var symbolic: [Int32] = []
        if configuration.allWindowsEnabled, configuration.allWindowsModifiers == .maskCommand {
            symbolic += [SymbolicHotKeys.commandTab, SymbolicHotKeys.commandShiftTab]
        }
        if configuration.currentAppEnabled,
           configuration.currentAppModifiers == .maskCommand,
           configuration.currentAppKeyCode == KeyCode.grave {
            symbolic.append(SymbolicHotKeys.commandKeyAboveTab)
        }
        SymbolicHotKeys.setEnabled(false, for: symbolic)
        disabledSymbolicHotKeys = symbolic

        if configuration.allWindowsEnabled {
            register(.allWindows, keyCode: KeyCode.tab, flags: configuration.allWindowsModifiers, into: &baseHotKeys)
            register(.allWindowsBackwards, keyCode: KeyCode.tab,
                     flags: configuration.allWindowsModifiers.union(.maskShift), into: &baseHotKeys)
        }
        if configuration.currentAppEnabled {
            register(.currentApp, keyCode: configuration.currentAppKeyCode,
                     flags: configuration.currentAppModifiers, into: &baseHotKeys)
            register(.currentAppBackwards, keyCode: configuration.currentAppKeyCode,
                     flags: configuration.currentAppModifiers.union(.maskShift), into: &baseHotKeys)
        }
        if switcherOpen {
            registerSessionHotKeys()
        }
    }

    private func deactivate() {
        guard isActive else { return }
        isActive = false
        unregister(&sessionHotKeys)
        unregister(&baseHotKeys)
        SymbolicHotKeys.setEnabled(true, for: disabledSymbolicHotKeys)
        disabledSymbolicHotKeys.removeAll()
    }

    // MARK: - Hot keys

    private func registerSessionHotKeys() {
        guard sessionHotKeys.isEmpty else { return }
        // The user is still holding the shortcut's modifier while navigating.
        var modifierSets: [CGEventFlags] = []
        if configuration.allWindowsEnabled { modifierSets.append(configuration.allWindowsModifiers) }
        if configuration.currentAppEnabled, !modifierSets.contains(configuration.currentAppModifiers) {
            modifierSets.append(configuration.currentAppModifiers)
        }
        for flags in modifierSets {
            for id in HotKeyID.sessionKeys {
                guard let keyCode = id.sessionKeyCode else { continue }
                register(id, keyCode: keyCode, flags: flags, into: &sessionHotKeys)
            }
        }
    }

    private func register(_ id: HotKeyID, keyCode: Int64, flags: CGEventFlags, into list: inout [EventHotKeyRef]) {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(keyCode),
            Self.carbonModifiers(flags),
            EventHotKeyID(signature: Self.signature, id: id.rawValue),
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            list.append(ref)
        } else {
            Log.error("RegisterEventHotKey failed for key \(keyCode) (status \(status))")
        }
    }

    private func unregister(_ list: inout [EventHotKeyRef]) {
        for ref in list {
            UnregisterEventHotKey(ref)
        }
        list.removeAll()
    }

    fileprivate func handle(rawID: UInt32) {
        guard isActive, let id = HotKeyID(rawValue: rawID) else { return }
        switch id {
        case .allWindows, .allWindowsBackwards, .currentApp, .currentAppBackwards:
            let currentApp = id == .currentApp || id == .currentAppBackwards
            let shift = id == .allWindowsBackwards || id == .currentAppBackwards
            if switcherOpen {
                let flags = currentApp ? configuration.currentAppModifiers : configuration.allWindowsModifiers
                onKeyDown?(KeyEventData(
                    keyCode: currentApp ? configuration.currentAppKeyCode : KeyCode.tab,
                    characters: "",
                    hasCommand: flags.contains(.maskCommand),
                    hasShift: shift,
                    hasControl: flags.contains(.maskControl),
                    hasOption: flags.contains(.maskAlternate)
                ))
            } else {
                Log.info("Switcher shortcut received through the Secure Input hot-key fallback")
                onHotKey?(shift, currentApp)
            }
        default:
            guard switcherOpen, let keyCode = id.sessionKeyCode else { return }
            // Delivered as plain navigation keys: the held modifier only
            // exists because the user is still holding the shortcut.
            onKeyDown?(KeyEventData(
                keyCode: keyCode,
                characters: "",
                hasCommand: false,
                hasShift: false,
                hasControl: false,
                hasOption: false
            ))
        }
    }

    private func installHandler() {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            secureInputHotKeyHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
        if status != noErr {
            Log.error("InstallEventHandler for hot keys failed (status \(status))")
        }
    }

    private func installSignalHandlers() {
        guard signalSources.isEmpty else { return }
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.deactivate()
                    Log.info("NeoHyperSwitch terminated by signal \(sig)")
                    exit(0)
                }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    // MARK: - Helpers

    private static func carbonModifiers(_ flags: CGEventFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.maskCommand) { result |= UInt32(cmdKey) }
        if flags.contains(.maskShift) { result |= UInt32(shiftKey) }
        if flags.contains(.maskAlternate) { result |= UInt32(optionKey) }
        if flags.contains(.maskControl) { result |= UInt32(controlKey) }
        return result
    }

    private static func secureInputHolder() -> pid_t {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              let pid = session["kCGSSessionSecureInputPID"] as? Int else { return 0 }
        return pid_t(pid)
    }

    private static func describe(pid: pid_t) -> String {
        guard pid > 0 else { return "an unknown process" }
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "process"
        return "\(name) (pid \(pid))"
    }
}

private let secureInputHotKeyHandler: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == 0x4E48_5357 else {
        return OSStatus(eventNotHandledErr)
    }
    let owner = Unmanaged<SecureInputHotKeys>.fromOpaque(userData).takeUnretainedValue()
    let rawID = hotKeyID.id
    MainActor.assumeIsolated {
        owner.handle(rawID: rawID)
    }
    return noErr
}

/// Private WindowServer switches for the system ⌘Tab family. Resolved with
/// `dlsym`; if the symbol disappears the fallback still registers its hot
/// keys, they just may lose to the system switcher.
enum SymbolicHotKeys {
    static let commandTab: Int32 = 1
    static let commandShiftTab: Int32 = 2
    static let commandKeyAboveTab: Int32 = 6
    static let all: [Int32] = [commandTab, commandShiftTab, commandKeyAboveTab]

    private typealias SetEnabled = @convention(c) (Int32, Bool) -> CGError

    private static let setEnabledFunction: SetEnabled? = {
        let name = "CGSSetSymbolicHotKeyEnabled"
        let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)
            ?? dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
                .flatMap { dlsym($0, name) }
        guard let pointer else { return nil }
        return unsafeBitCast(pointer, to: SetEnabled.self)
    }()

    static func setEnabled(_ enabled: Bool, for hotKeys: [Int32]) {
        guard !hotKeys.isEmpty else { return }
        guard let setEnabledFunction else {
            Log.error("CGSSetSymbolicHotKeyEnabled is unavailable")
            return
        }
        for hotKey in hotKeys {
            let result = setEnabledFunction(hotKey, enabled)
            if result != .success {
                Log.error("CGSSetSymbolicHotKeyEnabled(\(hotKey), \(enabled)) failed: \(result.rawValue)")
            }
        }
    }
}
