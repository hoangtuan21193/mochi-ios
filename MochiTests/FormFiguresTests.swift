import Foundation
import Testing
@testable import Mochi

/// The figures forms used to work out for themselves (rule 2), and the names
/// a book cannot hold twice because pickers find things by name.
struct FormFiguresTests {
    static let today = Calendar.current.startOfDay(for: .now)
    static func daysAgo(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)! }

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.channels = [SalesChannel(name: "Mercari", rate: 10),
                      SalesChannel(name: "MapCamera", rate: 12, isPoints: true)]
        a.ledgerStart = Self.daysAgo(60)
        a.postedThrough = Self.today
        a.transactions = []
        return a
    }

    func store() -> Store {
        let s = Store(data: .empty)
        s.data = book()
        return s
    }

    // MARK: figures

    @Test func aPointChannelsBonusIsWhatItPaysOverThePrice() {
        let item = Item(name: "Lens", boughtOn: Self.today, buyPrice: 100_000, cardName: "", estimatedPrice: 100_000, plannedChannel: "")
        #expect(Finance.pointBonus(item, channelName: "MapCamera", price: 100_000, book()) == 12_000)
        // A cash channel pays no points, so it has no bonus to show.
        #expect(Finance.pointBonus(item, channelName: "Mercari", price: 100_000, book()) == 0)
    }

    @Test func cashAfterThePlanIsTheSaleLessWhatTheLenderIsStillOwed() {
        let plan = Installment(name: "Plan", principal: 60_000, months: 12, firstAmount: 5_000, firstDate: Self.today)
        let sale = SaleRecord(price: 90_000, channel: "Mercari", net: 80_000, date: Self.today)
        #expect(Finance.cashAfterPlan(sale: sale, plan: plan, today: Self.today)
                == 80_000 - plan.remaining(on: Self.today))
        #expect(plan.paid(on: Self.today) == 60_000 - plan.remaining(on: Self.today))
    }

    @Test func aPlanPaidOffIsAllPaid() {
        var plan = Installment(name: "Plan", principal: 60_000, months: 12, firstAmount: 5_000, firstDate: Self.daysAgo(30))
        plan.closed = true
        #expect(plan.paid(on: Self.today) == 60_000)
        #expect(plan.paidFraction(on: Self.today) == 1)
    }

    @Test func aTypedBalanceAdjustsByTheGapToTheTransactions() {
        let a = book()
        #expect(Finance.balanceAdjustment(for: a.wallets[0], typed: 480_000, a) == -20_000)
        #expect(Finance.balanceAdjustment(for: a.wallets[0], typed: 500_000, a) == 0)
    }

    // MARK: names

    @Test func aChannelNameAlreadyInTheBookIsRefused() {
        let s = store()
        #expect(!s.addChannel(SalesChannel(name: " mercari ", rate: 5)))
        #expect(!s.addChannel(SalesChannel(name: "ＭＥＲＣＡＲＩ", rate: 5)))
        #expect(s.data.channels.count == 2)
        #expect(s.addChannel(SalesChannel(name: "  Rakuma ", rate: 6)))
        #expect(s.data.channels.last?.name == "Rakuma")
    }

    @Test func aChannelCannotBeRenamedOntoAnother() {
        let s = store()
        var map = s.data.channels[1]
        map.name = "Mercari"
        #expect(!s.updateChannel(map, oldName: "MapCamera"))
        #expect(s.data.channels[1].name == "MapCamera")
        // Its own name, in other letters, is still its own.
        map.name = "mapcamera"
        #expect(s.updateChannel(map, oldName: "MapCamera"))
    }

    @Test func anOwnerNameAlreadyInTheBookIsRefused() {
        let s = store()
        #expect(s.addOwner(Owner(name: "Mai")))
        #expect(!s.addOwner(Owner(name: "mai ")))
        #expect(!s.addOwner(Owner(name: "  ")))
        #expect(s.data.owners.filter { $0.name == "Mai" }.count == 1)
        var mai = s.data.owners.first { $0.name == "Mai" }!
        mai.name = s.data.owners.first { $0.id != mai.id }!.name
        #expect(!s.updateOwner(mai))
    }
}
