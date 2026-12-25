import Foundation
import Testing
@testable import Mochi

/// The money you have: accounts and marketplace balances, nothing owed taken
/// off, and the cards due this round shown apart (decision #36).
struct HoldingsTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000), Wallet(name: "Cash", balance: 30_000),
                     Wallet(name: "Mercari", balance: 42_000, payoutTo: "Bank")]
        var gold = Investment(name: "Gold bar", kind: "gold", value: 400_000); gold.quantity = 20
        var btc = Investment(name: "Bitcoin", kind: "crypto", value: 460_000); btc.quantity = 0.035
        a.investments = [gold, btc, Investment(name: "NISA", kind: "tsumitate", value: 820_000)]
        a.pointWallets = [PointWallet(name: "PayPay", points: 5_000, spendAnywhere: true)]
        a.loans = [Loan(person: "Linh", direction: 1, amount: 20_000, currency: "JPY")]
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 300_000, closingDay: 15)]
        return a
    }

    @Test func onlyAccountsAndMarketplacesAreCounted() {
        let h = Finance.holdings(book())
        #expect(h.parts.map(\.source) == [.accounts, .marketplace])
        #expect(h.parts.map(\.amount) == [530_000, 42_000])
        #expect(h.total == 572_000, "gold, coins, funds, points and money lent are not money you have")
    }

    /// What an older version was told to count is kept in the file, not read.
    @Test func theOldChoiceOfSourcesIsNotRead() {
        var a = book()
        a.holdingSources = ["gold", "lent"]
        #expect(Finance.holdings(a) == Finance.holdings(book()))
    }

    @Test func aSourceHoldingNothingIsNotListed() {
        var a = book()
        a.wallets.removeLast()
        #expect(Finance.holdings(a).parts.map(\.source) == [.accounts])
    }

    @Test func theCardsDueAreShownApartAndTakenOffWhatIsLeft() {
        // 6 Sep: the statement closed 15 Aug is debited 10 Sep.
        let today = Self.day(2026, 9, 6)
        let a = book()
        #expect(Finance.cardsDue(a, today: today) == 300_000)
        #expect(Finance.leftAfterCards(a, today: today) == 530_000 + 42_000 - 300_000)
        // Nothing owed is taken off what you have itself.
        #expect(Finance.holdings(a).total == 572_000)
    }

    /// Two cards on one day are both named under their one amount, and what is
    /// left is the figure Home shows, not the bank's running balance.
    @MainActor @Test func theNextPaymentNamesEveryCardAndSaysHomesFigure() {
        var a = book()
        // No closing day: the statement closes today, so it is due whenever this runs.
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 10, debt: 200_000),
                   CreditCard(name: "SMBC Card", dueDay: 10, debt: 100_000)]
        let s = Store(data: .empty)
        s.data = a
        #expect(s.cardsDue == 300_000)
        let day = Finance.DueDay(date: Self.day(2026, 9, 10), amount: -300_000, names: ["Rakuten Card", "SMBC Card"], balanceAfter: 230_000)
        let line = s.nextPaymentLine(day)
        #expect(line.contains("Rakuten Card and SMBC Card on"))
        #expect(line.contains(s.format(300_000)))
        #expect(line.contains("Cash left once the cards are paid: \(s.format(s.leftAfterCards))"))
        #expect(!line.contains(s.format(230_000)))
    }
}
