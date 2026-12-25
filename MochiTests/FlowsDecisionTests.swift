import Foundation
import Testing
@testable import Mochi

/// The flow decisions of 2026-12-24 (#48–#50): a guess in To review can be
/// taken as it stands, a bill is split with people the book already knows
/// under the spelling it has for them, and any receipt can become a
/// belonging whatever Notifications says.
struct FlowsDecisionTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 500_000)]
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, closingDay: 15)]
        a.ledgerStart = Self.day(2026, 1, 1)
        a.transactions = []
        return a
    }

    func store(_ a: AppData) -> Store {
        let s = Store(data: .empty)
        s.data = a
        return s
    }

    func tap(_ amount: Int, account: String, category: String) -> Transaction {
        var t = Transaction(date: Self.day(2026, 12, 20), amount: amount, kind: .spend, account: account, merchant: "JR East")
        t.category = category
        t.needsReview = true
        return t
    }

    // MARK: #48 Looks right

    @Test func onlyARowWithNothingMissingCanBeTakenAsItStands() {
        let a = book()
        #expect(Finance.canSettleAsIs(tap(-1_200, account: "Rakuten Card", category: "Transport"), a))
        #expect(!Finance.canSettleAsIs(tap(0, account: "Rakuten Card", category: "Transport"), a), "no amount yet: ¥0 would book")
        #expect(!Finance.canSettleAsIs(tap(-1_200, account: "", category: "Transport"), a), "no account")
        #expect(!Finance.canSettleAsIs(tap(-1_200, account: "Old card", category: "Transport"), a), "an account the book does not have")
        #expect(!Finance.canSettleAsIs(tap(-1_200, account: "SMBC", category: ""), a), "nothing guessed")
        var done = tap(-1_200, account: "SMBC", category: "Transport")
        done.needsReview = false
        #expect(!Finance.canSettleAsIs(done, a), "already out of To review")
    }

    @Test func looksRightKeepsTheGuessAndTakesTheRowOutOfToReview() {
        var a = book()
        let t = tap(-1_200, account: "Rakuten Card", category: "Transport")
        let gap = tap(0, account: "Rakuten Card", category: "Transport")
        a.transactions = [t, gap]
        let s = store(a)
        s.settleAsIs(t)
        s.settleAsIs(gap)
        let after = s.transactions.first { $0.id == t.id }!
        #expect(!after.needsReview)
        #expect(after.category == "Transport" && after.amount == -1_200 && after.account == "Rakuten Card")
        #expect(s.transactions.first { $0.id == gap.id }!.needsReview, "a row with a gap has to be opened")
    }

    // MARK: #50 This is a belonging

    @Test func everyLineReadIsOfferedWhateverTheLargeSpendSwitchSays() {
        let s = store(book())
        var p = s.notificationPrefs
        p.largeSpend = false
        s.setNotificationPrefs(p)
        var draft = ReceiptDraft()
        draft.merchant = "Yodobashi"
        draft.total = 12_800
        draft.lines = [.init(name: "SD card 128GB", price: 4_800), .init(name: "Bag", price: 8_000), .init(name: "Point", price: 0)]
        let g = s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil)
        #expect(g.belongingLine == nil, "nothing offered ready-made with the switch off")
        #expect(g.lines.map(\.name) == ["SD card 128GB", "Bag"], "but every priced line can still be picked")
    }
}
