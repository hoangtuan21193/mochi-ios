import Foundation
import Testing
@testable import Mochi

/// The screen decisions of 2026-12-24 (#52, #53): an account has a page of
/// its own with the month's transactions on it, and the Recurring calendar
/// dots each item on the day its money moves (LedgerTests holds those).
struct ScreensDecisionTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 500_000), Wallet(name: "PayPay", balance: 10_000)]
        a.ledgerStart = Self.day(2026, 1, 1)
        var topUp = Transaction(date: Self.day(2026, 12, 5), amount: 20_000, kind: .move, account: "SMBC", merchant: "")
        topUp.toAccount = "PayPay"
        a.transactions = [
            Transaction(date: Self.day(2026, 12, 10), amount: -1_200, kind: .spend, account: "PayPay", merchant: "Lawson"),
            Transaction(date: Self.day(2026, 12, 3), amount: -800, kind: .spend, account: "PayPay", merchant: "FamilyMart"),
            topUp,
            // Last month's, and another account's: neither is on PayPay's December.
            Transaction(date: Self.day(2026, 11, 28), amount: -500, kind: .spend, account: "PayPay", merchant: "7-Eleven"),
            Transaction(date: Self.day(2026, 12, 11), amount: -3_000, kind: .spend, account: "SMBC", merchant: "Amazon"),
            Transaction(date: Self.day(2026, 12, 25), amount: 300_000, kind: .income, account: "SMBC", merchant: "Salary"),
        ]
        return a
    }

    // MARK: #52 An account's page

    @Test func anAccountsMonthHoldsEveryTransactionThatTouchesIt() {
        let a = book()
        let paypay = Finance.walletMonth(a.wallets[1], a, today: Self.day(2026, 12, 24))
        // The top-up into it is on its page as well as the spends from it, newest first.
        #expect(paypay.transactions.map(\.merchant) == ["Lawson", "", "FamilyMart"])
        #expect(paypay.moneyIn == 20_000)
        #expect(paypay.moneyOut == 2_000)
        #expect(Calendar.book.component(.day, from: paypay.from) == 1)
    }

    @Test func aMoveCountsOutOfTheAccountItLeftAndNothingAheadOfTodayIsListed() {
        let a = book()
        let smbc = Finance.walletMonth(a.wallets[0], a, today: Self.day(2026, 12, 24))
        // The salary on the 25th has not happened on the 24th.
        #expect(smbc.transactions.map(\.merchant) == ["Amazon", ""])
        #expect(smbc.moneyIn == 0)
        #expect(smbc.moneyOut == 23_000)
    }
}
