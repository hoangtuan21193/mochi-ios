import Foundation
import Testing
@testable import Mochi

/// The demo book shows the states the canvas draws.
struct SampleBookTests {
    /// Transactions › To review shows "To review · Transport?" for a tap whose
    /// category was guessed, and a bare "To review" for one with no guess:
    /// the sample book carries both.
    @Test func applePayTapsInToReviewCarryAGuessOrNot() {
        let a = AppData.sample
        let taps = (a.transactions ?? []).filter { $0.needsReview && $0.source == .applePay }
        #expect(taps.count == 3)
        let guessed = Dictionary(uniqueKeysWithValues: taps.map { ($0.merchant, $0.category) })
        #expect(guessed["Tokyo Metro"] == "Transport")
        #expect(guessed["Nishi Pharmacy"] == "Household")
        #expect(guessed["Hanamaru Udon"] == "")
        // Each waits for a reason: a tap the app knows all of is booked done.
        #expect(taps.allSatisfy { !Finance.tapIsSettled($0, asks: false) })
        // And one row with nothing missing, for "Looks right" (decision #48).
        let ready = (a.transactions ?? []).filter { Finance.canSettleAsIs($0, a) }
        #expect(ready.map(\.merchant) == ["Yoshinoya 渋谷店"])
    }

    /// A Mercari sale lands in the Mercari balance, so sell forms default there.
    @Test func theDemoSaleLandsInMercari() {
        let sale = (AppData.sample.transactions ?? []).first { $0.kind == .income && $0.itemID != nil }
        #expect(sale?.account == "Mercari")
    }

    /// The phone's plan is the phone: its price, linked to it, starting after
    /// it was bought.
    @Test func thePhonePlanAddsUpToThePhone() throws {
        let a = AppData.sample
        let plan = try #require(a.installments?.first { $0.name == "iPhone 16 Pro" })
        let phone = try #require(a.items.first { $0.id == plan.itemID })
        #expect(plan.principal == phone.buyPrice)
        #expect(plan.firstDate > phone.boughtOn)
    }

    /// The net worth line runs into today's figure rather than jumping to it.
    @Test func theLastReadingSitsNearTodaysNetWorth() throws {
        let a = AppData.sample
        let last = try #require(a.snapshots?.last)
        let now = Finance.netWorth(a, today: .now).total
        #expect(abs(now - last.netWorth) < 100_000)
    }

    /// The demo book is dated from the day it is loaded, so what it shows has
    /// to hold on any day: the 1st, a month's end, the short month.
    @Test(arguments: 0..<36) func theSellersBookHoldsOnAnyDay(step: Int) throws {
        let cal = Calendar.book
        let first = cal.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 9))!
        let now = cal.date(byAdding: .day, value: step * 11, to: first)!
        let a = AppData.sample(now: now)
        func result(monthsAgo back: Int) -> Finance.BusinessResult {
            let c = cal.dateComponents([.year, .month], from: cal.date(byAdding: .month, value: -back, to: now)!)
            return Finance.businessResult(a, for: .month(year: c.year!, month: c.month!))
        }
        #expect((0..<8).allSatisfy { result(monthsAgo: $0).sold > 0 })
        #expect(result(monthsAgo: 0).profit > 0)
        #expect(result(monthsAgo: 1).refunds == 3_000)
        #expect(result(monthsAgo: 3).tradeProfit < 0)
        #expect(a.items.contains { $0.pastSales?.count == 1 && !$0.isSold })
        let toDo = Finance.sellerToDo(a, today: now)
        #expect(toDo.unlisted == 3 && toDo.stale == 1 && toDo.toShip == 0 && toDo.toReview == 4)
        #expect(Finance.unsaidSpends(a, for: .all).count == 2)
        // No account ever paid out money it did not have.
        #expect(a.wallets.allSatisfy { Finance.balance(of: $0, a) >= 0 })
        // Nothing sold, bought or spent has not happened yet.
        #expect((a.transactions ?? []).allSatisfy { cal.startOfDay(for: $0.date) <= now })
    }

    /// Recurring's calendar labels payday with the book's symbol: "+¥452K".
    @Test func calendarIncomeLabelCarriesTheSymbol() {
        #expect("+" + Currency.jpy.shortWithSymbol(452_000) == "+¥452K")
    }
}
