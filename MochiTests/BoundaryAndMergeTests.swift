import Foundation
import Testing
@testable import Mochi

/// Windows end where the next one starts and hold only one of the two, a
/// card's closing day is whole, and the store's undo, merge and delete paths
/// give back what they took and keep what others still use.
struct BoundaryTests {
    static func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    func ledger() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.ledgerStart = Self.day(2026, 1, 1)
        a.postedThrough = Self.day(2026, 1, 1)
        a.transactions = []
        return a
    }

    func spend(_ amount: Int, on account: String = "Bank", _ d: Date) -> Transaction {
        Transaction(date: d, amount: -amount, kind: .spend, account: account, merchant: "Shop", category: "Groceries")
    }

    // MARK: Half-open windows

    @Test func aSpendAtMidnightOnTheFirstCountsInItsOwnMonthOnly() {
        var a = ledger()
        a.transactions = [spend(3_000, Self.day(2026, 12, 1))]
        let cal = Calendar.current
        let nov = cal.dateInterval(of: .month, for: Self.day(2026, 11, 10))!
        let dec = cal.dateInterval(of: .month, for: Self.day(2026, 12, 10))!
        #expect(Finance.spending(a, in: nov) == 0)
        #expect(Finance.spending(a, in: dec) == 3_000)
        #expect(Finance.transactions(a, in: nov).isEmpty)
    }

    @Test func aSaleAtMidnightOnTheFirstOfJanuaryIsNextYears() {
        var a = ledger()
        var item = Item(name: "Lens", boughtOn: Self.day(2026, 6, 1), buyPrice: 50_000, cardName: "",
                        estimatedPrice: 60_000, plannedChannel: "Mercari")
        item.sale = SaleRecord(price: 60_000, channel: "Mercari", net: 54_000, date: Self.day(2027, 1, 1))
        a.items = [item]
        #expect(!Finance.Period.year(2026).contains(Self.day(2027, 1, 1)))
        #expect(Finance.summary(a, for: .year(2026)).soldCount == 0)
        #expect(Finance.summary(a, for: .year(2027)).soldCount == 1)
    }

    /// Salary and rent both on the 25th: the pay period runs 25 Nov to the
    /// day before 25 Dec, and rent is in it once.
    @Test func aBillOnPaydayIsListedOnceInThePayPeriod() {
        var a = ledger()
        a.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank"),
                       Recurring(name: "Rent", amount: 80_000, kind: "expense", category: "rent", day: 25, paidBy: "Bank")]
        let today = Self.day(2026, 12, 10, hour: 12)
        let period = Finance.payPeriod(a, today: today)
        #expect(period.start == Self.day(2026, 11, 25))
        #expect(period.end == Self.day(2026, 12, 25))
        let rent = [Self.day(2026, 11, 1), Self.day(2026, 12, 1)]
            .flatMap { Finance.recurringDue(a, month: $0, today: today) }
            .filter { $0.recurring.name == "Rent" && period.holds($0.paidOn) }
        #expect(rent.count == 1)
    }

    // MARK: A card's closing day

    /// 15日締め: a tap at 14:00 on the 15th is on the statement that closes
    /// that day, not on the next one.
    @Test func aChargeOnTheClosingDayIsOnThatStatement() {
        var a = ledger()
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 0, closingDay: 15)]
        a.transactions = [spend(4_000, on: "Card", Self.day(2026, 8, 15, hour: 14)),
                          spend(1_000, on: "Card", Self.day(2026, 8, 16, hour: 9))]
        let today = Self.day(2026, 9, 6, hour: 12)
        let cy = Finance.cycle(for: a.cards[0], a, today: today)
        #expect(cy.unbilledStockCost == 1_000)
        #expect(cy.statementAmount == 4_000)
        let list = Finance.cardCharges(for: a.cards[0], a, today: today)
        #expect(list.total == 1_000)
        #expect(list.firstDay == Self.day(2026, 8, 16))
        // On the closing day itself, the day's tap is not yet unbilled.
        let onTheDay = Finance.cycle(for: a.cards[0], a, today: Self.day(2026, 8, 15, hour: 18))
        #expect(onTheDay.unbilledStockCost == 0)
    }

    /// A yearly bill on the card is on one projected statement a year, not
    /// on every month's.
    @Test func aYearlyCardBillIsProjectedOnceAYear() {
        var a = ledger()
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 0, closingDay: 15, payFrom: "Bank")]
        a.recurring = [Recurring(name: "Insurance", amount: 24_000, kind: "expense", category: "insurance",
                                 day: 1, paidBy: "Card", month: 3)]
        let today = Self.day(2026, 9, 6, hour: 12)
        let cy = Finance.cycle(for: a.cards[0], a, today: today)
        #expect(cy.monthlyBills == 0)
        let later = Finance.events(a, from: today, to: Self.day(2027, 9, 30))
            .filter { $0.detail == String(localized: "Projected from bills and living") }
        // A 1 March charge closes on 15 March and is paid in April, alone.
        #expect(later.filter { $0.amount == -24_000 }.count == 1)
        #expect(later.filter { $0.amount == -24_000 }.first.map { Calendar.current.component(.month, from: $0.date) } == 4)
    }

    // MARK: Salary

    @Test func aLargerYearlyBonusDoesNotSetThePayPeriod() {
        var a = ledger()
        a.recurring = [Recurring(name: "Pay", amount: 300_000, kind: "income", category: "other", day: 25, paidBy: "Bank"),
                       Recurring(name: "Bonus", amount: 600_000, kind: "income", category: "other", day: 10, paidBy: "Bank", month: 6)]
        #expect(Finance.salary(a)?.name == "Pay")
        // A yearly income marked salary does not win over a monthly one either.
        a.recurring?[1].category = "salary"
        #expect(Finance.salary(a)?.name == "Pay")
        // With only a yearly income, it is what there is.
        a.recurring?.removeFirst()
        #expect(Finance.salary(a)?.name == "Bonus")
    }

}


struct StoreUndoAndMergeTests {
    func store(_ a: AppData) -> Store {
        let s = Store(data: .empty)
        s.data = a
        return s
    }

    func item(_ name: String) -> Item {
        Item(name: name, boughtOn: BoundaryTests.day(2026, 3, 1), buyPrice: 50_000, cardName: "",
             estimatedPrice: 60_000, plannedChannel: "Mercari")
    }

    // MARK: A sold sheet row over a belonging

    @Test func aSoldRowKeepsWhatNoSheetColumnCarries() {
        var existing = item("Lens")
        existing.valueHistory = [ValuePoint(date: BoundaryTests.day(2026, 4, 1), value: 58_000)]
        existing.warrantyUntil = BoundaryTests.day(2027, 3, 1)
        existing.warrantyNote = "Maker"
        existing.receiptFile = "r.jpg"
        existing.link = "https://example.com/item"
        existing.boughtToResell = true
        var row = item("Lens")
        row.sale = SaleRecord(price: 60_000, channel: "Mercari", net: 54_000, date: BoundaryTests.day(2026, 5, 1))
        let merged = Store.merge(row, over: existing)
        #expect(merged.id == existing.id)
        #expect(merged.isSold)
        #expect(merged.valueHistory == existing.valueHistory)
        #expect(merged.warrantyUntil == existing.warrantyUntil)
        #expect(merged.warrantyNote == "Maker")
        #expect(merged.receiptFile == "r.jpg")
        #expect(merged.link == existing.link)
        #expect(merged.boughtToResell)
    }

    @Test func aSoldRowOverAnItemAlreadySoldIsARepeatNotAnUpdate() {
        var a = AppData.empty
        a.channels = [SalesChannel(name: "Mercari", rate: 10)]
        var sold = item("Sigma 56")
        sold.boughtFrom = "Kitamura"
        sold.boughtOn = BoundaryTests.day(2024, 2, 8)
        sold.sale = SaleRecord(price: 42_500, channel: "Mercari", net: 37_250, date: BoundaryTests.day(2024, 5, 1))
        a.items = [sold]
        let s = store(a)
        let preview = s.parseImport("Sold?\tItem\t購入日\tBuy\tBuy on Market\tSell Price\tSell on\n" +
                                    "TRUE\tSigma 56\t2024/02/08\t¥36,500\tKitamura\t¥40,000\tMercari")
        #expect(preview.rows.count == 1)
        #expect(preview.rows[0].isUpdate == false)
        #expect(preview.rows[0].include == false)
    }

    // MARK: Load sample data

    @Test func aBookOfTransactionsIsNotEmpty() {
        var a = AppData.empty
        a.wallets = [Wallet(name: "Bank", balance: 0)]
        #expect(store(a).isEmptyBook)
        a.transactions = [Transaction(date: .now, amount: -500, kind: .spend, account: "Bank", merchant: "Shop")]
        #expect(!store(a).isEmptyBook)
        a.transactions = nil
        a.goals = [Goal(name: "Trip", target: 100_000)]
        #expect(!store(a).isEmptyBook)
    }

    // MARK: A receipt shared with a belonging

    @Test func deletingAPurchaseKeepsTheReceiptItsBelongingShows() throws {
        let dir = try #require(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
            .appendingPathComponent("receipts", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = "test-\(UUID().uuidString).jpg"
        let file = dir.appendingPathComponent(name)
        try Data([1, 2, 3]).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        var a = AppData.empty
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        var thing = item("Camera")
        thing.receiptFile = name
        a.items = [thing]
        var tx = Transaction(date: .now, amount: -50_000, kind: .asset, account: "Bank", merchant: "Shop")
        tx.itemID = thing.id
        tx.receiptFile = name
        a.transactions = [tx]
        let s = store(a)
        s.deleteTransaction(tx)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: Undoing an import

    @Test func undoingAnImportTakesItsPurchasesAsDeletingTheItemWould() {
        var a = AppData.empty
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        let thing = item("Camera"), other = item("Lens")
        a.items = [thing, other]
        var booked = Transaction(date: .now, amount: -50_000, kind: .asset, account: "Bank", merchant: "Shop",
                                 source: .manual)
        booked.itemID = thing.id
        var tapped = Transaction(date: .now, amount: -30_000, kind: .asset, account: "Bank", merchant: "Shop",
                                 source: .applePay)
        tapped.itemID = other.id
        a.transactions = [booked, tapped]
        a.importBatches = [ImportBatch(date: .now, itemIDs: [thing.id, other.id], itemNames: ["Camera", "Lens"],
                                       addedToDebt: false, source: "Pasted")]
        let s = store(a)
        s.deleteImportBatch(a.importBatches![0])
        #expect(s.data.items.isEmpty)
        #expect(!s.transactions.contains { $0.id == booked.id })
        let back = s.transactions.first { $0.id == tapped.id }
        #expect(back?.itemID == nil)
        #expect(back?.kind == .spend)
        #expect(back?.needsReview == true)
    }

    // MARK: Merging a book from another phone

    @Test func aMergedAccountWithTheSameNameIsOneAccount() {
        var book = AppData.empty
        book.wallets = [Wallet(name: "SMBC", balance: 100_000)]
        book.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0)]
        book.spendingCategories = [SpendingCategory(name: "Groceries")]
        var file = AppData.empty
        file.wallets = [Wallet(name: "smbc", balance: 120_000), Wallet(name: "PayPay", balance: 5_000)]
        file.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 10_000)]
        file.spendingCategories = [SpendingCategory(name: "Groceries"), SpendingCategory(name: "Travel")]
        let merged = BookTransfer.apply(file, to: book, groups: [.money, .transactions], mode: .merge)
        // This book's spelling stays: its transactions are on "SMBC".
        #expect(merged.wallets.map(\.name) == ["SMBC", "PayPay"])
        #expect(merged.wallets[0].id == book.wallets[0].id)
        #expect(merged.wallets[0].balance == 120_000)
        #expect(merged.cards.count == 1)
        #expect(merged.cards[0].debt == 10_000)
        #expect(merged.spendingCategories?.map(\.name) == ["Groceries", "Travel"])
    }
}
