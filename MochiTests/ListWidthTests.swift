import SwiftUI
import Testing
@testable import Mochi

/// The list beside the thing it opened: the line between them is the list's,
/// so the detail has the whole 720 pt its two columns start from.
struct ListWidthTests {
    private func detail(_ width: CGFloat) -> CGFloat {
        width - ListDetail<EmptyView, EmptyView>.listWidth(for: width) - Organic.stroke
    }

    @Test func theDetailKeepsRoomForTwoColumns() {
        for width in stride(from: CGFloat(1180), through: 1400, by: 1) {
            #expect(detail(width) >= 720, "\(width) pt leaves \(detail(width))")
        }
    }
}
