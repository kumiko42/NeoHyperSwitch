import AppKit
import CoreGraphics
import ScreenCaptureKit

/// Asynchronous thumbnail pipeline built on ScreenCaptureKit.
///
/// Design goals:
///  - never block the main thread while a window is being captured;
///  - show cached images immediately and fill in the rest later;
///  - bound concurrency so a large window list cannot swamp the WindowServer;
///  - never leave a request stuck forever if a capture callback never fires.
final class ThumbnailService: @unchecked Sendable {
    private final class CachedThumbnail {
        let image: CGImage
        let date: Date

        init(image: CGImage, date: Date) {
            self.image = image
            self.date = date
        }
    }

    private let stateQueue = DispatchQueue(
        label: "io.github.kumiko42.neohyperswitch.thumbnails.state",
        qos: .userInitiated
    )

    private let cache: NSCache<NSNumber, CachedThumbnail> = {
        let cache = NSCache<NSNumber, CachedThumbnail>()
        cache.countLimit = 80
        cache.totalCostLimit = 80 * 1_024 * 1_024
        return cache
    }()

    private var contentByWindowID: [CGWindowID: SCWindow] = [:]
    private var contentDate: Date = .distantPast
    private var contentFetchInFlight = false
    private var contentGeneration = UUID()
    private var requestedWindows: [WindowInfo] = []
    private var pending: [WindowInfo] = []
    private var pendingIDs: Set<CGWindowID> = []
    private var inFlight: Set<CGWindowID> = []
    private var captureTokens: [CGWindowID: UUID] = [:]
    private var activeCaptures = 0
    private var permissionDenied = false
    private var maxPixelWidth = 960
    private var backingScale: CGFloat = 2
    private var captureErrorCount = 0
    private var timedOutCaptures = 0
    private var lastForcedContentRefresh: TimeInterval = 0
    private let maxConcurrentCaptures = 4
    private let minRefreshInterval: TimeInterval = 1.0

    var onThumbnail: (@Sendable (CGWindowID, CGImage) -> Void)?
    var onError: (@Sendable (String) -> Void)?

    // MARK: - Public API

    func setMaxPixelWidth(_ width: Int) {
        stateQueue.async { [weak self] in
            guard let self, width != self.maxPixelWidth else { return }
            self.maxPixelWidth = width
            self.cache.removeAllObjects()
        }
    }

    func setBackingScale(_ scale: CGFloat) {
        stateQueue.async { [weak self] in
            self?.backingScale = max(1, scale)
        }
    }

    func cachedImage(for windowID: CGWindowID) -> CGImage? {
        // NSCache is thread-safe; reading it directly keeps the main thread
        // off the capture-scheduling queue during panel open.
        cache.object(forKey: NSNumber(value: windowID))?.image
    }

    func warmUp() {
        guard Permissions.screenRecording else { return }
        stateQueue.async { [weak self] in
            self?.ensureContentLocked(force: false)
        }
    }

    func prepare(windows: [WindowInfo]) {
        guard Permissions.screenRecording else {
            stateQueue.async { [weak self] in
                self?.permissionDenied = true
            }
            return
        }

        stateQueue.async { [weak self] in
            guard let self else { return }
            self.permissionDenied = false
            // Capture on-screen windows first. Off-screen/minimized windows
            // often fail or return a blank frame, so they must not occupy the
            // four capture slots ahead of windows the user can actually see.
            let ordered = windows.sorted { lhs, rhs in
                if lhs.isOnScreen != rhs.isOnScreen { return lhs.isOnScreen && !rhs.isOnScreen }
                return lhs.zIndex < rhs.zIndex
            }
            self.requestedWindows = ordered
            self.ensureContentLocked(force: false)
            self.enqueueLocked(ordered)
            self.pumpLocked()
        }
    }

    /// Opening the panel is interactive: drop queued background-prefetch work
    /// so visible cards are captured before stale off-screen requests. Work
    /// already submitted to ScreenCaptureKit cannot be cancelled, but it is
    /// bounded by `maxConcurrentCaptures`.
    func beginInteractiveSession(windows: [WindowInfo]) {
        guard Permissions.screenRecording else {
            stateQueue.async { [weak self] in
                self?.permissionDenied = true
            }
            return
        }

        stateQueue.async { [weak self] in
            guard let self else { return }
            self.permissionDenied = false
            self.pending.removeAll()
            self.pendingIDs.removeAll()
            self.ensureContentLocked(force: false)
            let ordered = windows.sorted { lhs, rhs in
                if lhs.isOnScreen != rhs.isOnScreen { return lhs.isOnScreen && !rhs.isOnScreen }
                return lhs.zIndex < rhs.zIndex
            }
            self.requestedWindows = ordered
            self.enqueueLocked(ordered)
            self.pumpLocked()
        }
    }

    func resetAfterPermissionChange() {
        stateQueue.async { [weak self] in
            guard let self else { return }
            self.permissionDenied = false
            self.contentGeneration = UUID()
            self.contentFetchInFlight = false
            self.contentDate = .distantPast
            self.contentByWindowID.removeAll()
            self.cache.removeAllObjects()
            self.captureErrorCount = 0
            self.timedOutCaptures = 0
            self.lastForcedContentRefresh = 0
            self.requestedWindows = []
            self.pending.removeAll()
            self.pendingIDs.removeAll()
            self.inFlight.removeAll()
            self.captureTokens.removeAll()
            self.activeCaptures = 0
        }
    }

    // MARK: - Content lookup

    private func ensureContentLocked(force: Bool) {
        guard !permissionDenied else { return }
        guard !contentFetchInFlight else { return }

        let age = Date().timeIntervalSince(contentDate)
        if !force && !contentByWindowID.isEmpty && age < 2.0 {
            return
        }

        contentFetchInFlight = true
        let generation = UUID()
        contentGeneration = generation
        let startedAt = Date()

        // A content request that never calls back must not disable previews
        // for the rest of the process lifetime.
        stateQueue.asyncAfter(deadline: .now() + 6.0) { [weak self] in
            guard let self, self.contentGeneration == generation, self.contentFetchInFlight else { return }
            self.contentFetchInFlight = false
            Log.error("ScreenCaptureKit content request timed out")
            self.onError?("Window previews timed out")
        }

        SCShareableContent.getExcludingDesktopWindows(
            false,
            onScreenWindowsOnly: false
        ) { [weak self] content, error in
            guard let self else { return }
            self.stateQueue.async {
                guard self.contentGeneration == generation else { return }
                self.contentFetchInFlight = false

                if let content {
                    var map: [CGWindowID: SCWindow] = [:]
                    map.reserveCapacity(content.windows.count)
                    for window in content.windows {
                        map[window.windowID] = window
                    }
                    self.contentByWindowID = map
                    self.contentDate = Date()
                    self.captureErrorCount = 0
                    self.timedOutCaptures = 0
                    let elapsed = Date().timeIntervalSince(startedAt)
                    Log.info(String(
                        format: "ScreenCaptureKit listed %d windows in %.2fs",
                        map.count,
                        elapsed
                    ))
                    // Retry anything that arrived while the content request
                    // was in flight.
                    self.enqueueLocked(self.requestedWindows)
                    self.pumpLocked()
                } else {
                    let message = error?.localizedDescription ?? "Unknown ScreenCaptureKit error"
                    Log.error("ScreenCaptureKit content failed: \(message)")
                    if Self.looksLikePermissionError(message) {
                        self.permissionDenied = true
                        self.onError?("Screen Recording permission is required for window previews.")
                    } else {
                        self.onError?("Could not load window previews: \(message)")
                    }
                }
            }
        }
    }

    // MARK: - Capture scheduling

    private func enqueueLocked(_ windows: [WindowInfo]) {
        let now = Date()
        var needsContentRefresh = false
        for window in windows {
            guard window.sharingState != 0 else { continue }
            guard window.frame.width >= 20, window.frame.height >= 20 else { continue }
            // Tiny off-screen helper windows are rarely useful and frequently
            // fail capture. Keep tiny on-screen windows because some apps use
            // real small utility windows.
            if !window.isOnScreen && (window.frame.width < 120 || window.frame.height < 80) {
                continue
            }
            guard !inFlight.contains(window.id) else { continue }
            guard pendingIDs.insert(window.id).inserted else { continue }

            if let cached = cache.object(forKey: NSNumber(value: window.id)),
               now.timeIntervalSince(cached.date) < minRefreshInterval {
                pendingIDs.remove(window.id)
                continue
            }

            // A new window can appear after the 2-second content cache was
            // filled. Ask for a fresh ScreenCaptureKit content list instead of
            // silently leaving that window on an app-icon placeholder forever.
            guard contentByWindowID[window.id] != nil else {
                needsContentRefresh = true
                pendingIDs.remove(window.id)
                continue
            }

            pending.append(window)
        }

        if needsContentRefresh {
            let uptime = ProcessInfo.processInfo.systemUptime
            if uptime - lastForcedContentRefresh > 1.0 {
                lastForcedContentRefresh = uptime
                ensureContentLocked(force: true)
            }
        }
    }

    private func pumpLocked() {
        guard !permissionDenied else {
            pending.removeAll()
            pendingIDs.removeAll()
            return
        }

        while activeCaptures < maxConcurrentCaptures, !pending.isEmpty {
            let window = pending.removeFirst()
            pendingIDs.remove(window.id)

            guard let scWindow = contentByWindowID[window.id] else { continue }
            guard !inFlight.contains(window.id) else { continue }

            let token = UUID()
            inFlight.insert(window.id)
            captureTokens[window.id] = token
            activeCaptures += 1

            let configuration = makeConfiguration(for: scWindow)
            let filter = SCContentFilter(desktopIndependentWindow: scWindow)
            let timeout: TimeInterval = window.isOnScreen ? 5.0 : 2.0

            // If the API callback never arrives, keep the slot reserved rather
            // than submitting more requests. Late callbacks are still accepted
            // by the token check below; this bounds outstanding SCK work at
            // `maxConcurrentCaptures` even when the WindowServer is unhealthy.
            stateQueue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self, self.captureTokens[window.id] == token else { return }
                self.timedOutCaptures += 1
                if self.timedOutCaptures <= 4 {
                    Log.error("Capture timed out for window \(window.id); holding its slot")
                }

                // Do not hold a slot forever: after a longer grace period,
                // release it and let the pipeline try again. Late callbacks
                // are still rejected by the token check.
                self.stateQueue.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                    guard let self, self.captureTokens[window.id] == token else { return }
                    self.captureTokens.removeValue(forKey: window.id)
                    self.inFlight.remove(window.id)
                    self.activeCaptures = max(0, self.activeCaptures - 1)
                    Log.error("Capture remained stuck for window \(window.id); released slot")
                    self.pumpLocked()
                }
            }

            SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: configuration
            ) { [weak self] image, error in
                guard let self else { return }
                self.stateQueue.async {
                    self.finishCaptureLocked(
                        windowID: window.id,
                        token: token,
                        image: image,
                        error: error?.localizedDescription
                    )
                }
            }
        }
    }

    private func finishCaptureLocked(
        windowID: CGWindowID,
        token: UUID,
        image: CGImage?,
        error: String?
    ) {
        guard captureTokens[windowID] == token else { return }
        captureTokens.removeValue(forKey: windowID)
        inFlight.remove(windowID)
        activeCaptures = max(0, activeCaptures - 1)

        // A blank image is no preview, and must not replace a good one.
        if let image, !Self.isNearlyBlank(image) {
            let cost = image.width * image.height * 4
            let cached = CachedThumbnail(image: image, date: Date())
            cache.setObject(cached, forKey: NSNumber(value: windowID), cost: cost)
            onThumbnail?(windowID, image)
        } else if let error {
            captureErrorCount += 1
            if captureErrorCount <= 3 {
                Log.error("Capture failed for window \(windowID): \(error)")
            }
            if Self.looksLikePermissionError(error) {
                permissionDenied = true
                onError?("Screen Recording permission is required for window previews.")
                pending.removeAll()
                pendingIDs.removeAll()
            }
        }

        pumpLocked()
    }

    private func makeConfiguration(for window: SCWindow) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        let scale = backingScale
        let sourceWidth = max(window.frame.width, 1)
        let sourceHeight = max(window.frame.height, 1)
        let targetWidth = min(
            CGFloat(maxPixelWidth),
            max(320, sourceWidth * scale)
        )
        let aspect = sourceHeight / sourceWidth

        configuration.width = max(1, Int(targetWidth.rounded()))
        configuration.height = max(1, Int((targetWidth * aspect).rounded()))
        configuration.showsCursor = false
        configuration.scalesToFit = true
        configuration.preservesAspectRatio = true
        configuration.ignoreShadowsSingleWindow = true
        configuration.captureResolution = .best
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        return configuration
    }

    private static func looksLikePermissionError(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("permission")
            || lower.contains("denied")
            || lower.contains("not authorized")
            || lower.contains("declined")
            || lower.contains("tcc")
    }

    /// ScreenCaptureKit can successfully return an all-black frame, for a
    /// minimized or off-screen window but also for a visible one: Steam stops
    /// drawing while other windows cover it. The switcher then keeps the last
    /// good preview, or shows the app icon.
    private static func isNearlyBlank(_ image: CGImage) -> Bool {
        guard
            image.width > 2,
            image.height > 2,
            image.bitsPerPixel >= 24,
            let data = image.dataProvider?.data,
            let bytes = CFDataGetBytePtr(data)
        else { return false }

        let bytesPerPixel = max(1, image.bitsPerPixel / 8)
        let bytesPerRow = image.bytesPerRow
        let dataLength = CFDataGetLength(data)
        let stepX = max(1, image.width / 16)
        let stepY = max(1, image.height / 16)
        var maximumComponent: UInt8 = 0

        var y = 0
        while y < image.height {
            var x = 0
            while x < image.width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                guard offset + 3 < dataLength else {
                    x += stepX
                    continue
                }
                let limit = offset + min(3, bytesPerPixel)
                var cursor = offset
                while cursor < limit {
                    maximumComponent = max(maximumComponent, bytes[cursor])
                    cursor += 1
                }
                x += stepX
            }
            y += stepY
        }
        return maximumComponent < 8
    }
}
