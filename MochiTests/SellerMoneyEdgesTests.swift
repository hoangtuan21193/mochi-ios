import Testing
import Foundation
@testable import Mochi

private func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.book.date(from: DateComponents(year: y, month: m, day: d))! }
private let december = Finance.Period.month(year: 2026, month: 12)

private func book() -> AppData {
    var a = AppData.empty
    a.ledgerStart = day(2026, 1, 1)
    a.transactions = []
    a.sellerBook = true
    a.spendingCategories = SpendingCategory.defaults
    a.wallets = [Wallet(name: "Bank", balance: 100_000), Wallet(name: "Balance", balance: 0, payoutTo: "Bank", payoutFee: 200)]
    a.channels = [SalesChannel(name: "Mercari", rate: 10)]
    a.defaultShippingFee = 800
    return a
}

private func thing(_ price: Int, units: Int? = nil, from account: String = "Bank") -> Item {
    var i = Item(name: "Lens", boughtOn: day(2026, 12, 1), buyPrice: price, boughtFrom: "Shop", cardName: account,
                 estimatedPrice: price, plannedChannel: "Mercari")
    i.quantity = units
    return i
}

@MainActor private func store(_ a: AppData) -> Store {
    let s = Store(data: .empty)
    s.data = a
    return s
}

@MainActor private func bank(_ s: Store) -> Int { s.balance(of: s.data.wallets.first { $0.name == "Bank" }!) }

/// Money a sale moves must come out the same whichever way the user gets
/// there: in another order, on part of a purchase, or after an account went.
@MainActor struct SellerMoneyEdgesTests {

    // MARK: The card that paid

    @Test func sellingAThingNoPurchaseWasBookedForLeavesItsCostOnTheCard() {
        var a = book()
        a.ledgerStart = day(2026, 12, 19)
        a.cards = [CreditCard(name: "Saison", dueDay: 4, debt: 0, closingDay: 15, payFrom: "Bank")]
        var one = thing(30_000, from: "Saison"); one.boughtOn = day(2026, 12, 17)
        var lot = thing(9_000, units: 3, from: "Saison"); lot.boughtOn = day(2026, 12, 17)
        a.items = [one, lot]
        let s = store(a)
        let today = day(2026, 12, 20)
        let owed = { Finance.cycle(for: s.data.cards[0], s.data, today: today).unbilled }
        #expect(owed() == 39_000)
        s.sell(one, channelName: "Mercari", price: 40_000, into: "Bank", on: today)
        #expect(owed() == 39_000)
        s.sell(lot, channelName: "Mercari", price: 6_000, into: "Bank", on: today, count: 1)
        #expect(owed() == 39_000)
    }

    // MARK: Refunds on a followed sale

    private func followed() -> Store {
        var a = book(); a.tracksOrders = true
        let s = store(a)
        s.addItem(thing(5_000))
        s.sell(s.data.items[0], channelName: "Mercari", price: 10_000, into: "Bank", on: day(2026, 12, 10))
        return s
    }
    private func pay(_ s: Store) {
        while Finance.stage(s.data.items[0].sale!) != .done { s.advanceSale(s.data.items[0], on: day(2026, 12, 12)) }
    }

    @Test func aRefundBeforeTheMoneyCanBeTypedAgainAfterIt() {
        let s = followed()
        s.refundSale(s.data.items[0], amount: 1_000, on: day(2026, 12, 11))
        pay(s)
        #expect(bank(s) == 102_200)
        s.refundSale(s.data.items[0], amount: 1_500, on: day(2026, 12, 13))
        #expect(bank(s) == 101_700)
        s.refundSale(s.data.items[0], amount: 0, on: day(2026, 12, 13))
        #expect(bank(s) == 103_200)
    }

    @Test func steppingBackAndPayingAgainTakesTheRefundOffOnce() {
        let s = followed()
        pay(s)
        s.refundSale(s.data.items[0], amount: 1_000, on: day(2026, 12, 13))
        s.stepSaleBack(s.data.items[0])
        #expect(bank(s) == 95_000 && s.awaitingPayout == 7_200)
        pay(s)
        #expect(bank(s) == 102_200)
        s.unsell(s.data.items[0])
        #expect(bank(s) == 95_000)
    }

    @Test func aSaleWhoseAccountWentAsksWhereItsMoneyLands() {
        let s = followed()
        let gone = s.data.wallets[0].name
        #expect(s.salesWaiting(for: gone) == 1 && !s.asksPayoutAccount(s.data.items[0].sale!))
        s.deleteWallet(s.data.wallets[0])
        for _ in 0..<2 { s.advanceSale(s.data.items[0], on: day(2026, 12, 12)) }
        #expect(s.asksPayoutAccount(s.data.items[0].sale!) && s.awaitingPayout == 8_200)
        s.advanceSale(s.data.items[0], on: day(2026, 12, 12), into: "Balance")
        #expect(s.balance(of: s.data.wallets[0]) == 8_200 && s.awaitingPayout == 0)
        #expect(s.data.items[0].sale?.payInto == "Balance" && !s.asksPayoutAccount(s.data.items[0].sale!))
    }

    // MARK: Parts of one purchase

    @Test func clearingWhatPaidForOnePartLeavesTheOthersPaidFor() {
        let s = store(book())
        s.addItem(thing(30_000, units: 3))
        s.sell(s.data.items[0], channelName: "Mercari", price: 15_000, on: day(2026, 12, 10), count: 1)
        var part = s.data.items.first { $0.isSold }!
        let was = part
        part.cardName = ""
        #expect(s.purchaseOutcome(of: part, was: was).contains("Bank"))
        s.update(part)
        #expect(bank(s) == 80_000)
        // What is left still pays for itself alone.
        var rest = s.data.items.first { !$0.isSold }!
        #expect(s.transactions.first { $0.kind == .asset }?.itemID == rest.id)
        rest.buyPrice = 22_000
        s.update(rest)
        #expect(bank(s) == 78_000)
        s.deleteItem(rest)
        #expect(bank(s) == 100_000)
    }

    @Test func anotherAccountOnOnePartMovesTheWholePurchase() {
        let s = store(book())
        s.addItem(thing(30_000, units: 3))
        s.sell(s.data.items[0], channelName: "Mercari", price: 15_000, on: day(2026, 12, 10), count: 1)
        let was = s.data.items.first { !$0.isSold }!
        var rest = was
        rest.cardName = "Balance"
        #expect(s.purchaseOutcome(of: rest, was: was).contains(s.format(30_000)))
        s.update(rest)
        #expect(bank(s) == 100_000 && s.balance(of: s.data.wallets[1]) == -30_000)
        #expect(s.data.items.allSatisfy { $0.cardName == "Balance" })
    }

    // MARK: Deleting what a mark came from

    @Test func deletingAFixedCostOrACategoryKeepsPastProfit() {
        var a = book()
        a.recurring = [Recurring(id: "r", name: "Shop", amount: 4_980, kind: "expense", day: 1, paidBy: "Bank", business: true)]
        a.transactions = [
            Transaction(date: day(2026, 12, 1), amount: -4_980, kind: .spend, account: "Bank", category: "Other", scheduleID: "r"),
            Transaction(date: day(2026, 12, 2), amount: -3_000, kind: .spend, account: "Bank", category: "Packaging"),
            Transaction(date: day(2026, 12, 2), amount: -700, kind: .spend, account: "Bank", category: "Transport"),
        ]
        let s = store(a)
        let was = s.businessResult(for: december)
        #expect(was.expenses == 7_980 && was.unsaidCount == 1)
        s.deleteRecurring(s.recurring[0])
        s.deleteSpendingCategory(s.spendingCategories.first { $0.name == "Packaging" }!)
        #expect(s.businessResult(for: december) == was)
        // Only what would have changed is written down.
        #expect(s.transactions.map(\.business) == [true, true, nil])
    }

    // MARK: A place that starts paying points

    @Test func aPlaceWithSalesKeepsHowItPays() {
        let s = store(book())
        s.addItem(thing(5_000))
        s.sell(s.data.items[0], channelName: "Mercari", price: 10_000, into: "Bank", on: day(2026, 12, 10))
        var ch = s.data.channels[0]; ch.isPoints = true
        #expect(!s.updateChannel(ch, oldName: "Mercari"))
        #expect(s.businessResult(for: december).profit == 3_200)
        // Returned, the sale is still told by the place's name.
        s.returnSale(s.data.items[0], on: day(2026, 12, 12))
        #expect(!s.updateChannel(ch, oldName: "Mercari"))
        ch.isPoints = false; ch.name = "メルカリ"
        #expect(s.updateChannel(ch, oldName: "Mercari"))
        #expect(s.data.items[0].pastSales?.first?.channel == "メルカリ")
    }

    // MARK: Undo

    @Test func undoingTheSaleOfAThingKeptToUseKeepsItAgain() {
        var a = book()
        var mine = thing(50_000); mine.keep = true
        a.items = [mine]
        let s = store(a)
        s.sell(mine, channelName: "Mercari", price: 60_000, into: "Bank", on: day(2026, 12, 10))
        #expect(!s.data.items[0].keep)
        s.unsell(s.data.items[0])
        #expect(s.data.items == a.items)
    }

    // MARK: What the last visit to a shop says

    @Test func theLastMarkAtAShopNeverBeatsTheCategory() {
        var a = book()
        a.transactions = [Transaction(date: day(2026, 12, 1), amount: -3_000, kind: .spend, account: "Bank", merchant: "Amazon",
                                      category: "Packaging", business: true)]
        let s = store(a)
        s.addTransaction(Transaction(date: day(2026, 12, 2), amount: -8_000, kind: .spend, account: "Bank", merchant: "Amazon", category: "Groceries"))
        #expect(s.businessResult(for: december).expenses == 3_000)
        // The rule names the category first, and then it is the one that says.
        s.addRule(Rule(contains: "Amazon", category: "Groceries"))
        s.addTransaction(Transaction(date: day(2026, 12, 3), amount: -500, kind: .spend, account: "Bank", merchant: "Amazon"))
        #expect(s.businessResult(for: december).expenses == 3_000)
        // A category that can be either still takes the shop's.
        s.addTransaction(Transaction(date: day(2026, 12, 4), amount: -400, kind: .spend, account: "Bank", merchant: "Amazon", category: "Other"))
        #expect(s.businessResult(for: december).expenses == 3_400)
    }

    // MARK: An emptied marketplace

    @Test func anEmptyMarketplaceHasNothingToWithdraw() {
        var a = book()
        a.cards = [CreditCard(name: "Card", dueDay: 26, debt: 9_000, closingDay: 31, payFrom: "Bank", statementDate: day(2026, 12, 31))]
        a.wallets[1].balance = 5_000
        let today = day(2027, 1, 5)
        let note = { (a: AppData) in Finance.accountNotes(a, today: today).first { $0.wallet.name == "Balance" }! }
        #expect(note(a).withdrawBy != nil)
        for left in [0, 200] {
            a.wallets[1].balance = left
            #expect(note(a).withdrawBy == nil && note(a).forDebit == nil && note(a).forDebitName == nil)
        }
    }
}

/// A sheet and a book file bring back what they took out.
@MainActor struct SellerTransferTests {

    // MARK: Sheet

    private func imported(_ channel: String, into a: AppData, plans: [String: Store.ImportChannelPlan] = [:]) -> Item {
        let s = store(a)
        let sheet = ["Name\tDate\tBuy\tChannel\tStatus\tSold price\tNet", "Strap\t1/12/2026\t5000\t\(channel)\tsold\t10000\t"].joined(separator: "\n")
        s.commitImport(s.parseImport(sheet), channelPlans: plans)
        return s.data.items[0]
    }

    @Test func aBlankNetIsWorkedOutFromTheChannelTheRowEndsUpOn() {
        #expect(imported("Mercari", into: book()).sale?.net == 8_200)
        #expect(imported("mercari", into: book()).sale?.net == 8_200)
        #expect(imported("Rakuma", into: book(), plans: ["Rakuma": .create(rate: 6, isPoints: false)]).sale?.net == 8_600)
        #expect(imported("Merucari", into: book(), plans: ["Merucari": .use("Mercari")]).sale?.net == 8_200)
    }

    @Test func aSheetBringsBackEveryPartOfAPurchaseAndItsCosts() {
        for format in Store.ExportFormat.allCases {
            let s = store(book())
            var i = thing(30_000, units: 3); i.purchaseCosts = 3_000
            s.addItem(i)
            s.sell(s.data.items[0], channelName: "Mercari", price: 15_000, into: "Bank", on: day(2026, 12, 10), count: 1)
            let sheet = s.exportText(format: format, scope: .all)

            let fresh = store(book())
            let preview = fresh.parseImport(sheet)
            #expect(preview.rows.map(\.include) == [true, true])
            fresh.commitImport(preview)
            #expect(fresh.data.items.map(\.units) == [1, 2] && fresh.data.items.map(\.cost) == [11_000, 22_000])
            #expect(fresh.businessResult(for: december).profit == s.businessResult(for: december).profit)

            // Read again it is the same purchase, and nothing is sold by it.
            let again = fresh.parseImport(sheet)
            #expect(again.rows.allSatisfy { !$0.include && $0.updates == nil })
        }
    }

    // MARK: Book file

    @Test func anOlderCopyMergedBackDoesNotDoubleWhatSold() {
        let s = store(book())
        s.addItem(thing(30_000, units: 3))
        let old = BookTransfer.export(s.data, groups: Set(BookGroup.allCases))
        s.sell(s.data.items[0], channelName: "Mercari", price: 15_000, into: "Bank", on: day(2026, 12, 10), count: 1)
        let merged = BookTransfer.apply(old, to: s.data, groups: Set(BookGroup.allCases), mode: .merge)
        #expect(merged.items.reduce(0) { $0 + $1.units } == 3 && merged.items.reduce(0) { $0 + $1.cost } == 30_000)
        #expect(merged.items == s.data.items)
        // The other way round: the file is the one that sold a part.
        let newer = BookTransfer.export(s.data, groups: Set(BookGroup.allCases))
        var before = book(); before.items = old.items; before.transactions = old.transactions
        let caughtUp = BookTransfer.apply(newer, to: before, groups: Set(BookGroup.allCases), mode: .merge)
        #expect(Set(caughtUp.items) == Set(s.data.items))
        // Another part sold since the file was written: still three.
        s.sell(s.data.items.first { !$0.isSold }!, channelName: "Mercari", price: 15_000, into: "Bank", on: day(2026, 12, 11), count: 1)
        let again = BookTransfer.apply(newer, to: s.data, groups: Set(BookGroup.allCases), mode: .merge)
        #expect(again.items.reduce(0) { $0 + $1.units } == 3 && again.items.reduce(0) { $0 + $1.cost } == 30_000)
    }

    @Test func aFollowedSaleIsPaidIntoTheAccountAsThisBookSpellsIt() {
        var a = book(); a.wallets = [Wallet(name: "SMBC", balance: 0)]
        var file = book(); file.wallets = [Wallet(name: "Smbc", balance: 0)]
        var sale = SaleRecord(price: 10_000, channel: "mercari", net: 8_200, date: day(2026, 12, 2))
        sale.tracked = true; sale.payInto = "Smbc"
        var i = thing(5_000, from: ""); i.sale = sale; i.pastSales = [sale]
        file.channels = [SalesChannel(name: "mercari", rate: 10)]
        file.items = [i]
        let out = BookTransfer.apply(file, to: a, groups: Set(BookGroup.allCases), mode: .merge)
        #expect(out.items[0].sale?.payInto == "SMBC" && out.items[0].sale?.channel == "Mercari")
        #expect(out.items[0].pastSales?[0].payInto == "SMBC" && out.items[0].pastSales?[0].channel == "Mercari")
    }

    @Test func anOlderFileDoesNotWipeWhatIsBusiness() {
        var a = book()
        let ix = a.spendingCategories!.firstIndex { $0.name == "Utilities" }!
        a.spendingCategories![ix].business = true
        a.recurring = [Recurring(id: "r", name: "Shop", amount: 900, kind: "expense", day: 1, paidBy: "Bank", business: true)]
        a.transactions = [
            Transaction(id: "u", date: day(2026, 12, 2), amount: -8_000, kind: .spend, account: "Bank", category: "Utilities"),
            Transaction(id: "r1", date: day(2026, 12, 1), amount: -900, kind: .spend, account: "Bank", category: "Other", scheduleID: "r"),
            Transaction(id: "o", date: day(2026, 12, 3), amount: -100, kind: .spend, account: "Bank", category: "Other", business: true),
        ]
        var old = a
        old.sellerBook = nil
        old.spendingCategories = [SpendingCategory(name: "Utilities"), SpendingCategory(name: "Groceries")]
        old.recurring![0].business = nil
        old.transactions![2].business = nil
        let merged = BookTransfer.apply(old, to: a, groups: Set(BookGroup.allCases), mode: .merge)
        #expect(Finance.businessResult(merged, for: december).expenses == 9_000)
        // Replaced, the categories are the file's, with the costs of selling it never had.
        let replaced = BookTransfer.apply(old, to: a, groups: [.transactions], mode: .replace)
        #expect(replaced.spendingCategories?.map(\.name) == ["Packaging", "Postage", "Selling fees", "Tools and supplies", "Utilities", "Groceries"])
        // A seller's own file keeps what they deleted deleted.
        var mine = a
        mine.spendingCategories = a.spendingCategories?.filter { $0.name != "Packaging" }
        let kept = BookTransfer.apply(mine, to: a, groups: [.transactions], mode: .replace)
        #expect(kept.spendingCategories == mine.spendingCategories)
    }
}
