import Foundation

/// A statement file — PayPay's 取引履歴, a card's 明細, a bank's 入出金明細 —
/// read by its header names into rows the book can match. Pure, so every
/// format and every matching rule has a test.
enum StatementParser {

    struct Row: Identifiable, Equatable {
        let id = UUID()
        var line: Int
        var date: Date
        var merchant: String
        /// As the imported account sees it: negative is money out of it (or
        /// charged to it, for a card).
        var amount: Int
        var kind: TransactionKind
        /// Why the row is what it is, for the preview.
        var note: String = ""
        static func == (a: Row, b: Row) -> Bool { a.id == b.id }
    }

    struct Result {
        var rows: [Row] = []
        var failures: [Int] = []
        var readColumns: [String] = []
        /// A header was found and no column of it holds an amount: the bank
        /// names it in a way not known here, and no row could be read.
        var noAmountColumn = false
    }

    // Banks name the same column many ways: MUFG (支払い金額 · 預かり金額 ·
    // 摘要内容), SMBC (お引出し · お預入れ · お取り扱い内容), Rakuten Bank (one
    // signed 入出金(円) · 入出金内容), Yucho (払出金額（円） · 受入金額（円） ·
    // 詳細１ · 詳細２). A name missing here reads no amount, and every row
    // would be dropped.
    private static let dateNames = ["取引日", "利用日", "ご利用日", "日付", "取引日時", "利用日時", "年月日", "お取引日", "取扱日", "取扱日付", "お取扱日", "date", "日時"]
    /// The finer column first: MUFG prints the kind in 摘要 and the name in 摘要内容.
    private static let merchantNames = ["取引先", "利用店名・商品名", "利用店名", "ご利用店名", "ご利用先", "利用先", "摘要内容", "お取り扱い内容", "お取扱内容",
                                        "入出金内容", "ご利用内容", "詳細2", "摘要", "お取引内容", "店名", "内容", "description", "merchant", "ご利用店名・商品名"]
    private static let outNames = ["出金金額(円)", "出金金額", "お支払金額", "支払金額", "支払い金額", "払出金額(円)", "払出金額", "利用金額", "ご利用金額",
                                   "お引出し", "お引出金額", "引出金額", "出金", "支払総額", "amount", "金額"]
    private static let inNames = ["入金金額(円)", "入金金額", "お預入れ", "お預入金額", "預入金額", "預かり金額", "受入金額(円)", "受入金額", "入金"]
    /// One column for both ways, negative for money out (Rakuten Bank).
    private static let signedNames = ["入出金(円)", "入出金", "入出金額", "入出金額(円)"]
    /// What kind of row it is, as words for `classify`: MUFG's 摘要 says
    /// 振込 or 口座振替 beside the name in 摘要内容, Yucho's 詳細１ the same.
    private static let kindNames = ["取引内容", "取引種別", "区分", "取引区分", "詳細1", "摘要"]

    static func parse(_ text: String, calendar: Calendar = .book) -> Result {
        var out = Result()
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let headerIndex = lines.firstIndex(where: { l in
            let cells = split(l).map(fold)
            return cells.contains { c in dateNames.contains { fold($0) == c } }
        }) else {
            return headerless(lines, calendar: calendar)
        }
        let header = split(lines[headerIndex]).map(fold)
        func col(_ names: [String]) -> Int? {
            for n in names { if let i = header.firstIndex(of: fold(n)) { return i } }
            return nil
        }
        let dCol = col(dateNames), mCol = col(merchantNames), oCol = col(outNames), iCol = col(inNames), kCol = col(kindNames)
        let sCol = oCol == nil && iCol == nil ? col(signedNames) : nil
        out.readColumns = [dCol, mCol, oCol, iCol, sCol, kCol].compactMap { $0 }.map { split(lines[headerIndex])[$0] }
        out.noAmountColumn = oCol == nil && iCol == nil && sCol == nil
        for (n, raw) in lines.enumerated() where n > headerIndex && !raw.isEmpty {
            let cells = split(raw)
            func cell(_ i: Int?) -> String { i.flatMap { $0 < cells.count ? cells[$0] : nil } ?? "" }
            guard let date = parseDate(cell(dCol), calendar: calendar),
                  let both = readAmount(cell(sCol)), let outCell = readAmount(cell(oCol)), let inCell = readAmount(cell(iCol))
            else { out.failures.append(n + 1); continue }
            let outAmt = sCol == nil ? outCell : (both < 0 ? -both : 0)
            let inAmt = sCol == nil ? inCell : max(both, 0)
            guard outAmt != 0 || inAmt != 0 else { continue }
            var merchant = cell(mCol)
            let kindText = cell(kCol)
            if merchant.isEmpty { merchant = kindText }
            // A statement that lists charges only prints them positive.
            var signed = inAmt != 0 && outAmt == 0 ? inAmt : -abs(outAmt)
            // A charges-only statement prints money back as a negative charge.
            let creditBack = iCol == nil && sCol == nil && outAmt < 0
            if creditBack { signed = abs(outAmt) }
            var row = Row(line: n + 1, date: date, merchant: merchant, amount: signed, kind: signed < 0 ? .spend : .income)
            classify(&row, hint: kindText)
            if creditBack, row.kind == .income {
                row.kind = .refund; row.note = String(localized: "Refund · money back")
            }
            out.rows.append(row)
        }
        return out
    }

    /// Some card statements carry no header at all: find the date, the
    /// amount and the widest text column by what they hold.
    private static func headerless(_ lines: [String], calendar: Calendar) -> Result {
        var out = Result()
        for (n, raw) in lines.enumerated() where !raw.isEmpty {
            let cells = split(raw)
            guard let di = cells.firstIndex(where: { parseDate($0, calendar: calendar) != nil }),
                  let date = parseDate(cells[di], calendar: calendar) else { continue }
            let amounts = cells.enumerated().filter { $0.offset != di && amount($0.element) != 0 && $0.element.filter(\.isLetter).isEmpty }
            guard let ai = amounts.first?.offset else { out.failures.append(n + 1); continue }
            let text = cells.enumerated().filter { $0.offset != di && $0.offset != ai }.max { $0.element.count < $1.element.count }?.element ?? ""
            var row = Row(line: n + 1, date: date, merchant: text, amount: -abs(amount(cells[ai])), kind: .spend)
            classify(&row, hint: "")
            out.rows.append(row)
        }
        return out
    }

    /// Top-ups, refunds, card payments and transfers are not spending.
    static func classify(_ row: inout Row, hint: String) {
        let text = row.merchant + " " + hint
        if ["チャージ", "charge", "Charge"].contains(where: text.contains) {
            row.kind = .move; row.note = String(localized: "Top-up · moves money between your own accounts")
        } else if ["返金", "取消", "キャンセル", "refund", "Refund"].contains(where: text.contains) {
            row.kind = .refund; row.amount = abs(row.amount); row.note = String(localized: "Refund · money back")
        } else if ["カード", "クレジット", "ｶｰﾄﾞ"].contains(where: text.contains) && row.amount < 0 {
            row.kind = .move; row.note = String(localized: "Looks like a card payment · counted once")
        } else if ["引落", "ﾋｷｵﾄｼ", "口座振替", "ｺｳｻﾞﾌﾘｶｴ"].contains(where: text.contains) && row.amount < 0 {
            // A direct debit pays a card or a bill: a move only once it is
            // matched to a card, spending otherwise (`booking`).
            row.kind = .move; row.note = String(localized: "A direct debit")
        } else if ["振替", "振込", "送る", "送った", "受け取る", "受け取った", "送金"].contains(where: text.contains) {
            row.kind = row.amount < 0 ? .move : .income
            row.note = row.amount < 0 ? String(localized: "A transfer out") : ""
        }
    }

    // MARK: - Cells

    static func split(_ line: String) -> [String] {
        let sep: Character = line.filter { $0 == "\t" }.count > line.filter { $0 == "," }.count ? "\t" : ","
        var cells: [String] = []
        var cur = "", quoted = false
        for ch in line {
            if ch == "\"" { quoted.toggle(); continue }
            if ch == sep && !quoted { cells.append(cur.trimmingCharacters(in: .whitespaces)); cur = ""; continue }
            cur.append(ch)
        }
        cells.append(cur.trimmingCharacters(in: .whitespaces))
        return cells
    }

    static func fold(_ s: String) -> String {
        (s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s)
            .lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "（", with: "(").replacingOccurrences(of: "）", with: ")")
    }

    static func amount(_ s: String) -> Int { readAmount(s) ?? 0 }

    /// A cell's figure: 0 when it is empty, nil when it holds something that
    /// is not a figure, so the row is reported rather than dropped unseen.
    /// Japanese statements mark money out with ▲ or △, and some print
    /// thousands with dots (74.700): read as a decimal that was ¥75.
    static func readAmount(_ s: String) -> Int? {
        var t = ReceiptParser.normalise(s)
        for mark in ["¥", "円", "₫", "VND", "đ", " "] { t = t.replacingOccurrences(of: mark, with: "") }
        t = t.trimmingCharacters(in: .whitespaces)
        var negative = false
        if let first = t.first, "-−▲△".contains(first) {
            negative = true
            t.removeFirst()
        }
        // An empty cell, or one printed as a dash (--), holds nothing.
        guard !t.allSatisfy({ "-−▲△".contains($0) }) else { return 0 }
        guard t.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }), t.contains(where: \.isNumber),
              let v = ReceiptParser.exactUnits(t) else { return nil }
        let units = Int(v.rounded())
        return negative ? -units : units
    }

    static func parseDate(_ s: String, calendar: Calendar) -> Date? {
        let t = ReceiptParser.normalise(s)
        // A year written in full first; then the Reiwa year (R8/09/28 is
        // 2026) and two digits (26/09/28), which some banks print. The
        // second figure is what turns a pattern's year into the calendar's.
        let patterns: [(String, Int)] = [(#"(20\d{2})[/\-.年](\d{1,2})[/\-.月](\d{1,2})"#, 0), (#"(20\d{2})(\d{2})(\d{2})"#, 0),
                                         (#"(?:令和|R)\s*(\d{1,2})[/\-.年](\d{1,2})[/\-.月](\d{1,2})"#, 2018),
                                         (#"(?<!\d)(\d{2})[/\-.](\d{1,2})[/\-.](\d{1,2})(?!\d)"#, 2000)]
        for (p, era) in patterns {
            guard let re = try? NSRegularExpression(pattern: p),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), m.numberOfRanges == 4,
                  let y = Range(m.range(at: 1), in: t).flatMap({ Int(t[$0]).map { $0 + era } }),
                  let mo = Range(m.range(at: 2), in: t).flatMap({ Int(t[$0]) }),
                  let d = Range(m.range(at: 3), in: t).flatMap({ Int(t[$0]) }),
                  (1...12).contains(mo), (1...31).contains(d) else { continue }
            var c = DateComponents(year: y, month: mo, day: d, hour: 12)
            if let tm = try? NSRegularExpression(pattern: #"(\d{1,2}):(\d{2})"#),
               let mm = tm.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
               let h = Range(mm.range(at: 1), in: t).flatMap({ Int(t[$0]) }),
               let mi = Range(mm.range(at: 2), in: t).flatMap({ Int(t[$0]) }) { c.hour = h; c.minute = mi }
            return calendar.date(from: c)
        }
        return nil
    }

    // MARK: - Matching against the book

    /// `account`: a move whose other end is an account the row names
    /// ("SMBC銀行" for the wallet SMBC) — money to it when the row is
    /// negative, from it when positive.
    enum Match: Equatable { case new, alreadyHere, twiceInFile, cardPayment(String), account(String) }

    /// A row is already in the book when the same account has a transaction
    /// on the same day for the same amount — a scan, an Apple Pay entry or an
    /// earlier import of the same file. A bank row that pays a card is matched
    /// to that card so it is counted once, as a move; so is a debit with no
    /// name at all whose amount is the card's statement. A move that names
    /// another of the book's wallets is matched to it.
    static func match(_ rows: [Row], account: String, _ data: AppData) -> [UUID: Match] {
        let cal = Calendar.book
        var used = Set<String>()
        var seen: [String: Int] = [:]
        var out: [UUID: Match] = [:]
        let existing = Finance.transactions(data).filter { $0.account == account || ($0.kind == .move && $0.toAccount == account) }
        for r in rows {
            let key = "\(cal.startOfDay(for: r.date).timeIntervalSince1970)|\(r.amount)|\(r.merchant)"
            seen[key, default: 0] += 1
            if let hit = existing.first(where: { t in
                !used.contains(t.id) && cal.isDate(t.date, inSameDayAs: r.date)
                    && (t.amount == r.amount || (t.kind == .move && t.amount == abs(r.amount)))
            }) {
                used.insert(hit.id)
                out[r.id] = .alreadyHere
                continue
            }
            // Only money leaving an account that is not a card pays a card: on a card's own
            // statement a row naming the card (its 年会費) is a charge, and
            // matching it to the card made a move from the card to itself.
            if r.amount < 0, r.kind == .move || (r.kind == .spend && r.merchant.isEmpty),
               !data.cards.contains(where: { $0.name == account }),
               let card = data.cards.first(where: { c in
                   (!r.merchant.isEmpty && r.merchant.localizedCaseInsensitiveContains(c.name))
                       || abs(Finance.cycle(for: c, data, today: r.date).statementAmount) == abs(r.amount)
               }) {
                out[r.id] = .cardPayment(card.name)
                continue
            }
            if r.kind == .move, let other = wallet(namedIn: r.merchant, besides: account, data) {
                out[r.id] = .account(other)
                continue
            }
            out[r.id] = seen[key, default: 0] > 1 ? .twiceInFile : .new
        }
        return out
    }

    /// The book's wallet a row's text names, other than the statement's own.
    /// Two letters at least, so a wallet called "A" is not found everywhere.
    static func wallet(namedIn text: String, besides account: String, _ data: AppData) -> String? {
        let t = fold(text)
        guard !t.isEmpty else { return nil }
        return data.wallets.map(\.name)
            .filter { $0 != account && fold($0).count >= 2 && t.contains(fold($0)) }
            .max { $0.count < $1.count }
    }

    /// Where money topped up into `account` usually comes from: the source of
    /// the last move into it, when that is still one of the book's accounts.
    static func usualSource(into account: String, _ data: AppData) -> String? {
        let names = Set(data.wallets.map(\.name) + data.cards.map(\.name))
        return Finance.transactions(data)
            .filter { $0.kind == .move && $0.toAccount == account && $0.account != account && names.contains($0.account) }
            .max { $0.date < $1.date }?.account
    }

    // MARK: - What a row is booked as

    /// What one row becomes in the book. A move needs a real account at
    /// both ends: one the row could not be tied to would leave this account
    /// for nowhere (or arrive from nowhere), and drop out of Spending and net
    /// worth at once. So a move out that pays no card and names no wallet is
    /// booked as spending, to review; a top-up with no source picked is money
    /// in, to review.
    struct Booking: Equatable {
        var kind: TransactionKind
        var account: String
        var toAccount: String? = nil
        /// As the book stores it: a move is positive, everything else signed.
        var amount: Int
        /// Waits in To review whatever its category.
        var review = false
    }

    static func booking(_ r: Row, _ m: Match, account: String, topUpFrom: String) -> Booking? {
        switch m {
        case .alreadyHere: return nil
        case .cardPayment(let card):
            return Booking(kind: .move, account: account, toAccount: card, amount: abs(r.amount))
        case .account(let other):
            return r.amount < 0 ? Booking(kind: .move, account: account, toAccount: other, amount: abs(r.amount))
                                : Booking(kind: .move, account: other, toAccount: account, amount: r.amount)
        case .new, .twiceInFile:
            guard r.kind == .move else { return Booking(kind: r.kind, account: account, amount: r.amount) }
            if r.amount > 0 {
                return topUpFrom.isEmpty || topUpFrom == account
                    ? Booking(kind: .income, account: account, amount: r.amount, review: true)
                    : Booking(kind: .move, account: topUpFrom, toAccount: account, amount: r.amount)
            }
            return Booking(kind: .spend, account: account, amount: r.amount)
        }
    }

    /// A top-up whose source is the one picker on the screen: new, money in,
    /// and not tied to a wallet by its own text.
    static func needsSource(_ r: Row, _ m: Match) -> Bool {
        r.kind == .move && r.amount > 0 && (m == .new || m == .twiceInFile)
    }
}
