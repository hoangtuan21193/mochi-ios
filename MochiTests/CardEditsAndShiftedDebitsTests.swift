import Foundation
import Testing
@testable import Mochi

/// A card's closing day changed with nothing typed, a debit pushed past the
/// next closing, a card added after the book started, plan days past the
/// short months, a bill filed by the day it leaves, and what imports and
/// deletions must not move.
struct CardEditsAndShiftedDebitsTests {
    static func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }
    static func same(_ a: Date, _ b: Date) -> Bool { Calendar.current.isDate(a, inSameDayAs: b) }

    func spend(_ amount: Int, _ date: Date, on account: String = "Card") -> Transaction {
        Transaction(date: date, amount: -amount, kind: .spend, account: account, merchant: "Shop", category: "Other")
    }

    func cardBook(_ card: CreditCard, charges: [Transaction]) -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.cards = [card]
        a.ledgerStart = Self.day(2026, 12, 1)
        a.postedThrough = Self.day(2026, 11, 30)
        a.transactions = charges
        return a
    }

    func owed(_ c: Finance.CardCycle) -> Int { c.owedStatement + c.unbilled }

    // MARK: a closing day added or taken off, nothing typed

    @Test func addingAClosingDayMovesNoCharge() {
        var card = CreditCard(name: "Card", dueDay: 10, debt: 70_000)
        card.statementDate = Self.day(2027, 1, 10)
        let today = Self.day(2027, 1, 20)
        let a = cardBook(card, charges: [spend(3_000, Self.day(2027, 1, 12)), spend(8_000, Self.day(2027, 1, 18))])
        let before = Finance.cycle(for: card, a, today: today)
        #expect(owed(before) == 81_000)

        let anchor = Finance.reanchored(card, closingDay: 15, a, today: today)
        var after = card
        after.closingDay = 15
        after.debt = anchor.debt
        after.statementDate = anchor.statementDate
        let c = Finance.cycle(for: after, a, today: today)
        #expect(Self.same(anchor.statementDate, Self.day(2027, 1, 15)))
        #expect(c.statementAmount == 73_000)
        #expect(c.unbilled == 8_000)
        #expect(owed(c) == owed(before))
    }

    @Test func takingAClosingDayOffDropsNoCharge() {
        var card = CreditCard(name: "Card", dueDay: 10, debt: 50_000, closingDay: 15)
        card.statementDate = Self.day(2026, 12, 15)
        let today = Self.day(2027, 1, 20)
        let a = cardBook(card, charges: [spend(4_000, Self.day(2026, 12, 20)), spend(3_000, Self.day(2027, 1, 12)),
                                         spend(8_000, Self.day(2027, 1, 18)), spend(1_000, Self.day(2027, 1, 20, hour: 9))])
        let before = Finance.cycle(for: card, a, today: today)
        #expect(owed(before) == 16_000)

        let anchor = Finance.reanchored(card, closingDay: nil, a, today: today)
        var after = card
        after.closingDay = nil
        after.debt = anchor.debt
        after.statementDate = anchor.statementDate
        let c = Finance.cycle(for: after, a, today: today)
        #expect(owed(c) == owed(before))
    }

    // MARK: a debit pushed past the next closing

    /// 31日締め 27日払い: January's statement is due Sat 27 Feb and leaves
    /// Mon 1 Mar, after February's closing on the 28th.
    @Test func aStatementDueAfterTheNextClosingStaysOpen() {
        var card = CreditCard(name: "Card", dueDay: 27, debt: 0, closingDay: 31)
        card.payFrom = "Bank"
        let a = cardBook(card, charges: [spend(10_000, Self.day(2027, 1, 10)), spend(5_000, Self.day(2027, 2, 10))])
        let c = Finance.cycle(for: card, a, today: Self.day(2027, 2, 28))
        #expect(c.owedStatement == 10_000)
        #expect(Self.same(c.statementDue, Self.day(2027, 3, 1)))
        #expect(c.unbilled == 5_000)
        let offered = Finance.duePostings(a, through: Self.day(2027, 3, 1)).filter { $0.toAccount == "Card" }
        #expect(offered.count == 1)
        #expect(offered.first.map { Self.same($0.date, Self.day(2027, 3, 1)) } == true)
        #expect(offered.first?.amount == 10_000)
        // Once it has left, February's statement is the open one.
        let next = Finance.cycle(for: card, a, today: Self.day(2027, 3, 1))
        #expect(next.statementAmount == 5_000)
        #expect(Self.same(next.statementDue, Self.day(2027, 3, 29)))
    }

    /// The payment of January's statement on Mon 1 Mar falls after
    /// February's closing; it paid January, and February's statement stays
    /// owed until its own debit on Mon 29 Mar.
    @Test func aPushedDebitOnceBookedLeavesTheNextStatementOwed() {
        var card = CreditCard(name: "Card", dueDay: 27, debt: 0, closingDay: 31)
        card.payFrom = "Bank"
        var a = cardBook(card, charges: [spend(10_000, Self.day(2027, 1, 10)), spend(5_000, Self.day(2027, 2, 10))])
        let january = Finance.duePostings(a, through: Self.day(2027, 3, 1)).filter { $0.toAccount == "Card" }
        #expect(january.count == 1)
        a.transactions = (a.transactions ?? []) + january
        for d in [1, 2, 20] {
            let c = Finance.cycle(for: card, a, today: Self.day(2027, 3, d))
            #expect(c.statementAmount == 5_000)
            #expect(c.owedStatement == 5_000)
        }
        let february = Finance.duePostings(a, through: Self.day(2027, 3, 31)).filter { $0.toAccount == "Card" }
        #expect(february.count == 1)
        #expect(february.first?.amount == 5_000)
        #expect(february.first.map { Self.same($0.date, Self.day(2027, 3, 29)) } == true)
    }

    // MARK: a card added after the book started

    @Test func aTypedStatementIsOfferedOnceWhenTheCardCameLater() {
        var card = CreditCard(name: "Card", dueDay: 10, debt: 50_000, closingDay: 15)
        card.payFrom = "Bank"
        card.statementDate = Self.day(2027, 1, 15)
        let a = cardBook(card, charges: [])
        let offered = Finance.duePostings(a, through: Self.day(2027, 2, 20)).filter { $0.toAccount == "Card" }
        #expect(offered.count == 1)
        #expect(offered.first.map { Self.same($0.date, Self.day(2027, 2, 10)) } == true)
        #expect(offered.first?.amount == 50_000)
    }

    // MARK: plan days past the short months

    @Test func aPlanKeepsItsTypedDayAfterAShortStartMonth() {
        let apr = InstallmentSchedule(months: 6, firstAmount: 1, monthly: 1, startYear: 2027, startMonth: 4, payDay: 31)
        let plan = apr.plan(name: "Lens")!
        #expect(Self.same(plan.firstDate, Self.day(2027, 4, 30)))
        // Sat 31 Jul leaves Mon 2 Aug — not Fri 30 Jul.
        #expect(Self.same(plan.dueDate(at: 3), Self.day(2027, 8, 2)))
        #expect(plan.schedule.payDay == 31)
        let feb = InstallmentSchedule(months: 3, firstAmount: 1, monthly: 1, startYear: 2027, startMonth: 2, payDay: 30)
        #expect(Self.same(feb.plan(name: "Body")!.dueDate(at: 1), Self.day(2027, 3, 30)))
        // A plan stored before the day was kept goes on from its first debit.
        var old = plan
        old.payDay = nil
        #expect(Self.same(old.dueDate(at: 3), Self.day(2027, 7, 30)))
    }

    /// The Jul 31 debit of an Apr 30 plan for the 31st leaves Mon 2 Aug, and
    /// the forecast says it moved from the 31st — the typed day, not the 30th.
    @Test func aPlanDebitSaysItMovedFromTheTypedDay() {
        let apr = InstallmentSchedule(months: 6, firstAmount: 1_000, monthly: 1_000, startYear: 2027, startMonth: 4, payDay: 31)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        var plan = apr.plan(name: "Lens")!
        plan.payFrom = "Bank"
        a.installments = [plan]
        let aug = Finance.events(a, from: Self.day(2027, 7, 20), to: Self.day(2027, 8, 10)).first { $0.kind == .installment }
        #expect(aug.map { Self.same($0.date, Self.day(2027, 8, 2)) } == true)
        #expect(aug?.movedFrom.map { Self.same($0, Self.day(2027, 7, 31)) } == true)
    }

    /// An old book's early payment settles the plan before its schedule ends:
    /// nothing more is forecast or offered once it is paid off, and the last
    /// debit is only what was left.
    @Test func anEarlyPaymentEndsTheDebitsWhenThePlanIsPaid() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        a.ledgerStart = Self.day(2027, 1, 1)
        a.transactions = []
        var plan = Installment(name: "Phone", principal: 40_000, months: 4, firstAmount: 10_000, firstDate: Self.day(2027, 1, 12))
        plan.payFrom = "Bank"
        plan.extraPaid = 15_000
        a.installments = [plan]
        #expect(plan.debit(at: 0) == 10_000)
        #expect(plan.debit(at: 1) == 10_000)
        #expect(plan.debit(at: 2) == 5_000)
        #expect(plan.debit(at: 3) == 0)
        let forecast = Finance.events(a, from: Self.day(2027, 1, 1), to: Self.day(2027, 6, 1)).filter { $0.kind == .installment }
        #expect(forecast.map(\.amount) == [-10_000, -10_000, -5_000])
        let offered = Finance.duePostings(a, through: Self.day(2027, 4, 30), windowDays: 200).filter { $0.toAccount == "Phone" }
        #expect(offered.map(\.amount) == [10_000, 10_000, 5_000])
    }

    // MARK: a bill filed by the day it leaves

    /// Rent on Sat 23 Jan 2027 leaves Mon 25 Jan, payday: it is this pay
    /// period's bill, not the last one's.
    @Test func aBillMovedOntoPaydayIsInThePeriodItLeavesIn() {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 0)]
        a.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank"),
                       Recurring(name: "Rent", amount: 80_000, kind: "expense", category: "utility", day: 23, paidBy: "Bank")]
        let today = Self.day(2027, 1, 26)
        let rent = Finance.recurringDue(a, month: today, today: today).first { $0.recurring.name == "Rent" }
        #expect(rent.map { Self.same($0.paidOn, Self.day(2027, 1, 25)) } == true)
        #expect(rent.map { Finance.payPeriod(a, today: today).holds($0.paidOn) } == true)
    }

    // MARK: store edits

    func store(_ edit: (inout AppData) -> Void = { _ in }) -> Store {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000), Wallet(name: "Cash", balance: 50_000)]
        a.channels = [SalesChannel(name: "Mercari", rate: 10), SalesChannel(name: "Yahoo", rate: 8.8)]
        a.ledgerStart = Calendar.current.date(byAdding: .day, value: -60, to: Calendar.current.startOfDay(for: .now))
        a.postedThrough = Calendar.current.startOfDay(for: .now)
        a.transactions = []
        edit(&a)
        s.data = a
        return s
    }

    /// The wallet's other transactions stay when it goes; so does the
    /// purchase of a belonging it paid for, through a later edit.
    @Test func editingABelongingAfterItsWalletWentKeepsItsPurchase() {
        let s = store()
        let bought = Calendar.current.date(byAdding: .day, value: -5, to: .now)!
        let it = Item(name: "Lens", boughtOn: bought, buyPrice: 40_000, cardName: "Cash",
                      estimatedPrice: 50_000, plannedChannel: "")
        s.addItem(it)
        #expect(s.data.transactions?.contains { $0.itemID == it.id && $0.kind == .asset } == true)
        s.deleteWallet(s.data.wallets[1])
        var renamed = s.data.items[0]
        #expect(renamed.cardName.isEmpty)
        renamed.name = "Lens 50mm"
        s.update(renamed)
        let kept = s.data.transactions?.first { $0.itemID == it.id && $0.kind == .asset }
        #expect(kept?.account == "Cash")
        #expect(kept?.amount == -40_000)
        // Clearing a payment that was there still takes the purchase out.
        let t = Store(data: .empty)
        t.data = s.data
        var paid = Item(name: "Body", boughtOn: bought, buyPrice: 90_000, cardName: "Bank",
                        estimatedPrice: 100_000, plannedChannel: "")
        t.addItem(paid)
        paid.cardName = ""
        t.update(paid)
        #expect(t.data.transactions?.contains { $0.itemID == paid.id } == false)
    }

    /// "Mercari" and "mercari" are two lines on screen; changing one leaves
    /// the other's rows where they were.
    /// A card with no closing day renamed and given a figure in one save:
    /// today's charge is inside the figure typed, and still is once the
    /// charge carries the new name.
    @Test func renamingACardAndTypingItsFigureCountsTodayOnce() {
        let s = store { a in
            var card = CreditCard(name: "Card", dueDay: 10, debt: 20_000)
            card.statementDate = Calendar.current.date(byAdding: .day, value: -5, to: Calendar.current.startOfDay(for: .now))
            a.cards = [card]
            a.transactions = [self.spend(3_000, .now)]
        }
        var edited = s.data.cards[0]
        edited.name = "Visa"
        edited.debt = 50_000
        s.updateCard(edited, oldName: "Card")
        #expect(s.data.transactions?.first?.account == "Visa")
        let c = Finance.cycle(for: s.data.cards[0], s.data)
        #expect(c.owedStatement == 50_000)
    }

    @Test func twoSpellingsOfOneChannelAreTwoDecisions() {
        let s = store()
        let preview = s.parseImport("Item\tBuy\tSell on\nTripod\t¥9,000\tMercari\nLamp\t¥3,000\tmercari")
        #expect(preview.channels.count == 2)
        s.commitImport(preview, source: "Test", channelPlans: ["Mercari": .use("Yahoo")])
        #expect(s.data.items.first { $0.name == "Tripod" }?.plannedChannel == "Yahoo")
        #expect(s.data.items.first { $0.name == "Lamp" }?.plannedChannel == "Mercari")
    }

    @Test func aCardOrPlanNeedsANameThatIsNotBlank() {
        let s = store()
        s.addCard(CreditCard(name: "   ", dueDay: 27, debt: 0))
        #expect(s.data.cards.isEmpty)
        #expect(!s.addInstallment(Installment(name: " ", principal: 10_000, months: 2, firstAmount: 5_000, firstDate: .now)))
        s.addCard(CreditCard(name: " Visa ", dueDay: 27, debt: 0))
        #expect(s.data.cards.map(\.name) == ["Visa"])
        var c = s.data.cards[0]
        c.name = "  "
        s.updateCard(c, oldName: "Visa")
        #expect(s.data.cards.map(\.name) == ["Visa"])
    }

    // MARK: replacing one side of cards and their postings

    func posted(_ scheduleID: String) -> Transaction {
        Transaction(date: Self.day(2027, 1, 12), amount: 30_000, kind: .move, account: "Bank", toAccount: "SMBC card",
                    merchant: "SMBC card", scheduleID: scheduleID, source: .schedule)
    }

    @Test func replacingCardsAloneCarriesThePostedStatementsOver() {
        var book = AppData()
        book.cards = [CreditCard(id: "c1", name: "SMBC card", dueDay: 10, debt: 0)]
        book.transactions = [posted("c1")]
        var file = AppData()
        file.cards = [CreditCard(id: "c2", name: "SMBC card", dueDay: 10, debt: 0)]
        let out = BookTransfer.apply(file, to: book, groups: [.money], mode: .replace)
        #expect(out.cards.map(\.id) == ["c2"])
        #expect(out.transactions?.first?.scheduleID == "c2")
    }

    @Test func replacingTransactionsAloneLandsThemOnThisBooksCards() {
        var book = AppData()
        book.cards = [CreditCard(id: "c1", name: "SMBC card", dueDay: 10, debt: 0)]
        book.transactions = []
        var file = AppData()
        file.cards = [CreditCard(id: "c2", name: "SMBC card", dueDay: 10, debt: 0)]
        file.transactions = [posted("c2")]
        let out = BookTransfer.apply(file, to: book, groups: [.transactions], mode: .replace)
        #expect(out.cards.map(\.id) == ["c1"])
        #expect(out.transactions?.first?.scheduleID == "c1")
    }
}
