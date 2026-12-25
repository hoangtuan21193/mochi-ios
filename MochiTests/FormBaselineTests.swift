import Foundation
import Testing
@testable import Mochi

/// "Discard changes?" asks only when a form holds something the book does
/// not: nothing before the form is filled in, nothing after a look, and
/// nothing once a change is typed back to what it was.
struct FormBaselineTests {
    @Test func nothingIsDirtyBeforeTheFormIsFilledIn() {
        let b = FormBaseline()
        #expect(!b.isDirty(["Mercari", 210]))
    }

    @Test func openingAndLookingChangesNothing() {
        var b = FormBaseline()
        b.mark(["Mercari", 210, true])
        #expect(!b.isDirty(["Mercari", 210, true]))
    }

    @Test func aTypedChangeIsDirtyUntilItIsTypedBack() {
        var b = FormBaseline()
        b.mark(["Mercari", 210, Optional<Int>.none])
        #expect(b.isDirty(["Mercari", 250, Optional<Int>.none]))
        #expect(b.isDirty(["Mercari", 210, Optional(25)]))
        #expect(!b.isDirty(["Mercari", 210, Optional<Int>.none]))
    }

    @Test func markingAfterSaveMakesTheSavedFormClean() {
        var b = FormBaseline()
        var wallet = Wallet(name: "Bank", balance: 0)
        b.mark([wallet])
        wallet.balance = 5_000
        let saved: [AnyHashable] = [wallet]
        #expect(b.isDirty(saved))
        b.mark(saved)
        #expect(!b.isDirty(saved))
    }
}
