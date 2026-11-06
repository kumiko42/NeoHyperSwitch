import AppKit
import CoreGraphics

struct HotKeyConfiguration: Sendable {
    var allWindowsEnabled: Bool = true
    var allWindowsModifiers: CGEventFlags = .maskCommand
    var currentAppEnabled: Bool = true
    var currentAppModifiers: CGEventFlags = .maskCommand
    var currentAppKeyCode: Int64 = 50

    static let `default` = HotKeyConfiguration()
}

/// A session-level CGEventTap that replaces Command-Tab.
///
/// Only a very small amount of work happens on the tap thread. Key events are
/// converted to plain values and dispatched to the main thread, so a slow
/// window enumeration or ScreenCaptureKit call can never delay the tap and
/// cause macOS to disable it for being unresponsive.
final class HotKeyTap: @unchecked Sendable {
    private let lock = NSLock()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var runLoop: CFRunLoop?
    private var switcherOpen = false
    private var opening = false
    private var openingGeneration = UUID()
    private var restartGeneration = UUID()
    private var consumedKeyCodes: [Int64: TimeInterval] = [:]
    private var pendingOpeningKeys: [KeyEventData] = []
    private var shiftDown = false
    private var configuration = HotKeyConfiguration.default

    var onCmdTab: (@Sendable (Bool, Bool) -> Void)?
    var onKeyDown: (@Sendable (KeyEventData) -> Void)?
    var onCommandReleased: (@Sendable () -> Void)?
    var onShiftChanged: (@Sendable (Bool) -> Void)?
    var onTapUnavailable: (@Sendable (String) -> Void)?

    func configure(_ configuration: HotKeyConfiguration) {
        lock.lock()
        self.configuration = configuration
        lock.unlock()
    }

    var isRunning: Bool {
        lock.lock()
        let currentTap = tap
        lock.unlock()
        guard let currentTap else { return false }
        return CGEvent.tapIsEnabled(tap: currentTap)
    }

    func setSwitcherOpen(_ open: Bool) {
        lock.lock()
        switcherOpen = open
        opening = false
        openingGeneration = UUID()
        let pending = open ? pendingOpeningKeys : []
        pendingOpeningKeys.removeAll()
        lock.unlock()

        if open, !pending.isEmpty {
            DispatchQueue.main.async { [weak self] in
                for data in pending {
                    self?.onKeyDown?(data)
                }
            }
        }
    }

    @discardableResult
    func start() -> Bool {
        lock.lock()
        let existingTap = tap
        lock.unlock()

        if let existingTap {
            if CGEvent.tapIsEnabled(tap: existingTap) {
                return true
            }
            stop()
        }

        let mask =
            (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)
            | (CGEventMask(1) << CGEventType.flagsChanged.rawValue)

        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: hyperSwitchEventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Log.error("CGEvent.tapCreate failed. \(Permissions.snapshotDescription())")
            return false
        }

        guard let newSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0) else {
            CFMachPortInvalidate(newTap)
            Log.error("CFMachPortCreateRunLoopSource failed")
            return false
        }

        lock.lock()
        tap = newTap
        source = newSource
        lock.unlock()

        let thread = Thread { [weak self] in
            guard let self else { return }
            let currentRunLoop = CFRunLoopGetCurrent()
            self.lock.lock()
            self.runLoop = currentRunLoop
            let source = self.source
            let tap = self.tap
            self.lock.unlock()

            guard let source, let tap else { return }
            CFRunLoopAddSource(currentRunLoop, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            Log.info("Event tap started")

            autoreleasepool {
                CFRunLoopRun()
            }
        }
        thread.name = "com.hyperswitch.ng.event-tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    func stop() {
        lock.lock()
        let oldRunLoop = runLoop
        let oldSource = source
        let oldTap = tap
        runLoop = nil
        source = nil
        tap = nil
        consumedKeyCodes.removeAll()
        pendingOpeningKeys.removeAll()
        opening = false
        shiftDown = false
        lock.unlock()

        if let oldRunLoop {
            CFRunLoopStop(oldRunLoop)
        }
        if let oldSource {
            CFRunLoopSourceInvalidate(oldSource)
        }
        if let oldTap {
            CFMachPortInvalidate(oldTap)
        }
    }

    func restart() {
        stop()
        let generation = UUID()
        lock.lock()
        restartGeneration = generation
        lock.unlock()

        // Give the old tap thread a moment to unwind before installing a new
        // port on a fresh run loop. Only the latest restart request wins.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let current = self.restartGeneration
            self.lock.unlock()
            guard current == generation else { return }
            _ = self.start()
        }
    }

    fileprivate func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let currentTap = tap
            lock.unlock()

            if AXIsProcessTrusted() {
                if let currentTap {
                    CGEvent.tapEnable(tap: currentTap, enable: true)
                    Log.error("Event tap was disabled by macOS; re-enabled")
                }
            } else {
                // Do not blindly re-arm a tap after Accessibility has been
                // revoked. That can leave the whole system keyboard stuck.
                Log.error("Event tap disabled and Accessibility is no longer trusted")
                DispatchQueue.main.async { [weak self] in
                    self?.onTapUnavailable?("Accessibility permission was revoked.")
                }
            }
            return Unmanaged.passUnretained(event)
        }

        lock.lock()
        let open = switcherOpen
        let opening = self.opening
        let configuration = self.configuration
        lock.unlock()
        let interactive = open || opening

        switch type {
        case .keyDown:
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            let command = flags.contains(.maskCommand)
            let shift = flags.contains(.maskShift)

            if !interactive {
                if configuration.allWindowsEnabled,
                   matches(
                       keyCode: keyCode,
                       expectedKeyCode: KeyCode.tab,
                       flags: flags,
                       requiredModifiers: configuration.allWindowsModifiers
                   ) {
                    beginOpening()
                    recordConsumedKey(keyCode)
                    DispatchQueue.main.async { [weak self] in
                        self?.onCmdTab?(shift, false)
                    }
                    return nil
                }
                if configuration.currentAppEnabled,
                   matches(
                       keyCode: keyCode,
                       expectedKeyCode: configuration.currentAppKeyCode,
                       flags: flags,
                       requiredModifiers: configuration.currentAppModifiers
                   ) {
                    beginOpening()
                    recordConsumedKey(keyCode)
                    DispatchQueue.main.async { [weak self] in
                        self?.onCmdTab?(shift, true)
                    }
                    return nil
                }
                return Unmanaged.passUnretained(event)
            }

            recordConsumedKey(keyCode)
            let data = KeyEventData(
                keyCode: keyCode,
                characters: characters(from: event),
                hasCommand: command,
                hasShift: shift,
                hasControl: flags.contains(.maskControl),
                hasOption: flags.contains(.maskAlternate)
            )
            if open {
                DispatchQueue.main.async { [weak self] in
                    self?.onKeyDown?(data)
                }
            } else {
                lock.lock()
                if pendingOpeningKeys.count < 16 {
                    pendingOpeningKeys.append(data)
                }
                lock.unlock()
            }
            // During the short opening window, consume input so it cannot
            // leak into the background app; queued keys are replayed as soon
            // as the panel signals that it is open.
            return nil

        case .keyUp:
            // Only swallow releases for keys whose down-event we swallowed.
            // Keys pressed before the switcher opened still belong to the
            // background app and must receive their key-up.
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            return consumeKeyUpIfOwned(keyCode)
                ? nil
                : Unmanaged.passUnretained(event)

        case .flagsChanged:
            let shift = event.flags.contains(.maskShift)
            lock.lock()
            let shiftChanged = shift != shiftDown
            if shiftChanged {
                shiftDown = shift
            }
            let interactiveNow = switcherOpen || opening
            lock.unlock()

            if interactiveNow && shiftChanged {
                DispatchQueue.main.async { [weak self] in
                    self?.onShiftChanged?(shift)
                }
            }

            if interactiveNow && !event.flags.contains(.maskCommand) {
                DispatchQueue.main.async { [weak self] in
                    self?.onCommandReleased?()
                }
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func matches(
        keyCode: Int64,
        expectedKeyCode: Int64,
        flags: CGEventFlags,
        requiredModifiers: CGEventFlags
    ) -> Bool {
        guard keyCode == expectedKeyCode else { return false }
        let relevant: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate]
        return flags.intersection(relevant) == requiredModifiers
    }

    private func beginOpening() {
        let generation = UUID()
        lock.lock()
        opening = true
        openingGeneration = generation
        pendingOpeningKeys.removeAll()
        lock.unlock()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            if self.openingGeneration == generation {
                self.opening = false
                self.pendingOpeningKeys.removeAll()
            }
            self.lock.unlock()
        }
    }

    private func recordConsumedKey(_ keyCode: Int64) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        consumedKeyCodes[keyCode] = now
        if consumedKeyCodes.count > 32 {
            consumedKeyCodes = consumedKeyCodes.filter { now - $0.value < 5.0 }
        }
        lock.unlock()
    }

    private func consumeKeyUpIfOwned(_ keyCode: Int64) -> Bool {
        lock.lock()
        let consumedAt = consumedKeyCodes.removeValue(forKey: keyCode)
        lock.unlock()
        return consumedAt != nil
    }

    private func characters(from event: CGEvent) -> String {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 16)
        event.keyboardGetUnicodeString(
            maxStringLength: buffer.count,
            actualStringLength: &length,
            unicodeString: &buffer
        )
        guard length > 0 else { return "" }
        return String(utf16CodeUnits: buffer, count: min(length, buffer.count))
    }
}

enum KeyCode {
    static let tab: Int64 = 48
    static let grave: Int64 = 50
    static let escape: Int64 = 53
    static let returnKey: Int64 = 36
    static let keypadEnter: Int64 = 76
    static let delete: Int64 = 51
    static let leftArrow: Int64 = 123
    static let rightArrow: Int64 = 124
    static let downArrow: Int64 = 125
    static let upArrow: Int64 = 126
}

private func hyperSwitchEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let tap = Unmanaged<HotKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
    return tap.handleEvent(proxy: proxy, type: type, event: event)
}
