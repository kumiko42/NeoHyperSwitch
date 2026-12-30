import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

/// WindowServer window tags, as far as the switcher cares.
struct WindowFlags: OptionSet {
    let rawValue: UInt64
    /// Clicks pass through to whatever is below (`ignoresMouseEvents`): an
    /// invisible overlay, not a window to work in.
    static let clickThrough = WindowFlags(rawValue: 1 << 9)
    static let minimized = WindowFlags(rawValue: 1 << 60)
    /// Off screen because its application is hidden (⌘H). Windows that were
    /// closed or never shown do not have it.
    static let hiddenWithApp = WindowFlags(rawValue: 1 << 39)
}

/// Thin, optional bindings to the private SkyLight (WindowServer client)
/// calls that make a specific window frontmost and key in one step.
///
/// Why: the public route (`NSRunningApplication.activate` followed by an
/// Accessibility raise) first brings the *application* forward, often with all
/// of its windows, and only then reorders the chosen window. That costs one or
/// two extra WindowServer round trips plus an AX IPC call into the target app,
/// which is the "lag" visible after releasing ⌘. Asking SkyLight to front the
/// process *with a window ID* does the whole thing in one transaction. The
/// same technique is used by other window switchers.
///
/// It also reads window flags that the public window list leaves out, see
/// `WindowFlags`.
///
/// Every symbol is resolved with `dlsym` at runtime. If Apple renames or
/// removes one, `isAvailable` becomes false and `WindowActivator` silently
/// falls back to the public API.
enum SkyLight {
    private typealias SetFrontProcess = @convention(c) (
        UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32
    ) -> CGError
    private typealias PostEventRecord = @convention(c) (
        UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>
    ) -> CGError
    private typealias GetProcessForPID = @convention(c) (
        pid_t, UnsafeMutablePointer<ProcessSerialNumber>
    ) -> OSStatus

    /// `kCPSUserGenerated`: treat the request as a user action (same as a
    /// click), so the target app is allowed to take focus.
    private static let userGenerated: UInt32 = 0x200

    private static let handle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    }()

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)
            ?? handle.flatMap { dlsym($0, name) }
        guard let pointer else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    private static let setFrontProcess = symbol("_SLPSSetFrontProcessWithOptions", as: SetFrontProcess.self)
    private static let postEventRecord = symbol("SLPSPostEventRecordTo", as: PostEventRecord.self)
    private static let getProcessForPID = symbol("GetProcessForPID", as: GetProcessForPID.self)

    static var isAvailable: Bool {
        setFrontProcess != nil && postEventRecord != nil && getProcessForPID != nil
    }

    /// Makes `windowID` the frontmost, key window of process `pid`.
    /// Returns false if the private API is unavailable or refused the request.
    @discardableResult
    static func focus(windowID: CGWindowID, pid: pid_t) -> Bool {
        guard let setFrontProcess, let postEventRecord, let getProcessForPID else { return false }

        var psn = ProcessSerialNumber()
        guard getProcessForPID(pid, &psn) == noErr else { return false }

        let result = setFrontProcess(&psn, windowID, userGenerated)
        guard result == .success else {
            Log.error("SkyLight front-process request failed for window \(windowID): \(result.rawValue)")
            return false
        }
        makeKeyWindow(windowID: windowID, psn: &psn, post: postEventRecord)
        return true
    }

    // MARK: - Window flags

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias QueryWindows = @convention(c) (Int32, CFArray, Int32) -> Unmanaged<CFTypeRef>?
    private typealias CopyWindows = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias Advance = @convention(c) (CFTypeRef) -> Bool
    private typealias GetWindowID = @convention(c) (CFTypeRef) -> CGWindowID
    private typealias GetTags = @convention(c) (CFTypeRef) -> UInt64

    private static let mainConnectionID = symbol("SLSMainConnectionID", as: MainConnectionID.self)
    private static let queryWindows = symbol("SLSWindowQueryWindows", as: QueryWindows.self)
    private static let copyWindows = symbol("SLSWindowQueryResultCopyWindows", as: CopyWindows.self)
    private static let advance = symbol("SLSWindowIteratorAdvance", as: Advance.self)
    private static let getWindowID = symbol("SLSWindowIteratorGetWindowID", as: GetWindowID.self)
    private static let getTags = symbol("SLSWindowIteratorGetTags", as: GetTags.self)

    /// The flags of all `ids` in one WindowServer round trip, or nil if the
    /// private API is unavailable.
    static func windowFlags(of ids: [CGWindowID]) -> [CGWindowID: WindowFlags]? {
        guard let mainConnectionID, let queryWindows, let copyWindows, let advance, let getWindowID, let getTags
        else { return nil }
        guard !ids.isEmpty else { return [:] }
        let numbers = ids.map { NSNumber(value: $0) } as CFArray
        guard let query = queryWindows(mainConnectionID(), numbers, Int32(ids.count))?.takeRetainedValue(),
              let iterator = copyWindows(query)?.takeRetainedValue()
        else { return nil }
        var flags: [CGWindowID: WindowFlags] = [:]
        while advance(iterator) {
            flags[getWindowID(iterator)] = WindowFlags(rawValue: getTags(iterator))
        }
        return flags
    }

    // MARK: - Spaces

    private typealias CopySpacesForWindows = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias CopyManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let copySpacesForWindows = symbol("SLSCopySpacesForWindows", as: CopySpacesForWindows.self)
    private static let copyManagedDisplaySpaces = symbol(
        "SLSCopyManagedDisplaySpaces", as: CopyManagedDisplaySpaces.self
    )

    /// The Space each display shows now, or nil if the system does not tell.
    static func visibleSpaces() -> Set<UInt64>? {
        guard let mainConnectionID, let copyManagedDisplaySpaces,
              let displays = copyManagedDisplaySpaces(mainConnectionID())?.takeRetainedValue() as? [[String: Any]]
        else { return nil }
        let current = displays.compactMap { display in
            ((display["Current Space"] as? [String: Any])?["id64"] as? NSNumber)?.uint64Value
        }
        return current.isEmpty ? nil : Set(current)
    }

    /// The Spaces a window is on; empty if it was never shown.
    static func spaces(of id: CGWindowID) -> Set<UInt64>? {
        guard let mainConnectionID, let copySpacesForWindows,
              let spaces = copySpacesForWindows(
                  mainConnectionID(), allSpaces, [NSNumber(value: id)] as CFArray
              )?.takeRetainedValue() as? [NSNumber]
        else { return nil }
        return Set(spaces.map(\.uint64Value))
    }

    /// `kCGSAllSpacesMask`
    private static let allSpaces: Int32 = 7

    // MARK: - Key window

    /// Synthesises the two WindowServer event records that a mouse-down on
    /// the window's title bar would send, which makes it key inside its app.
    private static func makeKeyWindow(
        windowID: CGWindowID,
        psn: inout ProcessSerialNumber,
        post: PostEventRecord
    ) {
        var bytes = [UInt8](repeating: 0, count: 0xF8)
        bytes[0x04] = 0xF8
        bytes[0x3A] = 0x10
        var id = windowID
        withUnsafeBytes(of: &id) { raw in
            for offset in 0..<MemoryLayout<CGWindowID>.size {
                bytes[0x3C + offset] = raw[offset]
            }
        }
        for offset in 0x20..<0x30 {
            bytes[offset] = 0xFF
        }

        bytes[0x08] = 0x01
        _ = bytes.withUnsafeMutableBufferPointer { buffer in
            post(&psn, buffer.baseAddress!)
        }
        bytes[0x08] = 0x02
        _ = bytes.withUnsafeMutableBufferPointer { buffer in
            post(&psn, buffer.baseAddress!)
        }
    }
}
