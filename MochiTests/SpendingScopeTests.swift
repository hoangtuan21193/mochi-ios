import Foundation
import Testing
@testable import Mochi

private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
    Calendar.book.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
}

/// Reports: spending split into the business's and the household's, and what
/// Profit steps through and ranks.
struct SpendingScopeTests {
    let today = day(2026, 12, 20)

    private func spend(_ amount: Int, _ d: Date, _ category: String, business: Bool? = nil) -> Transaction {
        Transaction(date: d, amount: -amount, kind: .spend, account: "SMBC", merchant: category, category: category, business: business)
    }

    private func thing(_ id: String, keep: Bool, paid: Int = 10_000) -> Item {
        var i = Item(name: id, boughtOn: day(2026, 12, 1), buyPrice: paid, cardName: "", estimatedPrice: 0, plannedChannel: "")
        i.id = id; i.keep = keep
        return i
    }

    private func sold(_ id: String, paid: Int, net: Int, points: Int = 0, on d: Date) -> Item {
        var i = thing(id, keep: false, paid: paid)
        i.pointsEarned = points
        i.sale = SaleRecord(price: net, channel: "Mercari", net: net, date: d)
        return i
    }

    private func book() -> AppData {
        var a = AppData()
        a.spendingCategories = SpendingCategory.defaults
        a.items = [thing("lens", keep: false), thing("chair", keep: true)]
        a.transactions = [
            spend(3_200, day(2026, 12, 3), "Packaging"),
            spend(5_000, day(2026, 12, 4), "Groceries"),
            spend(800, day(2026, 12, 5), "Other"),
            spend(700, day(2026, 12, 6), "Transport", business: true),
            Transaction(date: day(2026, 12, 7), amount: 200, kind: .refund, account: "SMBC", merchant: "Packaging", category: "Packaging"),
            Transaction(date: day(2026, 12, 8), amount: -10_000, kind: .asset, account: "SMBC", itemID: "lens"),
            Transaction(date: day(2026, 12, 8), amount: -4_000, kind: .asset, account: "SMBC", itemID: "chair"),
            spend(1_000, day(2026, 11, 5), "Packaging"),
            spend(9_000, day(2026, 11, 6), "Groceries"),
        ]
        return a
    }

    private func summary(_ scope: Finance.SpendingScope, by split: Finance.SpendingSplit = .categories) -> Finance.SpendingSummary {
        Finance.spendingSummary(book(), .month, containing: today, by: split, scope: scope, today: today)
    }

    @Test func eachSideCountsItsOwnAndTheUnmarkedMakeUpTheRest() {
        let b = summary(.business), p = summary(.personal), all = summary(.all)
        #expect(b.spent == 3_700 && p.spent == 5_000 && all.spent == 9_500)
        #expect(b.unsaid == .init(count: 1, amount: 800))
        #expect(p.unsaid == b.unsaid && all.unsaid == b.unsaid)
        #expect(b.spent + p.spent + all.unsaid.amount == all.spent)
    }

    @Test func theBusinessSideIsTheExpensesInTheNetProfit() {
        #expect(summary(.business).spent == Finance.businessResult(book(), for: .month(year: 2026, month: 12)).expenses)
    }

    @Test func sharesAndTheChangeAreOfTheSideOnScreen() {
        let b = summary(.business)
        #expect(b.shares.map(\.name) == ["Packaging", "Transport"])
        #expect(b.shares.map(\.percent) == [81, 19])
        // ¥1,000 of business in November 1–20, not the ¥9,000 of groceries.
        #expect(b.change == 2_700)
        #expect(summary(.personal, by: .shops).shares.map(\.name) == ["Groceries"])
        #expect(Finance.monthlySpending(Finance.scoped(book(), to: .business), months: 2, today: today).map(\.amount) == [1_000, 3_700])
    }

    @Test func aPurchaseGoesWithTheThingItBought() {
        #expect(summary(.business).belongingBuys == 10_000)
        #expect(summary(.personal).belongingBuys == 4_000)
        #expect(summary(.all).belongingBuys == 14_000)
    }

    @Test func markingTheLastOneLeavesNothingToSort() {
        var a = book()
        let december = Finance.spendingInterval(a, .month, containing: today)
        #expect(Finance.unsaidSpends(a, in: december).map(\.merchant) == ["Other"])
        a.transactions![2].business = false
        #expect(Finance.unsaid(a, in: december) == .init(count: 0, amount: 0))
        #expect(Finance.spendingSummary(a, .month, containing: today, by: .categories, scope: .personal, today: today).spent == 5_800)
    }

    @Test func tradesAreRankedOnMoneyWithThePointsBeside() {
        var a = AppData()
        a.items = [
            sold("Lens", paid: 100_000, net: 120_000, on: day(2026, 3, 10)),
            // Points would make this one a gain; the money lost says otherwise.
            sold("Body", paid: 200_000, net: 190_000, points: 30_000, on: day(2026, 3, 20)),
            sold("Even", paid: 5_000, net: 5_000, on: day(2026, 3, 21)),
            sold("Flash", paid: 10_000, net: 15_000, on: day(2026, 7, 2)),
        ]
        let march = Finance.bestAndWorstTrades(a, for: .month(year: 2026, month: 3))
        #expect(march.best.map(\.item.name) == ["Lens"])
        #expect(march.worst.map(\.item.name) == ["Body"])
        #expect(march.worst.first?.result == .init(cash: -10_000, points: 30_000))
        #expect(Finance.bestAndWorstTrades(a, for: .year(2026)).best.map(\.item.name) == ["Lens", "Flash"])
        #expect(Finance.bestAndWorstTrades(a, for: .year(2026), count: 1).best.map(\.item.name) == ["Lens"])
    }

    @Test func profitStepsBackToTheFirstThingInTheBookAndNoFurther() {
        let a = book()
        let december = Finance.spendingInterval(a, .month, containing: today)
        let november = Finance.previousReportInterval(a, .month, before: december)
        #expect(november == Finance.spendingInterval(a, .month, containing: day(2026, 11, 1)))
        #expect(Finance.previousReportInterval(a, .month, before: november!) == nil)
        #expect(Finance.previousReportInterval(AppData(), .month, before: december) == nil)
        #expect(Finance.reportPeriod(.month, containing: today) == .month(year: 2026, month: 12))
        #expect(Finance.reportPeriod(.year, containing: today) == .year(2026))
    }
}
