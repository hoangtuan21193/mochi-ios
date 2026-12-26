import Foundation
import Testing
@testable import Mochi

/// The Wallet automation runs with nobody looking: what the book already
/// knows fills the tap, and only a real question leaves it in To review.
struct TapGuessTests {
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!

    func book() -> AppData {
        var a = AppData.empty
        a.wallets = [Wallet(name: "PayPay", balance: 0)]
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, closingDay: 31),
                   CreditCard(name: "SMBC Card", dueDay: 10, debt: 0, closingDay: 15)]
        return a
    }

    func spend(_ merchant: String, _ category: String, on account: String = "SMBC Card", daysAgo: Int,
               review: Bool = false, walletCard: String? = nil) -> Transaction {
        var t = Transaction(date: day.addingTimeInterval(Double(-daysAgo) * 86_400), amount: -500, kind: .spend,
                            account: account, merchant: merchant, category: category, source: .applePay)
        t.needsReview = review
        t.walletCard = walletCard
        return t
    }

    @Test func aShopSeenBeforeTakesTheCategoryLastChosenThere() {
        var a = book()
        a.transactions = [spend("LAWSON 渋谷店", "Snacks", daysAgo: 20), spend("Lawson 渋谷店", "Groceries", daysAgo: 3)]
        #expect(Finance.tapGuess(merchant: "LAWSON 渋谷店", walletCard: nil, a).category == "Groceries")
    }

    @Test func aSpendStillInToReviewTeachesNothing() {
        var a = book()
        a.transactions = [spend("LAWSON", "Groceries", daysAgo: 9), spend("LAWSON", "Eating out", daysAgo: 1, review: true)]
        #expect(Finance.tapGuess(merchant: "LAWSON", walletCard: nil, a).category == "Groceries")
    }

    @Test func aRuleBeatsHistoryAndOneThatAsksGuessesNothing() {
        var a = book()
        a.transactions = [spend("Amazon", "Household", daysAgo: 2)]
        a.rules = [Rule(contains: "amazon", category: "", ask: true)]
        let g = Finance.tapGuess(merchant: "Amazon", walletCard: nil, a)
        #expect(g.asks && g.category.isEmpty)
        // A category the book has: a rule naming a deleted one settles nothing.
        a.rules = [Rule(contains: "amazon", category: "Fun")]
        #expect(Finance.tapGuess(merchant: "Amazon", walletCard: nil, a).category == "Fun")
    }

    @Test func aNewShopHasNoCategory() {
        var a = book()
        a.transactions = [spend("LAWSON", "Groceries", daysAgo: 2)]
        #expect(Finance.tapGuess(merchant: "FamilyMart", walletCard: nil, a).category.isEmpty)
        #expect(Finance.tapGuess(merchant: "", walletCard: nil, a).category.isEmpty)
    }

    @Test func theAccountSettledForAWalletCardIsTheNextTapsAccount() {
        var a = book()
        a.transactions = [spend("LAWSON", "Groceries", on: "Rakuten Card", daysAgo: 4, walletCard: "Visa ••1234"),
                          spend("Doutor", "Eating out", on: "PayPay", daysAgo: 1, review: true, walletCard: "Visa ••1234")]
        // The one still in To review was not settled, so the earlier answer stands.
        #expect(Finance.tapGuess(merchant: "Doutor", walletCard: "Visa ••1234", a).account == "Rakuten Card")
        #expect(Finance.tapGuess(merchant: "Doutor", walletCard: "Mastercard ••9999", a).account.isEmpty)
    }

    @Test func aCardNoLongerInTheBookIsNotBookedOn() {
        var a = book()
        a.transactions = [spend("LAWSON", "Groceries", on: "Old Card", daysAgo: 4, walletCard: "Visa ••1234")]
        #expect(Finance.tapGuess(merchant: "LAWSON", walletCard: "Visa ••1234", a).account.isEmpty)
    }

    @Test func onlyATapWithNothingInQuestionIsSettled() {
        var t = Transaction(date: day, amount: -800, kind: .spend, account: "SMBC Card", merchant: "LAWSON", category: "Groceries")
        #expect(Finance.tapIsSettled(t, asks: false))
        #expect(!Finance.tapIsSettled(t, asks: true))
        t.account = ""
        #expect(!Finance.tapIsSettled(t, asks: false))
        t.account = "SMBC Card"; t.category = ""
        #expect(!Finance.tapIsSettled(t, asks: false))
        t.category = "Groceries"; t.amount = 0
        #expect(!Finance.tapIsSettled(t, asks: false))
    }

    @Test func theWalletCardIsKeptAndABookWithoutItOpens() throws {
        var t = Transaction(date: day, amount: -800, kind: .spend, account: "SMBC Card")
        t.walletCard = "三井住友カード"
        let back = try JSONDecoder().decode(Transaction.self, from: JSONEncoder().encode(t))
        #expect(back.walletCard == "三井住友カード")
        let old = #"{"id":"t1","date":0,"amount":-800,"kind":"spend","account":"SMBC Card","source":"applePay"}"#
        #expect(try JSONDecoder().decode(Transaction.self, from: Data(old.utf8)).walletCard == nil)
    }

    @Test func aRuleThatOnlyNamesTheAccountLeavesTheCategoryToHistory() {
        var a = book()
        a.transactions = [spend("Starbucks", "Eating out", daysAgo: 2)]
        a.rules = [Rule(contains: "starbucks", category: "", account: "PayPay")]
        #expect(Finance.tapGuess(merchant: "Starbucks", walletCard: nil, a).category == "Eating out")
    }

    @Test func aWalletNameThatFitsTwoAccountsBooksOnNeither() {
        var a = book()
        a.wallets.append(Wallet(name: "Rakuten Bank", balance: 0))
        #expect(Finance.account(forWalletCard: "Rakuten", a).isEmpty)
        #expect(Finance.account(forWalletCard: "rakuten card", a) == "Rakuten Card")
        #expect(Finance.account(forWalletCard: "SMBC", a) == "SMBC Card")
        #expect(Finance.account(forWalletCard: "", a).isEmpty)
    }

    @Test func twoTapsOfTheSameAmountAreTwoSpendsButATapAndItsEmailAreOne() {
        var a = book()
        var tap = spend("Doutor", "Eating out", daysAgo: 0)
        tap.amount = -500
        a.transactions = [tap]
        #expect(Finance.sameSpend(a, amount: 500, account: "SMBC Card", on: day, besides: .applePay) == nil)
        var mail = tap
        mail.id = "mail"; mail.source = .email
        a.transactions = [mail]
        #expect(Finance.sameSpend(a, amount: 500, account: "SMBC Card", on: day, besides: .applePay)?.id == "mail")
        // The email path still finds the tap.
        a.transactions = [tap]
        #expect(Finance.sameSpend(a, amount: 500, account: "SMBC Card", on: day) != nil)
    }
}

/// The whole Shortcut Input handed over as text, because picking its fields
/// is a step Shortcuts does not always offer.
struct WalletInputTests {
    @Test func keyedLinesAreReadByTheirNames() {
        let r = CardEmailParser.walletInput("Amount: ¥1,200\nMerchant: LAWSON 渋谷店\nCard or Pass: PayPayカード ゴールド")
        #expect(r == .init(amount: "¥1,200", merchant: "LAWSON 渋谷店", card: "PayPayカード ゴールド"))
    }

    @Test func japaneseKeysToo() {
        let r = CardEmailParser.walletInput("金額：1,200円\n加盟店：ファミリーマート\nカード：楽天カード")
        #expect(r == .init(amount: "1,200円", merchant: "ファミリーマート", card: "楽天カード"))
        #expect(r.amountKeyed)
    }

    /// A figure read loose out of the text may be the shop's name, so it is
    /// marked as such and the tap waits in To review.
    @Test func aLooseFigureIsNotKeyed() {
        let r = CardEmailParser.walletInput("100円ショップ ダイソー")
        #expect(r.amount == "100円")
        #expect(!r.amountKeyed)
    }

    @Test(arguments: [
        "¥1,200 at LAWSON · PayPayカード ゴールド",
        "LAWSON\n¥1,200\nPayPayカード ゴールド",
        "PayPayカード ゴールド - LAWSON - ¥1,200",
    ])
    func loosePiecesAreSortedByWhatTheyLookLike(_ text: String) {
        let r = CardEmailParser.walletInput(text)
        #expect(r.amount == "¥1,200")
        #expect(r.merchant == "LAWSON")
        #expect(r.card == "PayPayカード ゴールド")
        #expect(CardEmailParser.tapAmount(r.amount ?? "") == 1_200)
    }

    @Test func aBareFigureIsOnlyAnAmount() {
        #expect(CardEmailParser.walletInput("¥1,200") == .init(amount: "¥1,200"))
        #expect(CardEmailParser.walletInput("1200") == .init())
        #expect(CardEmailParser.walletInput("US$12.50 Starbucks") == .init(amount: "US$12.50", merchant: "Starbucks"))
    }

    @Test func aShopWithNoFigureIsStillTheShop() {
        #expect(CardEmailParser.walletInput("セブン-イレブン") == .init(merchant: "セブン-イレブン"))
    }
}

/// What a real phone hands over: names in capitals, a date after the figure,
/// a shop whose name holds a card word or a figure of its own.
struct WalletInputEdgeTests {
    @Test func aFigureStopsWhereTheNextNumberStarts() {
        #expect(CardEmailParser.walletInput("¥500 7-Eleven") == .init(amount: "¥500", merchant: "7-Eleven"))
        let r = CardEmailParser.walletInput("LAWSON ¥1,200 12/19 10:32")
        #expect(CardEmailParser.tapAmount(r.amount ?? "") == 1_200)
        #expect(CardEmailParser.tapAmount(CardEmailParser.walletInput("¥1 200 000 Shop").amount ?? "") == 1_200_000)
        #expect(CardEmailParser.tapAmount(CardEmailParser.walletInput("¥1200 Shop").amount ?? "") == 1_200)
    }

    @Test func aCapitalShopNameKeepsItsLastLetters() {
        #expect(CardEmailParser.walletInput("LAWSON ¥1,200") == .init(amount: "¥1,200", merchant: "LAWSON"))
        let r = CardEmailParser.walletInput("AEON MALL ¥1,200")
        #expect(r.merchant == "AEON MALL")
        #expect(CardEmailParser.tapCurrency(r.amount ?? "") == "JPY")
        #expect(CardEmailParser.walletInput("USD 12.50 Starbucks").amount == "USD 12.50")
        #expect(CardEmailParser.walletInput("JP¥1,200 LAWSON").amount == "JP¥1,200")
    }

    @Test func aNameAloneIsTheShopWhateverItSays() {
        #expect(CardEmailParser.walletInput("ドン・キホーテ") == .init(merchant: "ドン・キホーテ"))
        #expect(CardEmailParser.walletInput("カードラボ") == .init(merchant: "カードラボ"))
        #expect(CardEmailParser.walletInput("¥1,200 at ドン・キホーテ · 楽天カード") == .init(amount: "¥1,200", merchant: "ドン・キホーテ", card: "楽天カード"))
    }

    @Test func anAmountFieldIsOnlyAFigure() {
        #expect(CardEmailParser.isPlainAmount("¥1,200"))
        #expect(CardEmailParser.isPlainAmount("1,200円"))
        #expect(CardEmailParser.isPlainAmount("USD 12.50"))
        #expect(CardEmailParser.isPlainAmount("1200"))
        #expect(!CardEmailParser.isPlainAmount("LAWSON ¥1,200"))
        #expect(!CardEmailParser.isPlainAmount("Amount: ¥1,200\nMerchant: LAWSON"))
        #expect(!CardEmailParser.isPlainAmount("LAWSON"))
    }

    @Test func aWalletCardIsTheIssuersCardNotTheCashAccountInItsName() {
        var a = AppData.empty
        a.wallets = [Wallet(name: "PayPay", balance: 0)]
        a.cards = [CreditCard(name: "PayPay Card", dueDay: 27, debt: 0, closingDay: 31)]
        #expect(Finance.account(forWalletCard: "PayPayカード ゴールド", a) == "PayPay Card")
        #expect(Finance.account(forWalletCard: "PayPay", a) == "PayPay")
        a.cards = []
        #expect(Finance.account(forWalletCard: "PayPayカード", a).isEmpty)
    }
}

/// Settings › Automatic capture reads the last spend an automation booked
/// to say whether its Shortcuts setup works (docs/design/automatic-capture.md).
struct CaptureStatusTests {
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!

    func book(_ taps: [Transaction]) -> AppData {
        var a = AppData.empty
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 27, debt: 0, closingDay: 31)]
        a.transactions = taps
        return a
    }

    func tap(_ amount: Int, _ merchant: String = "LAWSON", category: String = "Groceries", account: String = "Rakuten Card",
             walletCard: String? = "楽天カード", review: Bool = false, daysAgo: Int = 0, source: TransactionSource = .applePay) -> Transaction {
        var t = Transaction(date: day.addingTimeInterval(Double(-daysAgo) * 86_400), amount: -amount, kind: .spend,
                            account: account, merchant: merchant, category: category, source: source)
        t.walletCard = walletCard
        t.needsReview = review
        return t
    }

    @Test func aSettledTapSaysWhatItWasSavedAs() {
        let s = Finance.captureStatus(.applePay, book([tap(900, "FamilyMart", daysAgo: 3), tap(648)]), today: day)
        #expect(s.last == .saved(amount: 648, merchant: "LAWSON", category: "Groceries"))
        #expect(s.thisMonth == 2)
    }

    @Test func aTapWithNoAmountPointsAtTheAmountField() {
        let s = Finance.captureStatus(.applePay, book([tap(648, daysAgo: 1), tap(0, category: "", review: true)]), today: day)
        #expect(s.last == .noAmount)
    }

    @Test func aTapWithNoWalletCardAndNoAccountPointsAtTheCardField() {
        let s = Finance.captureStatus(.applePay, book([tap(648, account: "", walletCard: nil, review: true)]), today: day)
        #expect(s.last == .noCard)
        // Picked in To review since: the account is known, the tap is fine.
        #expect(Finance.captureStatus(.applePay, book([tap(648, walletCard: nil)]), today: day).last
                == .saved(amount: 648, merchant: "LAWSON", category: "Groceries"))
    }

    @Test func aTapInToReviewSaysWhatTheBookIsAsking() {
        #expect(Finance.captureStatus(.applePay, book([tap(648, category: "", review: true)]), today: day).last
                == .waiting(amount: 648, merchant: "LAWSON", for: .category))
        #expect(Finance.captureStatus(.applePay, book([tap(648, account: "", review: true)]), today: day).last
                == .waiting(amount: 648, merchant: "LAWSON", for: .account))
        var a = book([tap(3_280, "Amazon", category: "", review: true)])
        a.rules = [Rule(contains: "amazon", category: "", ask: true)]
        #expect(Finance.captureStatus(.applePay, a, today: day).last == .waiting(amount: 3_280, merchant: "Amazon", for: .ruleAsks))
        var abroad = tap(0, review: true)
        abroad.currency = "USD"; abroad.foreignAmount = 12.5
        #expect(Finance.captureStatus(.applePay, book([abroad]), today: day).last == .waiting(amount: 0, merchant: "LAWSON", for: .rate))
    }

    @Test func eachAutomationReadsOnlyItsOwnSpends() {
        let a = book([tap(648), tap(3_280, "AMAZON.CO.JP", review: true, daysAgo: 40, source: .email)])
        #expect(Finance.captureStatus(.email, a, today: day).last == .waiting(amount: 3_280, merchant: "AMAZON.CO.JP", for: .look))
        #expect(Finance.captureStatus(.email, a, today: day).thisMonth == 0)
        #expect(Finance.captureStatus(.applePay, book([]), today: day) == .init(last: nil, thisMonth: 0))
    }
}
