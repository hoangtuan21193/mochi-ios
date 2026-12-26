import Foundation
import Testing
@testable import Mochi

/// The notices, the shared answers and the selling rules Settings writes.
struct SellerNoticesTests {
    static let today = Calendar.book.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 12))!
    static func daysAgo(_ n: Int) -> Date { Calendar.book.date(byAdding: .day, value: -n, to: today)! }

    func item(_ name: String, bought: Date, cost: Int = 10_000) -> Item {
        Item(name: name, boughtOn: bought, buyPrice: cost, cardName: "", estimatedPrice: 15_000, plannedChannel: "Mercari")
    }
    func store(_ a: AppData) -> Store {
        let s = Store(data: .empty)
        s.data = a
        return s
    }

    @Test func aThingIsAnnouncedOnTheDayItBecomesOldAndNotBefore() {
        let lens = item("Lens", bought: Self.daysAgo(80))
        let day = Finance.staleDate(lens)
        #expect(Finance.isStale(lens, today: day))
        #expect(!Finance.isStale(lens, today: day.addingTimeInterval(-60)))
    }

    @Test func stockTurningOldIsGroupedByDaySoonestFirst() {
        var a = AppData()
        var kept = item("Chair", bought: Self.daysAgo(70)); kept.keep = true
        a.items = [item("Bag", bought: Self.daysAgo(10)), item("Lens", bought: Self.daysAgo(80)),
                   item("Hood", bought: Self.daysAgo(80)), item("Old", bought: Self.daysAgo(200)), kept]
        let days = Finance.turningStale(a, after: Self.today)
        #expect(days.map { $0.items.map(\.name) } == [["Lens", "Hood"], ["Bag"]])
        #expect(days[0].date == Finance.staleDate(a.items[1]))
    }

    @Test func onlyFollowedSalesNotYetPaidAreInProgress() {
        var a = AppData()
        var quick = item("A", bought: Self.daysAgo(5)); quick.sale = SaleRecord(price: 1, channel: "Mercari", net: 1, date: Self.today)
        var sent = quick; sent.sale?.tracked = true; sent.sale?.shippedOn = Self.today
        var paid = sent; paid.sale?.paidOn = Self.today
        a.items = [quick, sent, paid]
        #expect(Finance.ordersInProgress(a) == 1)
    }

    @Test func aSoldPriceLinkNeedsAWebPageAndAPlaceForTheName() {
        #expect(Finance.isSoldSearchLink("https://jp.mercari.com/search?keyword={item}&status=sold_out"))
        #expect(!Finance.isSoldSearchLink("https://jp.mercari.com/search?keyword=lens"))
        #expect(!Finance.isSoldSearchLink("jp.mercari.com/{item}"))
        #expect(!Finance.isSoldSearchLink("mochi://sell?{item}"))
    }

    @Test func noticePreferencesFromAnOlderBookTurnTheNewOnesOn() throws {
        let p = try JSONDecoder().decode(NotificationPrefs.self, from: Data(#"{"payments":false,"worthReminder":true}"#.utf8))
        #expect(!p.payments && p.worthReminder && p.staleStock && p.toShip)
        var off = p; off.staleStock = false; off.toShip = false
        #expect(try JSONDecoder().decode(NotificationPrefs.self, from: JSONEncoder().encode(off)) == off)
    }

    @Test func aCategorysMarkDecidesItsSpendsUntilItIsTakenBack() {
        var a = AppData()
        a.ledgerStart = .now.addingTimeInterval(-86_400 * 60)
        a.spendingCategories = [SpendingCategory(name: "Transport")]
        a.transactions = [Transaction(date: .now, amount: -500, kind: .spend, account: "", merchant: "JR", category: "Transport")]
        let s = store(a)
        #expect(s.businessThisMonth.unsaidAmount == 500)
        s.setBusiness(s.spendingCategories[0], true)
        #expect(s.businessThisMonth.expenses == 500)
        s.setBusiness(s.spendingCategories[0], nil)
        #expect(s.businessThisMonth.expenses == 0)
    }

    @Test func theProfitAnswerSaysTheResultTheReportsShow() {
        var a = AppData()
        a.channels = [SalesChannel(name: "Mercari", rate: 10)]
        let s = store(a)
        #expect(s.profitAnswer == String(localized: "Nothing sold yet this month."))
        var lens = item("Lens", bought: .now)
        lens.sale = SaleRecord(price: 20_000, channel: "Mercari", net: 17_000, date: .now, shipping: 1_000)
        s.data.items = [lens]
        #expect(s.businessThisMonth.feesAndPostage == 3_000)
        #expect(s.profitAnswer.hasPrefix(s.signed(7_000)))
    }

    @Test func aWithdrawalFeeIsKeptOnItsOwnMarketplace() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 0), Wallet(name: "Mercari", balance: 5_000, payoutTo: "Bank", payoutFee: 200),
                     Wallet(name: "Amazon", balance: 5_000, payoutTo: "Bank")]
        let s = store(a)
        #expect(s.marketplaces.map(\.name) == ["Mercari", "Amazon"])
        s.setWithdrawalFee(s.marketplaces[1], 300)
        #expect(s.data.wallets.map(\.payoutFee) == [nil, 200, 300])
        #expect(s.data.wallets.map(\.balance) == [0, 5_000, 5_000])
    }
}
