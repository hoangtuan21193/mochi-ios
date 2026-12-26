import Testing
import Foundation
@testable import Mochi

/// Transactions › Not marked: the list has to hold exactly the spends the
/// month's result says nobody has marked, or its count could never reach zero.
struct BusinessMarkTests {
    private func day(_ d: Int) -> Date { Calendar.book.date(from: DateComponents(year: 2026, month: 12, day: d))! }

    private var book: AppData {
        var a = AppData.empty
        a.ledgerStart = day(1)
        a.spendingCategories = SpendingCategory.defaults
        a.transactions = [
            Transaction(date: day(2), amount: -5_000, kind: .spend, account: "SMBC", category: "Groceries"),
            Transaction(date: day(3), amount: -800, kind: .spend, account: "SMBC", category: "Other"),
            Transaction(date: day(4), amount: -600, kind: .spend, account: "SMBC", category: "Other", business: true),
            Transaction(date: day(5), amount: -300, kind: .spend, account: "SMBC"),
            Transaction(date: day(6), amount: 200, kind: .refund, account: "SMBC", category: "Other"),
            Transaction(date: day(7), amount: -9_000, kind: .asset, account: "SMBC"),
            Transaction(date: day(8), amount: 4_000, kind: .income, account: "SMBC"),
            Transaction(date: day(9), amount: 1_000, kind: .move, account: "SMBC", toAccount: "Cash"),
        ]
        return a
    }

    @Test func theFilterListsWhatTheResultCounts() {
        let a = book
        let list = Finance.transactions(a, in: nil, filter: .unsaid)
        #expect(list.map(\.amount) == [200, -300, -800])
        let r = Finance.businessResult(a, in: nil)
        #expect(list.count == r.unsaidCount && -list.reduce(0) { $0 + $1.spendingAmount } == r.unsaidAmount)
        #expect(list.map(\.id) == Finance.unsaidSpends(a, for: .all).map(\.id))
    }

    @MainActor @Test func markingOneTakesItOffTheList() {
        let s = Store(data: .empty)
        s.data = book
        let t = s.transactions(in: nil, filter: .unsaid)[1]
        s.setBusiness(t, false)
        #expect(!s.transactions(in: nil, filter: .unsaid).contains { $0.id == t.id })
        #expect(s.transactions.first { $0.id == t.id }.map(s.isBusiness) == .some(false))
    }
}
