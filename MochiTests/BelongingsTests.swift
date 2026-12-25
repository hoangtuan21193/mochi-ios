import Foundation
import Testing
@testable import Mochi

/// A belonging is bought from the account that really paid, and its sale
/// lands as income in the account it was paid into, on the day it sold.
struct BelongingsTests {
    static let today = Calendar.current.startOfDay(for: .now)
    static func daysAgo(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)! }

    func book(_ edit: (inout AppData) -> Void = { _ in }) -> AppData {
        var a = AppData()
        a.owners = [Owner(id: "me", name: "Me"), Owner(id: "linh", name: "Linh")]
        a.wallets = [Wallet(name: "SMBC", balance: 500_000),
                     Wallet(name: "Mercari balance", balance: 0, payoutTo: "SMBC"),
                     Wallet(name: "Linh bank", balance: 100_000, ownerID: "linh")]
        a.cards = [CreditCard(name: "Rakuten", dueDay: 27, debt: 0, closingDay: 15),
                   CreditCard(name: "Linh JCB", dueDay: 10, debt: 0, ownerID: "linh", closingDay: 15)]
        a.channels = [SalesChannel(name: "Mercari", rate: 10),
                      SalesChannel(name: "MapCamera", rate: 5, isPoints: true)]
        a.ledgerStart = Self.daysAgo(90)
        a.postedThrough = Self.today
        a.transactions = []
        edit(&a)
        return a
    }

    func store(_ edit: (inout AppData) -> Void = { _ in }) -> Store {
        let s = Store(data: .empty)
        s.data = book(edit)
        return s
    }

    func item(_ name: String, paid: String, shop: String = "", on day: Date = daysAgo(5), price: Int = 100_000) -> Item {
        Item(name: name, boughtOn: day, buyPrice: price, boughtFrom: shop, cardName: paid,
             estimatedPrice: price, plannedChannel: "Mercari")
    }

    // MARK: what can pay, and which by default

    @Test func anOwnerCanPayFromTheirWalletsThenTheirCards() {
        let a = book()
        #expect(Finance.purchaseAccounts(owner: "me", a) == ["SMBC", "Mercari balance", "Rakuten"])
        #expect(Finance.purchaseAccounts(owner: "linh", a) == ["Linh bank", "Linh JCB"])
    }

    @Test func everyAccountThatCanPayIsListedUnderWhoseItIs() {
        let groups = Finance.accountsByOwner(book())
        #expect(groups.map(\.name) == ["Me", "Linh"])
        #expect(groups[0].wallets == ["SMBC", "Mercari balance"])
        #expect(groups[0].cards == ["Rakuten"])
        #expect(groups[1].cards == ["Linh JCB"])
    }

    @Test func anAccountWhoseOwnerIsGoneIsStillOffered() {
        let a = book { $0.owners.removeAll { $0.id == "linh" } }
        let last = Finance.accountsByOwner(a).last
        #expect(last?.name == nil)
        #expect(last?.wallets == ["Linh bank"])
        #expect(last?.cards == ["Linh JCB"])
    }

    @Test func theDefaultIsTheAccountLastUsedAtThatShopThenTheLastUsedAtAll() {
        let a = book {
            $0.items = [item("Bag", paid: "SMBC", shop: "Uniqlo", on: Self.daysAgo(2)),
                        item("Lens", paid: "Rakuten", shop: "MapCamera", on: Self.daysAgo(10)),
                        item("Her lens", paid: "Linh JCB", shop: "MapCamera", on: Self.daysAgo(1))]
        }
        #expect(Finance.usualPurchaseAccount(shop: "MapCamera", owner: "me", a) == "Rakuten")
        #expect(Finance.usualPurchaseAccount(shop: "mapcamera ", owner: "me", a) == "Rakuten")
        #expect(Finance.usualPurchaseAccount(shop: "Yodobashi", owner: "me", a) == "SMBC")
        #expect(Finance.usualPurchaseAccount(shop: "", owner: "linh", a) == "Linh JCB")
    }

    @Test func withNoPurchaseYetTheDefaultIsTheOwnersFirstWalletNotACard() {
        #expect(Finance.usualPurchaseAccount(shop: "", owner: "me", book()) == "SMBC")
    }

    @Test func aBelongingPaidFromAWalletBooksItsAssetOnThatWallet() {
        let s = store()
        let it = item("Chair", paid: "SMBC")
        s.addItem(it)
        let t = (s.data.transactions ?? []).first { $0.itemID == it.id }
        #expect(t?.kind == .asset)
        #expect(t?.account == "SMBC")
        #expect(s.balance(of: s.data.wallets[0]) == 400_000)
        #expect(s.purchaseOutcome(of: it, was: it).contains("SMBC"))
    }

    @Test func thePreviewSaysWhatSavingDoes() {
        let s = store()
        let fresh = item("Chair", paid: "SMBC")
        #expect(s.purchaseOutcome(of: fresh, was: nil).contains("leaves SMBC"))
        let old = item("Old chair", paid: "SMBC", on: Self.daysAgo(200))
        #expect(s.purchaseOutcome(of: old, was: nil).contains("before the book kept transactions"))
        var onPlan = fresh; onPlan.cardName = ""
        #expect(s.purchaseOutcome(of: onPlan, was: nil, onPlan: true).contains("plan pays"))
        // An imported record whose name is fixed moves no account.
        var imported = fresh; imported.id = "imp"
        s.data.items.append(imported)
        var renamed = imported; renamed.name = "Desk chair"
        #expect(s.purchaseOutcome(of: renamed, was: imported) == String(localized: "Only the record changes. No account moves."))
    }

    // MARK: what it would cost or make

    @Test func costIfSoldNowIsAGainWhenItWouldSellForMore() {
        var a = book()
        a.defaultShippingFee = 0
        let up = item("Lens", paid: "SMBC", price: 100_000)
        var dear = up; dear.estimatedPrice = 150_000
        // 150,000 less 10% is 135,000: 35,000 more than was paid.
        #expect(Finance.costIfSoldNow(dear, channelName: "Mercari", a) == -35_000)
        var cheap = up; cheap.estimatedPrice = 50_000
        #expect(Finance.costIfSoldNow(cheap, channelName: "Mercari", a) == 55_000)
    }

    // MARK: confirming a sale

    @Test func aSaleLandsByDefaultInTheWalletNamedAfterItsChannel() {
        let a = book()
        #expect(Finance.saleAccount(channelName: "Mercari", a) == "Mercari balance")
        #expect(Finance.saleAccount(channelName: "MapCamera", a) == "")
        #expect(Finance.saleAccount(channelName: "Yahoo", a) == "SMBC")
    }

    @Test func theLastSaleOnAChannelSetsWhereTheNextLands() {
        let a = book {
            $0.transactions = [Transaction(date: Self.daysAgo(3), amount: 9_000, kind: .income, account: "SMBC",
                                           merchant: "Mercari", note: "Old", itemID: "x")]
        }
        #expect(Finance.saleAccount(channelName: "Mercari", a) == "SMBC")
    }

    @Test func confirmingASaleBooksIncomeOnTheDayItSoldAndUndoTakesItBack() {
        let s = store { $0.defaultShippingFee = 0 }
        let it = item("Lens", paid: "Rakuten")
        s.addItem(it)
        let day = Self.daysAgo(2)
        s.sell(it, channelName: "Mercari", price: 120_000, into: "Mercari balance", on: day)
        let income = (s.data.transactions ?? []).filter { $0.kind == .income }
        #expect(income.count == 1)
        #expect(income.first?.amount == 108_000)
        #expect(income.first?.date == day)
        #expect(s.data.items.first?.sale?.date == day)
        #expect(s.balance(of: s.data.wallets[1]) == 108_000)
        #expect(s.unsellOutcome(s.data.items[0]).contains("Mercari balance"))
        s.unsell(s.data.items[0])
        #expect(s.balance(of: s.data.wallets[1]) == 0)
        #expect(!(s.data.transactions ?? []).contains { $0.kind == .income })
    }

    @Test func aPointSaleOrOneBeforeTheLedgerBooksNoMoney() {
        let s = store()
        let a = item("Lens", paid: "Rakuten")
        let b = item("Body", paid: "Rakuten", on: Self.daysAgo(300))
        s.addItem(a); s.addItem(b)
        s.sell(a, channelName: "MapCamera", price: 100_000, into: "SMBC")
        s.sell(b, channelName: "Mercari", price: 100_000, into: "SMBC", on: Self.daysAgo(200))
        #expect(!(s.data.transactions ?? []).contains { $0.kind == .income })
        #expect(s.saleOutcome(a, channelName: "MapCamera", price: 100_000, into: "SMBC", on: .now).contains("points"))
    }
}
