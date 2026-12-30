import CoreGraphics
import Testing
@testable import NeoHyperSwitch

@Suite struct PreviewLayoutTests {
    private let slot = CGRect(x: 6, y: 6, width: 164, height: 126)

    @Test(arguments: [
        CGSize(width: 1470, height: 860),  // wide: used to have bars above and below
        CGSize(width: 960, height: 910),   // nearly square: used to have bars at the sides
        CGSize(width: 400, height: 900),
        CGSize(width: 2000, height: 300)
    ])
    func previewKeepsTheWindowShapeAndTouchesTheSlot(size: CGSize) {
        let rect = PreviewLayout.fit(size, in: slot)
        #expect(slot.contains(rect))
        #expect(rect.width == slot.width || rect.height == slot.height)
        // Whole-point rounding moves each side by half a point at most.
        let scale = min(slot.width / size.width, slot.height / size.height)
        #expect(abs(rect.width - size.width * scale) <= 0.5)
        #expect(abs(rect.height - size.height * scale) <= 0.5)
        #expect(abs(rect.midX - slot.midX) <= 0.5 && abs(rect.midY - slot.midY) <= 0.5)
    }

    @Test func unknownSizeFillsTheSlot() {
        #expect(PreviewLayout.fit(.zero, in: slot) == slot)
    }
}
