import Testing
@testable import Mochi

/// The parts of the form fields that decide what is shown and what is
/// written: the label a filled field keeps, and the digits a number field
/// takes from what was typed or pasted.
struct DesignSystemFieldTests {

    @Test func aFilledFieldIsNamedByThePlaceholderWithoutItsExample() {
        #expect(floatingLabel(fromPlaceholder: "Paid on day (26)") == "Paid on day")
        #expect(floatingLabel(fromPlaceholder: "Closes on day (締め日)") == "Closes on day")
        #expect(floatingLabel(fromPlaceholder: "Unit (shots, %, cycles) — optional") == "Unit")
        #expect(floatingLabel(fromPlaceholder: "毎月のお支払日（26）") == "毎月のお支払日")
        #expect(floatingLabel(fromPlaceholder: "Bought for") == "Bought for")
        #expect(floatingLabel(fromPlaceholder: "Options, separated by |") == "Options, separated by |")
        // An example alone names nothing, so no label floats over the figure.
        #expect(floatingLabel(fromPlaceholder: "0") == nil)
        #expect(floatingLabel(fromPlaceholder: "") == nil)
    }

    @Test func aNumberFieldKeepsDigitsOnlyAndNoMoreThanItsCount() {
        #expect(NumberField.digitsOnly("26", count: 2) == "26")
        #expect(NumberField.digitsOnly("２６", count: 2) == "26")
        #expect(NumberField.digitsOnly("day 5", count: 2) == "5")
        // A pasted date is cut to the field's length, visibly, not clamped
        // to 31 behind the reader's back.
        #expect(NumberField.digitsOnly("20260527", count: 2) == "20")
        // A card's last four keep a leading zero.
        #expect(NumberField.digitsOnly("0123", count: 4) == "0123")
        #expect(NumberField.digitsOnly("", count: 4) == "")
    }

    @Test func aDayOutsideTheMonthIsNoDay() {
        #expect(dayOfMonth(Optional(31)) == 31)
        #expect(dayOfMonth(Optional(1)) == 1)
        #expect(dayOfMonth(Optional(0)) == nil)
        #expect(dayOfMonth(Optional(32)) == nil)
        #expect(dayOfMonth(nil as Int?) == nil)
    }
}
