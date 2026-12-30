import ApplicationServices
import CoreGraphics

/// Small helpers around the Accessibility C API.
///
/// Everything here can block on the target application until the messaging
/// timeout expires. Never call it on the main thread or while opening the
/// switcher.
enum AXWindow {
    private typealias GetWindowFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    /// Long-standing private AX call that maps an AX window to its CGWindowID.
    private static let getWindow: GetWindowFunction? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else {
            return nil
        }
        return unsafeBitCast(symbol, to: GetWindowFunction.self)
    }()

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard let getWindow, getWindow(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    static func attribute<T>(_ name: String, of element: AXUIElement) -> T? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        guard result == .success, let value else { return nil }
        return value as? T
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        guard
            let positionValue: AXValue = attribute(kAXPositionAttribute, of: element),
            let sizeValue: AXValue = attribute(kAXSizeAttribute, of: element)
        else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(positionValue, .cgPoint, &frame.origin),
              AXValueGetValue(sizeValue, .cgSize, &frame.size)
        else { return nil }
        return frame
    }
}
