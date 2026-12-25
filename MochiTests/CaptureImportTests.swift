import Foundation
import Testing
@testable import Mochi

/// Receipts whose total says tax is in it or whose words Vision spaced
/// apart, the live camera's partial frames, bank statements from MUFG, SMBC,
/// Rakuten Bank and Yucho, and a belonging taken off a receipt that paid for
/// more than it.
struct CaptureImportTests {
    let cal = Calendar(identifier: .gregorian)

    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    // MARK: Totals that say tax is included

    @Test func aTotalMarkedTaxIncludedIsTheTotal() {
        let d = ReceiptParser.parse(["Uniqlo 銀座店", "2026/12/20", "シャツ 1,990", "合計(税込) ¥1,990", "クレジット ¥1,990"], calendar: cal)
        #expect(d.total == 1_990)
        #expect(d.totalStrength == 2)
        #expect(d.lines.map(\.price) == [1_990])
        #expect(!d.missingBottom)
        for line in ["合計(税込) ¥1,990", "合計（税込） ¥1,990", "税込 合計 ¥1,990", "お買上計(税込) 1,990", "TOTAL (incl. tax) 1,990"] {
            #expect(ReceiptParser.totalScore(ReceiptParser.normalise(line)) >= 2, "\(line)")
        }
    }

    @Test func taxLinesAreStillNotTheTotal() {
        for line in ["消費税 ¥100", "(内消費税等 10% ¥100)", "(税込) 小計 ¥1,000", "税込10%対象 ¥1,100"] {
            #expect(ReceiptParser.totalScore(ReceiptParser.normalise(line)) == 0, "\(line)")
        }
    }

    @Test func anIzakayaBillWithSubtotalAndTaxAboveTheTotal() {
        let d = ReceiptParser.parse(["居酒屋 とり八", "2026/12/20 21:10", "生ビール ¥600", "枝豆 ¥400", "小計 ¥1,000",
                                     "消費税 ¥100", "合計(税込) ¥1,100", "お預り ¥2,000", "お釣 ¥900"], calendar: cal)
        #expect(d.total == 1_100)
        #expect(d.lines.map(\.price) == [600, 400])
    }

    // MARK: Words Vision spaced apart

    @Test func spacedOutWordsAreStillRead() {
        // As Vision gives them: ideographic and plain spaces inside the words.
        let d = ReceiptParser.parse(["ローソン 新宿店", "2026/12/20 12:00", "おにぎり 鮭 ¥180", "緑茶 ¥150", "小　計 ¥330",
                                     "消費税等 ¥26", "合　計 ¥356", "お預り ¥1,000", "お　釣 ¥644"], calendar: cal)
        #expect(d.total == 356)
        #expect(d.lines.map(\.name) == ["おにぎり 鮭", "緑茶"])
        #expect(ReceiptParser.total(in: ["パン ¥200", "牛乳 ¥180", "合 計 ¥380"]) == 380)
        // Latin words keep their spaces.
        #expect(ReceiptParser.fold("Grand Total") == "grand total")
    }

    // MARK: The live camera

    let fullReceipt = ["ローソン 新宿店", "2026/12/20 12:00", "おにぎり 鮭 ¥180", "緑茶 ¥150", "小計 ¥330", "合計 ¥330"]

    @Test func aPartialFrameDoesNotReplaceATotalReadByItsWord() {
        let held = ReceiptParser.parse(fullReceipt, calendar: cal)
        let frame = ReceiptParser.parse(["緑茶 ¥150"], calendar: cal)
        #expect(frame.total == 150 && frame.totalStrength == 0)
        let now = held.updated(byFrame: frame)
        #expect(now.total == 330)
        #expect(now.lines.count == 2)
    }

    @Test func aFrameThatReadsTheTotalWordReplacesAGuess() {
        let guessed = ReceiptParser.parse(["おにぎり 鮭 ¥180"], calendar: cal)
        #expect(guessed.total == 180 && guessed.totalStrength == 0)
        let now = guessed.updated(byFrame: ReceiptParser.parse(fullReceipt, calendar: cal))
        #expect(now.total == 330)
        #expect(now.totalStrength == 2)
        // Joined parts keep how the foot's total was found.
        let joined = ReceiptParser.parse(Array(fullReceipt.prefix(3)), calendar: cal)
            .joined(with: ReceiptParser.parse(Array(fullReceipt.suffix(3)), calendar: cal))
        #expect(joined.total == 330 && joined.totalStrength == 2)
    }

    // MARK: Bank statements

    @Test func mufgIsReadByItsOwnColumns() {
        let mufg = """
        "日付","摘要","摘要内容","支払い金額","預かり金額","差引残高","メモ","未資金化区分","入払区分"
        "2026/9/25","振込","ﾔﾏﾀﾞ ﾀﾛｳ","","250,000","1,250,000","","",""
        "2026/9/27","口座振替","ﾄｳｷﾖｳﾃﾞﾝﾘﾖｸ","8,420","","1,241,580","","",""
        """
        let r = StatementParser.parse(mufg)
        #expect(!r.noAmountColumn)
        #expect(r.rows.map(\.amount) == [250_000, -8_420])
        #expect(r.rows.map(\.merchant) == ["ﾔﾏﾀﾞ ﾀﾛｳ", "ﾄｳｷﾖｳﾃﾞﾝﾘﾖｸ"])
        #expect(r.rows[0].kind == .income)
        // A direct debit that pays no card is a bill: spending, to review.
        #expect(r.rows[1].kind == .move)
        let m = StatementParser.match(r.rows, account: "MUFG", AppData())
        #expect(StatementParser.booking(r.rows[1], m[r.rows[1].id]!, account: "MUFG", topUpFrom: "")?.kind == .spend)
    }

    @Test func smbcNamesEachRowAndItsCardDebitIsAMove() {
        var a = AppData()
        a.cards = [CreditCard(name: "Rakuten Card", dueDay: 10, debt: 142_300, closingDay: 15)]
        let smbc = """
        年月日,お引出し,お預入れ,お取り扱い内容,残高
        2026/10/10,142300,,ﾗｸﾃﾝｶｰﾄﾞｻｰﾋﾞｽ,370100
        2026/10/12,1200,,ﾐﾂｲｽﾐﾄﾓ ﾃｽｳﾘﾖｳ,368900
        """
        let r = StatementParser.parse(smbc)
        #expect(r.rows.first?.merchant == "ﾗｸﾃﾝｶｰﾄﾞｻｰﾋﾞｽ")
        let m = StatementParser.match(r.rows, account: "SMBC", a)
        #expect(m[r.rows[0].id] == .cardPayment("Rakuten Card"))
        // A debit with no name at all is still the card's when it is its statement.
        let unnamed = StatementParser.Row(line: 2, date: Self.day(2026, 10, 10), merchant: "", amount: -142_300, kind: .spend)
        #expect(StatementParser.match([unnamed], account: "SMBC", a)[unnamed.id] == .cardPayment("Rakuten Card"))
    }

    @Test func rakutenBankReadsOneSignedColumn() {
        let rakuten = """
        取引日,入出金(円),取引後残高(円),入出金内容
        20260928,-3300,96700,ﾃﾞﾋﾞｯﾄ ｱﾏｿﾞﾝ
        20260930,250000,346700,給与 ｶ)ﾔﾏﾀﾞｼﾖｳｼﾞ
        """
        let r = StatementParser.parse(rakuten)
        #expect(r.rows.map(\.amount) == [-3_300, 250_000])
        #expect(r.rows.map(\.merchant) == ["ﾃﾞﾋﾞｯﾄ ｱﾏｿﾞﾝ", "給与 ｶ)ﾔﾏﾀﾞｼﾖｳｼﾞ"])
    }

    @Test func yuchoIsReadByItsColumns() {
        let yucho = """
        取扱日付,記号番号,受入金額（円）,払出金額（円）,詳細１,詳細２,現在（貸付）高
        20260925,,,5000,ATM,,95000
        20260926,,30000,,振込,ﾔﾏﾀﾞ ﾀﾛｳ,125000
        """
        let r = StatementParser.parse(yucho)
        #expect(r.rows.map(\.amount) == [-5_000, 30_000])
        #expect(r.rows.map(\.merchant) == ["ATM", "ﾔﾏﾀﾞ ﾀﾛｳ"])
    }

    @Test func aFileWithNoAmountColumnSaysSo() {
        let r = StatementParser.parse("日付,摘要,ナニカ\n2026/10/01,X,100")
        #expect(r.noAmountColumn)
        #expect(r.rows.isEmpty)
    }

    @Test func aNegativeChargeOnACardStatementIsARefund() {
        let card = """
        利用日,利用店名・商品名,利用者,支払方法,利用金額,支払手数料,支払総額
        2026/09/29,AMAZON.CO.JP,本人,1回払い,-1280,0,-1280
        """
        let r = StatementParser.parse(card)
        #expect(r.rows.first?.kind == .refund)
        #expect(r.rows.first?.amount == 1_280)
    }

    @Test func payPayTransfersToAndFromPeopleAreRecognised() {
        let paypay = """
        取引日,出金金額（円）,入金金額（円）,海外出金金額,通貨,変換レート（円）,利用国,取引内容,取引先,取引方法,支払い区分,利用者,取引番号
        2026/10/01 10:00:00,3000,-,-,-,-,-,送った金額,山田 花子,PayPay残高,-,-,1
        2026/10/02 10:00:00,-,1500,-,-,-,-,受け取った金額,山田 花子,PayPay残高,-,-,2
        """
        let r = StatementParser.parse(paypay)
        #expect(r.rows[0].kind == .move)
        #expect(r.rows[0].note == "A transfer out")
        #expect(r.rows[1].kind == .income)
    }

    @Test func twoDigitAndReiwaYearsAreRead() {
        for text in ["26/09/28", "R8/09/28", "R8.9.28", "令和8年9月28日", "2026/09/28"] {
            let d = StatementParser.parseDate(text, calendar: cal)
            #expect(d.map { cal.dateComponents([.year, .month, .day], from: $0) } == DateComponents(year: 2026, month: 9, day: 28), "\(text)")
        }
    }

    // MARK: Moves need an account at both ends

    @Test func aMoveIsTiedToTheWalletItNamesOrGoesToReview() {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 0), Wallet(name: "PayPay", balance: 0)]
        let rows = [
            StatementParser.Row(line: 1, date: Self.day(2026, 10, 1), merchant: "SMBC銀行", amount: 10_000, kind: .move),
            StatementParser.Row(line: 2, date: Self.day(2026, 10, 1), merchant: "セブン銀行ATM", amount: 5_000, kind: .move),
            StatementParser.Row(line: 3, date: Self.day(2026, 10, 2), merchant: "山田 花子", amount: -3_000, kind: .move),
        ]
        let m = StatementParser.match(rows, account: "PayPay", a)
        #expect(m[rows[0].id] == .account("SMBC"))
        #expect(StatementParser.booking(rows[0], m[rows[0].id]!, account: "PayPay", topUpFrom: "")
                == .init(kind: .move, account: "SMBC", toAccount: "PayPay", amount: 10_000))
        // A top-up from somewhere the book cannot name: the picker's account, or money in to review.
        #expect(StatementParser.needsSource(rows[1], m[rows[1].id]!))
        #expect(StatementParser.booking(rows[1], m[rows[1].id]!, account: "PayPay", topUpFrom: "SMBC")
                == .init(kind: .move, account: "SMBC", toAccount: "PayPay", amount: 5_000))
        #expect(StatementParser.booking(rows[1], m[rows[1].id]!, account: "PayPay", topUpFrom: "")
                == .init(kind: .income, account: "PayPay", amount: 5_000, review: true))
        // Money out to a person is not a move to an account that does not exist.
        #expect(StatementParser.booking(rows[2], m[rows[2].id]!, account: "PayPay", topUpFrom: "SMBC")
                == .init(kind: .spend, account: "PayPay", amount: -3_000))
    }

    @Test func topUpsComeFromWhereTheyCameFromLastTime() {
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 0), Wallet(name: "Rakuten Bank", balance: 0), Wallet(name: "PayPay", balance: 0)]
        a.transactions = [
            Transaction(date: Self.day(2026, 8, 1), amount: 5_000, kind: .move, account: "SMBC", toAccount: "PayPay"),
            Transaction(date: Self.day(2026, 9, 1), amount: 5_000, kind: .move, account: "Rakuten Bank", toAccount: "PayPay"),
        ]
        #expect(StatementParser.usualSource(into: "PayPay", a) == "Rakuten Bank")
        #expect(StatementParser.usualSource(into: "SMBC", a) == nil)
    }

    @Test func importingAStatementNeverMovesMoneyToAnAccountThatIsNotThere() {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "SMBC", balance: 0), Wallet(name: "PayPay", balance: 0)]
        a.transactions = []
        s.data = a
        let rows = [
            StatementParser.Row(line: 1, date: Self.day(2026, 10, 1), merchant: "セブン銀行ATM", amount: 5_000, kind: .move),
            StatementParser.Row(line: 2, date: Self.day(2026, 10, 2), merchant: "山田 花子", amount: -3_000, kind: .move),
        ]
        let m = StatementParser.match(rows, account: "PayPay", s.data)
        #expect(s.importStatement(rows, matches: m, account: "PayPay", topUpFrom: "", source: "paypay.csv").count == 2)
        let names = Set(s.data.wallets.map(\.name))
        let booked = s.data.transactions ?? []
        #expect(booked.filter { $0.kind == .move }.allSatisfy { names.contains($0.account) && names.contains($0.toAccount ?? "") })
        #expect(booked.allSatisfy { $0.needsReview })
        #expect(booked.map(\.kind) == [.income, .spend])
    }

    /// Undo takes back exactly the rows the import wrote; with no account,
    /// nothing is written at all.
    @Test func aStatementImportIsUndoneExactlyAndNeedsAnAccount() {
        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "PayPay", balance: 0)]
        let mine = Transaction(date: Self.day(2026, 10, 1), amount: -800, kind: .spend, account: "PayPay", merchant: "Lawson")
        a.transactions = [mine]
        s.data = a
        let rows = [StatementParser.Row(line: 1, date: Self.day(2026, 10, 3), merchant: "FamilyMart", amount: -500, kind: .spend)]
        let m = StatementParser.match(rows, account: "PayPay", s.data)
        #expect(s.importStatement(rows, matches: m, account: "", topUpFrom: "", source: "x.csv").isEmpty)
        #expect(s.transactions.count == 1)
        let ids = s.importStatement(rows, matches: m, account: "PayPay", topUpFrom: "", source: "x.csv")
        #expect(s.transactions.count == 2)
        s.undoStatementImport(ids)
        #expect(s.transactions.map(\.id) == [mine.id])
    }

    // MARK: A belonging off a receipt

    @Test func aBelongingTakesItsLineAndTheRestStaysSpending() {
        #expect(Finance.receiptSplit(total: 30_000, line: 25_000) == (25_000, 5_000))
        #expect(Finance.receiptSplit(total: 30_000, line: 30_000) == (30_000, 0))
        #expect(Finance.receiptSplit(total: 30_000, line: 40_000) == (30_000, 0))
        #expect(Finance.receiptSplit(total: 30_000, line: nil) == (30_000, 0))

        let s = Store(data: .empty)
        var a = AppData()
        a.wallets = [Wallet(name: "Bank", balance: 100_000)]
        a.transactions = []
        s.data = a
        let t = Transaction(date: Self.day(2026, 12, 20), amount: -30_000, kind: .spend, account: "Bank", merchant: "Bic Camera",
                            category: "Household", source: .scan, receiptFile: "r.jpg")
        let item = s.makeBelonging(from: t, name: "Lens hood", worth: 20_000, points: 0, toResell: false, linePrice: 25_000)
        #expect(item.buyPrice == 25_000)
        let booked = s.data.transactions ?? []
        #expect(booked.reduce(0) { $0 + $1.amount } == -30_000)
        let asset = booked.first { $0.kind == .asset }
        #expect(asset?.amount == -25_000 && asset?.itemID == item.id && asset?.receiptFile == "r.jpg")
        let rest = booked.first { $0.kind == .spend }
        #expect(rest?.amount == -5_000 && rest?.category == "Household" && rest?.receiptFile == nil && rest?.needsReview == false)
    }
}
