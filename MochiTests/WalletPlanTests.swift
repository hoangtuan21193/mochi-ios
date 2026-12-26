import Foundation
import Testing
@testable import Mochi

/// The Wallet and Plan editors: what each form may offer, what it writes, and
/// the figures their lines are read from.
struct WalletPlanTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func store(_ edit: (inout AppData) -> Void = { _ in }) -> Store {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 100_000), Wallet(name: "Cash", balance: 10_000)]
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, closingDay: 25)]
        a.transactions = []
        edit(&a)
        s.data = a
        return s
    }

    // MARK: marketplace wallets

    @Test func aMarketplaceWithdrawsOnlyToAnotherWalletThatIsNotOneItself() {
        let s = store { a in
            a.wallets.append(Wallet(name: "Mercari", balance: 50_000, payoutTo: "SMBC", payoutFee: 200, payoutDays: 3))
        }
        let mercari = s.data.wallets[2]
        #expect(s.payoutTargets(for: nil) == ["SMBC", "Cash"])
        // Not to itself, and not to another balance waiting on a withdrawal.
        #expect(s.payoutTargets(for: mercari.id) == ["SMBC", "Cash"])
        #expect(s.payoutTargets(for: s.data.wallets[0].id) == ["Cash"])
    }

    @Test func theWalletFormWritesTheThreePayoutFieldsOrClearsThem() {
        var w = Wallet(name: "Mercari", balance: 50_000)
        PayoutFields.apply(to: &w, isMarketplace: true, payoutTo: "SMBC", fee: 200, days: 4,
                           targets: ["SMBC", "Cash"])
        #expect(w.isMarketplace && w.payoutTo == "SMBC" && w.payoutFee == 200 && w.payoutDays == 4)
        // One place to go is that place, picked or not.
        var one = Wallet(name: "Rakuma", balance: 1_000)
        PayoutFields.apply(to: &one, isMarketplace: true, payoutTo: "", fee: 0, days: nil, targets: ["SMBC"])
        #expect(one.payoutTo == "SMBC" && one.payoutDays == nil)
        // Switched off: plain cash again, every field cleared.
        PayoutFields.apply(to: &w, isMarketplace: false, payoutTo: "SMBC", fee: 200, days: 4, targets: ["SMBC"])
        #expect(!w.isMarketplace && w.payoutFee == nil && w.payoutDays == nil)
    }

    @Test func aMarketplaceAddedFromTheFormIsNotSpendableCash() {
        let s = store()
        var w = Wallet(name: "Mercari", balance: 50_000)
        PayoutFields.apply(to: &w, isMarketplace: true, payoutTo: "SMBC", fee: 200, days: 3, targets: s.payoutTargets(for: nil))
        #expect(s.addWallet(w))
        #expect(s.data.wallets.last?.isMarketplace == true)
        // In what is held, not in what pays a bill on its own.
        #expect(s.cash == 160_000)
        #expect(Finance.spendableCash(s.data) == 110_000)
    }

    // MARK: point wallets

    @Test func pointsUsableAnywhereCountInNetWorthAtTheirTypedWorth() {
        let s = store()
        s.addPointWallet(PointWallet(name: "PayPay points", points: 8_000, spendAnywhere: true,
                                     yenPerPoint: PointReachFields.stored(0, anywhere: true)))
        s.addPointWallet(PointWallet(name: "MapCamera", points: 5_000,
                                     yenPerPoint: PointReachFields.stored(2, anywhere: false)))
        #expect(s.data.pointWallets.map(\.yenPerPoint) == [nil, nil])
        #expect(s.spendablePoints == 8_000)
        #expect(PointReachFields.stored(0.5, anywhere: true) == 0.5)
        #expect(PointReachFields.stored(1, anywhere: true) == nil)
    }

    // MARK: recurring

    @Test func incomeLandsOnlyInAWallet() {
        let s = store()
        #expect(s.payers(income: true) == ["SMBC", "Cash"])
        #expect(s.payers(income: false) == ["SMBC", "Cash", "Rakuten Card"])
    }

    @Test func anItemWaitingToBeConfirmedIsNotAlsoCountedAsLeft() {
        var d = AppData.empty
        d.ledgerStart = Self.day(2026, 9, 1)
        d.transactions = []
        d.recurring = [
            Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "SMBC"),
            Recurring(name: "Rent", amount: 85_000, kind: "expense", category: "rent", day: 5, paidBy: "SMBC"),
        ]
        let today = Self.day(2026, 9, 10)
        let due = Finance.recurringDue(d, month: today, today: today)
        #expect(due.first { $0.recurring.name == "Rent" }?.toConfirm == true)
        let t = Finance.recurringTotals(due)
        // Rent waits under To confirm, still to pay; only the salary is left.
        #expect(t.leftCount == 1)
        #expect(t.stillToPay == 85_000)
        // The tile says how much of it is the waiting rent.
        #expect(t.stillToPayWaiting == 85_000)
        // The Upcoming heading adds up its own rows: the salary, no rent.
        #expect(t.upcomingOut == 0)
        #expect(t.upcomingIn == 300_000)
    }

    /// Last month's rent still waiting under To confirm does not hide this
    /// month's, whose day is still ahead.
    @Test func anOlderOccurrenceWaitingLeavesThisMonthsRowUpcoming() {
        var d = AppData.empty
        d.ledgerStart = Self.day(2026, 10, 1)
        d.transactions = []
        d.recurring = [Recurring(name: "Rent", amount: 85_000, kind: "expense", category: "rent", day: 27, paidBy: "SMBC")]
        let today = Self.day(2026, 12, 24)
        #expect(Finance.duePostings(d, through: today).contains { $0.scheduleID == d.recurring![0].id })
        let due = Finance.recurringDue(d, month: today, today: today)
        #expect(due.count == 1)
        #expect(due[0].toConfirm == false && due[0].done == false)
        let t = Finance.recurringTotals(due)
        #expect(t.leftCount == 1)
        #expect(t.upcomingOut == 85_000)
    }

    /// A salary moved to the Friday before waits under To confirm from that
    /// Friday, while its own day is still ahead — by date, not by id.
    @Test func aSalaryMovedEarlierWaitsFromItsBusinessDay() {
        var d = AppData.empty
        d.ledgerStart = Self.day(2026, 9, 1)
        d.transactions = []
        // 25 Oct 2026 is a Sunday: the salary lands Friday the 23rd.
        d.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "SMBC")]
        let today = Self.day(2026, 10, 24)
        let due = Finance.recurringDue(d, month: today, today: today)
        #expect(due[0].toConfirm == true)
        #expect(Finance.recurringTotals(due).leftCount == 0)
    }

    /// The tiles' subtitles count what the month holds, by kind, instead of
    /// naming "rent, power, insurance" whatever the book has.
    @Test func recurringTotalsCountEachKind() {
        var d = AppData.empty
        d.ledgerStart = Self.day(2026, 9, 1)
        d.transactions = []
        d.recurring = [
            Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "SMBC"),
            Recurring(name: "Rent", amount: 85_000, kind: "expense", category: "rent", day: 5, paidBy: "SMBC"),
            Recurring(name: "Power", amount: 6_000, kind: "expense", category: "utilities", day: 12, paidBy: "SMBC"),
            Recurring(name: "Netflix", amount: 1_590, kind: "expense", category: "subscription", day: 20, paidBy: "SMBC"),
        ]
        let today = Self.day(2026, 9, 10)
        let t = Finance.recurringTotals(Finance.recurringDue(d, month: today, today: today))
        #expect(t.incomeCount == 1)
        #expect(t.billCount == 2)
        #expect(t.subscriptionCount == 1)
    }

    // MARK: forms

    @Test func cardFieldsSayWhatIsWrongInsteadOfClampingIt() {
        #expect(CardSheetView.fieldProblem(due: 27, closing: nil, last4: "") == nil)
        #expect(CardSheetView.fieldProblem(due: 27, closing: 15, last4: "1234") == nil)
        #expect(CardSheetView.fieldProblem(due: 0, closing: 15, last4: "") != nil)
        #expect(CardSheetView.fieldProblem(due: nil, closing: nil, last4: "") != nil)
        // A closing day of 32 used to become "no closing day" without a word.
        #expect(CardSheetView.fieldProblem(due: 27, closing: 32, last4: "") != nil)
        #expect(CardSheetView.fieldProblem(due: 27, closing: 15, last4: "123") != nil)
        #expect(dayOfMonth("31") == 31 && dayOfMonth("32") == nil && dayOfMonth("") == nil && dayOfMonth("0") == nil)
    }

    @Test func daysAreWrittenAsTheLanguageWritesOrdinals() {
        guard Locale.current.language.languageCode == .english else { return }
        #expect([1, 2, 3, 22, 31].map(ordinal) == ["1st", "2nd", "3rd", "22nd", "31st"])
    }

    // MARK: deletes

    @Test func aDeleteSaysHowManyThingsLoseTheCategory() {
        let s = store { a in
            a.transactions = [Transaction(date: .now, amount: -500, kind: .spend, account: "Cash", merchant: "Shop", category: "Fun"),
                              Transaction(date: .now, amount: -700, kind: .spend, account: "Cash", merchant: "Bar", category: "Fun"),
                              Transaction(date: .now, amount: -900, kind: .spend, account: "Cash", merchant: "Mart", category: "Groceries")]
            a.items = [Item(name: "Z8", categoryName: "Camera", boughtOn: .now, buyPrice: 100_000, cardName: "",
                            estimatedPrice: 120_000, plannedChannel: "")]
        }
        #expect(s.transactionsUsing(spendingCategory: "Fun") == 2)
        #expect(s.itemsUsing(category: "Camera") == 1)
        #expect(s.itemsUsing(category: "Lens") == 0)
    }
}
