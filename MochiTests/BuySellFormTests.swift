import Foundation
import Testing
@testable import Mochi

/// What the Buy and Sell forms work out before anything is saved.
struct BuySellFormTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.book.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func book() -> AppData {
        var a = AppData()
        a.channels = [SalesChannel(name: "Mercari", rate: 10), SalesChannel(name: "Trade-in", rate: 15, isPoints: true)]
        a.defaultShippingFee = 1_000
        return a
    }

    func item(_ price: Int, units: Int? = nil, costs: Int? = nil, points: Int = 0) -> Item {
        var i = Item(name: "Z8", boughtOn: Self.day(2026, 12, 1), buyPrice: price, cardName: "",
                     estimatedPrice: price, plannedChannel: "Mercari")
        i.quantity = units
        i.purchaseCosts = costs
        i.pointsEarned = points
        return i
    }

    // MARK: - The sum under the Sell form

    @Test func theFeeAndPostageFillThemselvesAndTheLinesAddUp() {
        let r = Finance.saleBreakdown(item(441_000, costs: 1_000), selling: 1, channelName: "Mercari", price: 505_000, book())
        #expect(r.fee == 50_500 && r.postage == 1_000 && r.goods == 442_000)
        #expect(r.profit == 505_000 - 50_500 - 1_000 - 442_000)
    }

    @Test func aTypedFeeWinsEvenAtZero() {
        let r = Finance.saleBreakdown(item(10_000), selling: 1, channelName: "Mercari", price: 9_000, fee: 0, postage: 0, book())
        #expect(r.fee == 0 && r.postage == 0 && r.profit == -1_000)
    }

    @Test func someOfARowCostTheirShare() {
        let r = Finance.saleBreakdown(item(10_000, units: 3, points: 90), selling: 2, channelName: "Mercari", price: 9_000,
                                      fee: 900, postage: 0, book())
        #expect(r.goods == 6_666 && r.points == 60 && r.profit == 9_000 - 900 - 6_666)
        // All of them is the row itself.
        #expect(Finance.saleBreakdown(item(10_000, units: 3), selling: 3, channelName: "Mercari", price: 1, book()).goods == 10_000)
    }

    @Test func aPointChannelBringsPointsAndNoCash() {
        let r = Finance.saleBreakdown(item(10_000, points: 100), selling: 1, channelName: "Trade-in", price: 12_000, book())
        #expect(r.paysPoints && r.fee == 0)
        #expect(r.points == 100 + 13_800)
        #expect(r.profit == -10_000 - 1_000)
    }

    /// What the form promises is what Reports shows once it is recorded.
    @Test func theFormAndTheReportAgree() {
        for channel in ["Mercari", "Trade-in"] {
            var a = book()
            var i = item(30_000, costs: 500, points: 300)
            let form = Finance.saleBreakdown(i, selling: 1, channelName: channel, price: 42_000, postage: 700, a)
            let net = form.paysPoints ? form.points - i.pointsEarned : form.price - form.fee - form.postage
            i.sale = SaleRecord(price: 42_000, channel: channel, net: net, date: Self.day(2026, 12, 20), shipping: 700)
            a.items = [i]
            let report = Finance.businessResult(a, for: .month(year: 2026, month: 12))
            #expect(form.profit == report.tradeProfit && form.points == report.points)
        }
    }

    // MARK: - What a screenshot may fill

    let today = day(2026, 12, 25)

    var sale: OrderDraft {
        OrderDraft(isSale: true, name: "Nikon Z8", price: 505_000, fee: 50_500, postage: 1_500, net: 453_000,
                   date: Self.day(2026, 12, 24), channel: "Mercari", currency: "JPY")
    }

    @Test func aSaleFillsTheSellForm() {
        let f = sale.fill(selling: true, currency: "JPY", today: today)
        #expect(f == OrderFill(note: .filled, name: "Nikon Z8", price: 505_000, fee: 50_500, postage: 1_500,
                               date: Self.day(2026, 12, 24), channel: "Mercari"))
    }

    @Test func theOtherKindOfOrderFillsNothing() {
        #expect(sale.fill(selling: false, currency: "JPY", today: today) == OrderFill(note: .otherKind))
        var bought = sale
        bought.isSale = false
        #expect(bought.fill(selling: true, currency: "JPY", today: today) == OrderFill(note: .otherKind))
    }

    @Test func dollarsNeverFillAYenForm() {
        var d = sale
        d.currency = "USD"
        let f = d.fill(selling: true, currency: "JPY", today: today)
        #expect(f.note == .foreignMoney("USD") && f.price == nil && f.fee == nil && f.postage == nil)
        #expect(f.name == "Nikon Z8" && f.date != nil)
        #expect(d.fill(selling: true, currency: "USD", today: today).price == 505_000)
    }

    @Test func aPageThatDoesNotSayLeavesTheSellersPostageAlone() {
        var d = sale
        d.isSale = nil
        let sell = d.fill(selling: true, currency: "JPY", today: today)
        #expect(sell.note == .unsure && sell.price == 505_000 && sell.fee == nil && sell.postage == nil)
        #expect(d.fill(selling: false, currency: "JPY", today: today).postage == 1_500)
    }

    @Test func nothingReadAndADayStillToCome() {
        #expect(OrderDraft().fill(selling: true, currency: "JPY", today: today).note == .nothingRead)
        var d = sale
        d.date = Self.day(2027, 1, 3)
        #expect(d.fill(selling: true, currency: "JPY", today: today).date == nil)
    }
}
