import Foundation
import Testing
@testable import Mochi

/// Moving a book, or parts of it, between phones: what a file carries, and
/// what replacing or merging a part does to the book it lands in.
struct BookTransferTests {
    let day = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func item(_ id: String, _ name: String) -> Item {
        Item(id: id, name: name, boughtOn: day, buyPrice: 1000, cardName: "", estimatedPrice: 1200, plannedChannel: "")
    }

    func book() -> AppData {
        var b = AppData()
        b.items = [item("a", "Lens A"), item("b", "Body B")]
        b.wallets = [Wallet(name: "SMBC", balance: 100_000)]
        b.transactions = [Transaction(date: day, amount: 1000, kind: .asset, account: "SMBC", itemID: "b")]
        b.installments = [Installment(name: "Body plan", principal: 60_000, months: 12, firstAmount: 5000, firstDate: day, itemID: "b")]
        b.currency = "¥"
        return b
    }

    @Test func anExportCarriesOnlyThePartsPickedAndSaysWhich() throws {
        let out = BookTransfer.export(book(), groups: [.belongings])
        let back = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(out))
        #expect(back.items.count == 2)
        #expect(back.wallets.isEmpty && back.transactions == nil)
        #expect(BookTransfer.groups(in: back) == [.belongings])
    }

    @Test func replacingBelongingsLeavesEveryOtherPartAlone() {
        var file = AppData()
        file.items = [item("c", "Lens C")]
        file.exportedGroups = ["belongings"]
        let out = BookTransfer.apply(file, to: book(), groups: [.belongings], mode: .replace)
        #expect(out.items.map(\.id) == ["c"])
        #expect(out.wallets.map(\.name) == ["SMBC"])
        // B did not come along: its hand-typed purchase goes with it, as
        // deleting B would take it (`Transaction.unlinking`).
        #expect(out.transactions?.count == 0)
        #expect(out.exportedGroups == nil)
    }

    @Test func aLinkToAnItemThatWentIsDroppedNotTheThingThatLinked() {
        var file = AppData()
        file.items = [item("c", "Lens C")]
        let out = BookTransfer.apply(file, to: book(), groups: [.belongings], mode: .replace)
        #expect(out.installments?.first?.itemID == nil)
        #expect(out.installments?.count == 1)
        #expect(out.transactions?.first?.itemID == nil)
    }

    @Test func mergingKeepsTheBooksAddsTheFilesAndTakesTheFilesCopyOfBoth() {
        var file = AppData()
        var renamed = item("a", "Lens A (sold)")
        renamed.estimatedPrice = 900
        file.items = [renamed, item("c", "Lens C")]
        let out = BookTransfer.apply(file, to: book(), groups: [.belongings], mode: .merge)
        #expect(out.items.map(\.id) == ["a", "b", "c"])
        #expect(out.items[0].name == "Lens A (sold)")
        #expect(out.installments?.first?.itemID == "b")
    }

    @Test func settingsAreReplacedEvenWhenMerging() {
        var file = AppData()
        file.currency = "₫"
        let out = BookTransfer.apply(file, to: book(), groups: [.settings], mode: .merge)
        #expect(out.currency == "₫")
    }

    @Test func aPartTheFileLacksIsNotOfferedAndAnEqualOneIsNotPicked() {
        let b = book()
        let file = BookTransfer.export(b, groups: [.belongings, .money])
        #expect(BookTransfer.groups(in: file) == [.belongings, .money])
        #expect(!BookTransfer.differs(.belongings, book: b, file: file))
        var changed = file
        changed.items.removeLast()
        #expect(BookTransfer.differs(.belongings, book: b, file: changed))
    }

    @Test func thePreviewSaysWhatEachPartHoldsAfter() {
        var file = AppData()
        file.items = [item("c", "Lens C")]
        let replace = BookTransfer.preview(file, to: book(), groups: [.belongings], mode: .replace)
        // B goes, so its typed purchase leaves Transactions and its plan
        // loses the link: parts left off that change all the same are said.
        #expect(replace == [.init(group: .belongings, before: 2, after: 1),
                            .init(group: .money, before: 2, after: 2, changes: true, picked: false),
                            .init(group: .transactions, before: 1, after: 0, changes: true, picked: false)])
        let merge = BookTransfer.preview(file, to: book(), groups: [.belongings], mode: .merge)
        #expect(merge == [.init(group: .belongings, before: 2, after: 3)])
    }

    @Test func thePreviewSaysWhenAPartChangesWithoutChangingItsCount() {
        var file = BookTransfer.export(book(), groups: [.belongings])
        file.items[0].estimatedPrice = 900
        let edited = BookTransfer.preview(file, to: book(), groups: [.belongings], mode: .replace)
        #expect(edited == [.init(group: .belongings, before: 2, after: 2, changes: true)])
        let same = BookTransfer.preview(BookTransfer.export(book(), groups: [.belongings]), to: book(),
                                        groups: [.belongings], mode: .replace)
        #expect(same == [.init(group: .belongings, before: 2, after: 2, changes: false)])
    }

    @Test func aWholeBookReplacedTakesTheFilesLedgerStart() {
        var file = book()
        file.ledgerStart = day
        var mine = book()
        mine.ledgerStart = nil
        let partial = BookTransfer.apply(file, to: mine, groups: [.transactions], mode: .replace)
        #expect(partial.ledgerStart == nil)
        let whole = BookTransfer.apply(file, to: mine, groups: Set(BookGroup.allCases), mode: .replace)
        #expect(whole.ledgerStart == day)
    }

    /// Two phones that each added the same plan hold it under two ids. A merge
    /// gives the file's copy the book's id, and the debit the file already
    /// confirmed follows it, so To confirm does not offer it a second time.
    @Test func mergingAPlanByNameCarriesItsConfirmedDebits() {
        let cal = Calendar.current
        let first = cal.date(from: DateComponents(year: 2026, month: 12, day: 10))!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        func plan(_ id: String) -> Installment {
            Installment(id: id, name: "Phone plan", principal: 120_000, months: 12, firstAmount: 10_000,
                        firstDate: first, payFrom: "SMBC")
        }
        var mine = AppData()
        mine.ledgerStart = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))
        mine.wallets = [Wallet(name: "SMBC", balance: 100_000)]
        mine.installments = [plan("p-book")]
        mine.transactions = []
        #expect(Finance.duePostings(mine, through: today).count == 1)
        var file = mine
        file.installments = [plan("p-file")]
        file.transactions = [Transaction(date: first, amount: 10_000, kind: .move, account: "SMBC",
                                         toAccount: "Phone plan", scheduleID: "p-file", source: .schedule)]
        let out = BookTransfer.apply(file, to: mine, groups: [.money, .transactions], mode: .merge)
        #expect(out.installments?.map(\.id) == ["p-book"])
        #expect(out.transactions?.first?.scheduleID == "p-book")
        #expect(Finance.duePostings(out, through: today).isEmpty)
    }

    /// Under Merge a part whose file side the book already holds changes
    /// nothing, so it is not one of the parts the import starts with or counts.
    /// The other phone wrote "Smbc": the merge keeps this book's "SMBC",
    /// and the file's transactions land on it rather than on no account.
    @Test func mergingANameSpelledOtherwiseKeepsThisBooksSpelling() {
        let mine = book()
        var file = AppData()
        file.wallets = [Wallet(name: "Smbc", balance: 100_000)]
        file.transactions = [Transaction(date: day, amount: -500, kind: .spend, account: "Smbc", merchant: "Lawson")]
        let out = BookTransfer.apply(file, to: mine, groups: [.money, .transactions], mode: .merge)
        #expect(out.wallets.map(\.name) == ["SMBC"])
        #expect(out.transactions?.allSatisfy { $0.account == "SMBC" } == true)
        #expect(out.transactions?.count == 2)
    }

    @Test func mergeLeavesOutPartsThatAddNothing() {
        let b = book()
        var f = b
        f.items = [b.items[0]]
        f.wallets = [Wallet(name: "PayPay", balance: 5_000)]
        #expect(BookTransfer.changing(f, book: b, mode: .replace).contains(.belongings))
        let merging = BookTransfer.changing(f, book: b, mode: .merge)
        #expect(!merging.contains(.belongings))
        #expect(merging.contains(.money))
    }
}
