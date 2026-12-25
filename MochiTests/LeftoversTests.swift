import Foundation
import Testing
@testable import Mochi

/// Undo gives back exactly what was added, an account keeps a name it
/// already had, a plan's name is an account's name, and an unreadable book
/// is rescued once.
struct LeftoversTests {
    static let today = Calendar.current.startOfDay(for: .now)
    static func daysAgo(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)! }

    func store(_ edit: (inout AppData) -> Void = { _ in }) -> Store {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.ledgerStart = Self.daysAgo(400)
        a.postedThrough = Self.today
        a.transactions = []
        edit(&a)
        s.data = a
        return s
    }

    func nisa(id: String, name: String = "NISA") -> Investment {
        Investment(id: id, name: name, contributed: 100_000, contributedThisYear: 50_000,
                   value: 120_000, monthly: 30_000, monthlyDay: 27, paidBy: "Bank")
    }

    func payment(into id: String, toAccount: String = "NISA", on date: Date = today, amount: Int = 30_000) -> Transaction {
        Transaction(date: date, amount: amount, kind: .move, account: "Bank", toAccount: toAccount,
                    scheduleID: id, source: .schedule)
    }

    // MARK: investment payments
    // Investments left the app; a payment booked while they were in it still
    // moves its stored holding when it is edited or deleted.

    /// The book as confirming `pay` left it: the money moved, the holding up.
    func paid(_ pay: Transaction, into holdings: [Investment]) -> Store {
        store { a in
            a.transactions = [pay]
            a.investments = holdings.map { i in
                guard i.id == pay.scheduleID else { return i }
                var i = i
                i.value += pay.amount
                i.contributed += pay.amount
                if Calendar.current.isDate(pay.date, equalTo: Self.today, toGranularity: .year) { i.contributedThisYear += pay.amount }
                return i
            }
        }
    }
    func holding(_ s: Store, _ ix: Int = 0) -> Investment { s.data.investments![ix] }

    @Test func deletingAPaymentLowersItsOwnHoldingNotOneOfTheSameName() {
        let pay = payment(into: "b")
        let s = paid(pay, into: [nisa(id: "a"), nisa(id: "b")])
        s.deleteTransaction(pay)
        #expect(holding(s, 0).value == 120_000)
        #expect(holding(s, 1).value == 120_000)
    }

    @Test func deletingAPaymentAfterTheHoldingWasRenamedStillTakesItBack() {
        let pay = payment(into: "a")
        let s = paid(pay, into: [nisa(id: "a")])
        s.data.investments?[0].name = "NISA (SBI)"
        s.deleteTransaction(pay)
        #expect(holding(s).value == 120_000 && holding(s).contributed == 100_000)
    }

    @Test func aPaymentFromLastYearLeavesThisYearsFigureAlone() throws {
        let lastYear = try #require(Calendar.current.date(byAdding: .year, value: -1, to: Self.today))
        let pay = payment(into: "a", on: lastYear)
        let s = paid(pay, into: [nisa(id: "a")])
        #expect(holding(s).contributedThisYear == 50_000 && holding(s).contributed == 130_000)
        s.deleteTransaction(pay)
        #expect(holding(s).contributedThisYear == 50_000 && holding(s).contributed == 100_000)
    }

    @Test func editingAPaymentsAmountMovesTheHoldingByTheDifference() {
        let pay = payment(into: "a")
        let s = paid(pay, into: [nisa(id: "a")])
        var edited = pay
        edited.amount = 20_000
        s.updateTransaction(edited)
        #expect(holding(s).value == 140_000 && holding(s).contributedThisYear == 70_000)
        s.deleteTransaction(edited)
        #expect(holding(s).value == 120_000 && holding(s).contributedThisYear == 50_000)
    }

    // MARK: account names

    @Test func aWalletSharingItsNameWithAnotherCanStillBeCorrected() {
        let s = store { $0.wallets = [Wallet(id: "w1", name: "Bank", balance: 100_000), Wallet(id: "w2", name: "Bank", balance: 0)] }
        #expect(!s.isAccountNameTaken("Bank", except: "w1"))
        var w = s.data.wallets[0]
        w.balance = 90_000
        s.updateWallet(w, oldName: "Bank")
        #expect((s.data.transactions ?? []).contains { $0.kind == .adjustment && $0.amount == -10_000 })
        // Renaming one onto a name in use is still refused.
        #expect(s.isAccountNameTaken("Cash", except: "w1") == false)
        s.data.wallets.append(Wallet(id: "w3", name: "Cash", balance: 0))
        #expect(s.isAccountNameTaken("cash", except: "w1"))
    }

    @Test func aPlanCannotTakeAnAccountsName() {
        let s = store()
        let plan = Installment(name: "bank", principal: 60_000, months: 12, firstAmount: 5_000, firstDate: Self.today)
        #expect(!s.addInstallment(plan))
        #expect(s.installments.isEmpty)
        #expect(s.addInstallment(Installment(id: "p", name: "Camera", principal: 60_000, months: 12, firstAmount: 5_000, firstDate: Self.today)))
        #expect(s.isAccountNameTaken("Camera"))
    }

    @Test func renamingAPlanCarriesItsBookedDebits() {
        let s = store { $0.installments = [Installment(id: "p", name: "Camera", principal: 60_000, months: 12,
                                                       firstAmount: 5_000, firstDate: Self.daysAgo(10), payFrom: "Bank")] }
        s.addTransaction(Transaction(date: Self.daysAgo(10), amount: 5_000, kind: .move, account: "Bank",
                                     toAccount: "Camera", scheduleID: "p", source: .schedule), applyRules: false)
        var plan = s.installments[0]
        plan.name = "Z8"
        s.updateInstallment(plan)
        #expect(s.installments[0].name == "Z8")
        #expect(s.transactions.allSatisfy { $0.toAccount == "Z8" })
        plan.name = "Bank"
        s.updateInstallment(plan)
        #expect(s.installments[0].name == "Z8")
    }

    // MARK: a belonging's purchase row

    @Test func aShopTypedOnThePurchaseRowSurvivesAPriceEdit() {
        let s = store()
        let it = Item(id: "i", name: "Lens", boughtOn: Self.daysAgo(3), buyPrice: 100_000, boughtFrom: "MapCamera",
                      cardName: "Bank", estimatedPrice: 120_000, plannedChannel: "")
        s.addItem(it)
        var row = s.transactions.first { $0.itemID == "i" }!
        row.merchant = "MapCamera Shinjuku"
        s.updateTransaction(row)
        var edited = it
        edited.buyPrice = 90_000
        s.update(edited)
        let after = s.transactions.first { $0.itemID == "i" }!
        #expect(after.merchant == "MapCamera Shinjuku" && after.amount == -90_000)
    }

    // MARK: an unreadable book

    @Test func anUnreadableBookIsRescuedOnceNotOnEveryLaunch() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bad = Data("{ not a book".utf8)
        let first = Store.rescueName(for: bad, in: folder)
        try bad.write(to: folder.appendingPathComponent(first))
        let later = Date.now.addingTimeInterval(60)
        #expect(Store.rescueName(for: bad, in: folder, now: later) == first)
        #expect(Store.rescueName(for: Data("{ another".utf8), in: folder, now: later) != first)
    }
}
