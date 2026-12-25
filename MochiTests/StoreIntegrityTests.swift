import Foundation
import Testing
@testable import Mochi

/// What deleting, renaming, importing and backing up must leave intact: money
/// that moved stays, links follow a rename or drop with what they pointed at,
/// and no two accounts share a name.
struct StoreIntegrityTests {
    static let today = Calendar.current.startOfDay(for: .now)
    static func daysAgo(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)! }

    func store(_ edit: (inout AppData) -> Void = { _ in }) -> Store {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.cards = [CreditCard(name: "Card", dueDay: 27, debt: 0, closingDay: 15)]
        a.ledgerStart = Self.daysAgo(60)
        a.postedThrough = Self.today
        a.transactions = []
        edit(&a)
        s.data = a
        return s
    }

    func item(_ id: String, card: String = "Card", bought: Date = daysAgo(5)) -> Item {
        Item(id: id, name: "Lens \(id)", boughtOn: bought, buyPrice: 100_000, cardName: card,
             estimatedPrice: 120_000, plannedChannel: "")
    }

    // MARK: deleting a belonging

    @Test func deletingASoldItemKeepsItsPayoutAndDropsOnlyThePurchaseTypedWithIt() {
        let s = store()
        let it = item("a")
        s.addItem(it)
        s.sell(it, channelName: "Mercari", price: 130_000, into: "Bank")
        let bankBefore = s.balance(of: s.data.wallets[0])
        s.deleteItem(it)
        let left = s.data.transactions ?? []
        #expect(!left.contains { $0.kind == .asset })
        #expect(left.filter { $0.kind == .income }.count == 1)
        #expect(left.allSatisfy { $0.itemID == nil })
        // The sale really paid into the bank; deleting the record does not take it back.
        #expect(s.balance(of: s.data.wallets[0]) == bankBefore)
    }

    @Test func aScannedSpendMadeABelongingIsASpendAgainWhenTheItemGoes() {
        let s = store()
        var t = Transaction(date: Self.daysAgo(3), amount: -40_000, kind: .spend, account: "Card",
                            merchant: "Yodobashi", category: "Other")
        t.source = .scan
        s.data.transactions = [t]
        let it = s.makeBelonging(from: t, name: "Flash", worth: 30_000, points: 0, toResell: false)
        #expect(s.deleteItemOutcome(it).contains("To review"))
        s.deleteItem(it)
        let back = s.data.transactions?.first { $0.id == t.id }
        #expect(back?.kind == .spend && back?.needsReview == true && back?.itemID == nil)
        #expect(back?.amount == -40_000)
    }

    // MARK: editing a belonging with no purchase booked

    @Test func editingAnImportedItemsNameBooksNoPurchase() {
        let it = item("a")
        let s = store { $0.items = [it] }
        var renamed = it
        renamed.name = "Lens a, cleaned"
        s.update(renamed)
        #expect(s.data.transactions?.isEmpty == true)
        var repriced = renamed
        repriced.buyPrice = 90_000
        s.update(repriced)
        #expect(s.data.transactions?.count == 1)
        #expect(s.data.transactions?.first?.amount == -90_000 && s.data.transactions?.first?.kind == .asset)
    }

    // MARK: undoing an import

    @Test func undoingAnImportUnlinksWhatWasLinkedToItsItemsSince() {
        let it = item("imp")
        let s = store {
            $0.items = [it]
            $0.importBatches = [ImportBatch(date: Self.daysAgo(1), itemIDs: ["imp"], itemNames: [it.name],
                                            addedToDebt: false, source: "Pasted")]
            $0.installments = [Installment(name: "Lens plan", principal: 60_000, months: 12, firstAmount: 5000,
                                           firstDate: Self.daysAgo(1), itemID: "imp")]
            $0.transactions = [Transaction(date: Self.today, amount: 110_000, kind: .income, account: "Bank", itemID: "imp")]
        }
        s.deleteImportBatch(s.data.importBatches![0])
        #expect(s.data.items.isEmpty)
        #expect(s.data.installments?.first?.itemID == nil)
        #expect(s.data.transactions?.count == 1 && s.data.transactions?.first?.itemID == nil)
    }

    // MARK: backups

    @Test func timedCopiesDoNotPushOutDailyOnes() {
        let url = URL(fileURLWithPath: "/tmp/x.json")
        let daily = (0..<30).map { Store.BackupFile(url: url, day: Self.daysAgo($0), timed: false, bytes: 1) }
        let timed = (0..<15).map { Store.BackupFile(url: url, day: Self.daysAgo($0), timed: true, bytes: 1) }
        let list = (daily + timed).sorted { $0.day > $1.day }
        let drop = Store.backupsToDrop(list)
        #expect(drop.allSatisfy { $0.timed })
        #expect(drop.count == 15 - Store.timedCopies)
        let more = list + [Store.BackupFile(url: url, day: Self.daysAgo(40), timed: false, bytes: 1)]
        #expect(Store.backupsToDrop(more).filter { !$0.timed }.count == 1)
    }

    // MARK: renaming and deleting a wallet

    func linkedBook(_ a: inout AppData) {
        a.wallets.append(Wallet(name: "Mercari", balance: 10_000, payoutTo: "Bank"))
        a.cards[0].payFrom = "Bank"
        a.items = [item("w", card: "Bank")]
        var inv = Investment(name: "NISA", value: 0)
        inv.monthly = 30_000; inv.paidBy = "Bank"
        a.investments = [inv]
        a.rules = [Rule(contains: "Lawson", category: "Groceries", account: "Bank")]
        a.recurring = [Recurring(name: "Rent", amount: 80_000, kind: "rent", day: 27, paidBy: "Bank")]
        var plan = Installment(name: "Plan", principal: 60_000, months: 12, firstAmount: 5000, firstDate: Self.daysAgo(30))
        plan.payFrom = "Bank"
        a.installments = [plan]
    }

    @Test func renamingAWalletCarriesEverythingThatNamesIt() {
        let s = store(linkedBook)
        var w = s.data.wallets[0]
        w.name = "SMBC"
        w.balance = s.balance(of: w)
        s.updateWallet(w, oldName: "Bank")
        #expect(s.data.items[0].cardName == "SMBC")
        #expect(s.data.investments?[0].paidBy == "SMBC")
        #expect(s.data.wallets[1].payoutTo == "SMBC")
        #expect(s.data.rules?[0].account == "SMBC")
        #expect(s.data.cards[0].payFrom == "SMBC")
        #expect(s.data.installments?[0].payFrom == "SMBC")
        #expect(s.data.recurring?[0].paidBy == "SMBC")
    }

    @Test func deletingAWalletUnlinksWhatPaidFromIt() {
        let s = store(linkedBook)
        s.deleteWallet(s.data.wallets[0])
        #expect(s.data.cards[0].payFrom == nil)
        #expect(s.data.installments?[0].payFrom == nil)
        #expect(s.data.investments?[0].paidBy == "")
        #expect(s.data.rules?[0].account == nil)
        #expect(s.data.recurring?[0].paidBy == "")
        // Still a marketplace balance, not spendable cash.
        #expect(s.data.wallets[0].isMarketplace)
        // Nothing is offered to post from an account that is not there.
        let due = Finance.duePostings(s.data, through: Self.today)
        #expect(!due.contains { $0.account == "Bank" })
    }

    // MARK: one name, one account

    @Test func aNameAlreadyUsedIsRefusedWhateverItsCase() {
        let s = store()
        #expect(s.isAccountNameTaken(" bank "))
        #expect(s.isAccountNameTaken("CARD"))
        #expect(!s.isAccountNameTaken("Bank", except: s.data.wallets[0].id))
        #expect(s.accountNameProblem("bank") != nil)
        #expect(!s.addWallet(Wallet(name: "BANK", balance: 1)))
        #expect(s.data.wallets.count == 1)
        var w = s.data.wallets[0]
        w.name = "Card"
        s.updateWallet(w, oldName: "Bank")
        #expect(s.data.wallets[0].name == "Bank")
        s.addCard(CreditCard(name: "bank", dueDay: 4, debt: 0))
        #expect(s.data.cards.count == 1)
    }

    @Test func aBookThatAlreadyHasTwoWalletsOfOneNameStillOpens() {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 10_000), Wallet(name: "SMBC", balance: 20_000)]
        a.cards = [CreditCard(name: "JCB", dueDay: 10, debt: 0, closingDay: 15),
                   CreditCard(name: "JCB", dueDay: 10, debt: 0, closingDay: 15)]
        a.recurring = [Recurring(name: "Rent", amount: 90_000, kind: "rent", day: 20, paidBy: "SMBC")]
        let end = Calendar.current.date(byAdding: .day, value: 60, to: Self.today)!
        _ = Finance.transfersNeeded(a, to: end, today: Self.today)
        _ = Finance.accountNotes(a, today: Self.today)
        _ = Finance.largestUnbilledPurchase(a, today: Self.today)
        _ = Finance.netWorth(a, today: Self.today)
    }

    // MARK: a card with no closing day

    @Test func savingANoClosingDayCardUnchangedCountsNothingTwice() {
        let s = store {
            var card = CreditCard(name: "Saison", dueDay: 4, debt: 50_000)
            card.statementDate = Self.daysAgo(10)
            $0.cards = [card]
            $0.transactions = [Transaction(date: Self.daysAgo(3), amount: -5_000, kind: .spend, account: "Saison",
                                           category: "Other")]
        }
        let before = Finance.cycle(for: s.data.cards[0], s.data).statementAmount
        #expect(before == 55_000)
        var copy = s.data.cards[0]
        copy.debt = before
        copy.payFrom = "Bank"
        s.updateCard(copy, oldName: "Saison")
        // Twice, as the sheet would: each save shows the book's sum and saves it.
        var again = s.data.cards[0]
        again.debt = Finance.cycle(for: again, s.data).statementAmount
        s.updateCard(again, oldName: "Saison")
        #expect(Finance.cycle(for: s.data.cards[0], s.data).statementAmount == 55_000)
        #expect(s.data.cards[0].payFrom == "Bank")
    }

    // MARK: categories

    @Test func renamingACategoryCarriesItsItemsAndRefusesATakenName() {
        let s = store {
            $0.categories = [Category(id: "c1", name: "Camera", attributes: []), Category(id: "c2", name: "Phone", attributes: [])]
            var i = item("a"); i.categoryName = "Camera"
            $0.items = [i]
        }
        #expect(s.saveCategory(Category(id: "c1", name: "Cameras", attributes: [])))
        #expect(s.data.items[0].categoryName == "Cameras")
        #expect(!s.saveCategory(Category(id: "c1", name: "phone", attributes: [])))
        #expect(s.data.categories[0].name == "Cameras")
    }

    // MARK: a book imported in parts

    @Test func replacingTransactionsAndMoneyTakesTheFilesClock() {
        var book = AppData()
        book.ledgerStart = Self.daysAgo(10)
        book.postedThrough = Self.daysAgo(1)
        var file = AppData()
        file.ledgerStart = Self.daysAgo(90)
        file.postedThrough = Self.daysAgo(2)
        file.cards = [CreditCard(name: "Card", dueDay: 27, debt: 0, closingDay: 15)]
        file.recurring = [Recurring(name: "Phone", amount: 3_000, kind: "utility", day: 5, paidBy: "Card")]
        file.transactions = (1...3).map { m in
            Transaction(date: Calendar.current.date(byAdding: .month, value: -m, to: Self.today)!, amount: -3_000,
                        kind: .spend, account: "Card", category: "Utilities")
        }
        let groups = Set(BookGroup.allCases).subtracting([.settings])
        let out = BookTransfer.apply(file, to: book, groups: groups, mode: .replace)
        #expect(out.ledgerStart == file.ledgerStart && out.postedThrough == file.postedThrough)
        #expect(Finance.cycle(for: out.cards[0], out, today: Self.today).statementAmount
                == Finance.cycle(for: file.cards[0], file, today: Self.today).statementAmount)
        let merged = BookTransfer.apply(file, to: book, groups: groups, mode: .merge)
        #expect(merged.ledgerStart == book.ledgerStart)
    }
}
