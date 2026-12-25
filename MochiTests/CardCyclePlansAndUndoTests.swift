import Foundation
import Testing
@testable import Mochi

/// A card with no closing day, plans and pay periods at the month's edges,
/// and what undoing a repayment, an erase or an import has to give back.
struct CardCyclePlansAndUndoTests {
    static func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }
    static func same(_ a: Date, _ b: Date) -> Bool { Calendar.current.isDate(a, inSameDayAs: b) }

    // MARK: a card with no closing day

    func noClosingBook() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        var card = CreditCard(name: "Card", dueDay: 27, debt: 50_000)
        card.payFrom = "Bank"
        a.cards = [card]
        a.ledgerStart = Self.day(2027, 2, 1)
        a.postedThrough = Self.day(2027, 1, 31)
        a.transactions = []
        return a
    }

    /// Sat 27 Feb 2027: the 27th's debit leaves Mon 1 Mar and is still ahead.
    @Test func aWeekendDueDayIsStillTheNextDebit() {
        let a = noClosingBook()
        #expect(Self.same(Finance.cycle(for: a.cards[0], a, today: Self.day(2027, 2, 27)).statementDue, Self.day(2027, 3, 1)))
        #expect(Self.same(Finance.cycle(for: a.cards[0], a, today: Self.day(2027, 2, 28)).statementDue, Self.day(2027, 3, 1)))
        #expect(Self.same(Finance.cycle(for: a.cards[0], a, today: Self.day(2027, 3, 1)).statementDue, Self.day(2027, 3, 29)))
        // An ordinary due day keeps its meaning: on 27 Jan the next is February's.
        #expect(Self.same(Finance.cycle(for: a.cards[0], a, today: Self.day(2027, 1, 27)).statementDue, Self.day(2027, 3, 1)))
        #expect(Self.same(Finance.cycle(for: a.cards[0], a, today: Self.day(2027, 1, 26)).statementDue, Self.day(2027, 1, 27)))
    }

    @Test func aWeekendDueDayIsOfferedToConfirmOnTheDayItLeaves() {
        let a = noClosingBook()
        let offered = Finance.duePostings(a, through: Self.day(2027, 3, 1)).filter { $0.toAccount == "Card" }
        #expect(offered.count == 1)
        #expect(offered.first.map { Self.same($0.date, Self.day(2027, 3, 1)) } == true)
        #expect(offered.first?.amount == 50_000)
    }

    /// Today's charge is inside the statement (typed figure + charges through
    /// today); counting it as unbilled too put it in net worth twice.
    @Test func todaysChargeOnACardWithNoClosingDayCountsOnce() {
        var a = noClosingBook()
        a.cards[0].debt = 0
        let today = Self.day(2027, 2, 10)
        a.transactions = [Transaction(date: Self.day(2027, 2, 10, hour: 12), amount: -5_000, kind: .spend,
                                      account: "Card", merchant: "Shop", category: "Other")]
        let c = Finance.cycle(for: a.cards[0], a, today: today)
        #expect(c.unbilled == 0)
        #expect(c.owedStatement == 5_000)
        let nw = Finance.netWorth(a, today: today)
        #expect(nw.cardDebt + nw.unbilledCharges == 5_000)
    }

    // MARK: plans and pay periods

    /// The plan forms name the first line still blank, in the confirmation's
    /// order, and a blank payment day blocks the plan instead of meaning the 1st.
    @Test func aPlanSaysWhatIsStillMissing() {
        var s = InstallmentSchedule()
        #expect(s.missing == .payments)
        s.months = 12
        #expect(s.missing == .firstPayment)
        s.firstAmount = 10_000; s.monthly = 10_000
        #expect(s.missing == .start)
        s.startYear = 2027; s.startMonth = 1
        #expect(s.missing == .payDay)
        #expect(s.plan(name: "Lens") == nil)
        s.payDay = 27
        #expect(s.missing == nil)
        #expect(s.plan(name: "Lens")?.principal == 120_000)
    }

    @Test func aPlanPaidOnThe30thKeepsThe30th() {
        let sched = InstallmentSchedule(months: 3, firstAmount: 10_000, monthly: 10_000,
                                        startYear: 2027, startMonth: 1, payDay: 30)
        let plan = sched.plan(name: "Lens")!
        #expect(Self.same(plan.firstDate, Self.day(2027, 1, 30)))
        // 28 Feb is a Sunday: the debit leaves Monday 1 Mar.
        #expect(Self.same(plan.dueDate(at: 1), Self.day(2027, 3, 1)))
        #expect(Self.same(plan.dueDate(at: 2), Self.day(2027, 3, 30)))
        // A February start is clamped to February.
        let feb = InstallmentSchedule(months: 2, firstAmount: 1, monthly: 1, startYear: 2027, startMonth: 2, payDay: 30)
        #expect(feb.firstDate.map { Self.same($0, Self.day(2027, 2, 28)) } == true)
    }

    @Test func aPausedSalaryIsNotNamedOnItsAccount() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        var salary = Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank")
        salary.active = false
        a.recurring = [salary]
        #expect(Finance.accountNotes(a, today: Self.day(2026, 11, 1)).first?.incomes == [])
    }

    // MARK: undo and erase

    /// A repayment as the app booked one while it kept loans: such books are
    /// still opened, and editing or deleting the money keeps the loan right.
    private func repaid(_ amount: Int, of loan: Loan) -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        var left = loan
        let event = LoanEvent(date: .now, title: "They paid back", amount: "¥\(amount)", value: amount)
        left.amount -= amount
        left.history = [event]
        a.loans = [left]
        a.ledgerStart = Calendar.current.startOfDay(for: .now)
        var t = Transaction(date: .now, amount: amount, kind: .move, account: loan.person, toAccount: "Bank", merchant: loan.person)
        t.loanEventID = event.id
        a.transactions = [t]
        return a
    }

    @Test func deletingALoanRepaymentGivesTheLoanBack() {
        let s = Store(data: .empty)
        s.data = repaid(20_000, of: Loan(person: "Ken", direction: 1, amount: 30_000, currency: "JPY"))
        #expect(s.data.loans[0].amount == 10_000)
        var t = s.data.transactions!.first!
        #expect(t.loanEventID != nil)
        // Typed again as ¥15,000: the loan moves by the difference.
        t.amount = 15_000
        s.updateTransaction(t)
        #expect(s.data.loans[0].amount == 15_000)
        #expect(s.data.loans[0].history.first?.value == 15_000)
        s.deleteTransaction(t)
        #expect(s.data.loans[0].amount == 30_000)
        #expect(s.data.loans[0].history.isEmpty)
        #expect(s.balance(of: s.data.wallets[0]) == 100_000)
    }

    /// A repayment typed again above what was owed takes the loan to zero
    /// and no further; deleting it then gives back what it took, not the typo.
    @Test func aRepaymentTypedAboveTheLoanGivesBackOnlyWhatItTook() {
        let s = Store(data: .empty)
        s.data = repaid(10_000, of: Loan(person: "Ken", direction: 1, amount: 10_000, currency: "JPY"))
        #expect(s.data.loans[0].amount == 0)
        var t = s.data.transactions!.first!
        t.amount = 12_000
        s.updateTransaction(t)
        #expect(s.data.loans[0].amount == 0)
        #expect(s.data.loans[0].history.first?.value == 10_000)
        t.amount = 4_000
        s.updateTransaction(t)
        #expect(s.data.loans[0].amount == 6_000)
        s.deleteTransaction(t)
        #expect(s.data.loans[0].amount == 10_000)
    }

    @Test func afterEraseAPurchaseIsBookedAtOnce() {
        let s = Store(data: .empty)
        s.resetEverything()
        #expect(s.data.ledgerStart != nil)
        s.data.wallets = [Wallet(name: "Bank", balance: 100_000)]
        s.addItem(Item(name: "Lens", boughtOn: .now, buyPrice: 40_000, cardName: "Bank",
                       estimatedPrice: 50_000, plannedChannel: ""))
        #expect(s.data.transactions?.contains { $0.kind == .asset && $0.amount == -40_000 } == true)
        #expect(s.balance(of: s.data.wallets[0]) == 60_000)
        s.resetEverything()
    }

    @Test func importingABookWithoutABelongingTakesItsPurchaseAsDeletingWould() {
        var book = AppData()
        book.wallets = [Wallet(name: "Bank", balance: 100_000)]
        let lens = Item(name: "Lens", boughtOn: .now, buyPrice: 40_000, cardName: "Bank",
                        estimatedPrice: 50_000, plannedChannel: "")
        let flash = Item(name: "Flash", boughtOn: .now, buyPrice: 10_000, cardName: "Bank",
                         estimatedPrice: 8_000, plannedChannel: "")
        book.items = [lens, flash]
        var typed = Transaction(date: .now, amount: -40_000, kind: .asset, account: "Bank", merchant: "Shop", source: .manual)
        typed.itemID = lens.id
        var scanned = Transaction(date: .now, amount: -10_000, kind: .asset, account: "Bank", merchant: "Shop", source: .scan)
        scanned.itemID = flash.id
        book.transactions = [typed, scanned]
        var file = AppData()
        file.items = []
        let out = BookTransfer.apply(file, to: book, groups: [.belongings], mode: .replace)
        #expect(!(out.transactions ?? []).contains { $0.id == typed.id })
        let back = out.transactions?.first { $0.id == scanned.id }
        #expect(back?.kind == .spend && back?.needsReview == true && back?.itemID == nil)
    }

    @Test func aRepeatIsFlaggedPastASameNameLineBetween() {
        let s = Store(data: .empty)
        s.data = AppData.empty
        let sheet = "Item\t購入日\tBuy\tBuy on Market\n" +
            "Z8\t2025/01/10\t¥400,000\tMapCamera\n" +
            "Z8\t2025/02/10\t¥390,000\tKitamura\n" +
            "Z8\t2025/01/10\t¥400,000\tMapCamera"
        let preview = s.parseImport(sheet)
        #expect(preview.rows.count == 3)
        #expect(preview.rows[2].duplicate == .repeatedInFile)
        #expect(preview.rows[1].duplicate != .repeatedInFile)
    }
}
