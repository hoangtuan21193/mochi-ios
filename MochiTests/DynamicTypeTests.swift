import SwiftUI
import UIKit
import Testing
@testable import Mochi

/// The type scale follows the phone's text size, up to `Organic.maxTextSize`
/// (decision D3). Measured by drawing a line, since a `Font` says nothing
/// about its size until something lays it out.
@MainActor
struct DynamicTypeTests {

    private func width(_ font: Font, _ size: DynamicTypeSize, capped: Bool = false,
                       _ text: String = "¥1,234,567 Mochi 領収書 Tiền") -> CGFloat {
        let line = Text(verbatim: text).font(font).fixedSize()
        let view = Group {
            if capped {
                line.dynamicTypeSize(...Organic.maxTextSize).environment(\.dynamicTypeSize, size)
            } else {
                line.environment(\.dynamicTypeSize, size)
            }
        }
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.uiImage?.size.width ?? 0
    }

    @Test func atTheDefaultSizeTheScaleDrawsWhatTheFixedSizesDid() {
        // The scaled tokens fall back to the system face; if they ever drew in
        // another face, or lost their weight, this line would change width.
        #expect(abs(width(Organic.body, .large) - width(.system(size: 14), .large)) < 1)
        #expect(abs(width(Organic.hero, .large)
                    - width(.system(size: 36, weight: .bold).monospacedDigit(), .large)) < 1)
        #expect(abs(width(Organic.rowValue, .large)
                    - width(.system(size: 14, weight: .semibold).monospacedDigit(), .large)) < 1)
        #expect(abs(width(Organic.mono, .large) - width(.system(size: 12, design: .monospaced), .large)) < 1)
        #expect(width(Organic.rowValue, .large) > width(Organic.body, .large))
        #expect(width(Organic.body, .xSmall) < width(Organic.body, .large))
    }

    @Test func everyTokenGrowsAndShrinksWithTheTextSize() {
        let tokens: [Font] = [Organic.hero, Organic.screenTitle, Organic.title, Organic.statValue,
                              Organic.body, Organic.row, Organic.rowValue, Organic.value,
                              Organic.caption, Organic.meta, Organic.badge, Organic.mono,
                              Organic.display(30)]
        for token in tokens {
            // The smallest styles have a floor (caption2 stays 11 below Large),
            // so smaller sizes may only not grow.
            #expect(width(token, .xSmall) <= width(token, .large))
            #expect(width(token, .large) < width(token, .accessibility1))
        }
    }

    @Test func textStopsGrowingAtTheCap() {
        let atCap = width(Organic.body, .accessibility1)
        #expect(abs(width(Organic.body, .accessibility5, capped: true) - atCap) < 1)
        #expect(width(Organic.body, .accessibility5) > atCap)
        // Below the cap the cap changes nothing.
        #expect(abs(width(Organic.body, .xxLarge, capped: true) - width(Organic.body, .xxLarge)) < 1)
    }

    @Test func theMoneyFieldScalesLikeTheTextBesideIt() {
        let base = Organic.bodyUI.font(for: .large)
        #expect(abs(base.pointSize - 14) < 0.5)
        #expect(Organic.bodyUI.font(for: .accessibility1).pointSize > base.pointSize)
        #expect(Organic.heroUI.font(for: .xSmall).pointSize < Organic.heroUI.font(for: .large).pointSize)
    }
}
