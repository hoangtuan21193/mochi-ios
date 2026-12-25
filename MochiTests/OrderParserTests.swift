import Foundation
import Testing
@testable import Mochi

/// Order pages read off a screenshot. The layouts are written from general
/// knowledge of each site, not taken from real screenshots: replace a page
/// here with real OCR output as soon as there is one.
struct OrderParserTests {
    static func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        Calendar.book.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // MARK: - Sold

    let mercari = [
        "15:30", "取引画面", "Nikon Z8 ボディ 美品", "¥398,000 送料込み", "取引情報",
        "商品代金 ¥398,000", "販売手数料 ¥39,800", "配送料 ¥1,200", "販売利益 ¥357,000",
        "購入日時 2026年12月20日 15:30", "商品ID m12345678901", "らくらくメルカリ便",
    ]

    @Test func aMercariSaleIsReadWhole() {
        let d = OrderParser.parse(mercari)
        #expect(d.isSale == true)
        #expect(d.name == "Nikon Z8 ボディ 美品")
        #expect(d.price == 398_000)
        #expect(d.fee == 39_800)
        #expect(d.postage == 1_200)
        #expect(d.net == 357_000)
        #expect(d.date == Self.day(2026, 12, 20, 15, 30))
        #expect(d.channel == "Mercari")
        #expect(d.currency == "JPY")
    }

    @Test func spacedWordsAndFullWidthFiguresAreRead() {
        let d = OrderParser.parse(["商 品 代 金 ￥１２，８００", "販 売 手 数 料 （１０％） − ￥ １,２８０", "送 料 ７５０ 円", "販 売 利 益 ￥10, 770"])
        #expect([d.price, d.fee, d.postage, d.net] == [12_800, 1_280, 750, 10_770])
    }

    @Test func aFigureUnderItsLabelBelongsToIt() {
        let d = OrderParser.parse(["販売価格", "¥12,800", "販売手数料 (10%)", "¥1,280", "送料", "¥750", "販売利益", "¥10,770"])
        #expect([d.price, d.fee, d.postage, d.net] == [12_800, 1_280, 750, 10_770])
    }

    @Test func aColumnOfLabelsPairsWithAColumnOfAsManyFigures() {
        let labels = ["商品代金", "販売手数料", "配送料", "販売利益"]
        let d = OrderParser.parse(labels + ["¥12,800", "¥1,280", "¥750", "¥10,770"])
        #expect([d.price, d.fee, d.postage, d.net] == [12_800, 1_280, 750, 10_770])
        // One figure missing: which one is not known, so none is taken.
        let short = OrderParser.parse(labels + ["¥12,800", "¥1,280", "¥10,770"])
        #expect([short.price, short.fee, short.postage, short.net] == [nil, nil, nil, nil])
    }

    @Test func rakumaIsReadAndNamedAsTheBookNamesIt() {
        let page = ["ラクマ", "ノースフェイス ジャケット", "¥8,000 送料込", "販売価格 8,000円", "販売手数料 528円", "送料 750円", "利益 6,722円", "取引開始日 2026/12/18"]
        let d = OrderParser.parse(page, channels: ["Mercari", "楽天ラクマ"])
        #expect(d.isSale == true)
        #expect(d.name == "ノースフェイス ジャケット")
        #expect([d.price, d.fee, d.postage, d.net] == [8_000, 528, 750, 6_722])
        #expect(d.date == Self.day(2026, 12, 18))
        #expect(d.channel == "楽天ラクマ")
        #expect(OrderParser.parse(page).channel == "Rakuma")
    }

    @Test func yahooPagesAreToldApart() {
        let flea = OrderParser.parse(["Yahoo! フリマ", "商品代金 ¥5,000", "販売手数料 ¥250", "配送料 ¥230", "販売利益 ¥4,520"])
        #expect(flea.channel == "PayPay Flea")
        #expect(flea.net == 4_520)
        let auction = OrderParser.parse(["ヤフオク!", "落札価格 10,000円", "落札システム利用料 1,000円", "落札日時 2026年12月1日 22:10"], channels: ["ヤフオク"])
        #expect(auction.channel == "ヤフオク")
        #expect(auction.isSale == true)
        #expect([auction.price, auction.fee, auction.postage, auction.net] == [10_000, 1_000, nil, nil])
        #expect(auction.date == Self.day(2026, 12, 1, 22, 10))
    }

    @Test func ebayInDollarsKeepsItsCurrencyAndCountsPostageTheBuyerPaid() {
        let d = OrderParser.parse([
            "eBay", "Order details", "Sony FE 85mm F1.8 Lens", "Item number: 1234567890", "Date sold: Dec 5, 2026",
            "What your buyer paid", "Item subtotal $350.00", "Shipping $12.50", "Sales tax $25.38", "Order total $387.88",
            "What you earned", "Transaction fees -$46.38", "Shipping label −$12.50", "Order earnings $303.62",
        ])
        #expect(d.isSale == true)
        #expect(d.name == "Sony FE 85mm F1.8 Lens")
        #expect(d.currency == "USD")
        #expect([d.price, d.fee, d.postage, d.net] == [363, 46, 13, 304])
        #expect(d.date == Self.day(2026, 12, 5))
        #expect(d.channel == "eBay")
    }

    @Test func aDollarPageWritesTheMonthFirst() {
        #expect(OrderParser.parse(["Date sold 12/05/2026", "Sold for $20.00"]).date == Self.day(2026, 12, 5))
    }

    @Test func amazonFeesAreAddedUpUnlessOneIsTheTotal() {
        let parts = OrderParser.parse(["Seller Central", "Product charges ¥10,000", "Referral fee -¥800", "Transaction fee -¥100", "Net proceeds ¥9,100"])
        #expect(parts.channel == "Amazon")
        #expect([parts.price, parts.fee, parts.postage, parts.net] == [10_000, 900, 0, 9_100])
        let total = OrderParser.parse(["Product charges ¥10,000", "Referral fee -¥800", "Transaction fee -¥100", "Amazon fees -¥900"])
        #expect(total.fee == 900)
    }

    // MARK: - The sum

    @Test func threeFiguresGiveTheFourth() {
        let price = "商品代金 ¥12,800", fee = "販売手数料 ¥1,280", post = "配送料 ¥750", net = "販売利益 ¥10,770"
        for lines in [[price, fee, post], [price, fee, net], [price, post, net], [fee, post, net]] {
            let d = OrderParser.parse(lines)
            #expect([d.price, d.fee, d.postage, d.net] == [12_800, 1_280, 750, 10_770], "\(lines)")
        }
    }

    @Test func twoFiguresGiveNoThird() {
        let d = OrderParser.parse(["商品代金 ¥12,800", "販売利益 ¥10,770"])
        #expect([d.price, d.fee, d.postage, d.net] == [12_800, nil, nil, 10_770])
    }

    @Test func figuresThatDisagreeAreNotFilledIn() {
        // The fee lost a digit and nothing on the page says so.
        let d = OrderParser.parse(["商品代金 ¥12,800", "販売手数料 ¥128", "配送料 ¥750", "販売利益 ¥10,770"])
        #expect([d.price, d.fee, d.postage, d.net] == [nil, nil, nil, nil])
        #expect(d.isSale == true)
        // The printed rate clears the price and the fee.
        let rate = OrderParser.parse(["商品代金 ¥12,800", "販売手数料 (10%) ¥1,280", "配送料 ¥150", "販売利益 ¥10,770"])
        #expect([rate.price, rate.fee, rate.postage, rate.net] == [12_800, 1_280, nil, nil])
        // More left over than it sold for.
        let more = OrderParser.parse(["商品代金 ¥1,280", "販売手数料 ¥1,280", "販売利益 ¥10,770"])
        #expect(more.price == nil)
    }

    @Test func aBrokenFigureIsWorkedOutFromTheOthersNotReadAsItStands() {
        let d = OrderParser.parse(["商品代金 ¥12,80", "販売手数料 ¥1,280", "配送料 ¥750", "販売利益 ¥10,770"])
        #expect(d.price == 12_800)
    }

    @Test func aFigureWithALetterInItIsNotReadAsHalfAFigure() {
        let d = OrderParser.parse(["商品代金 ¥12,800", "販売手数料 ¥1,280", "配送料 ¥75O", "販売利益 ¥10,770"])
        #expect(d.postage == 750)
        #expect(OrderParser.parse(["商品代金 ¥12,8OO"]).price == nil)
    }

    @Test func aNameOnTwoLinesKeepsTheModel() {
        let d = OrderParser.parse(["取引画面", "発送をしてください", "SONY α7C ボディ", "ブラック 極美品", "¥150,000 送料込み", "購入者情報"])
        #expect(d.name == "SONY α7C ボディ ブラック 極美品")
        #expect(d.isSale == true)
        #expect(d.price == 150_000)
    }

    @Test func aSaleCanLoseMoney() {
        let d = OrderParser.parse(["商品代金 ¥500", "販売手数料 ¥50", "配送料 ¥750", "販売利益 -¥300"])
        #expect(d.net == -300)
    }

    @Test func sentencesAndRemarksAreNotFigures() {
        let d = OrderParser.parse(["販売手数料は販売価格の10%です", "送料込み", "配送料の負担 出品者", "利益率 20%", "商品代金 ¥3,000"])
        #expect([d.price, d.fee, d.postage, d.net] == [3_000, nil, nil, nil])
    }

    // MARK: - Bought

    @Test func aMercariPurchaseTakesWhatWasPaid() {
        let d = OrderParser.parse(["メルカリ", "取引画面", "Canon EF 50mm F1.8", "¥9,800 送料込み", "商品代金 ¥9,800", "支払い金額 ¥9,800",
                                   "支払い方法 クレジットカード", "購入日時 2026/12/10 09:05"])
        #expect(d.isSale == false)
        #expect(d.name == "Canon EF 50mm F1.8")
        #expect(d.price == 9_800)
        #expect([d.fee, d.postage, d.net] == [nil, nil, nil])
        #expect(d.date == Self.day(2026, 12, 10, 9, 5))
    }

    @Test func anAmazonPurchaseSplitsThePostageOffTheTotal() {
        let d = OrderParser.parse(["amazon.co.jp", "注文日 2026年12月3日", "お届け予定日 2026年12月6日", "商品の小計: ￥5,000", "配送料・手数料: ￥410",
                                   "注文合計: ￥5,410", "ご請求額: ￥5,410", "Anker 充電器 65W", "販売: AnkerDirect"])
        #expect(d.isSale == false)
        #expect([d.price, d.postage] == [5_000, 410])
        #expect(d.date == Self.day(2026, 12, 3))
        #expect(d.name == "Anker 充電器 65W")
        #expect(d.channel == "Amazon")
    }

    @Test func severalThingsInOneOrderAddUpToWhatWasPaid() {
        #expect(OrderParser.parse(["商品代金 ¥1,000", "商品代金 ¥2,000", "支払い金額 ¥3,000"]).price == 3_000)
    }

    @Test func pointsUsedComeOffWhatWasPaid() {
        let d = OrderParser.parse(["商品代金 ¥10,000", "送料 ¥500", "ポイント利用 -¥1,000", "支払い金額 ¥9,500"])
        #expect([d.price, d.postage] == [9_000, 500])
    }

    @Test func aPurchaseThatDoesNotAddUpIsLeftToType() {
        let d = OrderParser.parse(["商品代金 ¥10,000", "送料 ¥500", "支払い金額 ¥1,050"])
        #expect(d.isSale == false)
        #expect([d.price, d.postage] == [nil, nil])
    }

    // MARK: - Nothing there

    @Test func aPageThatIsNoOrderGivesNothing() {
        #expect(OrderParser.parse([]).isEmpty)
        let d = OrderParser.parse(["設定", "通知", "ログアウト"])
        #expect(d.isEmpty)
        #expect(d.isSale == nil)
        #expect(d.channel == nil)
    }

    @Test func twoPlacesOrTwoDatesOnOnePageNameNeither() {
        let d = OrderParser.parse(["メルカリ", "ラクマ", "2026/12/01", "2026/12/05", "商品代金 ¥3,000"])
        #expect(d.channel == nil)
        #expect(d.date == nil)
    }

    // MARK: - Which thing in stock

    static func item(_ name: String, sold: Bool = false, keep: Bool = false) -> Item {
        var i = Item(name: name, keep: keep, boughtOn: day(2026, 11, 1), buyPrice: 1_000, cardName: "", estimatedPrice: 0, plannedChannel: "")
        if sold { i.sale = SaleRecord(price: 1, channel: "", net: 1, date: day(2026, 12, 1)) }
        return i
    }

    static func match(_ name: String, _ stock: [String]) -> String? {
        OrderParser.match(name, in: stock.map { item($0) })?.name
    }

    @Test(arguments: [
        ("【美品】ニコン Z8 ボディ 元箱付き", ["Nikon Z8", "Nikon Z6", "Canon R8"], "Nikon Z8"),
        ("Nikon Z 8 body", ["Nikon Z8", "Nikon Z6"], "Nikon Z8"),
        ("ソニーα7C ブラック", ["Sony α7", "Sony α7C"], "Sony α7C"),
        ("SONY FE 24-70mm F2.8 GM", ["Sony 24-70 f/2.8", "Sony 70-200 f/2.8"], "Sony 24-70 f/2.8"),
        ("iPhone15 Pro 128GB", ["iPhone 15 128GB", "iPhone 15 Pro 128GB", "iPhone 15 Pro 256GB"], "iPhone 15 Pro 128GB"),
        ("Nikon Z8 充電器", ["Nikon Z8", "Nikon Z8 充電器"], "Nikon Z8 充電器"),
        ("ノースフェイス ジャケット M", ["ジャケット", "スニーカー"], "ジャケット"),
    ])
    func theListingFindsItsItem(_ listing: String, _ stock: [String], _ expected: String) {
        #expect(Self.match(listing, stock) == expected)
    }

    /// Lines as Vision read them off a drawn order page.
    @Test func aNameKeepsTheEndThatWrappedAndLeavesAMisreadHeadingOut() {
        let sold = ["取引画面", "Nintendo Switch 有機ELモデル ホワイ", "ト", "¥29,800 送料込み", "商品代金 ¥29,800",
                    "販売手数料 ¥2,980", "配送料 ¥750", "販売利益 ¥26,070"]
        #expect(OrderParser.parse(sold).name == "Nintendo Switch 有機ELモデル ホワイト")
        let bought = ["腾入した商品", "Canon EF 50mm F1.4 USM", "商品代金 ¥26,000", "クーポン -￥500", "支払い金額 ¥25,500"]
        #expect(OrderParser.parse(bought).name == "Canon EF 50mm F1.4 USM")
    }

    @Test func nothingIsProposedWhenTwoFitOrNoneDoes() {
        #expect(Self.match("Nikon Z8 ボディ", ["Nikon Z8", "Nikon Z8"]) == nil)
        #expect(Self.match("Sony α7 III", ["Sony α7"]) == nil)
        #expect(Self.match("Nikon Z8", ["Canon R8", "Nikon 70-200 f2.8"]) == nil)
        #expect(Self.match("【】", ["Nikon Z8"]) == nil)
        #expect(Self.match("Nikon Z8", []) == nil)
    }

    @Test func onlyThingsInStockAreProposed() {
        let items = [Self.item("Nikon Z8", sold: true), Self.item("Nikon Z8", keep: true), Self.item("Nikon Z8")]
        #expect(OrderParser.match("Nikon Z8", in: items)?.id == items[2].id)
        #expect(OrderParser.match("Nikon Z8", in: Array(items.prefix(2))) == nil)
    }
}
