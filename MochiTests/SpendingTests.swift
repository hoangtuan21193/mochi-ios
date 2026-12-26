import Foundation
import Testing
@testable import Mochi

/// Transactions › Spending: the period, its four figures, the split by
/// place, and the income followed to where it went.
struct SpendingTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    let today = day(2026, 10, 10)

    func spend(_ amount: Int, _ d: Date, category: String = "Groceries", place: String? = nil) -> Transaction {
        var t = Transaction(date: d, amount: -amount, kind: .spend, account: "Bank", merchant: "Shop", category: category)
        t.placeName = place
        return t
    }

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000)]
        a.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank")]
        a.transactions = [
            Transaction(date: Self.day(2026, 9, 25), amount: 300_000, kind: .income, account: "Bank", merchant: "Salary"),
            spend(85_000, Self.day(2026, 9, 27), category: "Housing", place: "Home"),
            spend(28_000, Self.day(2026, 10, 2), place: "Sunmart"),
            spend(12_000, Self.day(2026, 10, 3), category: "Eating out", place: "Sunmart"),
            spend(9_000, Self.day(2026, 10, 4), category: "Transport"),
            spend(6_000, Self.day(2026, 10, 5), category: "Fun"),
            spend(20_000, Self.day(2026, 9, 10)),
        ]
        return a
    }

    /// A refund alone in a category, shop or place nets below zero: it is
    /// no share of the ring.
    @Test func aRefundAloneIsNoNegativeShare() {
        var a = book()
        var refund = Transaction(date: Self.day(2026, 10, 6), amount: 4_000, kind: .refund, account: "Bank",
                                 merchant: "Returns desk", category: "Clothes")
        refund.placeName = "Mall"
        a.transactions?.append(refund)
        let month = DateInterval(start: Self.day(2026, 10, 1), end: Self.day(2026, 11, 1))
        #expect(Finance.spendingByCategory(a, in: month).allSatisfy { $0.amount > 0 })
        #expect(!Finance.spendingByCategory(a, in: month).contains { $0.name == "Clothes" })
        #expect(!Finance.spendingByMerchant(a, in: month).contains { $0.name == "Returns desk" })
        #expect(!Finance.spendingByPlace(a, in: month).contains { $0.name == "Mall" })
    }

    /// A shop's colour follows its name, not the order a dictionary
    /// happened to come out in.
    @Test func aShopKeepsItsColour() {
        var a = AppData()
        a.transactions = ["Lawson", "Aeon", "FamilyMart"].map {
            Transaction(date: Self.day(2026, 10, 2), amount: -1_000, kind: .spend, account: "Bank", merchant: $0, category: "Other")
        }
        let month = DateInterval(start: Self.day(2026, 10, 1), end: Self.day(2026, 11, 1))
        let colours = Dictionary(uniqueKeysWithValues: Finance.spendingByMerchant(a, in: month).map { ($0.name, $0.colorIndex) })
        #expect(colours == ["Aeon": 0, "FamilyMart": 1, "Lawson": 2])
    }

    @Test func aPayPeriodRunsPaydayToPaydayAndStepsBackOne() {
        let a = book()
        let i = Finance.spendingInterval(a, .payPeriod, containing: today)
        #expect(Calendar.current.component(.day, from: i.start) == 25)
        #expect(Calendar.current.component(.month, from: i.start) == 9)
        let before = Finance.previousSpendingInterval(a, .payPeriod, before: i)
        #expect(Calendar.current.component(.month, from: before.start) == 8)
        #expect(Finance.nextSpendingInterval(a, .payPeriod, after: i, today: today) == nil)
    }

    /// D8: a day between the landing day and the payslip's is already the
    /// new pay period — 25 July 2026 is a Saturday, paid Friday the 24th.
    @Test func aPayPeriodStartsTheDayTheSalaryLands() {
        var a = book()
        a.transactions = [spend(5_000, Self.day(2026, 7, 24)), spend(3_000, Self.day(2026, 7, 23))]
        let cal = Calendar.current
        let i = Finance.spendingInterval(a, .payPeriod, containing: Self.day(2026, 7, 24))
        #expect(i.start == cal.startOfDay(for: Self.day(2026, 7, 24)))
        #expect(i.end == cal.startOfDay(for: Self.day(2026, 8, 25)))
        #expect(Finance.spending(a, in: i) == 5_000)
        let before = Finance.previousSpendingInterval(a, .payPeriod, before: i)
        #expect(before.start == cal.startOfDay(for: Self.day(2026, 6, 25)))
        #expect(before.end == i.start)
        #expect(Finance.spending(a, in: before) == 3_000)
        let after = Finance.nextSpendingInterval(a, .payPeriod, after: before, today: today)
        #expect(after == i)
    }

    @Test func theFourFiguresOfAMonthSoFar() {
        let s = Finance.spendingSummary(book(), .month, containing: today, by: .categories, today: today)
        #expect(s.spent == 55_000)
        // October 1–10 against September 1–10, not the whole of September
        // (¥105,000, most of it after the 10th): ¥20,000 then, ¥35,000 more now.
        #expect(s.comparedInterval.start == s.previousInterval.start)
        #expect(s.comparedInterval.end == Calendar.book.date(byAdding: .day, value: 10, to: s.previousInterval.start))
        #expect(s.change == 35_000)
        #expect(s.days == 10)
        #expect(s.perDay == 5_500)
        #expect(s.largest?.name == "Groceries")
        // 28,000 of 55,000 is 50.9%: rounded, not cut.
        #expect(s.largest?.percent == 51)
    }

    @Test func nothingBeforeMeansNoChange() {
        let s = Finance.spendingSummary(book(), .month, containing: Self.day(2026, 9, 1), by: .categories, today: today)
        #expect(s.change == nil)
        #expect(s.days == 30)
    }

    /// A period that has ended is set against the whole period before.
    @Test func anEndedPeriodIsComparedWithTheWholeOneBefore() {
        let s = Finance.spendingSummary(book(), .month, containing: Self.day(2026, 9, 15), by: .categories,
                                        today: Self.day(2026, 10, 10))
        #expect(s.comparedInterval == s.previousInterval)
    }

    @Test func placesGatherByTheNameKept() {
        let s = Finance.spendingSummary(book(), .month, containing: today, by: .places, today: today)
        #expect(s.shares.map(\.name) == ["Sunmart", "No place kept"])
        #expect(s.shares.first?.amount == 40_000)
    }

    @Test func theIncomeIsFollowedToWhatWasLeft() {
        let a = book()
        let s = Finance.spendingSummary(a, .payPeriod, containing: today, by: .categories, today: today)
        let f = Finance.incomeFlow(a, in: s.interval, shares: s.shares)
        #expect(f.income == 300_000)
        #expect(f.top.map(\.name) == ["Housing", "Groceries", "Eating out"])
        #expect(f.rest?.amount == 15_000)
        #expect(f.restCount == 2)
        #expect(f.leftOver == 300_000 - 140_000)
        #expect(f.fromSavings == 0)
    }

    @Test func spendingMoreThanCameInComesFromWhatYouHad() {
        let a = book()
        let s = Finance.spendingSummary(a, .month, containing: today, by: .categories, today: today)
        let f = Finance.incomeFlow(a, in: s.interval, shares: s.shares)
        #expect(f.income == 0)
        #expect(f.leftOver == 0)
        #expect(f.fromSavings == 55_000)
    }

    /// A buyer's refund is a negative income. A month that gave back more than
    /// it took handed the flow a negative income, and drawing it stopped the app.
    @Test func aMonthOfRefundsHasNoIncomeToFollow() {
        var a = book()
        a.transactions = (a.transactions ?? []) + [
            Transaction(date: Self.day(2026, 10, 3), amount: 4_000, kind: .income, account: "Bank", merchant: "Sale"),
            Transaction(date: Self.day(2026, 10, 5), amount: -9_000, kind: .income, account: "Bank", merchant: "Refund"),
        ]
        let s = Finance.spendingSummary(a, .month, containing: today, by: .categories, today: today)
        let f = Finance.incomeFlow(a, in: s.interval, shares: s.shares)
        #expect(f.income == 0)
        #expect(f.refunded)
        #expect(f.leftOver == 0)
        // What was spent, not that and the refund too.
        #expect(f.fromSavings == s.shares.reduce(0) { $0 + $1.amount })
    }

    /// A ring draws the largest shares and the others as one, so it adds up to
    /// the total written in it.
    @Test func theSharesNotNamedAreDrawnAsOne() {
        let shares = (1...11).map { Finance.Share(name: "S\($0)", amount: 1_200 - $0 * 100, count: 1, colorIndex: $0 % 7, percent: 5) }
        let f = Finance.folded(shares, showing: 8)
        #expect(f.top.count == 8)
        #expect(f.restCount == 3)
        #expect(f.rest?.percent == 15)
        #expect(f.top.reduce(0) { $0 + $1.amount } + (f.rest?.amount ?? 0) == shares.reduce(0) { $0 + $1.amount })
        #expect(Finance.folded(Array(shares.prefix(8)), showing: 8).rest == nil)
        // One left over is named, not "1 more".
        #expect(Finance.folded(Array(shares.prefix(9)), showing: 8).top.count == 9)
    }

    @Test func aColumnFigureIsShort() {
        #expect(Currency.jpy.short(85_000) == "85k")
        #expect(Currency.jpy.short(168_420) == "168k")
        #expect(Currency.jpy.short(1_250_000) == "1.3m" || Currency.jpy.short(1_250_000) == "1.2m")
        #expect(Currency.jpy.short(800) == "800")
    }
}
