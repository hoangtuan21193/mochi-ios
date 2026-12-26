import Foundation
import Testing
@testable import Mochi

/// Splits, edits and deletes in the ledger: undo gives back exactly what a
/// split or a confirmed schedule took, a corrected date does not bring a
/// schedule back, and a move or a transfer always has somewhere to go.
struct LedgerSplitsTests {
    static let today = Calendar.current.startOfDay(for: .now)
    static func daysAgo(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)! }
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func store(_ edit: (inout AppData) -> Void = { _ in }) -> Store {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000), Wallet(name: "Cash", balance: 20_000)]
        a.ledgerStart = Self.daysAgo(60)
        a.postedThrough = Self.today
        a.transactions = []
        edit(&a)
        s.data = a
        return s
    }

    func dinner() -> Transaction {
        Transaction(date: Self.daysAgo(2), amount: -12_000, kind: .spend, account: "Bank", merchant: "Yakiniku", category: "Eating out")
    }

    // MARK: bills split before sharing left the app

    /// A split as the app wrote it while it offered one: your share on the
    /// bill, everyone else's an IOU under the same id.
    func split(_ s: Store, _ t: Transaction, mine: Int, others: [(name: String, amount: Int)]) {
        let id = UUID().uuidString
        let ix = s.data.transactions!.firstIndex { $0.id == t.id }!
        s.data.transactions![ix].myShare = mine
        s.data.transactions![ix].splitID = id
        for o in others {
            let event = LoanEvent(id: id, date: t.date, title: t.merchant, amount: s.format(o.amount), value: o.amount)
            if let l = s.data.loans.firstIndex(where: { $0.person == o.name }) {
                s.data.loans[l].amount += o.amount
                s.data.loans[l].history.insert(event, at: 0)
            } else {
                s.data.loans.append(Loan(person: o.name, direction: 1, amount: o.amount, currency: "JPY", history: [event]))
            }
        }
    }

    @Test func deletingASplitTakesOnlyItsShareOffAnEarlierLoan() {
        let s = store { $0.loans = [Loan(person: "Hana", direction: 1, amount: 30_000, currency: "JPY",
                                         history: [LoanEvent(date: Self.daysAgo(40), title: "Lent", amount: "¥30,000")])] }
        let t = dinner()
        s.addTransaction(t, applyRules: false)
        split(s, t, mine: 6_000, others: [("Hana", 6_000)])
        #expect(s.data.loans.count == 1 && s.data.loans[0].amount == 36_000)
        s.deleteTransaction(t)
        #expect(s.data.loans.count == 1)
        #expect(s.data.loans[0].amount == 30_000)
        #expect(s.data.loans[0].history.map(\.title) == ["Lent"])
    }

    @Test func deletingASplitRemovesALoanItAloneMade() {
        let s = store()
        let t = dinner()
        s.addTransaction(t, applyRules: false)
        split(s, t, mine: 4_000, others: [("Hana", 4_000), ("Ken", 4_000)])
        #expect(s.data.loans.count == 2)
        #expect(Set(s.splitPeople(t)) == ["Hana", "Ken"])
        s.deleteTransaction(t)
        #expect(s.data.loans.isEmpty)
    }

    /// The shares were typed against the bill: a new amount takes them back,
    /// and so does a new kind, rather than leaving IOUs for a bill that is
    /// not one any more.
    @Test func editingASplitBillsAmountOrKindTakesTheSplitBack() {
        let s = store()
        let t = dinner()
        s.addTransaction(t, applyRules: false)
        split(s, t, mine: 4_000, others: [("Hana", 4_000), ("Ken", 4_000)])
        var edited = s.transactions[0]
        edited.amount = -15_000
        s.updateTransaction(edited)
        #expect(s.data.loans.isEmpty)
        #expect(s.transactions[0].splitID == nil && s.transactions[0].myShare == nil)
        #expect(s.transactions[0].spendingAmount == -15_000)

        split(s, s.transactions[0], mine: 5_000, others: [("Hana", 10_000)])
        var refund = s.transactions[0]
        refund.kind = .refund
        refund.amount = 15_000
        s.updateTransaction(refund)
        #expect(s.data.loans.isEmpty)
        #expect(s.transactions[0].splitID == nil)
    }

    /// A note typed on a split bill keeps the split.
    @Test func editingASplitBillsNoteKeepsTheSplit() {
        let s = store()
        let t = dinner()
        s.addTransaction(t, applyRules: false)
        split(s, t, mine: 6_000, others: [("Hana", 6_000)])
        var edited = s.transactions[0]
        edited.note = "Birthday"
        s.updateTransaction(edited)
        #expect(s.data.loans.count == 1)
        #expect(s.transactions[0].myShare == 6_000)
    }

    /// A book from before `LoanEvent.value` kept only "¥4,000".
    @Test func anOlderSplitIsTakenBackFromItsPrintedFigure() {
        var t = dinner()
        t.splitID = "old"
        t.myShare = 8_000
        let s = store {
            $0.loans = [Loan(person: "Hana", direction: 1, amount: 5_200, currency: "JPY",
                             history: [LoanEvent(id: "old", date: Self.daysAgo(2), title: "Yakiniku", amount: "¥4,000"),
                                       LoanEvent(date: Self.daysAgo(9), title: "Taxi", amount: "¥1,200")])]
            $0.transactions = [t]
        }
        s.deleteTransaction(t)
        #expect(s.data.loans.first?.amount == 1_200)
        #expect(s.data.loans.first?.history.map(\.title) == ["Taxi"])
    }

    /// The editor holds the copy it opened with; saving it after a split
    /// must keep the split, and deleting it must take the IOUs.
    @Test func aFormOpenedBeforeTheSplitNeitherDropsNorOrphansIt() {
        let s = store()
        let t = dinner()
        s.addTransaction(t, applyRules: false)
        split(s, t, mine: 6_000, others: [("Hana", 6_000)])
        var stale = t
        stale.note = "with Hana"
        s.updateTransaction(stale)
        #expect(s.transactions.first?.myShare == 6_000 && s.transactions.first?.splitID != nil)
        #expect(s.transactions.first?.note == "with Hana")
        s.deleteTransaction(t)
        #expect(s.data.loans.isEmpty)
    }

    // MARK: schedules

    /// Ledger from 1 Sep 2026, salary on the 25th (a Friday).
    func salaryBook() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 0)]
        a.recurring = [Recurring(name: "Salary", amount: 450_000, kind: "income", category: "salary", day: 25, paidBy: "Bank")]
        a.ledgerStart = Self.day(2026, 9, 1)
        a.transactions = []
        return a
    }

    @Test func aConfirmedSalaryWhoseDateWasCorrectedIsNotOfferedAgain() {
        var a = salaryBook()
        let today = Self.day(2026, 9, 30)
        var booked = Finance.duePostings(a, through: today).first { $0.merchant == "Salary" }!
        booked.date = Self.day(2026, 9, 28)   // it landed on Monday, the user says
        a.transactions = [booked]
        #expect(!Finance.duePostings(a, through: today).contains { $0.merchant == "Salary" })
        let row = Finance.recurringDue(a, month: today, today: today).first!
        #expect(row.done && !row.toConfirm)
    }

    /// 31 Jan and 28 Feb 2026 are Saturdays: a bank debit on the 31st leaves
    /// on 2 Feb and 2 Mar. Each month's row follows its own debit.
    @Test func aDebitPushedIntoTheNextMonthStaysItsOwnMonths() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 0)]
        a.recurring = [Recurring(name: "Loan", amount: 30_000, kind: "expense", category: "other", day: 31, paidBy: "Bank")]
        // From the 10th: December's debit, pushed past the new-year bank
        // holidays into January, is not part of this.
        a.ledgerStart = Self.day(2026, 1, 10)
        a.transactions = []
        let today = Self.day(2026, 3, 1)
        let offered = Finance.duePostings(a, through: today)
        #expect(offered.map { Calendar.current.component(.day, from: $0.date) } == [2])
        // Before 2 Feb's debit is confirmed, January waits and February's day has not come.
        let jan = Self.day(2026, 1, 1), feb = Self.day(2026, 2, 1)
        #expect(Finance.recurringDue(a, month: jan, today: today).first?.toConfirm == true)
        a.transactions = offered
        #expect(Finance.recurringDue(a, month: jan, today: today).first?.done == true)
        let febRow = Finance.recurringDue(a, month: feb, today: today).first!
        #expect(!febRow.done && !febRow.toConfirm)
        // On 2 Mar February's own debit waits, not covered by January's.
        let mar2 = Self.day(2026, 3, 2)
        #expect(Finance.recurringDue(a, month: feb, today: mar2).first?.toConfirm == true)
        #expect(Finance.duePostings(a, through: mar2).map { Calendar.current.component(.month, from: $0.date) } == [3])
    }

    // MARK: moves and transfers

    @Test func aTransferWhoseFeeEatsTheAmountBooksNothing() {
        let s = store()
        s.transfer(from: "Bank", to: "Cash", amount: 200, fee: 210)
        s.transfer(from: "Bank", to: "", amount: 5_000, fee: 0)
        s.transfer(from: "Bank", to: "Bank", amount: 5_000, fee: 0)
        #expect(s.transactions.isEmpty)
        s.transfer(from: "Bank", to: "Cash", amount: 5_000, fee: 210)
        #expect(s.balance(of: s.data.wallets[1]) == 24_790)
    }

    /// "Arrives" on Move money and the balances after on a suggested move are
    /// what booking the transfer then shows on the two accounts.
    @Test func whatAMoveSaysItLeavesIsWhatTheBookShowsAfter() {
        #expect(Finance.transferArrives(amount: 5_000, fee: 210) == 4_790)
        #expect(Finance.transferArrives(amount: 200, fee: 210) == 0)
        let s = store()
        let said = s.balancesAfterMove(from: "Bank", to: "Cash", amount: 5_000, fee: 210)
        #expect(said == Finance.MoveBalances(fromNow: 500_000, fromAfter: 495_000, toNow: 20_000, toAfter: 24_790))
        s.transfer(from: "Bank", to: "Cash", amount: 5_000, fee: 210)
        #expect(s.balance(ofAccount: "Bank") == said.fromAfter)
        #expect(s.balance(ofAccount: "Cash") == said.toAfter)
        // A suggestion has no fee: the whole amount arrives.
        let free = s.balancesAfterMove(from: "Bank", to: "Cash", amount: 66_000)
        #expect(free.fromAfter == said.fromAfter - 66_000 && free.toAfter == said.toAfter + 66_000)
    }

    @Test func aMoveIsLoggedAsAMoveAndADeleteIsLogged() {
        let s = store()
        let m = Transaction(date: Self.daysAgo(1), amount: 5_000, kind: .move, account: "Bank", toAccount: "Cash")
        s.addTransaction(m, applyRules: false)
        #expect(s.data.ledger.first?.kind == "x")
        var edited = m
        edited.amount = 6_000
        s.updateTransaction(edited)
        #expect(s.data.ledger.first?.amount == 1_000)
        s.deleteTransaction(edited)
        #expect(s.data.ledger.count == 3)
    }

    // MARK: point wallets

    @Test func aPointWalletIsEditedAtTheBalanceShownAndKeepsItsTransactionsThroughARename() {
        let pw = PointWallet(name: "PayPay pts", points: 1_000)
        let s = store {
            $0.pointWallets = [pw]
            $0.transactions = [Transaction(date: Self.daysAgo(3), amount: 500, kind: .income, account: "PayPay pts")]
        }
        #expect(s.pointBalance(pw) == 1_500)
        var copy = pw
        copy.name = "PayPay points"
        copy.points = 1_800
        s.updatePointWallet(copy, oldName: pw.name)
        let now = s.data.pointWallets[0]
        #expect(s.transactions.first?.account == "PayPay points")
        #expect(s.pointBalance(now) == 1_800)
    }
}
