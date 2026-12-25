import Foundation
import Testing
@testable import Mochi

/// What a rename or a delete must carry along, a card figure typed on a day
/// with charges, the rounding of point sales, a card email with its yen sign
/// first, the one copy of a tap that is the same spend, and loans in a book
/// not kept in yen.
struct RenamesAndEdgesTests {
    static func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    // MARK: renaming and deleting a points channel

    func pointsBook() -> AppData {
        var a = AppData.empty
        a.wallets = [Wallet(name: "Bank", balance: 0)]
        a.channels = [SalesChannel(name: "MapCamera", rate: 10, isPoints: true),
                      SalesChannel(name: "Mercari", rate: 10)]
        var sold = Item(name: "Lens", boughtOn: Self.day(2026, 10, 1), buyPrice: 100_000, cardName: "",
                        estimatedPrice: 120_000, plannedChannel: "MapCamera")
        sold.sale = SaleRecord(price: 120_000, channel: "MapCamera", net: 132_000, date: Self.day(2026, 11, 1))
        a.items = [sold]
        return a
    }

    @Test func renamingAPointsChannelKeepsItsSalesInPoints() {
        let s = Store(data: .empty)
        s.data = pointsBook()
        let before = Finance.trade(s.data.items[0], s.data)
        let profitBefore = Finance.realizedProfit(s.data.items[0], s.data)
        var ch = s.data.channels[0]
        ch.name = "Map Camera"
        #expect(s.updateChannel(ch, oldName: "MapCamera"))
        #expect(s.data.items[0].sale?.channel == "Map Camera")
        #expect(Finance.realizedProfit(s.data.items[0], s.data) == profitBefore)
        #expect(Finance.trade(s.data.items[0], s.data) == before)
        #expect(before.points == 132_000)
    }

    @Test func renamingACashChannelMovesItsPayoutsAndItsImportUndo() {
        let s = Store(data: .empty)
        var a = pointsBook()
        a.transactions = [Transaction(date: Self.day(2026, 11, 2), amount: 50_000, kind: .income, account: "Bank",
                                      merchant: "Mercari", itemID: "x")]
        var batch = ImportBatch(date: .now, itemIDs: [], itemNames: [], addedToDebt: false, source: "Pasted")
        batch.createdChannels = ["Mercari"]
        a.importBatches = [batch]
        s.data = a
        var ch = s.data.channels[1]
        ch.name = "メルカリ"
        #expect(s.updateChannel(ch, oldName: "Mercari"))
        #expect(s.data.transactions?.first?.merchant == "メルカリ")
        #expect(s.data.importBatches?.first?.createdChannels == ["メルカリ"])
        #expect(Finance.saleAccount(channelName: "メルカリ", s.data) == "Bank")
    }

    @Test func aPointsChannelWithSalesIsNotDeleted() {
        let s = Store(data: .empty)
        s.data = pointsBook()
        #expect(s.pointsSales(through: s.data.channels[0]) == 1)
        s.deleteChannel(s.data.channels[0])
        #expect(s.data.channels.count == 2)
        // A cash channel has no points to lose.
        s.deleteChannel(s.data.channels[1])
        #expect(s.data.channels.map(\.name) == ["MapCamera"])
    }

    // MARK: deleting a spending category

    @Test func deletingACategoryTakesItsRulesAndLeavesTheStoredBudgets() {
        let s = Store(data: .empty)
        var a = AppData.empty
        a.spendingCategories = [SpendingCategory(name: "Snacks"), SpendingCategory(name: "Groceries")]
        a.rules = [Rule(contains: "lawson", category: "Snacks"),
                   Rule(contains: "seven", category: "Snacks", account: "PayPay"),
                   Rule(contains: "aeon", category: "Groceries")]
        a.budgets = [BudgetLine(category: "Snacks", limit: 5_000), BudgetLine(category: "Groceries", limit: 40_000)]
        s.data = a
        let snacks = s.spendingCategories[0]
        #expect(s.rulesUsing(spendingCategory: "Snacks") == 2)
        s.deleteSpendingCategory(snacks)
        // The rule that only named the category goes; the one with an account stays, without it.
        #expect(s.rules.map(\.contains) == ["seven", "aeon"])
        #expect(s.rules[0].category.isEmpty)
        // Budgets left the app; what was typed stays in the file as it was.
        #expect(s.data.budgets?.map(\.category) == ["Snacks", "Groceries"])
    }

    @Test func aRuleNamingADeletedCategorySettlesNoTap() {
        var a = AppData.empty
        a.spendingCategories = [SpendingCategory(name: "Groceries")]
        a.rules = [Rule(contains: "lawson", category: "Snacks")]
        #expect(Finance.tapGuess(merchant: "LAWSON", walletCard: nil, a).category.isEmpty)
        a.rules = [Rule(contains: "lawson", category: "Groceries")]
        #expect(Finance.tapGuess(merchant: "LAWSON", walletCard: nil, a).category == "Groceries")
    }

    // MARK: card figures

    func cardBook(_ card: CreditCard, _ txs: [Transaction]) -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.cards = [card]
        a.ledgerStart = Self.day(2026, 12, 1)
        a.postedThrough = Self.day(2026, 11, 30)
        a.transactions = txs
        return a
    }
    func spend(_ amount: Int, _ date: Date) -> Transaction {
        Transaction(date: date, amount: -amount, kind: .spend, account: "Card", merchant: "Shop", category: "Other")
    }
    func payment(_ amount: Int, _ date: Date) -> Transaction {
        Transaction(date: date, amount: amount, kind: .move, account: "Bank", toAccount: "Card", merchant: "Card")
    }
    func owed(_ c: Finance.CardCycle) -> Int { c.owedStatement + c.unbilled }

    @Test func aFigureTypedWithoutAClosingDayHoldsTodaysChargesOnce() {
        var card = CreditCard(name: "Card", dueDay: 10, debt: 30_000)
        card.statementDate = Self.day(2027, 1, 5)
        let today = Self.day(2027, 1, 20, hour: 15)
        let a = cardBook(card, [spend(2_000, Self.day(2027, 1, 20, hour: 9))])
        // The card's app says 50,000 now, this morning's 2,000 included.
        let typed = Finance.owedToday(card, owed: 50_000, a, today: today)
        var after = card
        after.debt = typed.debt
        after.statementDate = typed.statementDate
        #expect(typed.debt == 48_000)
        #expect(owed(Finance.cycle(for: after, a, today: today)) == 50_000)
    }

    @Test func addingAClosingDayKeepsAPaymentMadeBeforeIt() {
        var card = CreditCard(name: "Card", dueDay: 10, debt: 70_000)
        card.statementDate = Self.day(2027, 1, 10)
        let today = Self.day(2027, 1, 20)
        let a = cardBook(card, [spend(3_000, Self.day(2027, 1, 12)), spend(8_000, Self.day(2027, 1, 18)),
                                payment(70_000, Self.day(2027, 1, 12))])
        let before = Finance.cycle(for: card, a, today: today)
        #expect(owed(before) == 11_000)
        let anchor = Finance.reanchored(card, closingDay: 15, a, today: today)
        var after = card
        after.closingDay = 15
        after.debt = anchor.debt
        after.statementDate = anchor.statementDate
        #expect(owed(Finance.cycle(for: after, a, today: today)) == 11_000)
    }

    @Test func movingAClosingDayLaterKeepsAPaymentBetween() {
        var card = CreditCard(name: "Card", dueDay: 27, debt: 40_000, closingDay: 5)
        card.statementDate = Self.day(2027, 1, 5)
        let today = Self.day(2027, 1, 25)
        let a = cardBook(card, [spend(6_000, Self.day(2027, 1, 8)), spend(4_000, Self.day(2027, 1, 22)),
                                payment(40_000, Self.day(2027, 1, 15))])
        let before = Finance.cycle(for: card, a, today: today)
        #expect(owed(before) == 10_000)
        let anchor = Finance.reanchored(card, closingDay: 20, a, today: today)
        var after = card
        after.closingDay = 20
        after.debt = anchor.debt
        after.statementDate = anchor.statementDate
        #expect(owed(Finance.cycle(for: after, a, today: today)) == 10_000)
    }

    // MARK: rounding a point sale

    @Test func aPointSaleAt15PercentPaysEveryPoint() {
        var a = AppData.empty
        a.channels = [SalesChannel(name: "MapCamera", rate: 15, isPoints: true)]
        let item = Item(name: "Body", boughtOn: Self.day(2026, 10, 1), buyPrice: 2_000, cardName: "",
                        estimatedPrice: 3_000, plannedChannel: "MapCamera")
        #expect(Finance.netProceeds(item, channelName: "MapCamera", a) == 3_450)
        let ch = SalesChannel(name: "MapCamera", rate: 15, isPoints: true)
        #expect(Finance.listPrice(buyPrice: 3_450, shipping: 0, targetProfit: 0, channel: ch) == 3_000)
    }

    // MARK: card emails

    @Test func aCardEmailWithTheYenSignFirstIsRead() {
        for figure in ["￥3,280", "¥3,280", "￥ 3,280"] {
            let body = """
            カードご利用のお知らせ
            ご利用日：2026/10/01
            ご利用先：AMAZON.CO.JP
            ご利用金額：\(figure)
            """
            let mail = CardEmailParser.parse(subject: "【三井住友カード】ご利用のお知らせ", body: body)
            #expect(mail?.amount == 3_280, "\(figure)")
        }
    }

    // MARK: the same spend

    @Test func onlyTheCardEmailsCopyIsTheSameSpendAsATap() {
        let day = Self.day(2026, 11, 10, hour: 12)
        var a = AppData.empty
        a.cards = [CreditCard(name: "SMBC Card", dueDay: 10, debt: 0, closingDay: 15)]
        a.transactions = [Transaction(date: day, amount: -500, kind: .spend, account: "SMBC Card",
                                      merchant: "Lawson", category: "Other", source: .manual)]
        #expect(Finance.sameSpend(a, amount: 500, account: "SMBC Card", on: day, only: .email) == nil)
        a.transactions?.append(Transaction(date: day, amount: -500, kind: .spend, account: "SMBC Card",
                                           merchant: "Lawson", category: "Other", source: .email))
        #expect(Finance.sameSpend(a, amount: 500, account: "SMBC Card", on: day, only: .email)?.source == .email)

        var f = Transaction(date: day, amount: -1_700, kind: .spend, account: "SMBC Card", merchant: "Shop",
                            category: "Other", source: .scan)
        f.currency = "USD"; f.foreignAmount = 12.5
        a.transactions = [f]
        #expect(Finance.sameSpend(a, paid: 12.5, currency: "USD", account: "SMBC Card", on: day, only: .email) == nil)
    }

}
