import Foundation
import Testing
@testable import Mochi

/// Dates at the edges of a month, the forecast on the last day to withdraw,
/// and buy advice for a shop whose points look like the whole price.
struct EngineDatesTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d))!
    }

    // MARK: closing on the 31st

    func closingOn31st() -> AppData {
        var a = AppData()
        a.ledgerStart = Self.day(2026, 3, 1)
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, closingDay: 31, payFrom: "Bank")]
        a.transactions = [
            Transaction(date: Self.day(2026, 3, 31), amount: -10_000, kind: .spend, account: "Rakuten Card"),
            Transaction(date: Self.day(2026, 4, 15), amount: -3_000, kind: .spend, account: "Rakuten Card"),
        ]
        return a
    }

    /// April has no 31st, so its closing is the 30th; the closings either
    /// side of it are still March 31st and May 31st, not the 30th.
    @Test func aChargeOnThe31stIsInOneStatementOnly() {
        let a = closingOn31st()
        let march = Finance.cycle(for: a.cards[0], a, today: Self.day(2026, 4, 10))
        #expect(march.lastClosing == Self.day(2026, 3, 31))
        #expect(march.statementAmount == 10_000)

        let april = Finance.cycle(for: a.cards[0], a, today: Self.day(2026, 5, 10))
        #expect(april.previousClosing == Self.day(2026, 3, 31))
        #expect(april.lastClosing == Self.day(2026, 4, 30))
        #expect(april.nextClosing == Self.day(2026, 5, 31))
        #expect(april.statementAmount == 3_000)
    }

    // MARK: projected statements further out

    func cardWithBill(dueDay: Int) -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.cards = [CreditCard(name: "JCB", dueDay: dueDay, debt: 0, closingDay: 15, payFrom: "Bank")]
        a.recurring = [Recurring(name: "Phone", amount: 3_000, kind: "expense", category: "bills", day: 5, paidBy: "JCB")]
        return a
    }

    func projected(_ a: AppData, from: Date, to: Date) -> [Date] {
        Finance.events(a, from: from, to: to)
            .filter { $0.kind == .card && $0.detail == String(localized: "Projected from bills and living") }
            .map(\.date)
    }

    /// 27 Sep 2026 is a Sunday, so the next statement leaves on the 28th; the
    /// ones after it are still the 27th, not the 28th carried forward.
    @Test func aWeekendDueDayDoesNotMoveTheMonthsAfterIt() {
        let a = cardWithBill(dueDay: 27)
        let c = Finance.cycle(for: a.cards[0], a, today: Self.day(2026, 8, 20))
        #expect(c.unbilledDue == Self.day(2026, 9, 28))
        #expect(projected(a, from: Self.day(2026, 8, 20), to: Self.day(2026, 12, 1))
                == [Self.day(2026, 10, 27), Self.day(2026, 11, 27)])
    }

    /// A due day of the 31st falls on Feb 28; March's is still the 31st.
    @Test func aDueDayCutShortInFebruaryIsWholeAgainInMarch() {
        let a = cardWithBill(dueDay: 31)
        let dates = projected(a, from: Self.day(2027, 1, 20), to: Self.day(2027, 6, 1))
        #expect(dates.first == Self.day(2027, 3, 31))
        #expect(dates.contains(Self.day(2027, 5, 31)))
        #expect(!dates.contains { Calendar.current.component(.day, from: $0) == 28 })
    }

    // MARK: withdrawing on the last day

    func marketplaceBook() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 0),
                     Wallet(name: "Mercari", balance: 50_000, payoutTo: "SMBC", payoutFee: 200, payoutDays: 3)]
        a.recurring = [Recurring(name: "Rent", amount: 40_000, kind: "expense", category: "rent", day: 20, paidBy: "SMBC")]
        return a
    }

    /// Wallet says "withdraw by today" on the last day; the forecast has to
    /// count that withdrawal too, or it calls the account short. It counts
    /// from the day the money lands, three business days on.
    @Test func aWithdrawalWhoseLastDayIsTodayStillCounts() {
        let a = marketplaceBook()
        let end = Self.day(2026, 10, 31)
        let by = BusinessCalendar.latestStart(businessDays: 3, arrivingBy: Self.day(2026, 10, 20))
        let payouts = Finance.events(a, from: by, to: end).filter { $0.kind == .payout }
        #expect(payouts.map(\.date) == [BusinessCalendar.adding(businessDays: 3, to: by)])
        #expect(payouts.first!.date < Self.day(2026, 10, 20))
        #expect(payouts.first?.amount == 49_800)
        #expect(Finance.accountForecast(a, to: end, today: by)["SMBC"]?.allSatisfy { $0.balanceAfter >= 0 } == true)

        let dayAfter = Calendar.current.date(byAdding: .day, value: 1, to: by)!
        #expect(Finance.events(a, from: dayAfter, to: end).allSatisfy { $0.kind != .payout })
    }

    /// ¥10,000 in the bank, ¥100,000 on Mercari (three business days to
    /// withdraw), rent of ¥60,000 on Mon 1 Feb 2027 and JCB's ¥30,000 on Thu 4 Feb.
    func withdrawalBook() -> AppData {
        var a = AppData()
        a.ledgerStart = Self.day(2026, 12, 1)
        a.wallets = [Wallet(name: "Bank", balance: 10_000),
                     Wallet(name: "Mercari", balance: 100_000, payoutTo: "Bank", payoutDays: 3)]
        var card = CreditCard(name: "JCB", dueDay: 4, debt: 30_000, closingDay: 15, payFrom: "Bank")
        card.statementDate = Self.day(2027, 1, 15)
        a.cards = [card]
        a.recurring = [Recurring(name: "Rent", amount: 60_000, kind: "expense", category: "rent", day: 1, paidBy: "Bank")]
        return a
    }

    /// Asked for on Thu 28 Jan, the money lands Tue 2 Feb: it pays JCB on
    /// the 4th and not the rent on the 1st, and Home and Wallet both say so.
    /// Dated on the day it was asked for, it covered the rent and Home said
    /// all was paid while Wallet called the bank short.
    @Test func aWithdrawalPaysNoDebitBeforeItLands() {
        let a = withdrawalBook()
        let today = Self.day(2027, 1, 28)
        let end = Self.day(2027, 2, 5)
        let payout = Finance.events(a, from: today, to: end).first { $0.kind == .payout }
        #expect(payout?.date == Self.day(2027, 2, 2))
        let short = Finance.accountShortfalls(a, to: end, today: today)
        #expect(short.first?.account == "Bank")
        #expect(short.first?.date == Self.day(2027, 2, 1))
        #expect(short.first?.shortBy == 50_000)
        #expect(Finance.cardRound(a, to: end, today: today) != .covered)
        let note = Finance.accountNotes(a, today: today).first { $0.wallet.name == "Mercari" }
        #expect(note?.withdrawBy == today)
        #expect(note?.forDebit == Self.day(2027, 2, 4))
    }

    /// In time, the withdrawal aims at the first debit the bank cannot pay
    /// alone — the rent — not the last one: asked for by Tue 26 Jan, it
    /// lands Fri 29 and both debits are paid.
    @Test func aWithdrawalAimsAtTheFirstDebitThatNeedsIt() {
        let a = withdrawalBook()
        let today = Self.day(2027, 1, 20)
        let end = Self.day(2027, 2, 5)
        let payout = Finance.events(a, from: today, to: end).first { $0.kind == .payout }
        #expect(payout?.date == Self.day(2027, 1, 29))
        #expect(Finance.accountShortfalls(a, to: end, today: today).isEmpty)
        #expect(Finance.cardRound(a, to: end, today: today) == .covered)
        let note = Finance.accountNotes(a, today: today).first { $0.wallet.name == "Mercari" }
        #expect(note?.withdrawBy == Self.day(2027, 1, 26))
        #expect(note?.forDebit == Self.day(2027, 2, 1))
        #expect(note?.forDebitName == "Rent")
    }

    // MARK: buy advice

    /// Points typed as the whole price would make the shop pay for it all;
    /// the rate is held under 100% so the most to pay is still a figure.
    @Test func pointsAsLargeAsThePriceDoNotBreakBuyAdvice() {
        var a = AppData()
        a.channels = [SalesChannel(name: "Mercari", rate: 10)]
        a.items = [Item(name: "Lens", boughtOn: Self.day(2026, 1, 1), buyPrice: 100_000, boughtFrom: "MapCamera",
                        cardName: "", pointsEarned: 100_000, estimatedPrice: 0, plannedChannel: "Mercari")]
        #expect(Finance.pointRate(atShop: "MapCamera", a) == 99)
        let advice = Finance.buyAdvice(sellFor: 120_000, channel: "Mercari", postage: 0,
                                       shop: "MapCamera", target: 108_000, a)
        #expect(advice.maxPrice == 0)
        let dearer = Finance.buyAdvice(sellFor: 120_000, channel: "Mercari", postage: 0,
                                       shop: "MapCamera", target: 10_000, a)
        #expect(dearer.maxPrice > 0)
    }
}
