import Foundation
import Testing
@testable import Mochi

/// Net worth's rows, the Siri and card-email intents, the assistant's
/// keyword fallback and the large-spend switch.
struct HomeNetWorthAppTests {
    static let today = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!
    static func daysAgo(_ n: Int) -> Date { today.addingTimeInterval(Double(-n) * 86_400) }

    func book() -> AppData {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 500_000), Wallet(name: "PayPay", balance: 20_000)]
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, closingDay: 15)]
        a.channels = [SalesChannel(name: "Mercari", rate: 10), SalesChannel(name: "MapCamera", rate: 5, isPoints: true)]
        a.ledgerStart = Self.daysAgo(90)
        a.postedThrough = Self.today
        a.transactions = []
        return a
    }

    func store(_ a: AppData) -> Store {
        let s = Store(data: .empty)
        s.data = a
        return s
    }

    // MARK: Net worth's rows

    @Test func shopPointsAreTheOnesLeftOutOfNetWorthWithWhatTheBookMoved() {
        var a = book()
        a.pointWallets = [PointWallet(name: "PayPay points", points: 4_000, spendAnywhere: true),
                          PointWallet(name: "MapCamera", points: 18_400)]
        a.transactions = [Transaction(date: Self.daysAgo(2), amount: -400, kind: .spend, account: "MapCamera", merchant: "MapCamera")]
        #expect(Finance.shopPoints(a) == 18_000)
        #expect(Finance.spendablePointsValue(a) == 4_000)
        // Every point wallet, minus the ones net worth counts.
        #expect(Finance.shopPoints(a) + 4_000 == Finance.pointsHeld(a))
        #expect(Finance.netWorth(a).points == 4_000)
    }

    @Test func theBelongingsCountIsTheThingsItsFigureAddsUp() {
        var a = book()
        a.items = [Item(name: "Lens", boughtOn: Self.daysAgo(30), buyPrice: 100_000, cardName: "",
                        estimatedPrice: 120_000, plannedChannel: "Mercari"),
                   Item(name: "Body", boughtOn: Self.daysAgo(30), buyPrice: 200_000, cardName: "",
                        estimatedPrice: 150_000, plannedChannel: "MapCamera"),
                   Item(name: "Chair", boughtOn: Self.daysAgo(30), buyPrice: 30_000, cardName: "",
                        estimatedPrice: 20_000, plannedChannel: "Mercari")]
        a.items[2].keep = true
        #expect(Finance.unsold(a).count == 3)
        #expect(Finance.stockForCash(a).map(\.name) == ["Lens"])
        #expect(Finance.liquidation(a) == Finance.stockForCash(a).reduce(0) { $0 + Finance.netProceeds($1, channelName: $1.plannedChannel, a) })
    }

    @Test func theAxisCarriesTheBooksOwnSymbolAfterTheSign() {
        #expect(Currency.jpy.shortWithSymbol(85_000) == "¥85K")
        #expect(Currency.jpy.shortWithSymbol(-50_000) == "−¥50K")
        #expect(Currency.usd.shortWithSymbol(1_200_000) == "$1.2M")
        #expect(Currency.vnd.shortWithSymbol(5_000_000) == "5M ₫")
    }

    // MARK: Add a spend from Siri

    @Test func aSpokenSpendIsNotHandedTheFirstWallet() {
        let s = store(book())
        let t = s.addSpokenSpend(amount: 1_200, merchant: "New shop", on: Self.today)
        #expect(t.account.isEmpty)
        #expect(t.needsReview)
        #expect(s.data.transactions?.count == 1)
    }

    @Test func aSpokenSpendTakesTheShopsLastAccountAndCategory() {
        var a = book()
        a.transactions = [Transaction(date: Self.daysAgo(5), amount: -800, kind: .spend, account: "PayPay",
                                      merchant: "Doutor 新宿", category: "Eating out")]
        let s = store(a)
        let t = s.addSpokenSpend(amount: 600, merchant: "DOUTOR 新宿", on: Self.today)
        #expect(t.account == "PayPay")
        #expect(t.category == "Eating out")
        #expect(!t.needsReview)
        #expect(t.amount == -600)
    }

    @Test func aRulesAccountReachesASpokenSpend() {
        var a = book()
        a.rules = [Rule(contains: "lawson", category: "Groceries", account: "Rakuten Card")]
        let t = store(a).addSpokenSpend(amount: 500, merchant: "LAWSON", on: Self.today)
        #expect(t.account == "Rakuten Card")
        #expect(t.category == "Groceries")
        #expect(!t.needsReview)
    }

    @Test func aShopsAccountThatIsGoneIsNotGuessed() {
        var a = book()
        a.transactions = [Transaction(date: Self.daysAgo(5), amount: -800, kind: .spend, account: "Old bank",
                                      merchant: "Doutor", category: "Eating out")]
        #expect(Finance.usualAccount(atShop: "Doutor", a).isEmpty)
        #expect(Finance.usualAccount(atShop: "", a).isEmpty)
    }

    // MARK: Read a card email

    @Test func aCardEmailForATapAlreadyBookedSaysItAddedNothing() {
        var a = book()
        let body = """
        楽天カードをご利用いただきありがとうございます。
        ■利用日: 2026/10/01
        ■利用先: AMAZON.CO.JP
        ■利用者: 本人
        ■支払方法: 1回
        ■利用金額: 3,280 円
        """
        let subject = "【楽天カード】カード利用のお知らせ"
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 1, hour: 9))!
        a.transactions = [Transaction(date: day, amount: -3_280, kind: .spend, account: "Rakuten Card",
                                      merchant: "Amazon", source: .applePay)]
        let s = store(a)
        let mail = s.addCardEmail(subject: subject, body: body)
        #expect(mail?.added == false)
        #expect(s.data.transactions?.count == 1)
    }

    @Test func twoEqualCardEmailsInADayAreTwoSpends() {
        let body = """
        楽天カードをご利用いただきありがとうございます。
        ■利用日: 2026/10/01
        ■利用先: AMAZON.CO.JP
        ■利用金額: 3,280 円
        """
        let subject = "【楽天カード】カード利用のお知らせ"
        let s = store(book())
        #expect(s.addCardEmail(subject: subject, body: body)?.added == true)
        #expect(s.addCardEmail(subject: subject, body: body)?.added == true)
        #expect(s.data.transactions?.count == 2)
    }

    @Test func aCardEmailWithNoKnownCardMatchesNothing() {
        var a = book()
        a.cards = []
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 1, hour: 9))!
        a.transactions = [Transaction(date: day, amount: -3_280, kind: .spend, account: "",
                                      merchant: "Amazon", source: .applePay)]
        let s = store(a)
        let mail = s.addCardEmail(subject: "【楽天カード】カード利用のお知らせ",
                                  body: "■利用日: 2026/10/01\n■利用先: AMAZON.CO.JP\n■利用金額: 3,280 円")
        #expect(mail?.added == true)
        #expect(mail?.transaction.account == "")
        #expect(s.data.transactions?.count == 2)
    }

    // MARK: The assistant without the model

    @Test func keywordsMatchWholeWordsAndSpendingComesFirst() {
        typealias Q = AssistantView.Question
        #expect(Q.guess("How much did I spend?") == .spentThisMonth)
        #expect(Q.guess("What did I spend on internet?") == .spentThisMonth)
        #expect(Q.guess("internet bill") == .have)
        #expect(Q.guess("What am I worth?") == .netWorth)
        #expect(Q.guess("my net worth") == .netWorth)
        #expect(Q.guess("What do I pay next?") == .nextPayment)
        #expect(Q.guess("What did I make in December?") == .profit)
        #expect(Q.guess("my net profit") == .profit)
        #expect(Q.guess("How many have I sold?") == .profit)
        #expect(Q.guess("Which channel pays most?") == .channel)
        #expect(Q.guess("old stock") == .stale)
        #expect(Q.guess("在庫はいくら") == .stock)
        #expect(Q.guess("không biết") == .have)
        #expect(Q.guess("今月の資産") == .netWorth)
        // Every suggested question still lands on itself.
        for q in Q.allCases { #expect(Q.guess(q.text) == q) }
    }

    // MARK: Large spend

    @Test func theLargeSpendSwitchStopsTheBelongingOffer() {
        let s = store(book())
        var draft = ReceiptDraft()
        draft.merchant = "Yodobashi"
        draft.total = 80_000
        #expect(s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).belongingLine != nil)
        var p = s.notificationPrefs
        p.largeSpend = false
        s.setNotificationPrefs(p)
        #expect(s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).belongingLine == nil)
        // A shop's own rule still asks.
        s.data.rules = [Rule(contains: "yodobashi", category: "Shopping", belongingOver: 50_000)]
        #expect(s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).belongingLine != nil)
    }

    // MARK: A receipt paid by card

    @Test func aCardReceiptWithNoNumberIsBookedOnACardNeverTheBank() {
        var a = book()
        a.cards.append(CreditCard(name: "SMBC Card", dueDay: 10, debt: 0, closingDay: 15))
        a.transactions = [Transaction(date: Self.daysAgo(3), amount: -1_000, kind: .spend, account: "SMBC Card", merchant: "Lawson"),
                          Transaction(date: Self.daysAgo(2), amount: -1_000, kind: .spend, account: "SMBC Card", merchant: "FamilyMart"),
                          Transaction(date: Self.daysAgo(1), amount: -900, kind: .spend, account: "SMBC", merchant: "Nishi Pharmacy")]
        let s = store(a)
        var draft = ReceiptDraft()
        draft.merchant = "Bic Camera"
        draft.total = 5_000
        draft.payment = .card
        // The card used most, and the reason says that is what the pick rests on.
        let g = s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil)
        #expect(g.transaction.account == "SMBC Card")
        #expect(g.accountReason == String(localized: "Paid by card · the card you use most, check it"))
        // Paid there before from the bank, by card this time: still a card.
        draft.merchant = "Nishi Pharmacy"
        draft.payment = .quicPay
        #expect(s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).transaction.account == "SMBC Card")
        // A cash receipt keeps what was used there before.
        draft.payment = .unknown
        #expect(s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).transaction.account == "SMBC")
        // Paid there by card before: that card, and the reason says so.
        draft.merchant = "Lawson"
        draft.payment = .card
        let again = s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil)
        #expect(again.transaction.account == "SMBC Card")
        #expect(again.accountReason == String(localized: "Paid by card · the one you used here last time"))
    }

    // MARK: Notes on Check and save

    /// A shop simply printed on the receipt has no note: the whole screen was
    /// read from it. A gap or the book's memory still says why.
    @Test func aPrintedShopHasNoNoteOnlyAGapOrTheBookDoes() {
        let s = store(book())
        var draft = ReceiptDraft()
        draft.merchant = "Unseen Bakery"
        draft.total = 600
        #expect(s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).shopReason.isEmpty)
        draft.merchant = ""
        #expect(!s.guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).shopReason.isEmpty)
        var a = book()
        a.transactions = [Transaction(date: Self.daysAgo(1), amount: -500, kind: .spend, account: "SMBC", merchant: "Unseen Bakery")]
        draft.merchant = "Unseen Bakery"
        #expect(!store(a).guess(from: draft, receiptFile: nil, latitude: nil, longitude: nil).shopReason.isEmpty)
    }
}
