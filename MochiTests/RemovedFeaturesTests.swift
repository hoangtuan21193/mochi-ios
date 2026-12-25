import Foundation
import Testing
@testable import Mochi

/// Budgets, goals, investments and money lent left the app
/// (docs/design/seller-pivot.md). A book that has them opens, keeps every one
/// of them in its file, and no figure reads them.
struct RemovedFeaturesTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    let today = Self.day(2026, 12, 14)

    func plain() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 500_000), Wallet(name: "Mercari", balance: 42_000, payoutTo: "Bank")]
        a.cards = [CreditCard(name: "Card", dueDay: 10, debt: 300_000, closingDay: 15, payFrom: "Bank")]
        a.recurring = [Recurring(name: "Salary", amount: 300_000, kind: "income", category: "salary", day: 25, paidBy: "Bank")]
        a.ledgerStart = Self.day(2026, 11, 1)
        a.transactions = []
        a.safetyBuffer = 50_000
        return a
    }

    func old() -> AppData {
        var a = plain()
        a.loans = [Loan(person: "Ken", direction: 1, amount: 90_000, currency: "JPY",
                        history: [LoanEvent(date: Self.day(2026, 11, 2), title: "Lent", amount: "¥90,000", value: 90_000)],
                        expectedOn: Self.day(2026, 12, 20)),
                   Loan(person: "Mai", direction: -1, amount: 70_000, currency: "JPY", expectedOn: Self.day(2026, 12, 21))]
        a.investments = [Investment(name: "NISA", kind: "tsumitate", value: 820_000, monthly: 30_000, monthlyDay: 7, paidBy: "Bank"),
                         Investment(name: "Fund", value: 100_000, monthly: 20_000, monthlyDay: 17, paidBy: "Card"),
                         Investment(name: "Gold bar", kind: "gold", value: 400_000)]
        a.goals = [Goal(name: "Trip", target: 120_000, due: Self.day(2027, 3, 1))]
        a.budgets = [BudgetLine(category: "Groceries", limit: 40_000)]
        a.holdingSources = ["gold", "lent"]
        a.lookUpPrices = true
        return a
    }

    @Test func noFigureReadsThem() {
        let a = old(), b = plain()
        let end = Self.day(2027, 3, 31)
        func events(_ d: AppData) -> [String] {
            Finance.events(d, from: today, to: end).map { "\($0.id) \($0.amount)" }
        }
        #expect(events(a) == events(b))
        #expect(Finance.duePostings(a, through: today).map(\.merchant) == Finance.duePostings(b, through: today).map(\.merchant))
        #expect(Finance.holdings(a) == Finance.holdings(b))
        #expect(Finance.leftAfterCards(a, today: today) == Finance.leftAfterCards(b, today: today))
        #expect(Finance.safeToSpend(a, horizon: .days(30), today: today).total == Finance.safeToSpend(b, horizon: .days(30), today: today).total)
        #expect(Finance.snapshot(a, today: today).netWorth == Finance.snapshot(b, today: today).netWorth)
        #expect(Finance.cycle(for: a.cards[0], a, today: today).projectedNext == Finance.cycle(for: b.cards[0], b, today: today).projectedNext)
    }

    @Test func theFileKeepsThem() throws {
        let a = old()
        let back = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(a))
        #expect(back.loans == a.loans)
        #expect(back.investments == a.investments)
        #expect(back.goals == a.goals)
        #expect(back.budgets == a.budgets)
        #expect(back.holdingSources == a.holdingSources && back.lookUpPrices == true)
    }

    @Test func anInvestmentWrittenBeforeGoldAndCoinsStillOpens() throws {
        let old = #"{"id":"i1","name":"NISA","kind":"tsumitate","contributed":700000,"value":820000}"#
        let i = try JSONDecoder().decode(Investment.self, from: Data(old.utf8))
        #expect(i.value == 820_000 && i.quantity == nil && i.coinID == nil && i.pricedAt == nil)
    }

    @Test func whoOwesMeIsNoLongerOffered() {
        #expect(!WhoOwesMeIntent.isDiscoverable)
    }
}
