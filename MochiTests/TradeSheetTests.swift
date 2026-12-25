import Testing
import Foundation
@testable import Mochi

/// A thing's page prints the sale as a sum, so the lines have to add up,
/// planned or done, in money or in points.
struct TradeSheetTests {
    private func day(_ m: Int, _ d: Int) -> Date { Calendar.book.date(from: DateComponents(year: 2026, month: m, day: d))! }

    private func book() -> AppData {
        var a = AppData.empty
        a.ledgerStart = day(1, 1)
        a.transactions = []
        a.wallets = [Wallet(name: "SMBC", balance: 100_000)]
        a.channels = [SalesChannel(name: "Mercari", rate: 10), SalesChannel(name: "Trade-in", rate: 15, isPoints: true)]
        a.defaultShippingFee = 1_000
        return a
    }

    private func item(_ channel: String = "Mercari") -> Item {
        var i = Item(name: "Z8", boughtOn: day(12, 1), buyPrice: 10_000, cardName: "SMBC", pointsEarned: 300,
                     estimatedPrice: 20_000, plannedChannel: channel)
        i.purchaseCosts = 500
        return i
    }

    private func addsUp(_ s: Finance.TradeSheet) -> Bool {
        s.price - s.fee - s.postage - s.refund == s.arrives && s.arrives - s.cost == s.profit
    }

    @Test func aPlannedSaleAddsUp() {
        let s = Finance.tradeSheet(item(), book())
        #expect(s.fee == 2_000 && s.postage == 1_000 && s.arrives == 17_000 && s.cost == 10_500 && s.profit == 6_500)
        #expect(s.points == 300 && !s.paysPoints && addsUp(s))
    }

    @Test func withNoChannelNothingIsTakenOff() {
        let s = Finance.tradeSheet(item(""), book())
        #expect(s.fee == 0 && s.postage == 0 && s.arrives == 20_000 && addsUp(s))
    }

    @Test func aRecordedSaleKeepsItsOwnFiguresAndItsRefund() {
        var i = item()
        i.sale = SaleRecord(price: 18_000, channel: "Mercari", net: 15_500, date: day(12, 20), shipping: 700, refund: 1_000)
        let s = Finance.tradeSheet(i, book())
        #expect(s.fee == 1_800 && s.postage == 700 && s.refund == 1_000 && s.arrives == 14_500 && s.profit == 4_000)
        #expect(addsUp(s))
    }

    @Test func aPointSaleBringsPointsAndItsCashSideIsTheCost() {
        for sold in [false, true] {
            var i = item("Trade-in")
            if sold { i.sale = SaleRecord(price: 20_000, channel: "Trade-in", net: 23_000, date: day(12, 20), shipping: 1_000) }
            let s = Finance.tradeSheet(i, book())
            #expect(s.paysPoints && s.fee == 0 && s.arrives == 23_000 && s.points == 23_300)
            #expect(s.profit == -s.postage - s.cost)
        }
    }

    @MainActor private func store(_ a: AppData) -> Store {
        let s = Store(data: .empty)
        s.data = a
        return s
    }

    @MainActor @Test func aCardSaysWhoseItIsOnlyWithTwoPeople() {
        var a = book()
        a.owners = [Owner(id: "me", name: "Me")]
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, ownerID: "linh")]
        var i = item(); i.cardName = "Rakuten Card"
        #expect(store(a).paidWith(i) == "Rakuten Card")
        a.owners.append(Owner(id: "linh", name: "Linh"))
        #expect(store(a).paidWith(i) == "Rakuten Card · Linh")
    }

    /// The account named before a refund or a return is the one this sale
    /// paid, never an earlier sale's of the same thing.
    @MainActor @Test func theAccountNamedIsThisSales() {
        var a = book()
        var i = item()
        var first = SaleRecord(price: 9_000, channel: "Mercari", net: 7_000, date: day(12, 5))
        first.incomeID = "t1"
        i.pastSales = [first]
        i.sale = SaleRecord(price: 18_000, channel: "Mercari", net: 15_000, date: day(12, 20))
        a.items = [i]
        a.transactions = [Transaction(id: "t1", date: day(12, 5), amount: 7_000, kind: .income, account: "SMBC", itemID: i.id)]
        #expect(store(a).saleLandedIn(i) == nil)
        i.sale?.incomeID = "t2"
        a.transactions?.append(Transaction(id: "t2", date: day(12, 20), amount: 15_000, kind: .income, account: "Cash", itemID: i.id))
        #expect(store(a).saleLandedIn(i) == "Cash")
    }
}
