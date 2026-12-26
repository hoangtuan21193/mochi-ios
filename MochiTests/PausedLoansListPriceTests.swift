import Foundation
import Testing
@testable import Mochi

/// Figures the views used to work out themselves: paused Every month lines,
/// the sell plan's list price, the Credit cards heading — and the small
/// parsers beside them.
struct PausedLoansListPriceTests {
    let today = AccountForecastTests.day(2026, 10, 1)

    // MARK: Paused lines

    @Test func pausedLinesAreListedByNameAndNoMonthListsThem() {
        var a = AppData()
        var gym = Recurring(name: "Gym", amount: 8_000, kind: "expense", category: "subscription", day: 5, paidBy: "")
        gym.active = false
        var bonus = Recurring(name: "Allowance", amount: 20_000, kind: "income", category: "salary", day: 10, paidBy: "")
        bonus.active = false
        let rent = Recurring(name: "Rent", amount: 98_000, kind: "expense", category: "rent", day: 27, paidBy: "")
        a.recurring = [gym, rent, bonus]
        #expect(Finance.pausedRecurring(a).map(\.name) == ["Allowance", "Gym"])
        #expect(Finance.recurringDue(a, month: today, today: today).map(\.recurring.name) == ["Rent"])
        #expect(Finance.subscriptions(a).isEmpty)
    }

    // MARK: List price

    @Test func aCashChannelsListPriceEarnsBackItsCutAndPostage() {
        let mercari = SalesChannel(name: "Mercari", rate: 10)
        let price = Finance.listPrice(buyPrice: 10_000, shipping: 700, targetProfit: 1_000, channel: mercari)
        #expect(price == 13_000)
        // Listing at it makes the target once the cut and postage are out.
        #expect(Int(Double(13_000) * 0.9) - 700 - 10_000 == 1_000)
    }

    @Test func aFlatFeeIsEarnedBackTooAndThePriceRoundsUp() {
        let ebay = SalesChannel(name: "eBay", rate: 13, fixedFee: 50)
        let price = Finance.listPrice(buyPrice: 10_000, shipping: 700, targetProfit: 1_000, channel: ebay)!
        // (11,700 + 50) / 0.87 = 13,505.7…
        #expect(price == 13_506)
        #expect(Int(Double(price) * 0.87) - 50 - 700 - 10_000 >= 1_000)
    }

    @Test func aChannelTakingTheWholePriceHasNoListPrice() {
        #expect(Finance.listPrice(buyPrice: 10_000, shipping: 700, targetProfit: 0,
                                  channel: SalesChannel(name: "All", rate: 100)) == nil)
        #expect(Finance.listPrice(buyPrice: 10_000, shipping: 700, targetProfit: 0,
                                  channel: SalesChannel(name: "More", rate: 120)) == nil)
    }

    @Test func aPointChannelUsesTheItemsOwnRateWhenItHasOne() {
        let map = SalesChannel(name: "MapCamera", rate: 10, isPoints: true)
        #expect(Finance.listPrice(buyPrice: 10_000, shipping: 700, targetProfit: 1_000, channel: map) == 10_637)
        // 11,700 / 1.05 = 11,142.8…
        #expect(Finance.listPrice(buyPrice: 10_000, shipping: 700, targetProfit: 1_000, channel: map, pointRate: 5) == 11_143)
    }

    @Test func aCashFeeHasToBeUnder100Percent() {
        #expect(Finance.isValidChannelRate(10, isPoints: false))
        #expect(!Finance.isValidChannelRate(100, isPoints: false))
        #expect(!Finance.isValidChannelRate(-1, isPoints: false))
        #expect(Finance.isValidChannelRate(150, isPoints: true))
    }

    // MARK: Rates as typed

    @Test func aRateTypedWithADecimalCommaIsRead() {
        #expect(Finance.parseRate("0,0067") == 0.0067)
        #expect(Finance.parseRate(" 0.0067 ") == 0.0067)
        #expect(Finance.parseRate("") == nil)
        // A Japanese keyboard types full-width digits.
        #expect(Finance.parseRate("１０") == 10)
        #expect(Finance.parseRate("０．５") == 0.5)
        #expect(Finance.parseRate("abc") == nil)
    }

    // MARK: Cards

    @Test func theCardsHeadingAddsUpEveryCardsLine() {
        let book = AccountForecastTests().book()
        let lines = Finance.cardLines(book, today: today)
        let t = Finance.cardTotals(book, today: today)
        #expect(t.statement == lines.reduce(0) { $0 + $1.statement })
        #expect(t.unbilled == lines.reduce(0) { $0 + $1.unbilled })
        #expect(t.statement > 0)
    }

    // MARK: Reminders

    func move(deadline: Date, lastBusinessDay: Date? = nil) -> Finance.TransferSuggestion {
        Finance.TransferSuggestion(from: "SMBC", to: "MUFG", amount: 66_000, deadline: deadline,
                                   debitDate: deadline.addingTimeInterval(86_400 * 3), debitLabel: "JCB Card W",
                                   debitAmount: 96_200, balanceNow: 31_000, shortBy: 65_200,
                                   lastBusinessDay: lastBusinessDay)
    }

    @Test func aMoveReminderIsOfferedOnlyWhileNineOnItsLastDayIsAhead() {
        let deadline = AccountForecastTests.day(2026, 10, 9)
        let nine = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: deadline)!
        #expect(Notifier.reminderTime(for: move(deadline: deadline), now: today) == nine)
        // The same day after nine: nothing would ever come.
        #expect(Notifier.reminderTime(for: move(deadline: deadline), now: nine.addingTimeInterval(60)) == nil)
        // A late move (its last business day has gone) is made today, not reminded.
        let late = move(deadline: deadline, lastBusinessDay: AccountForecastTests.day(2026, 10, 8))
        #expect(Notifier.reminderTime(for: late, now: today) == nil)
    }
}
