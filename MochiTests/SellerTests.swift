import Testing
import Foundation
@testable import Mochi

private func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.book.date(from: DateComponents(year: y, month: m, day: d))! }

/// A book that has kept transactions since the start of 2026.
private func book() -> AppData {
    var a = AppData.empty
    a.ledgerStart = day(2026, 1, 1)
    a.transactions = []
    a.sellerBook = true
    a.spendingCategories = SpendingCategory.defaults
    a.wallets = [Wallet(name: "SMBC", balance: 1_000_000), Wallet(name: "Mercari", balance: 0, payoutTo: "SMBC", payoutFee: 200)]
    a.cards = [CreditCard(name: "Rakuten", dueDay: 27, debt: 0, closingDay: 31, payFrom: "SMBC")]
    a.channels = [SalesChannel(name: "Mercari", rate: 10), SalesChannel(name: "Trade-in", rate: 15, isPoints: true)]
    a.defaultShippingFee = 1000
    return a
}

private func stock(_ name: String = "Z8", price: Int = 10_000, units: Int? = nil, card: String = "Rakuten", on d: Date = day(2026, 12, 1)) -> Item {
    var i = Item(name: name, boughtOn: d, buyPrice: price, cardName: card, estimatedPrice: price * 2, plannedChannel: "Mercari")
    i.quantity = units
    return i
}

/// The shared shape of every store test: the initialiser reads the disk, so
/// the made-up book is put in after it.
@MainActor private func store(_ a: AppData) -> Store {
    let s = Store(data: .empty)
    s.data = a
    return s
}

struct BusinessResultTests {
    let december = Finance.Period.month(year: 2026, month: 12)

    @Test func theLinesAddUpToTheProfit() {
        var a = book()
        var i = stock(price: 441_000); i.purchaseCosts = 1_000
        i.sale = SaleRecord(price: 505_000, channel: "Mercari", net: 453_000, date: day(2026, 12, 24), shipping: 1_500, refund: 2_000)
        a.items = [i]
        a.transactions = [Transaction(date: day(2026, 12, 3), amount: -3_200, kind: .spend, account: "SMBC", merchant: "Daiso", category: "Packaging")]
        let r = Finance.businessResult(a, for: december)
        #expect(r.sales == 505_000 && r.goods == 442_000 && r.fees == 50_500 && r.postage == 1_500 && r.refunds == 2_000 && r.expenses == 3_200)
        #expect(r.profit == 505_000 - 442_000 - 50_500 - 1_500 - 2_000 - 3_200)
        #expect(r.tradeProfit == Finance.realizedProfit(i, a))
    }

    @Test func groceriesNeverReachTheBusinessAndTheUnsaidAreCounted() {
        var a = book()
        a.transactions = [
            Transaction(date: day(2026, 12, 3), amount: -5_000, kind: .spend, account: "SMBC", category: "Groceries"),
            Transaction(date: day(2026, 12, 4), amount: -800, kind: .spend, account: "SMBC", category: "Other"),
            Transaction(date: day(2026, 12, 5), amount: -700, kind: .spend, account: "SMBC", category: "Groceries", business: true),
            Transaction(date: day(2026, 12, 6), amount: -9_000, kind: .asset, account: "SMBC"),
        ]
        let r = Finance.businessResult(a, for: december)
        #expect(r.expenses == 700 && r.unsaidCount == 1 && r.unsaidAmount == 800)
        #expect(Finance.unsaidSpends(a, for: december).map(\.amount) == [-800])
    }

    @Test func aFixedCostSaysItForEverySpendItBooks() {
        var a = book()
        a.recurring = [Recurring(id: "r", name: "Amazon", amount: 5_390, kind: "expense", day: 1, paidBy: "SMBC", business: true)]
        a.transactions = [Transaction(date: day(2026, 12, 1), amount: -5_390, kind: .spend, account: "SMBC", category: "Other", scheduleID: "r")]
        #expect(Finance.businessResult(a, for: december).expenses == 5_390)
    }

    @Test func aPointSaleBringsNoSalesMoney() {
        var a = book()
        var i = stock(); i.sale = SaleRecord(price: 20_000, channel: "Trade-in", net: 23_000, date: day(2026, 12, 5))
        a.items = [i]
        let r = Finance.businessResult(a, for: december)
        #expect(r.sales == 0 && r.fees == 0 && r.points == 23_000 && r.profit == -10_000)
    }

    @Test func channelsAreRankedByWhatTheyMade() {
        var a = book()
        a.channels.append(SalesChannel(name: "Rakuma", rate: 6))
        var x = stock("A"); x.sale = SaleRecord(price: 12_000, channel: "Mercari", net: 11_000, date: day(2026, 12, 5))
        var y = stock("B"); y.sale = SaleRecord(price: 20_000, channel: "Rakuma", net: 18_000, date: day(2026, 12, 6))
        a.items = [x, y]
        #expect(Finance.channelResults(a, for: december).map(\.channel) == ["Rakuma", "Mercari"])
        #expect(Finance.businessByMonth(a, year: 2026).map(\.result.sold).reduce(0, +) == 2)
    }

    @Test func theSameShopIsMarkedAsLastTime() {
        var a = book()
        a.transactions = [Transaction(date: day(2026, 12, 1), amount: -500, kind: .spend, account: "SMBC", merchant: "ダイソー", business: true)]
        #expect(Finance.businessGuess(merchant: "ダイソー", a) == true)
        #expect(Finance.businessGuess(merchant: "ライフ", a) == nil)
    }
}

@MainActor struct SellingPartOfAPurchaseTests {
    @Test func theSharesAddUpToWhatWasPaid() throws {
        var i = stock(price: 1_000, units: 3); i.purchaseCosts = 100; i.pointsEarned = 10
        let cut = try #require(Finance.split(i, selling: 1))
        #expect(cut.sold.cost + cut.rest.cost == 1_100 && cut.sold.pointsEarned + cut.rest.pointsEarned == 10)
        #expect(cut.sold.units == 1 && cut.rest.units == 2 && cut.sold.lotID == i.id && cut.rest.lotID == i.id)
        #expect(Finance.split(i, selling: 3) == nil && Finance.split(i, selling: 0) == nil)
    }

    @Test func theCardIsChargedOnceHoweverManyPartsSold() {
        let s = store(book())
        s.addItem(stock(price: 9_000, units: 3))
        let today = day(2026, 12, 20)
        let before = Finance.cardDebt(s.data, today: today) + Finance.unbilledCharges(s.data, today: today)
        s.sell(s.data.items[0], channelName: "Mercari", price: 6_000, into: "SMBC", on: day(2026, 12, 10), count: 1)
        #expect(s.data.items.count == 2)
        #expect(Finance.cardDebt(s.data, today: today) + Finance.unbilledCharges(s.data, today: today) == before && before == 9_000)
        // Editing what is left rewrites the purchase for the whole lot.
        var rest = s.data.items.first { !$0.isSold }!
        rest.buyPrice = 6_600
        s.update(rest)
        #expect(s.transactions.first { $0.kind == .asset }?.amount == -9_600)
    }

    @Test func undoingAPartSalePutsTheRowBackAsItWas() {
        let s = store(book())
        s.addItem(stock(price: 10_000, units: 3))
        let id = s.sell(s.data.items[0], channelName: "Mercari", price: 6_000, into: "SMBC", on: day(2026, 12, 10), count: 1)
        s.unsell(s.data.items.first { $0.id == id }!)
        #expect(s.data.items.count == 1 && s.data.items[0].units == 3 && s.data.items[0].buyPrice == 10_000)
        #expect(s.transactions.map(\.kind) == [.asset])
    }

    @Test func deletingOnePartLeavesTheOthersPaidFor() {
        let s = store(book())
        s.addItem(stock(price: 9_000, units: 3))
        s.sell(s.data.items[0], channelName: "Mercari", price: 6_000, into: "SMBC", on: day(2026, 12, 10), count: 1)
        s.deleteItem(s.data.items.first { !$0.isSold }!)
        let paid = s.transactions.filter { $0.kind == .asset }
        #expect(paid.map(\.amount) == [-3_000] && paid[0].itemID == s.data.items[0].id)
    }
}

@MainActor struct FollowingAnOrderTests {
    private func sold(tracked: Bool) -> Store {
        var a = book(); a.tracksOrders = tracked ? true : nil
        let s = store(a)
        s.addItem(stock())
        s.sell(s.data.items[0], channelName: "Mercari", price: 20_000, into: "Mercari", on: day(2026, 12, 10))
        return s
    }

    @Test func aQuickSaleIsDoneAndPaidAtOnce() {
        let s = sold(tracked: false)
        #expect(Finance.stage(s.data.items[0].sale!) == .done)
        #expect(s.balance(of: s.data.wallets[1]) == 17_000 && s.awaitingPayout == 0)
    }

    @Test func aFollowedSaleIsMoneyOnlyOncePaid() {
        let s = sold(tracked: true)
        #expect(s.balance(of: s.data.wallets[1]) == 0 && s.awaitingPayout == 17_000)
        #expect(Finance.businessResult(s.data, for: .month(year: 2026, month: 12)).profit == 7_000)
        let worth = Finance.netWorth(s.data, today: day(2026, 12, 11)).total
        for stage in [Finance.SaleStage.toShip, .shipped, .awaitingMoney] {
            #expect(Finance.stage(s.data.items[0].sale!) == stage)
            s.advanceSale(s.data.items[0], on: day(2026, 12, 11))
        }
        #expect(Finance.stage(s.data.items[0].sale!) == .done)
        #expect(s.balance(of: s.data.wallets[1]) == 17_000 && s.awaitingPayout == 0)
        #expect(Finance.netWorth(s.data, today: day(2026, 12, 11)).total == worth)
        s.stepSaleBack(s.data.items[0])
        #expect(s.balance(of: s.data.wallets[1]) == 0 && s.awaitingPayout == 17_000)
    }

    @Test func aReturnKeepsTheSaleAndGivesTheMoneyBack() {
        let s = sold(tracked: false)
        s.returnSale(s.data.items[0], on: day(2026, 12, 15), returnPostage: 800, from: "SMBC")
        let i = s.data.items[0]
        #expect(!i.isSold && i.pastSales?.count == 1 && s.balance(of: s.data.wallets[1]) == 0)
        #expect(Finance.businessResult(s.data, for: .month(year: 2026, month: 12)).profit == -800)
        // Sold again and undone, the first sale and its return stay.
        s.sell(i, channelName: "Mercari", price: 15_000, into: "Mercari", on: day(2026, 12, 20))
        s.unsell(s.data.items[0])
        #expect(s.transactions.filter { $0.kind == .income }.map(\.amount) == [17_000, -17_000])
    }

    @Test func aPartialRefundLowersTheSaleAndCanBeTakenAway() {
        let s = sold(tracked: false)
        s.refundSale(s.data.items[0], amount: 3_000, on: day(2026, 12, 12))
        s.refundSale(s.data.items[0], amount: 2_000, on: day(2026, 12, 12))
        #expect(s.balance(of: s.data.wallets[1]) == 15_000 && Finance.realizedProfit(s.data.items[0], s.data) == 5_000)
        s.refundSale(s.data.items[0], amount: 0)
        #expect(s.balance(of: s.data.wallets[1]) == 17_000)
        s.refundSale(s.data.items[0], amount: 2_000, on: day(2026, 12, 12))
        s.unsell(s.data.items[0])
        #expect(s.balance(of: s.data.wallets[1]) == 0)
    }

    @Test func aSaleThatOnlyCostMoneyIsRecorded() {
        let s = store(book())
        s.addItem(stock(price: 500))
        s.sell(s.data.items[0], channelName: "Mercari", price: 300, into: "Mercari", on: day(2026, 12, 10))
        #expect(s.data.items[0].isSold && s.balance(of: s.data.wallets[1]) == -730)
    }

    @Test func theFeeAndPostageTypedAreTheOnesRecorded() {
        let s = store(book())
        s.addItem(stock())
        s.sell(s.data.items[0], channelName: "Mercari", price: 20_000, into: "Mercari", on: day(2026, 12, 10), fee: 1_000, postage: 210)
        #expect(s.data.items[0].sale?.net == 18_790 && s.data.items[0].sale?.shipping == 210)
        #expect(Finance.businessResult(s.data, for: .month(year: 2026, month: 12)).fees == 1_000)
    }

    @Test func takingMoneyOffAMarketplaceIsACostOfSelling() {
        let s = sold(tracked: false)
        s.transfer(from: "Mercari", to: "SMBC", amount: 10_000, fee: 200, on: day(2026, 12, 20))
        #expect(Finance.businessResult(s.data, for: .month(year: 2026, month: 12)).expenses == 200)
    }
}

struct StockListTests {
    @Test func eachChipListsWhatItsNameSays() {
        var a = book()
        let today = day(2026, 12, 25)
        var listed = stock("Listed"); listed.listedOn = today
        let old = stock("Old", units: 2, on: day(2026, 9, 1))
        var mine = stock("Mine", on: day(2025, 1, 1)); mine.keep = true
        var sold = stock("Sold"); sold.sale = SaleRecord(price: 1, channel: "Mercari", net: 1, date: today, tracked: true)
        a.items = [listed, old, mine, sold]
        let names = { (f: Finance.StockFilter) in Finance.stock(a, filter: f, today: today).map(\.name).sorted() }
        #expect(names(.inStock) == ["Listed", "Old"] && names(.unlisted) == ["Old"] && names(.listed) == ["Listed"])
        #expect(names(.stale) == ["Old"] && names(.mine) == ["Mine"] && names(.sold) == ["Sold"] && names(.toShip) == ["Sold"])
        let s = Finance.stockSummary(a, today: today)
        #expect(s.units == 3 && s.cost == 20_000 && s.staleUnits == 2)
        #expect(Finance.sellerToDo(a, today: today).unlisted == 1)
    }

    @Test func thingsKeptToUseAreNeverStock() {
        var a = book(); var i = stock(); i.keep = true; a.items = [i]
        #expect(Finance.stockSummary(a).units == 0)
    }
}

struct SellerCompatibilityTests {
    @Test func everyNewFieldSurvivesSavingAndAnOldBookHasNone() throws {
        var a = book()
        var i = stock(units: 4); i.purchaseCosts = 5; i.place = "A2"; i.listedOn = day(2026, 12, 2); i.lotID = "L"
        i.sale = SaleRecord(price: 9, channel: "Mercari", net: 8, date: day(2026, 12, 3), tracked: true, shippedOn: day(2026, 12, 4),
                            completedOn: day(2026, 12, 5), paidOn: day(2026, 12, 6), payInto: "SMBC", incomeID: "x", refund: 1,
                            refundID: "y", returnedOn: day(2026, 12, 7))
        i.pastSales = [i.sale!]
        a.items = [i]; a.tracksOrders = true
        a.recurring = [Recurring(name: "Fee", amount: 1, kind: "expense", day: 1, business: true)]
        a.transactions = [Transaction(date: day(2026, 12, 1), amount: -1, kind: .spend, account: "", business: false)]
        let back = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(a))
        #expect(back.items == a.items && back.tracksOrders == true && back.sellerBook == true)
        #expect(back.recurring == a.recurring && back.transactions == a.transactions && back.spendingCategories == a.spendingCategories)

        let old = try JSONDecoder().decode(AppData.self, from: Data(CompatibilityTests().version1.utf8))
        #expect(old.tracksOrders == nil && old.sellerBook == nil)
        #expect(old.items[0].units == 1 && old.items[0].cost == 100_000 && old.items[0].listedOn == nil && old.items[0].lotID == nil)
    }

    @MainActor @Test func openingAnOldBookAddsSellingCategoriesAndTouchesNothingElse() throws {
        var a = book(); a.sellerBook = nil
        a.spendingCategories = [SpendingCategory(name: "Groceries"), SpendingCategory(name: "postage")]
        a.items = [stock()]
        let s = store(a)
        s.openSellerBook()
        #expect(s.spendingCategories.map(\.name) == ["Packaging", "Selling fees", "Tools and supplies", "Groceries", "postage"])
        #expect(s.data.items == a.items && s.data.sellerBook == true)
    }
}
