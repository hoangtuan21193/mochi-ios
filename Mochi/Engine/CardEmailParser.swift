import Foundation

/// A card's "you just used your card" email (カード利用のお知らせ), read on the
/// phone from the Subject and Body a Shortcuts Mail automation passes over.
/// Pure, so a test can hold an email and the spend it must give. It would
/// rather read nothing than guess: an email without a figure and a shop is
/// not a spend.
struct CardEmail: Equatable {
    var date: Date?
    var merchant: String
    var amount: Int
    /// The issuer the email names (楽天カード, JCB), matched to a card in the
    /// book by `CardEmailParser.card(for:in:)`.
    var issuer: String
}

enum CardEmailParser {
    /// Issuers whose emails are known, each with the words that name it in a
    /// subject or a sender and the words a card in the book is called by.
    static let issuers: [(name: String, says: [String], card: [String])] = [
        ("Rakuten Card", ["楽天カード", "rakuten"], ["rakuten", "楽天"]),
        ("JCB", ["jcb"], ["jcb"]),
        ("SMBC Card", ["三井住友カード", "smbc", "vpass"], ["smbc", "三井住友"]),
        ("Saison", ["セゾン", "saison"], ["saison", "セゾン"]),
        ("AEON Card", ["イオンカード", "aeon"], ["aeon", "イオン"]),
        ("PayPay Card", ["paypayカード", "paypay card"], ["paypay card", "paypayカード"]),
    ]

    static func parse(subject: String, body: String, calendar: Calendar = .book) -> CardEmail? {
        let text = fold(subject + "\n" + body)
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let amount = value(after: ["ご利用金額", "利用金額", "ご請求金額", "金額"], in: lines).flatMap(yen),
              let merchant = value(after: ["ご利用先", "利用先", "ご利用店名", "利用店名", "ご利用加盟店", "加盟店名"], in: lines),
              !merchant.isEmpty else { return nil }
        let date = value(after: ["ご利用日時", "ご利用日", "利用日"], in: lines).flatMap { day($0, calendar) }
        let lower = text.lowercased()
        let issuer = issuers.first { $0.says.contains { lower.contains($0.lowercased()) } }?.name ?? ""
        return CardEmail(date: date, merchant: merchant, amount: amount, issuer: issuer)
    }

    /// The card in the book this email is about: the one whose name carries
    /// the issuer's words. nil when none, or more than one, does — a guess
    /// between two JCB cards would book the spend on the wrong one.
    static func card(for email: CardEmail, in cards: [CreditCard]) -> CreditCard? {
        guard let words = issuers.first(where: { $0.name == email.issuer })?.card else { return nil }
        let hits = cards.filter { c in words.contains { c.name.lowercased().contains($0) } }
        return hits.count == 1 ? hits[0] : nil
    }

    /// Full-width digits, letters, colons and spaces folded to ASCII, so
    /// "３，２８０円" and "3,280円" read alike. Only that block: the system's
    /// full-to-half transform would turn カード into half-width ｶｰﾄﾞ too.
    static func fold(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { u in
            switch u.value {
            case 0xFF01...0xFF5E: return Unicode.Scalar(u.value - 0xFEE0)!
            case 0x3000: return " "
            default: return u
            }
        }))
    }

    /// What follows a label on its line — "ご利用先:AMAZON" or "■ご利用先 AMAZON" —
    /// or, when the label stands alone, the next line that is not empty.
    private static func value(after labels: [String], in lines: [String]) -> String? {
        for label in labels {
            for (i, line) in lines.enumerated() {
                guard let r = line.range(of: label) else { continue }
                var rest = String(line[r.upperBound...])
                rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " :：　\t■・】」"))
                if !rest.isEmpty { return rest }
                if let next = lines[(i + 1)...].first(where: { !$0.isEmpty }) { return next }
            }
        }
        return nil
    }

    /// The amount a Shortcuts Wallet automation hands over, as text: the
    /// transaction's Amount arrives formatted by the phone's region — "¥1,200",
    /// "1,200円", "JP¥1,200", "1.200 ¥" on a Vietnamese phone, "¥1,200.00".
    /// A separator with one or two digits after it is a decimal point;
    /// any other is grouping, so "1.200" is twelve hundred, never 1.2.
    /// Nil when there is no figure, so nothing is booked as ¥0.
    static func tapAmount(_ s: String) -> Int? {
        tapFigure(s).map { Int($0.rounded()) }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// The same figure with its cents, for a tap in another currency:
    /// "US$12.50" is 12.5, kept as charged.
    static func tapFigure(_ s: String) -> Double? {
        let t = ReceiptParser.normalise(s).filter { $0.isNumber || $0 == "." || $0 == "," }
        guard t.contains(where: \.isNumber) else { return nil }
        var whole = t, fraction = ""
        if let last = t.lastIndex(where: { $0 == "." || $0 == "," }) {
            let after = t[t.index(after: last)...]
            if (1...2).contains(after.count) {
                whole = String(t[..<last])
                fraction = String(after)
            }
        }
        let digits = whole.filter(\.isNumber)
        guard let units = digits.isEmpty ? 0 : Int(digits) else { return nil }
        let value = Double(units) + (Double("0." + fraction) ?? 0)
        return value > 0 ? value : nil
    }

    /// What a Wallet automation's whole Shortcut Input says, when it is handed
    /// over as one piece of text instead of field by field. Picking Amount,
    /// Merchant and Card or Pass out of it is a step Shortcuts does not always
    /// offer (on iOS 27 the input can be typed as "Apps and 18 more", which
    /// hides the transaction's fields), so the text is read here: "Key: value"
    /// lines first, in English or Japanese; otherwise the first figure with a
    /// currency mark is the amount, a piece naming a card ("カード", "Card",
    /// "Visa", "Pay") the card, and the first other piece the shop.
    struct WalletInput: Equatable {
        var amount: String?
        var merchant: String?
        var card: String?
        /// The amount came from an "Amount:" / "金額：" line, not a loose
        /// figure: a loose one can be part of the shop's name ("100円ショップ"),
        /// so a tap booked from it alone waits in To review.
        var amountKeyed = false

        static func == (a: WalletInput, b: WalletInput) -> Bool {
            (a.amount, a.merchant, a.card) == (b.amount, b.merchant, b.card)
        }
    }

    static func walletInput(_ text: String) -> WalletInput {
        var out = WalletInput()
        var loose: [String] = []
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for line in lines {
            if let colon = line.firstIndex(where: { $0 == ":" || $0 == "：" }) {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !value.isEmpty {
                    if ["amount", "金額", "số tiền", "total"].contains(key) { out.amount = value; out.amountKeyed = true; continue }
                    if ["merchant", "加盟店", "店舗", "name", "người bán", "shop"].contains(key) { out.merchant = value; continue }
                    if ["card", "card or pass", "カード", "thẻ", "pass"].contains(key) { out.card = value; continue }
                }
            }
            loose.append(line)
        }
        // A line can still carry several pieces: "¥1,200 at LAWSON · 楽天カード".
        var pieces: [String] = []
        for line in loose {
            let figure = firstFigure(in: line)
            if out.amount == nil, let figure {
                out.amount = figure.trimmingCharacters(in: .whitespaces)
            }
            let rest = figure.map { line.replacingOccurrences(of: $0, with: "\n") } ?? line
            // "・" is not one: it sits inside shop names (ドン・キホーテ).
            let separators: Set<Character> = ["\n", "·", "|", ","]
            let trim = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-–—@"))
            for part in rest.split(whereSeparator: { separators.contains($0) }) {
                let spaced = [" at ", " - ", " – ", " — "].reduce(String(part)) { $0.replacingOccurrences(of: $1, with: "\n") }
                for bit in spaced.split(separator: "\n").map(String.init) {
                    let piece = bit.trimmingCharacters(in: trim)
                    if !piece.isEmpty { pieces.append(piece) }
                }
            }
        }
        // One piece and no figure is the shop, even one named カードラボ: Wallet
        // turned into text is at least the transaction's name.
        if pieces.count == 1, out.merchant == nil, out.card == nil, out.amount == nil, pieces[0].contains(where: \.isLetter) {
            out.merchant = pieces[0]
            return out
        }
        for piece in pieces {
            let lower = piece.lowercased()
            if out.card == nil, cardWords.contains(where: { lower.contains($0) }) { out.card = piece; continue }
            if out.merchant == nil, piece.contains(where: \.isLetter) { out.merchant = piece }
        }
        return out
    }

    /// A figure with a currency mark on either side: "¥1,200", "JP¥1,200",
    /// "1,200円", "US$12.50", "12,50 €", "USD 12.50". A space only groups
    /// thousands when three digits follow it, so "¥500 7-Eleven" is ¥500 and
    /// "¥1,200 12/19" is ¥1,200; and only a known prefix or code is read
    /// before the mark, so the end of "LAWSON ¥1,200" stays the shop's.
    private static let figurePattern: Regex<AnyRegexOutput> = {
        let figure = #"(?:\d{1,3}(?:[,.\u00A0\u202F ]\d{3})+|\d+)(?:[.,]\d{1,2})?"#
        let codes = "USD|EUR|GBP|KRW|CNY|TWD|HKD|SGD|AUD|CAD|THB|VND|JPY|CHF|PHP|MYR|IDR|INR|NZD"
        let marks = "[¥￥$€£₩₫฿]"
        let pattern = "(?:US|JP|NT|HK|CN|CA|AU|A|C|S)?\(marks)\\s?\(figure)"
            + "|\\b(?:\(codes))\\s?\(figure)"
            + "|\(figure)\\s?(?:円|¥|￥|€|₫|đ|₩|원|元|(?:\(codes))\\b)"
        return try! Regex(pattern)
    }()

    /// The text a figure came as, if any.
    static func firstFigure(in line: String) -> String? {
        line.firstMatch(of: figurePattern).map { String(line[$0.range]) }
    }

    /// True when an Amount field holds a figure and nothing else — "¥1,200",
    /// "USD 12.50", "1,200円" — rather than the whole transaction dropped in.
    static func isPlainAmount(_ s: String) -> Bool {
        !s.contains(where: \.isNewline) && s.filter(\.isLetter).count <= 3 && tapFigure(s) != nil
    }

    private static let cardWords = ["カード", "card", "visa", "mastercard", "jcb", "amex", "american express", "suica",
                                    "pasmo", "icoca", "quicpay", "debit", "デビット"]

    /// The currency of a Wallet automation's Amount, as an ISO code. A code
    /// written out ("USD 12.50") is taken first; then the symbols that say
    /// one currency ("US$", "NT$", "CN¥", "₫", "€", "₩"); a bare "$" is
    /// the US dollar and a bare "¥" the yen, which is how a Japanese phone
    /// writes both. Nil when nothing says, and the caller books its own.
    static func tapCurrency(_ s: String) -> String? {
        let t = ReceiptParser.normalise(s).replacingOccurrences(of: "￥", with: "¥")
        let upper = t.uppercased()
        if let code = upper.matches(of: /[A-Z]{3}/).map({ String($0.output) })
            .first(where: Locale.commonISOCurrencyCodes.contains) {
            return code
        }
        for (marks, code) in currencyMarks where marks.contains(where: { upper.contains($0.uppercased()) }) {
            return code
        }
        return nil
    }

    /// Longest marks first: "NT$" must be read before "$", "CN¥" before "¥".
    private static let currencyMarks: [([String], String)] = [
        (["US$"], "USD"), (["NT$"], "TWD"), (["HK$"], "HKD"), (["S$"], "SGD"), (["A$", "AU$"], "AUD"),
        (["CA$", "C$"], "CAD"), (["CN¥", "RMB", "元"], "CNY"), (["JP¥", "円"], "JPY"),
        (["₫", "VNĐ", "đ"], "VND"), (["€"], "EUR"), (["£"], "GBP"), (["₩", "원"], "KRW"), (["฿"], "THB"),
        (["$"], "USD"), (["¥"], "JPY"),
    ]

    private static func yen(_ s: String) -> Int? {
        // Some issuers print the sign first (ご利用金額：￥3,280); full-width ￥
        // is not folded, so both signs are dropped before the digits.
        let t = s.drop { "¥￥ 　".contains($0) }
        let digits = t.prefix { $0.isNumber || $0 == "," || $0 == " " }.filter(\.isNumber)
        return Int(digits).flatMap { $0 > 0 ? $0 : nil }
    }

    private static func day(_ s: String, _ calendar: Calendar) -> Date? {
        let parts = s.split { !$0.isNumber }.compactMap { Int($0) }
        guard parts.count >= 3, parts[0] > 2000 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

extension Finance {
    /// A spend already booked for the same tap: same day, same card, same
    /// amount. A card that sends an email and an Apple Pay tap for one
    /// payment hands both over, and the book keeps it once. `besides` leaves
    /// out what came the same way: two ¥500 coffees tapped on one card in a
    /// day are two spends, and only the other channel's copy is the same one.
    /// `only` narrows it to one channel: a card email is the copy of an Apple
    /// Pay tap, never of another email or of a spend typed by hand.
    static func sameSpend(_ data: AppData, amount: Int, account: String, on day: Date,
                          besides source: TransactionSource? = nil,
                          only: TransactionSource? = nil) -> Transaction? {
        let cal = Calendar.book
        return (data.transactions ?? []).first {
            $0.kind == .spend && $0.currency == nil && -$0.amount == amount && $0.source != source
                && (only == nil || $0.source == only)
                && $0.account == account && cal.isDate($0.date, inSameDayAs: day)
        }
    }

    /// The same for a tap in another currency, matched on the figure paid
    /// and not the yen: the yen moves with whatever rate was typed between.
    static func sameSpend(_ data: AppData, paid: Double, currency: String, account: String, on day: Date,
                          besides source: TransactionSource? = nil,
                          only: TransactionSource? = nil) -> Transaction? {
        let cal = Calendar.book
        return (data.transactions ?? []).first {
            $0.kind == .spend && $0.currency == currency && $0.foreignAmount == paid && $0.source != source
                && (only == nil || $0.source == only)
                && $0.account == account && cal.isDate($0.date, inSameDayAs: day)
        }
    }

    /// The account Wallet's card name means, as the book calls it: "楽天カード"
    /// is the Rakuten Card. A name equal to an account's wins; otherwise the
    /// one account whose name holds it or is held by it, then the card of the
    /// issuer the name says. A cash account is matched only by its whole
    /// name. Empty when nothing, or more than one, fits — a
    /// tap booked on the wrong card would be saved as done, so it waits in
    /// To review instead.
    static func account(forWalletCard name: String?, _ data: AppData) -> String {
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return "" }
        let names = data.wallets.map(\.name) + data.cards.map(\.name)
        if let same = names.first(where: { $0.compare(name, options: [.caseInsensitive, .widthInsensitive]) == .orderedSame }) {
            return same
        }
        let fits = names.filter { name.localizedCaseInsensitiveContains($0) || $0.localizedCaseInsensitiveContains(name) }
        guard fits.count <= 1 else { return "" }
        // Wallet holds cards, so a part-match on a card is the card; one on a
        // cash account ("PayPay" inside "PayPayカード") is only a hint, and the
        // issuer's card wins over it.
        if let one = fits.first, data.cards.contains(where: { $0.name == one }) { return one }
        let lower = name.lowercased()
        guard let issuer = CardEmailParser.issuers.first(where: { $0.says.contains { lower.contains($0.lowercased()) } }) else { return "" }
        return CardEmailParser.card(for: CardEmail(date: nil, merchant: "", amount: 0, issuer: issuer.name),
                                    in: data.cards)?.name ?? ""
    }
}
