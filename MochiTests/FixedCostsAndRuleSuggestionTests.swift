import Foundation
import Testing
@testable import Mochi

/// A fixed cost waits to be confirmed on its business day, and Rules
/// does not offer a rule for a shop a place rule already covers.
struct FixedCostsAndRuleSuggestionTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d))!
    }
    static func same(_ a: Date, _ b: Date) -> Bool { Calendar.current.isDate(a, inSameDayAs: b) }

    /// Electricity on Sun 20 Dec 2026 leaves Mon 21 Dec; on the 24th, unbooked,
    /// it waits to be confirmed, and so does a subscription due on the 1st.
    @Test func anOverdueBillIsToConfirmOnItsBusinessDay() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank"),
                       Recurring(name: "Electricity", amount: 8_000, kind: "expense", category: "utility", day: 20, paidBy: "Bank"),
                       Recurring(name: "Music", amount: 1_080, kind: "expense", category: "subscription", day: 1, paidBy: "Bank")]
        a.ledgerStart = Self.day(2026, 11, 1)
        a.transactions = []
        let today = Self.day(2026, 12, 24)
        let due = Finance.recurringDue(a, month: today, today: today)
        let power = due.first { $0.recurring.name == "Electricity" }
        #expect(power?.toConfirm == true)
        #expect(power?.done == false)
        #expect(power.map { Self.same($0.paidOn, Self.day(2026, 12, 21)) } == true)
        let music = due.first { $0.recurring.name == "Music" }
        #expect(music?.toConfirm == true && music?.done == false)
    }

    /// Before the book kept transactions a passed day is settled, not waiting.
    @Test func aSubscriptionBeforeTheLedgerIsPaidNotToConfirm() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank"),
                       Recurring(name: "Music", amount: 1_080, kind: "expense", category: "subscription", day: 1, paidBy: "Bank")]
        a.ledgerStart = nil
        let today = Self.day(2026, 12, 24)
        let music = Finance.recurringDue(a, month: today, today: today).first { $0.recurring.name == "Music" }
        #expect(music?.toConfirm == false && music?.done == true)
    }

    func cafeStore(rule: Rule?) -> Store {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        a.spendingCategories = [SpendingCategory(name: "Cafe")]
        a.rules = rule.map { [$0] } ?? []
        a.transactions = (1...3).map { i in
            var t = Transaction(date: Self.day(2026, 12, i), amount: 600, kind: .spend, account: "Bank")
            t.merchant = "Kobe Coffee"; t.category = "Cafe"
            t.latitude = 35.6909; t.longitude = 139.7046
            return t
        }
        s.data = a
        return s
    }

    @Test func aShopWithThreeSpendsIsOfferedARule() {
        #expect(cafeStore(rule: nil).suggestedRule(for: "Kobe Coffee")?.category == "Cafe")
    }

    @Test func aPlaceRuleCoveringTheShopMeansNoSuggestion() {
        let place = Rule(latitude: 35.6909, longitude: 139.7046, placeName: "Shinjuku 3-chome", category: "Cafe")
        #expect(cafeStore(rule: place).suggestedRule(for: "Kobe Coffee") == nil)
    }

    @Test func aPlaceRuleNamedAfterTheShopMeansNoSuggestion() {
        let place = Rule(latitude: 34.69, longitude: 135.19, placeName: "Kobe Coffee", category: "Cafe")
        #expect(cafeStore(rule: place).suggestedRule(for: "Kobe Coffee") == nil)
    }
}

/// The net worth axis draws a line only where its short label is exact.
struct AxisValuesTests {
    @Test func millionsStepInWholeTenths() {
        let v = Currency.jpy.axisValues(from: 1_700_000, to: 2_560_000)
        #expect(!v.isEmpty)
        #expect(v.allSatisfy { $0 % 100_000 == 0 })
        #expect(v.allSatisfy { (1_700_000...2_560_000).contains($0) })
        // Every label names the value its line is at.
        #expect(v.allSatisfy { Double(Currency.jpy.short($0).dropLast()).map { Int(($0 * 1_000_000).rounded()) } == $0 })
    }

    @Test func thousandsStepInWholeThousands() {
        let v = Currency.jpy.axisValues(from: 12_300, to: 48_700)
        #expect(v.allSatisfy { $0 % 1_000 == 0 })
        #expect(v.count >= 2 && v.count <= 5)
    }

    @Test func aRangeBelowZeroStartsInside() {
        let v = Currency.jpy.axisValues(from: -350_000, to: 420_000)
        #expect(v.first! >= -350_000)
        #expect(v.contains(0))
    }
}
