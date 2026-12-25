import Foundation
import Testing
@testable import Mochi

/// An account's and a card's own page (decision D3 of the inner-screen plan):
/// what moves it over the Wallet's horizon, what it holds after each, its
/// lowest point and the move that saves it; and the page's stepper back
/// through earlier months and statements.
struct AccountComingUpTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d))!
    }
    let today = day(2026, 9, 6)

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000), Wallet(name: "Savings", balance: 500_000)]
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 150_000, closingDay: 15)]
        a.cards[0].payFrom = "Bank"
        a.cards[0].statementDate = Self.day(2026, 8, 15)
        a.recurring = [
            Recurring(name: "Salary", amount: 450_000, kind: "income", category: "salary", day: 25, paidBy: "Bank"),
            Recurring(name: "Netflix", amount: 1_590, kind: "expense", category: "subscription", day: 20, paidBy: "Card"),
        ]
        a.ledgerStart = Self.day(2026, 7, 1)
        a.transactions = []
        return a
    }

    @Test func anAccountsPageWalksItsOwnForecast() {
        let a = book()
        let bank = Finance.comingUp(of: a.wallets[0], a, today: today)
        #expect(bank.account == "Bank")
        // The statement first, leaving the account short; the salary after it.
        let first = bank.rows.first!
        #expect(first.event.label == "Card")
        #expect(first.event.date == Self.day(2026, 9, 10))
        #expect(first.balanceAfter == 100_000 - 150_000)
        #expect(bank.rows.contains { $0.event.label == "Salary" && $0.event.amount == 450_000 })
        // Each row's balance is the one before it plus its amount.
        for (prev, row) in zip(bank.rows, bank.rows.dropFirst()) {
            #expect(row.balanceAfter == prev.balanceAfter! + row.event.amount)
        }
        #expect(bank.lowest?.balanceAfter == -50_000)
        #expect(bank.lowest?.date == Self.day(2026, 9, 10))
        // The move Wallet's row names, from the account with room.
        #expect(bank.move?.from == "Savings")
        #expect(bank.move?.amount == 50_000)
        // Nothing moves Savings: no rows, no lowest point, no move.
        let savings = Finance.comingUp(of: a.wallets[1], a, today: today)
        #expect(savings.rows.isEmpty && savings.lowest == nil && savings.move == nil)
    }

    @Test func aCardsPageShowsItsDebitsAgainstThePayingAccountAndTheBillsChargedToIt() {
        let a = book()
        let card = Finance.comingUp(of: a.cards[0], a, today: today)
        let bank = Finance.comingUp(of: a.wallets[0], a, today: today)
        #expect(card.account == "Bank")
        let debits = card.rows.filter { $0.event.kind == .card }
        #expect(!debits.isEmpty)
        // A debit's balance is the paying account's, walked with its other events.
        for d in debits {
            #expect(d.balanceAfter == bank.rows.first { $0.id == d.id }?.balanceAfter)
        }
        // Netflix goes on the card on the 20th: a row, but no cash that day.
        let netflix = card.rows.first { $0.event.label == "Netflix" }
        #expect(netflix?.event.date == Self.day(2026, 9, 20))
        #expect(netflix?.balanceAfter == nil)
        #expect(card.lowest?.balanceAfter == bank.lowest?.balanceAfter)
        #expect(card.move == bank.move)
        // Soonest first.
        #expect(card.rows.map(\.event.date) == card.rows.map(\.event.date).sorted())
    }

    @Test func aCardPaidFromNowhereListsItsRowsWithoutABalance() {
        var a = book()
        a.cards[0].payFrom = nil
        let card = Finance.comingUp(of: a.cards[0], a, today: today)
        #expect(card.account == nil)
        #expect(!card.rows.isEmpty)
        #expect(card.rows.allSatisfy { $0.balanceAfter == nil })
        #expect(card.lowest == nil && card.move == nil)
    }

    @Test func anAccountsPageStepsBackAMonthAtATime() {
        var a = book()
        let july = Transaction(date: Self.day(2026, 7, 20), amount: -2_000, kind: .spend, account: "Bank", merchant: "July")
        let august = Transaction(date: Self.day(2026, 8, 3), amount: -5_000, kind: .spend, account: "Bank", merchant: "August")
        let now = Transaction(date: Self.day(2026, 9, 2), amount: -1_000, kind: .spend, account: "Bank", merchant: "September")
        a.transactions = [july, august, now]
        let sep = Finance.walletMonth(a.wallets[0], a, today: today)
        #expect(sep.transactions.map(\.merchant) == ["September"])
        #expect(sep.hasEarlier)
        let aug = Finance.walletMonth(a.wallets[0], a, month: Self.day(2026, 8, 1), today: today)
        #expect(aug.transactions.map(\.merchant) == ["August"])
        #expect(aug.moneyOut == 5_000)
        #expect(aug.hasEarlier)
        // July is the month the book started keeping transactions.
        let jul = Finance.walletMonth(a.wallets[0], a, month: Self.day(2026, 7, 31), today: today)
        #expect(jul.transactions.map(\.merchant) == ["July"])
        #expect(!jul.hasEarlier)
    }

    @Test func aCardsPageStepsBackAStatementAtATime() {
        var a = book()
        let before = Transaction(date: Self.day(2026, 7, 15), amount: -3_000, kind: .spend, account: "Card", merchant: "On the July statement")
        let after = Transaction(date: Self.day(2026, 7, 16), amount: -4_000, kind: .spend, account: "Card", merchant: "On the August statement")
        let closing = Transaction(date: Self.day(2026, 8, 15), amount: -6_000, kind: .spend, account: "Card", merchant: "Closing day")
        a.transactions = [before, after, closing]
        let last = Finance.cardCharges(for: a.cards[0], a, cyclesBack: 1, today: today)
        // 16 Jul – 15 Aug: a closing day's charge is on the statement it closes.
        #expect(last.firstDay == Self.day(2026, 7, 16))
        #expect(last.closes == Self.day(2026, 8, 15))
        #expect(last.transactions.map(\.merchant) == ["Closing day", "On the August statement"])
        #expect(last.total == 10_000)
        #expect(last.hasEarlier)
        let earlier = Finance.cardCharges(for: a.cards[0], a, cyclesBack: 2, today: today)
        #expect(earlier.transactions.map(\.merchant) == ["On the July statement"])
        #expect(earlier.closes == Self.day(2026, 7, 15))
        // Without a closing day the page steps by calendar month.
        a.cards[0].closingDay = nil
        let month = Finance.cardCharges(for: a.cards[0], a, cyclesBack: 1, today: today)
        #expect(month.firstDay == Self.day(2026, 8, 1))
        #expect(month.transactions.map(\.merchant) == ["Closing day"])
        #expect(month.closes == nil)
    }

    /// Salary and a debit on one business day: the day's close is the
    /// lowest point, as Wallet's row reads it, so a page never shows a dip
    /// that the row and the move suggestion do not.
    @Test func moneyInAndOutOnOneDayIsReadAtTheDaysClose() {
        var a = book()
        a.cards[0].dueDay = 25
        a.cards[0].statementDate = Self.day(2026, 8, 15)
        a.cards[0].debt = 200_000
        let bank = Finance.comingUp(of: a.wallets[0], a, today: today)
        let sameDay = bank.rows.filter { Calendar.current.isDate($0.event.date, inSameDayAs: Self.day(2026, 9, 25)) }
        #expect(sameDay.count == 2)
        // Money in first, so no row's balance drops below the day's close.
        #expect(sameDay.first?.event.amount == 450_000)
        #expect((bank.lowest?.balanceAfter ?? 0) >= 0)
        #expect(bank.move == nil)
    }
}
