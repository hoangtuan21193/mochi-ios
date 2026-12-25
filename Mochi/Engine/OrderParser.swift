import Foundation

/// What a screenshot of a marketplace order says. Everything is optional: a
/// field the page does not print, or prints in a way that does not add up,
/// is left for the user to type.
struct OrderDraft: Equatable {
    /// true on a page of something sold, false on a purchase, nil when the
    /// page says neither.
    var isSale: Bool? = nil
    var name: String? = nil
    /// Sold: what the buyer paid for it. Bought: what was paid, without the
    /// postage when `postage` holds it, so the two together left the account.
    var price: Int? = nil
    var fee: Int? = nil
    var postage: Int? = nil
    /// What arrives after the fee and the postage. Only on a sale.
    var net: Int? = nil
    var date: Date? = nil
    var channel: String? = nil
    /// "JPY", "USD"… as the figures are printed. The figures are never
    /// converted: an eBay page in dollars must not fill a form in yen.
    var currency: String? = nil

    var isEmpty: Bool { name == nil && price == nil && fee == nil && postage == nil && net == nil && date == nil }
}

/// Reads an order page off the lines OCR gives, top to bottom. Pure.
///
/// The words and layouts here come from general knowledge of these sites, not
/// from real screenshots: none was at hand when this was written. When a real
/// page reads wrong, add its lines to `OrderParserTests` and the word here.
enum OrderParser {

    /// `channels`: the names the book already uses for places to sell, so
    /// メルカリ lands on the user's own "Mercari".
    static func parse(_ raw: [String], channels: [String] = [], calendar: Calendar = .book) -> OrderDraft {
        let lines = raw.map { ReceiptParser.normalise($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var d = OrderDraft()
        d.currency = ReceiptParser.currency(in: lines)
        let read = lines.map { classify($0, wholeYen: d.currency != "USD" && d.currency != "EUR") }
        let figures = pair(read)
        d.isSale = isSale(lines, figures)
        // With no word either way, a page with a total to pay is worked out
        // as a purchase: that reading needs no fee.
        if d.isSale ?? !figures.contains(where: { $0.kind == .total }) {
            solveSale(figures, header: headerPrice(read), into: &d)
        } else {
            solvePurchase(figures, into: &d)
        }
        d.date = date(in: lines, calendar: calendar)
        d.name = name(in: lines, read)
        d.channel = channel(in: lines.filter { d.name?.contains($0) != true }, known: channels)
        return d
    }

    // MARK: - Labels

    private enum Kind {
        case price, fee, postage, net, total
        /// "Shipping" on an English page: what the buyer pays for it, which on
        /// a sale is money in and not the seller's postage.
        case charged
        /// Taken off what a buyer pays: points used, a coupon.
        case discount
        /// Put on top of it: a convenience-store fee.
        case extra
        case tax
    }

    /// Words as printed, spaces and case dropped. The longest that a line
    /// starts with wins, so 配送料割引 is a discount and not postage.
    private static let labels: [(word: String, kind: Kind)] = {
        let table: [(Kind, [String])] = [
            (.price, ["商品代金", "販売価格", "販売金額", "商品価格", "商品金額", "商品の価格", "商品の小計", "商品小計", "小計", "価格",
                      "落札価格", "落札金額",
                      "itemsubtotal", "subtotal", "itemprice", "itemtotal", "items", "item(s)subtotal", "soldfor", "soldprice", "saleprice",
                      "winningbid", "productcharges", "productsales"]),
            (.fee, ["販売手数料", "落札システム利用料", "システム利用料", "出品手数料", "成約手数料", "amazon手数料", "手数料",
                    "transactionfees", "transactionfee", "finalvaluefee", "finalvaluefees", "adfee", "adfees", "promotedlistingsfee",
                    "internationalfee", "regulatoryoperatingfee", "referralfee", "referralfees", "sellingfees", "amazonfees",
                    "ebayfees", "totalfees", "fees"]),
            (.postage, ["配送料・手数料", "配送料", "送料", "配送費", "運賃", "shippinglabel", "shippinglabels", "postagelabel", "shippinglabelcost"]),
            (.charged, ["shipping&handling", "shippingandhandling", "postage&packaging", "postageandpackaging", "shipping", "postage", "shippingcharges"]),
            (.net, ["販売利益", "利益", "受取金額", "受け取り金額", "受取り金額", "入金予定額", "入金額",
                    "orderearnings", "netproceeds", "totalproceeds", "yourproceeds", "youearned", "yourearnings", "netearnings", "net"]),
            (.total, ["支払い金額", "お支払い金額", "支払金額", "お支払金額", "支払い合計", "お支払い合計", "支払合計", "お支払合計",
                      "ご請求額", "ご請求金額", "請求額", "請求金額", "注文合計", "ご注文合計", "購入金額", "合計金額", "合計",
                      "ordertotal", "grandtotal", "totalpaid", "amountpaid", "amountcharged", "youpaid", "total"]),
            (.discount, ["ポイント利用", "ポイント使用", "ポイント消費", "利用ポイント", "使用ポイント", "amazonポイント", "クーポン", "割引", "値引",
                         "注文割引", "配送料割引", "送料割引", "discount", "coupon", "promotion", "promotionapplied", "giftcard", "freeshipping", "pointsused"]),
            (.extra, ["支払手数料", "支払い手数料", "お支払い手数料", "決済手数料", "コンビニ手数料", "代引手数料", "代金引換手数料"]),
            (.tax, ["salestax", "tax", "estimatedtax", "vat", "importcharges"]),
        ]
        return table.flatMap { kind, words in words.map { ($0, kind) } }.sorted { $0.word.count > $1.word.count }
    }()

    /// What follows a word when it is a sentence or another word and not a
    /// label: 送料込み, 販売手数料は, 送料の負担, 利益率.
    private static let notAfterLabel = Set("込無はがをのにで率負別")

    private struct Figure {
        let kind: Kind
        let label: String
        let value: Double
        /// "(10%)" printed beside a fee.
        var rate: Double? = nil
    }

    private enum Line {
        case figure(Figure)
        case label(Kind, String, rate: Double?)
        /// A figure alone. `listing`: with 送料込み beside it, which is how a
        /// listing prints its own price.
        case bare(Double, listing: Bool)
        case other
    }

    private static func classify(_ line: String, wholeYen: Bool) -> Line {
        let text = compact(line)
        guard let (word, kind) = labels.first(where: { starts(text, with: $0.word) }) else {
            let stripped = plain(text)
            guard let v = amount(in: stripped, alone: true, wholeYen: wholeYen) else { return .other }
            let listing = ["送料込", "着払", "送料別", "送料無料"].contains { text.contains($0) }
            return .bare(v, listing: listing)
        }
        let after = String(text.dropFirst(word.count))
        let rate = after.firstMatch(of: #/(\d{1,2}(?:\.\d+)?)%/#).flatMap { Double($0.1) }
        let rest = plain(after)
        if let v = amount(in: rest, alone: false, wholeYen: wholeYen) {
            return .figure(Figure(kind: kind, label: word, value: v, rate: rate))
        }
        // The small (i) or ? beside a label is read as a letter or a mark.
        return rest.isEmpty || rest == "i" ? .label(kind, word, rate: rate) : .other
    }

    private static func starts(_ text: String, with word: String) -> Bool {
        guard text.hasPrefix(word) else { return false }
        guard let next = text.dropFirst(word.count).first else { return true }
        if notAfterLabel.contains(next) { return false }
        // "Net" is not "Network", "Shipping" is not "Shipping to".
        return !(word.last!.isASCII && next.isASCII && next.isLetter)
    }

    /// Folded, with the gaps OCR leaves closed ("販 売 手 数 料", "¥12, 800")
    /// except between two digits, and bullets before the first word dropped.
    private static func compact(_ line: String) -> String {
        var t = ReceiptParser.fold(line)
        t = t.replacing(#/(\d)\s*([.,])\s*(?=\d)/#) { "\($0.1)\($0.2)" }
        t = t.replacing(#/(?:us|\bc|\bau)\s*\$/#, with: "$").replacing(#/\bjpy(?![a-z])/#, with: "¥").replacing(#/\busd(?![a-z])/#, with: "$")
        t = t.replacing(#/(\D)\s+|\s+(?=\D)/#) { $0.1.map(String.init) ?? "" }
        return String(t.drop { "・•●○◎■□>*:".contains($0) })
    }

    /// Without what sits around a figure and is not one: the percentage, a
    /// bracket holding no money, the tax and postage remarks.
    private static func plain(_ text: String) -> String {
        text.replacing(#/\([^)$¥円]*\)/#, with: "")
            .replacing(#/\d+(?:\.\d+)?%/#, with: "")
            .replacing(#/税込み?|送料込み?|送料無料|送料別|着払い?/#, with: "")
            .trimmingCharacters(in: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "¥$€£-−–—▲△")).inverted)
    }

    // MARK: - Figures

    /// The first figure with a currency beside it, or the whole text when it
    /// is nothing but a figure. A bare number inside other words is a size, a
    /// count or an order number, never money.
    private static func amount(in text: String, alone: Bool, wholeYen: Bool) -> Double? {
        let sign = "[-−–—▲△]?"
        // A digit OCR took for a letter ("¥75O") leaves half a figure: not read.
        let money = "\(sign)\\s*[¥$€£]\\s*\(sign)\\s*\\d[\\d.,]*(?![\\d.,a-z])(?:円|-)?|\(sign)\\s*\\d[\\d.,]*\\s*円"
        let bare = "\(sign)\\d[\\d.,]*"
        let token: String
        if text.range(of: "^(?:\(money)|\(bare))$", options: .regularExpression) != nil { token = text }
        else if !alone, let r = text.range(of: money, options: .regularExpression) { token = String(text[r]) }
        else { return nil }

        guard let r = token.range(of: #"\d[\d.,]*"#, options: .regularExpression) else { return nil }
        let number = token[r].trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
        // "12,80" or "12,8000" lost or gained a digit: not read rather than
        // read as twelve yen.
        guard number.wholeMatch(of: #/(?:\d{1,3}(?:[.,]\d{3})+|\d{1,7})(?:[.,]\d{1,2})?/#) != nil,
              let v = ReceiptParser.exactUnits(number), !wholeYen || v == v.rounded() else { return nil }
        return token[..<r.lowerBound].contains { "-−–—▲△".contains($0) } ? -v : v
    }

    /// A label and its figure, on one line or the figure below. Labels in a
    /// block with their figures in a block after them (two columns read one
    /// after the other) go together in order, but only when there are as many
    /// of one as of the other: otherwise which is whose is a guess.
    private static func pair(_ lines: [Line]) -> [Figure] {
        var out: [Figure] = []
        var i = 0
        while i < lines.count {
            if case .figure(let f) = lines[i] { out.append(f) }
            var waiting: [(Kind, String, Double?)] = []
            while i < lines.count, case .label(let k, let w, let rate) = lines[i] { waiting.append((k, w, rate)); i += 1 }
            guard !waiting.isEmpty else { i += 1; continue }
            var values: [Double] = []
            while i < lines.count, case .bare(let v, _) = lines[i] { values.append(v); i += 1 }
            if values.count == waiting.count {
                for (l, v) in zip(waiting, values) { out.append(Figure(kind: l.0, label: l.1, value: v, rate: l.2)) }
            }
        }
        return out
    }

    private static func headerPrice(_ lines: [Line]) -> Double? {
        let found = unique(lines.compactMap { if case .bare(let v, true) = $0 { v } else { nil } })
        return found.count == 1 ? found[0] : nil
    }

    /// In the order found, a figure repeated once.
    private static func unique(_ values: [Double]) -> [Double] {
        values.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private static func same(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.005 }

    private static func whole(_ v: Double?) -> Int? { v.map { Int($0.rounded()) } }

    // MARK: - Working it out

    /// price − fee − postage = net. The page prints all four, so three give
    /// the fourth, and four that disagree hold a misread.
    private static func solveSale(_ figures: [Figure], header: Double?, into d: inout OrderDraft) {
        func values(_ k: Kind) -> [Double] { unique(figures.filter { $0.kind == k }.map { k == .net ? $0.value : abs($0.value) }) }
        let printed = values(.price).isEmpty ? [header].compactMap { $0 } : values(.price)
        let postages = values(.postage), nets = values(.net), totals = values(.total)
        let taxes = values(.tax), charged = values(.charged)

        // Several fees are added up, unless one of them is the total already.
        let feeLines = figures.filter { $0.kind == .fee }
        let perLabel = Dictionary(feeLines.map { ($0.label, abs($0.value)) }, uniquingKeysWith: { a, _ in a }).values
        let feeSum = perLabel.reduce(0, +), largest = perLabel.max() ?? 0
        let fees = perLabel.isEmpty ? [] : unique(same(feeSum, largest * 2) ? [largest] : [feeSum, largest])

        // What the buyer paid may be printed with the postage they paid and
        // the tax the site keeps. Only a sum that agrees picks among them.
        var prices = printed
        for p in printed { prices += charged.map { p + $0 } }
        for t in totals { prices += [t] + taxes.map { t - $0 } }
        prices = unique(prices)

        func set(_ p: Double?, _ f: Double?, _ s: Double?, _ n: Double?) {
            d.price = whole(p); d.fee = whole(f); d.postage = whole(s); d.net = whole(n)
        }

        for n in nets {
            for p in prices {
                for f in fees {
                    // No postage line and nothing left over: none was paid.
                    for s in postages.isEmpty ? [0] : postages where same(p - f - s, n) { return set(p, f, s, n) }
                }
            }
        }

        let p = printed.count == 1 ? printed[0] : nil
        let f = fees.first
        let s = postages.count == 1 ? postages[0] : nil
        let n = nets.count == 1 ? nets[0] : nil
        // More than one figure could be the price, so the sum has no answer.
        let onePrice = prices.count == 1

        switch (p, f, s, n) {
        case let (p?, f?, s?, _?):
            guard onePrice else { return set(p, f, s, nil) }
            // One of the four is misread. The rate printed beside the fee can
            // clear the price and the fee; otherwise nothing says which.
            let rate = feeLines.count == 1 ? feeLines[0].rate : nil
            if let rate, abs(p * rate / 100 - f) <= 1 { return set(p, f, nil, nil) }
            return set(nil, nil, nil, nil)
        case let (nil, f?, s?, n?) where printed.isEmpty: return set(n + f + s, f, s, n)
        case let (p?, nil, s?, n?) where onePrice:
            return p - s - n >= 0 ? set(p, p - s - n, s, n) : set(nil, nil, nil, nil)
        case let (p?, f?, nil, n?) where onePrice && postages.isEmpty:
            return p - f - n >= 0 ? set(p, f, p - f - n, n) : set(nil, nil, nil, nil)
        case let (p?, f?, s?, nil) where onePrice && nets.isEmpty: return set(p, f, s, p - f - s)
        default: break
        }
        // Too few to check: still, neither the fee nor what is left can be
        // more than the price.
        if let p, (f ?? 0) >= p || (onePrice && (n ?? 0) > p) { return set(nil, nil, nil, nil) }
        set(p, f, s, n)
    }

    /// goods + postage + extras − points and coupons = what was paid.
    private static func solvePurchase(_ figures: [Figure], into d: inout OrderDraft) {
        func values(_ k: [Kind]) -> [Double] { unique(figures.filter { k.contains($0.kind) }.map { abs($0.value) }) }
        func sum(_ k: Kind) -> Double { values([k]).reduce(0, +) }
        let goods = values([.price])
        let postages = values([.postage, .charged])
        let postage = postages.count == 1 ? postages[0] : nil

        // 支払 and 請求 are what left the account; 合計 may be before points.
        let totals = figures.filter { $0.kind == .total }
        let strong = totals.filter { l in ["支払", "請求", "paid", "charged", "grand"].contains { l.label.contains($0) } }
        let paidFigures = unique((strong.isEmpty ? totals : strong).map { abs($0.value) })

        guard !paidFigures.isEmpty else {
            // No total to hold them against: only what is printed, and not a
            // price that something still comes off.
            if goods.count == 1, sum(.discount) == 0 { d.price = whole(goods[0] + sum(.extra)); d.postage = whole(postage) }
            return
        }
        guard paidFigures.count == 1 else { return }
        let paid = paidFigures[0]
        // Several things in one order: each printed, and one total.
        let explained = (goods + [goods.reduce(0, +)]).contains { same($0 + (postage ?? 0) + sum(.extra) + sum(.tax) - sum(.discount), paid) }
        if goods.isEmpty || explained {
            // Points can pay for more than the goods; then the split is moot.
            if let postage, paid > postage { d.price = whole(paid - postage); d.postage = whole(postage) }
            else { d.price = whole(paid) }
        } else if goods.contains(where: { same($0, paid) }) {
            // Two figures agree, so the postage is the odd one out.
            d.price = whole(paid)
        }
    }

    // MARK: - Sold or bought

    private static let soldWords = ReceiptWords(["購入者情報", "購入者の情報", "落札者情報", "発送をしてください", "商品を発送してください", "発送してください", "売れました",
                                                 "販売履歴", "出品した商品", "販売済みの商品", "ship by", "date sold", "sold on", "buyer paid",
                                                 "what your buyer paid", "order earnings", "seller central"])
    private static let boughtWords = ReceiptWords(["支払い金額", "支払金額", "ご請求額", "ご請求金額", "支払い方法", "支払方法", "注文日", "お届け先", "出品者情報",
                                                   "購入履歴", "購入した商品", "order placed", "you paid", "payment method", "purchase history", "sold by", "grand total"])

    private static func isSale(_ lines: [String], _ figures: [Figure]) -> Bool? {
        // Only the seller's page prints what the site takes and what is left.
        // A bare 手数料 may be the buyer's, so it settles nothing.
        if figures.contains(where: { $0.kind == .net || ($0.kind == .fee && !["手数料", "fees"].contains($0.label)) }) { return true }
        let folded = lines.map(ReceiptParser.fold)
        let sold = folded.contains(where: soldWords.found), bought = folded.contains(where: boughtWords.found)
        return sold == bought ? nil : sold
    }

    // MARK: - Date

    /// Best first: the day it was bought is the day it was sold.
    private static let dateWords = ["購入日時", "購入日", "落札日時", "落札日", "注文日時", "注文日", "販売日", "取引開始", "取引日", "終了日時", "取引完了",
                                    "datesold", "soldon", "orderplaced", "orderdate", "purchasedate", "purchasedon", "orderedon", "datepaid", "paidon"]
    private static let otherDates = ["お届け", "配達", "到着", "期限", "発送", "入金", "振込", "shipby", "deliver", "arriv", "estimated", "payout"]

    private static func date(in lines: [String], calendar: Calendar) -> Date? {
        let texts = lines.map(compact)
        // A dollar page writes the month first, and the line alone does not say so.
        let dollars = lines.contains { $0.contains("$") } ? ["$"] : []
        func read(_ found: [String]) -> Date? { ReceiptParser.date(in: found + dollars, calendar: calendar) }
        for word in dateWords {
            for (i, t) in texts.enumerated() where t.contains(word) {
                if let d = read([lines[i]]) ?? read(Array(lines[(i + 1)...].prefix(1))) { return d }
            }
        }
        let rest = zip(lines, texts).filter { _, t in !otherDates.contains { t.contains($0) } }.compactMap { read([$0.0]) }
        guard let first = rest.first, rest.allSatisfy({ calendar.isDate($0, inSameDayAs: first) }) else { return nil }
        return first
    }

    // MARK: - Where

    /// How each place is written on its own pages, spaces dropped. The first
    /// spelling is one `ListingReader` knows, so a shared page and a
    /// screenshot name the same place.
    private static let places: [(spellings: [String], words: [String])] = [
        (["メルカリ"], ["メルカリ", "mercari"]),
        (["ラクマ", "楽天ラクマ"], ["ラクマ", "rakuma"]),
        (["Yahoo!フリマ", "PayPayフリマ"], ["yahoo!フリマ", "yahooフリマ", "ヤフーフリマ", "paypayフリマ"]),
        (["ヤフオク!", "Yahoo!オークション", "ヤフオク"], ["ヤフオク", "yahoo!オークション", "yahooオークション", "落札システム利用料"]),
        (["Amazon"], ["amazon", "アマゾン", "sellercentral"]),
        (["eBay"], ["ebay"]),
        (["楽天市場"], ["楽天市場"]),
    ]

    private static func channel(in lines: [String], known: [String]) -> String? {
        let text = lines.map(compact).joined(separator: "\n")
        let found = places.filter { $0.words.contains { text.contains($0) } }
        guard found.count == 1 else { return nil }
        let names = found[0].spellings.map { ListingReader.shopName(site: $0, host: nil, known: known) }
        return names.first(where: known.contains) ?? names[0]
    }

    // MARK: - Name

    private static let nameLabels = ["商品名", "itemname", "productname", "itemtitle"]
    /// The page's own words, which sit where a name could. "した商品" alone,
    /// since Vision reads the 購 of 購入した商品 as another character.
    private static let pageWords = ReceiptWords(["取引", "発送を", "発送して", "発送通知", "発送済", "発送期限", "発送方法", "購入者", "購入日", "購入履歴", "購入した", "した商品", "出品者",
                                                 "出品した", "落札者", "注文", "商品情報", "商品の情報", "商品id", "お届け", "支払", "評価", "メッセージ", "配送", "販売済", "販売履歴",
                                                 "売り切れ", "売却済", "詳細", "売上", "領収書", "数量", "コンディション", "商品の状態", "ください", "ました", "ます。",
                                                 "sold", "order", "orders", "buyer", "seller", "payment", "shipping", "ship", "paid", "earnings", "earned",
                                                 "delivered", "arriving", "invoice", "quantity", "qty", "asin", "sku", "condition", "item number", "details", "summary"])
    /// A line that stands right under the name of the thing.
    private static let underName = ["販売:", "出品者:", "コンディション:", "soldby", "condition:", "asin", "sku", "itemnumber", "itemid", "商品id"]

    private static func name(in lines: [String], _ read: [Line]) -> String? {
        let texts = lines.map(compact)

        func usable(_ i: Int) -> Bool {
            guard case .other = read[i] else { return false }
            return isName(lines[i])
        }
        /// A long name wraps onto a second line, and the model is on the first.
        func ending(at i: Int) -> String {
            i > 0 && usable(i - 1) ? lines[i - 1] + " " + lines[i] : lines[i]
        }
        for (i, t) in texts.enumerated() {
            guard let label = nameLabels.first(where: t.hasPrefix) else { continue }
            if t.count > label.count + 1 {
                // The words after the label as printed, not as folded.
                let after = lines[i].split(separator: #/[:\s]+/#, maxSplits: 1).last.map(String.init) ?? ""
                if !after.isEmpty, compact(after) != t { return after }
            } else if i + 1 < lines.count, case .other = read[i + 1] { return lines[i + 1] }
        }
        for (i, t) in texts.enumerated() where i > 0 && underName.contains(where: t.hasPrefix) && usable(i - 1) { return ending(at: i - 1) }

        // Otherwise it stands above the first money on the page, or beside it.
        for (i, l) in read.enumerated() {
            if case .other = l {
                guard let r = lines[i].range(of: #"[¥$€£]\s*\d|\d[\d.,]*\s*円"#, options: .regularExpression) else { continue }
                let before = lines[i][..<r.lowerBound].trimmingCharacters(in: .whitespaces)
                if isName(before) { return before }
            }
            guard let last = (0..<i).last(where: usable) else { return nil }
            // The end of a word that wrapped: "ホワイ", then "ト" on its own.
            if last + 1 < i, case .other = read[last + 1], (1...2).contains(texts[last + 1].count),
               lines[last + 1].allSatisfy(\.isLetter) { return ending(at: last) + lines[last + 1] }
            return ending(at: last)
        }
        return nil
    }

    private static func isName(_ line: String) -> Bool {
        let text = compact(line)
        let letters = line.unicodeScalars.filter(CharacterSet.letters.contains).count
        let japanese = line.unicodeScalars.contains { $0.value >= 0x3040 }
        return letters >= (japanese ? 2 : 3)
            && !pageWords.found(in: ReceiptParser.fold(line))
            && !places.contains { $0.words.contains(text) }
            && ReceiptParser.date(in: [line], calendar: .book) == nil
    }

    // MARK: - Which thing in stock

    /// The thing in stock a listing's name most likely is. A listing says more
    /// than the book does ("【美品】ニコン Z8 ボディ 元箱付き" for "Nikon Z8"), so
    /// the item's words are looked for in it: every one with a digit has to be
    /// there, since that is the model. nil when nothing fits, or two fit
    /// equally — two of the same thing are the user's to tell apart.
    static func match(_ name: String, in items: [Item]) -> Item? {
        let stock = items.filter { !$0.isSold && !$0.keep }
        let key = Finance.searchKey(name)
        guard !key.isEmpty else { return nil }
        let listing = words(name)
        // Words run together two at a time, so "Z 8" answers "Z8".
        let texts = listing + zip(listing, listing.dropFirst()).map { $0 + $1 }

        var best: [Item] = [], bestScore = (found: 0, missing: 0)
        for item in stock {
            guard let score = score(words(item.name), listing: listing, texts: texts) else { continue }
            let order = (score.found, -score.missing), top = (bestScore.found, -bestScore.missing)
            if best.isEmpty || order > top { best = [item]; bestScore = score }
            else if order == top { best.append(item) }
        }
        // Written the same way settles it over one that only scores the same.
        let exact = best.filter { Finance.searchKey($0.name) == key }
        let left = exact.isEmpty ? best : exact
        return left.count == 1 ? left[0] : nil
    }

    /// An "iPhone 15 Pro" is not an "iPhone 15", in either direction.
    private static let variants: Set<String> = ["ii", "iii", "iv", "pro", "max", "plus", "ultra", "mini"]

    private static func score(_ item: [String], listing: [String], texts: [String]) -> (found: Int, missing: Int)? {
        guard variants.intersection(item) == variants.intersection(listing) else { return nil }
        var found = 0, missing = 0, model = false
        for w in Set(item) {
            let digits = w.contains(where: \.isNumber)
            if texts.contains(where: { holds($0, w) }) {
                found += w.count
                if digits, w.contains(where: \.isLetter) { model = true }
            } else if digits { return nil } else { missing += w.count }
        }
        // The brand may be written ニコン on one side, so a model is enough.
        return found > 0 && (model || found >= missing) ? (found, missing) : nil
    }

    /// `word` inside `text` as a word of its own: the 7 of "a7" is not in
    /// "a72", nor "a7" in "a7c", but "200" is in "f200mm".
    private static func holds(_ text: String, _ word: String) -> Bool {
        func latin(_ c: Character) -> Bool { c.isASCII && c.isLetter }
        let hasDigit = word.contains(where: \.isNumber), mixed = hasDigit && word.contains(where: \.isLetter)
        // One or two Latin letters are found in anything.
        let strictLetters = mixed || (!hasDigit && word.count < 3)
        func clash(_ edge: Character, _ next: Character?) -> Bool {
            guard let next else { return false }
            if edge.isNumber, next.isNumber { return true }
            return strictLetters && latin(next) && (latin(edge) || edge.isNumber)
        }
        var from = text.startIndex
        while let r = text.range(of: word, range: from..<text.endIndex) {
            let before = r.lowerBound > text.startIndex ? text[text.index(before: r.lowerBound)] : nil
            let after = r.upperBound < text.endIndex ? text[r.upperBound] : nil
            if !clash(word.first!, before), !clash(word.last!, after) { return true }
            from = text.index(after: r.lowerBound)
        }
        return false
    }

    /// A name's words, folded as `Finance.searchKey` folds them but keeping
    /// letters and digits in their order: "FE 24-70mm F/2.8 GM II" →
    /// fe, 2470, f28, gm, ii.
    private static func words(_ name: String) -> [String] {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "α", with: "a")
            .split { $0.isWhitespace || "【】[]()「」『』,、。・|+★☆!".contains($0) }
            .flatMap { part in
                String(part.filter { $0.isLetter || $0.isNumber })
                    .replacing(#/(\d)mm/#) { "\($0.1) " }
                    .replacing(#/(\d)(iii|ii|iv|pro|max|plus|ultra|mini)(?![a-z])/#) { "\($0.1) \($0.2)" }
                    .split(separator: " ").map(String.init)
            }
    }
}
