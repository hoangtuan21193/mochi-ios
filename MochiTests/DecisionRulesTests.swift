import Foundation
import Testing
@testable import Mochi

/// The rules decided together on 2026-12-24 (decisions #43–#47 and #37
/// amended): things kept to use count in net worth, what the cards leave is
/// counted from the money that pays them, the reserve is the line a shortage
/// is measured from, a budget line opens its spends, search finds an
/// account, and an empty part of a book file starts off.
struct DecisionRulesTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    let today = Self.day(2026, 9, 6)

    func item(_ name: String, keep: Bool, worth: Int, channel: String = "Mercari") -> Item {
        var i = Item(name: name, boughtOn: Self.day(2026, 8, 1), buyPrice: 200_000, cardName: "Card",
                     estimatedPrice: worth, plannedChannel: channel)
        i.keep = keep
        return i
    }

    // MARK: #43 things kept to use

    @Test func aThingKeptToUseCountsInNetWorthAtItsWorthOnItsOwnLine() {
        var a = AppData()
        a.channels = [SalesChannel(name: "Mercari", rate: 10)]
        a.defaultShippingFee = 0
        a.items = [item("Camera I use", keep: true, worth: 150_000), item("Lens to sell", keep: false, worth: 100_000)]
        let w = Finance.netWorth(a, today: today)
        #expect(w.kept == 150_000, "kept at the worth typed, no channel's fee taken off")
        #expect(w.inventory == Finance.liquidation(a), "the stock to sell stays its own line")
        #expect(w.assets == w.inventory + 150_000)
    }

    @Test func aKeptThingSoldOrWorthNothingAddsNothing() {
        var a = AppData()
        var sold = item("Old body", keep: true, worth: 90_000)
        sold.sale = SaleRecord(price: 90_000, channel: "Mercari", net: 81_000, date: today, shipping: 0)
        a.items = [sold, item("Broken", keep: true, worth: 0)]
        #expect(Finance.keptAtWorth(a) == 0)
    }

    @Test func buyingAThingToUseOnACardMovesNetWorthOnlyByTheGap() {
        var a = AppData()
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 0, closingDay: 15)]
        let before = Finance.netWorth(a, today: today).total
        // Charged on the card (a liability) and owned (an asset at worth).
        a.transactions = [Transaction(date: Self.day(2026, 9, 1), amount: -200_000, kind: .asset, account: "Card")]
        a.items = [item("Camera I use", keep: true, worth: 170_000)]
        a.ledgerStart = Self.day(2026, 1, 1)
        let after = Finance.netWorth(a, today: today)
        #expect(after.kept == 170_000)
        #expect(after.total - before == after.kept - after.unbilledCharges - after.cardDebt)
    }

    @Test func trackAsABelongingSaysWhatNetWorthWillHoldForUseAndForSale() {
        var a = AppData()
        a.channels = [SalesChannel(name: "Mercari", rate: 10)]
        a.defaultShippingFee = 1_000
        let spend = Transaction(date: today, amount: -100_000, kind: .spend, account: "Bank")
        let use = Finance.belongingEffect(transaction: spend, worth: 80_000, toResell: false, a)
        #expect(use == Finance.BelongingEffect(spending: -100_000, belongings: 80_000))
        // Saving moves net worth by what the thing is counted at: the money
        // left when the spend was booked, and stays left.
        #expect(use.netWorth == 80_000)
        var booked = a
        booked.wallets = [Wallet(name: "Bank", balance: 300_000)]
        booked.ledgerStart = Self.day(2026, 1, 1)
        booked.transactions = [spend]
        let before = Finance.netWorth(booked, today: today).total
        var tracked = spend
        tracked.kind = .asset
        booked.transactions = [tracked]
        var kept = Item(name: "Lens", boughtOn: today, buyPrice: 100_000, cardName: "Bank", estimatedPrice: 80_000, plannedChannel: "Mercari")
        kept.keep = true
        booked.items = [kept]
        #expect(Finance.netWorth(booked, today: today).total - before == use.netWorth)
        // To sell on: what it would bring through the first channel, as
        // `liquidation` counts it, not the worth typed.
        let sell = Finance.belongingEffect(transaction: spend, worth: 80_000, toResell: true, a)
        #expect(sell.belongings == 80_000 - 8_000 - 1_000)
        #expect(sell.netWorth == sell.belongings)
        // A point channel pays no yen: nothing in net worth.
        a.channels = [SalesChannel(name: "MapCamera", rate: 5, isPoints: true)]
        #expect(Finance.belongingEffect(transaction: spend, worth: 80_000, toResell: true, a).belongings == 0)
    }

    // MARK: #44 left once the cards are paid

    @Test func leftAfterCardsCountsOnlyTheMoneyThatPaysThem() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 200_000), Wallet(name: "Mercari", balance: 30_000, payoutTo: "Bank")]
        var gold = Investment(name: "Gold", kind: "gold", value: 900_000); gold.quantity = 40
        a.investments = [gold]
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 300_000, closingDay: 15)]
        #expect(Finance.holdings(a).total == 230_000, "gold typed into an older book is not money you have")
        // Gold cannot pay a card on the 10th: what is left is short.
        #expect(Finance.leftAfterCards(a, today: today) == 230_000 - 300_000)
        // Whatever Home is set to count, the cards are measured against the same money.
        a.holdingSources = ["gold"]
        #expect(Finance.leftAfterCards(a, today: today) == -70_000)
    }

    // MARK: #45 the reserve

    @Test func theShortfallIsMeasuredFromTheReserve() {
        let d = Self.day(2026, 9, 10)
        let days = [Finance.DueDay(date: d, amount: -50_000, names: ["Card"], balanceAfter: 60_000)]
        #expect(Finance.shortfall(days) == nil, "above zero: the payment can be made")
        let short = Finance.shortfall(days, reserve: 100_000)
        #expect(short?.amount == 40_000)
        #expect(short?.from == d)
    }

    @Test func theHouseholdVerdictKeepsTheReserveAndAnAccountKeepsZero() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 350_000)]
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 300_000, closingDay: 15, payFrom: "Bank")]
        let end = Finance.Horizon.cards.end(a, today: today)
        #expect(Finance.cardRound(a, to: end, today: today) == .covered)
        a.safetyBuffer = 100_000
        guard case .householdShort(let amount, _) = Finance.cardRound(a, to: end, today: today) else {
            Issue.record("50,000 left against a 100,000 reserve is short"); return
        }
        #expect(amount == 50_000)
        #expect(Finance.accountShortfalls(a, to: end, today: today).isEmpty, "the account itself can pay")
    }

    @Test func uncategorisedSpendsAreCountedUnderOther() {
        var a = AppData()
        a.transactions = [Transaction(date: today, amount: -1_000, kind: .spend, account: "Bank")]
        let day = DateInterval(start: Calendar.current.startOfDay(for: today), duration: 86_400)
        #expect(Finance.spendingByCategory(a, in: day).map(\.name) == ["Other"])
    }

    // MARK: #47 search by account

    @Test func searchFindsTheAccountsATransactionMovesBetween() {
        var a = AppData()
        a.transactions = [
            Transaction(date: today, amount: -1_200, kind: .spend, account: "PayPay", merchant: "Lawson"),
            Transaction(date: today, amount: -30_000, kind: .move, account: "SMBC", toAccount: "PayPay", merchant: "Top-up"),
            Transaction(date: today, amount: -800, kind: .spend, account: "Cash", merchant: "Kiosk"),
        ]
        #expect(Finance.transactions(a, in: nil, search: "paypay").count == 2)
        #expect(Finance.transactions(a, in: nil, search: "smbc").map(\.merchant) == ["Top-up"])
        #expect(Finance.transactions(a, in: nil, search: "lawson").count == 1, "the shop is still found")
    }

    // MARK: #37 amended: an empty part starts off

    @Test func aPartTheFileHasNoneOfStartsOffUnderReplaceButCanBeTaken() {
        var book = AppData()
        book.items = [item("Lens", keep: false, worth: 10_000)]
        book.wallets = [Wallet(name: "Bank", balance: 1_000)]
        var file = AppData()
        file.wallets = [Wallet(name: "Bank", balance: 2_000), Wallet(name: "Cash", balance: 500)]
        file.exportedGroups = ["belongings", "money"]
        #expect(BookTransfer.changing(file, book: book, mode: .replace).contains(.belongings),
                "replacing would change it: it would empty it")
        let on = BookTransfer.startsOn(file, book: book, mode: .replace)
        #expect(!on.contains(.belongings))
        #expect(on.contains(.money))
        // Under Merge nothing is added from an empty part, so it is off there too.
        #expect(!BookTransfer.startsOn(file, book: book, mode: .merge).contains(.belongings))
        #expect(BookTransfer.isEmpty(.belongings, in: file))
        #expect(!BookTransfer.isEmpty(.settings, in: file), "settings are values, never empty")
    }
}
