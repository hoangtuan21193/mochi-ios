import Foundation

/// A demo book: a couple in Tokyo who buy things and sell them on. Two
/// people's cards, stock listed, not listed and gone old, a sale in each of
/// the last eight months (one at a loss, one with some money given back, one
/// that came back), the boxes and tape it takes, and the household around it.
/// Dates are relative to the day it is loaded, so the book always looks current.
/// Loaded from Settings → Load a sample book, or `-demo 1` at launch.
extension AppData {
    static var sample: AppData { sample(now: .now) }

    /// The book as it would be loaded at `now`, so a test can walk the year:
    /// what falls in which month depends on the day.
    static func sample(now: Date) -> AppData {
        let cal = Calendar.book
        let today = cal.startOfDay(for: now)
        func ago(_ days: Int, _ hour: Int = 12) -> Date {
            cal.date(bySettingHour: hour, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -days, to: today)!)!
        }
        func monthsAgo(_ m: Int) -> Date { cal.date(byAdding: .month, value: -m, to: today)! }
        func days(_ n: Int, from d: Date) -> Date { cal.date(byAdding: .day, value: n, to: d)! }
        /// The `day` of the month `back` months ago, never later than now: on
        /// the 1st this month's sales are today's.
        func sold(_ back: Int, _ day: Int) -> Date {
            min(now, cal.date(byAdding: .hour, value: 12, to: Finance.date(day: day, in: monthsAgo(back)))!)
        }

        var a = AppData()
        a.schemaVersion = 2
        // Already a seller's book: nothing for the first launch to add to it.
        a.sellerBook = true
        a.owners = [Owner(id: "me", name: "Me"), Owner(id: "linh", name: "Linh")]
        a.spendingCategories = SpendingCategory.defaults

        // The book started keeping transactions 70 days ago; the balances
        // below were what the bank said then. What was bought or sold before
        // it is on the item only.
        let start = ago(70, 0)
        a.ledgerStart = start
        a.wallets = [
            Wallet(name: "SMBC bank", balance: 240_000, note: "salary comes in here"),
            Wallet(name: "PayPay", balance: 18_000, note: "shops and Yahoo!フリマ"),
            Wallet(name: "Cash", balance: 25_000),
            // Linh's bank pays Linh's card; it is short this round, which is
            // what Home's move suggestion is for.
            // ¥83,000 when the book started; the ¥52,000 statement typed on the
            // card has left it since, leaving ¥31,000 today.
            Wallet(name: "MUFG", balance: 83_000, note: "Linh", ownerID: "linh"),
            // Sales wait here until withdrawn to SMBC.
            Wallet(name: "Mercari", balance: 21_400, note: "sales, not withdrawn",
                   payoutTo: "SMBC bank", payoutFee: 200, payoutDays: 3),
            Wallet(name: "Yahoo!フリマ", balance: 0, note: "sales, not withdrawn",
                   payoutTo: "SMBC bank", payoutFee: 100, payoutDays: 3),
        ]
        a.pointWallets = [
            PointWallet(name: "PayPay points", points: 8_200, spendAnywhere: true),
            PointWallet(name: "Rakuten points", points: 10_220, note: "expires monthly"),
        ]
        a.cards = [
            CreditCard(name: "Rakuten Card", dueDay: 10, debt: 96_000, closingDay: 15, payFrom: "SMBC bank", last4: "1234"),
            CreditCard(name: "SMBC Card", dueDay: 26, debt: 112_000, closingDay: 31, payFrom: "SMBC bank", last4: "5678"),
            CreditCard(name: "JCB Card W", dueDay: 10, debt: 52_000, ownerID: "linh", closingDay: 15, payFrom: "MUFG", last4: "4321"),
        ]
        a.channels = [
            SalesChannel(name: "Mercari", rate: 10, searchURL: "https://jp.mercari.com/search?keyword={item}&status=sold_out"),
            SalesChannel(name: "Yahoo!フリマ", rate: 5),
            SalesChannel(name: "Rakuma", rate: 6.6, searchURL: "https://fril.jp/s?query={item}&transaction=soldout"),
            SalesChannel(name: "Amazon", rate: 10, fixedFee: 100),
        ]
        a.categories = [
            Category(name: "Cameras", attributes: [AttributeSpec(name: "Shutter count", kind: .number, unit: "shots"),
                                                   AttributeSpec(name: "Box and charger", kind: .bool)]),
            Category(name: "Phones", attributes: [AttributeSpec(name: "Battery health", kind: .number, unit: "%")]),
            Category(name: "Computers", attributes: [AttributeSpec(name: "Battery cycles", kind: .number, unit: "cycles")]),
            Category(name: "Audio", attributes: []),
            Category(name: "Games", attributes: []),
            Category(name: "Clothes", attributes: []),
            Category(name: "Home", attributes: []),
        ]
        a.recurring = [
            Recurring(name: "Salary", amount: 312_000, kind: "income", category: "salary", day: 25, paidBy: "SMBC bank"),
            Recurring(name: "Rent", amount: 85_000, kind: "expense", category: "rent", day: 27, paidBy: "SMBC Card", business: false),
            Recurring(name: "Trunk room", amount: 6_600, kind: "expense", category: "other", day: 5, paidBy: "Rakuten Card", business: true),
            Recurring(name: "Electricity", amount: 9_800, kind: "expense", category: "utility", day: 20, paidBy: "SMBC bank", business: false),
            Recurring(name: "Netflix", amount: 1_590, kind: "expense", category: "subscription", day: 8, paidBy: "SMBC Card", business: false),
            Recurring(name: "Kindle Unlimited", amount: 980, kind: "expense", category: "subscription",
                      day: cal.component(.day, from: days(3, from: today)), paidBy: "Rakuten Card", business: false),
            Recurring(name: "Duolingo", amount: 4_440, kind: "expense", category: "subscription", day: 2, paidBy: "Rakuten Card", month: 2, business: false),
        ]
        a.safetyBuffer = 50_000
        a.horizon = "cards"

        var t: [Transaction] = []

        // MARK: Stock, sales and the two things kept

        /// Something bought to sell. Since the book keeps transactions the
        /// account that paid says so too, as saving the form books it.
        func buy(_ name: String, _ category: String, _ price: Int, from shop: String, with account: String, on date: Date,
                 worth: Int, on channel: String, listed: Date? = nil, points: Int = 0) -> Item {
            var i = Item(name: name, categoryName: category, boughtOn: date, buyPrice: price, boughtFrom: shop, cardName: account,
                         pointsEarned: points, estimatedPrice: worth, plannedChannel: channel)
            i.boughtToResell = true
            i.listedOn = listed
            if date >= start {
                t.append(Transaction(date: date, amount: -price, kind: .asset, account: account, merchant: shop, note: name, itemID: i.id))
            }
            return i
        }
        /// Sells it at its price, and books the money into `account`.
        func sell(_ item: inout Item, postage: Int, on date: Date, into account: String) {
            let channel = a.channels.first { $0.name == item.plannedChannel }!
            let net = item.estimatedPrice - Finance.channelFee(item.estimatedPrice, channel) - postage
            var sale = SaleRecord(price: item.estimatedPrice, channel: channel.name, net: net, date: date, shipping: postage)
            if date >= start {
                let income = Transaction(date: date, amount: net, kind: .income, account: account,
                                         merchant: channel.name, note: item.name, itemID: item.id)
                t.append(income)
                sale.incomeID = income.id
            }
            item.sale = sale
        }

        // Sold, and sent back ten days later: in stock again, not listed yet,
        // its sale kept on its page.
        var x100v = buy("Fujifilm X100V", "Cameras", 139_000, from: "Yahoo!フリマ", with: "Rakuten Card", on: ago(52),
                        worth: 168_000, on: "Mercari")
        sell(&x100v, postage: 1_200, on: ago(34), into: "Mercari")
        var returned = x100v.sale!
        let givenBack = Transaction(date: ago(24), amount: -returned.net, kind: .income, account: "Mercari",
                                    merchant: "Mercari", note: "Returned: Fujifilm X100V", itemID: x100v.id)
        t.append(givenBack)
        t.append(Transaction(date: ago(24), amount: -1_200, kind: .spend, account: "Cash", merchant: "Mercari",
                             category: "Postage", note: "Return of Fujifilm X100V", business: true))
        returned.refundID = givenBack.id
        returned.returnedOn = ago(24)
        x100v.pastSales = [returned]
        x100v.sale = nil
        x100v.condition = "Used, small mark on the top plate"

        var z6 = buy("Nikon Z6 II body", "Cameras", 128_000, from: "MapCamera", with: "Rakuten Card", on: ago(12, 15),
                     worth: 165_000, on: "Mercari", listed: ago(8), points: 1_280)
        z6.attributes = [["Shutter count", "18200"], ["Box and charger", "Yes"]]
        z6.condition = "Used, very good"
        z6.place = "Shelf A1"

        // Linh's card, in the cycle that last closed on the 15th: with the two
        // spends below, ¥99,400 due from MUFG, which holds ¥31,000 — the gap
        // Home suggests a move for.
        let jcbClosed = cal.dateComponents([.day], from: Finance.latest(day: 15, onOrBefore: today), to: today).day ?? 0
        let headphones = buy("Sony WH-1000XM5", "Audio", 24_800, from: "Yahoo!フリマ", with: "JCB Card W", on: ago(jcbClosed + 6),
                             worth: 33_800, on: "Mercari", listed: ago(jcbClosed + 2))
        let console = buy("Nintendo Switch OLED", "Games", 22_000, from: "Hard Off 新宿", with: "PayPay", on: ago(5, 14),
                          worth: 29_800, on: "Yahoo!フリマ")
        // Six bought at once: one row, and every figure on it is for the six.
        var chargers = buy("Anker 65W charger", "Home", 14_400, from: "Amazon", with: "SMBC Card", on: ago(9),
                           worth: 23_800, on: "Amazon")
        chargers.quantity = 6
        chargers.place = "Trunk room"
        // Four months in stock: what "over 90 days" is about.
        var lens = buy("Canon EF 50mm f/1.4 USM", "Cameras", 26_000, from: "Hard Off 新宿", with: "Rakuten Card", on: ago(128),
                       worth: 31_800, on: "Mercari", listed: ago(121))
        lens.place = "Shelf A2"

        var ds = buy("Nintendo 3DS LL", "Games", 9_800, from: "Book Off 渋谷", with: "PayPay", on: days(-16, from: sold(0, 9)),
                     worth: 19_800, on: "Mercari", listed: days(-13, from: sold(0, 9)))
        sell(&ds, postage: 750, on: sold(0, 9), into: "Mercari")
        var osmo = buy("DJI Osmo Pocket 3", "Cameras", 52_000, from: "Yahoo!フリマ", with: "Rakuten Card", on: days(-19, from: sold(0, 4)),
                       worth: 72_800, on: "Yahoo!フリマ", listed: days(-17, from: sold(0, 4)), points: 520)
        sell(&osmo, postage: 950, on: sold(0, 4), into: "Yahoo!フリマ")
        // The buyer kept it and got ¥3,000 back for a scratch nobody mentioned.
        var a7c = buy("Sony α7C II body", "Cameras", 198_000, from: "MapCamera", with: "Rakuten Card", on: days(-24, from: sold(1, 22)),
                      worth: 249_000, on: "Mercari", listed: days(-20, from: sold(1, 22)), points: 1_980)
        sell(&a7c, postage: 1_500, on: sold(1, 22), into: "Mercari")
        let partBack = Transaction(date: days(4, from: sold(1, 22)), amount: -3_000, kind: .income, account: "Mercari",
                                   merchant: "Mercari", note: "Refund: Sony α7C II body", itemID: a7c.id)
        t.append(partBack)
        a7c.sale!.refund = 3_000
        a7c.sale!.refundID = partBack.id
        var power = buy("Jackery 240 power station", "Home", 19_800, from: "Amazon", with: "SMBC Card", on: days(-30, from: sold(2, 14)),
                        worth: 27_800, on: "Amazon", listed: days(-28, from: sold(2, 14)))
        sell(&power, postage: 1_400, on: sold(2, 14), into: "SMBC bank")
        // The one that lost money.
        var gopro = buy("GoPro HERO11", "Cameras", 38_000, from: "Yahoo!フリマ", with: "JCB Card W", on: days(-75, from: sold(3, 18)),
                        worth: 35_000, on: "Mercari", listed: days(-72, from: sold(3, 18)))
        sell(&gopro, postage: 750, on: sold(3, 18), into: "Mercari")
        // Two of the same lens bought at MapCamera and sold on, so Buy advice
        // has a history to quote and a shop's points rate to learn.
        var tele1 = buy("Nikon Z 70-200mm f/2.8 VR S", "Cameras", 205_000, from: "MapCamera", with: "Rakuten Card", on: days(-40, from: sold(4, 20)),
                        worth: 245_000, on: "Mercari", listed: days(-36, from: sold(4, 20)), points: 8_200)
        sell(&tele1, postage: 1_500, on: sold(4, 20), into: "Mercari")
        var dyson = buy("Dyson V12 vacuum", "Home", 29_800, from: "Bic Camera 新宿", with: "SMBC Card", on: days(-21, from: sold(5, 11)),
                        worth: 41_000, on: "Rakuma", listed: days(-20, from: sold(5, 11)))
        sell(&dyson, postage: 1_500, on: sold(5, 11), into: "SMBC bank")
        var tele2 = buy("Z 70-200 f2.8 VR S", "Cameras", 212_000, from: "MapCamera", with: "Rakuten Card", on: days(-33, from: sold(6, 16)),
                        worth: 243_000, on: "Mercari", listed: days(-30, from: sold(6, 16)), points: 8_480)
        sell(&tele2, postage: 1_500, on: sold(6, 16), into: "Mercari")
        var jeans = buy("Levi's 501 66", "Clothes", 8_500, from: "2nd Street 下北沢", with: "JCB Card W", on: days(-26, from: sold(7, 8)),
                        worth: 17_500, on: "Yahoo!フリマ", listed: days(-25, from: sold(7, 8)))
        sell(&jeans, postage: 750, on: sold(7, 8), into: "Yahoo!フリマ")

        // Kept to use, so personal: never in stock and never in the profit.
        // Both have a history of worth, so their pages can draw a line.
        var mac = Item(name: "MacBook Pro 14″", categoryName: "Computers", keep: true, boughtOn: monthsAgo(18),
                       buyPrice: 248_000, boughtFrom: "Apple", cardName: "SMBC Card", pointsEarned: 12_400,
                       estimatedPrice: 165_000, plannedChannel: "Mercari")
        mac.valueHistory = [ValuePoint(date: monthsAgo(18), value: 248_000), ValuePoint(date: monthsAgo(12), value: 205_000),
                            ValuePoint(date: monthsAgo(6), value: 182_000), ValuePoint(date: ago(28), value: 165_000)]
        mac.warrantyUntil = cal.date(byAdding: .month, value: 18, to: today)
        mac.warrantyNote = "AppleCare+"
        var phone = Item(name: "iPhone 16 Pro", categoryName: "Phones", keep: true, boughtOn: monthsAgo(23), buyPrice: 159_800,
                         boughtFrom: "Apple", cardName: "", estimatedPrice: 98_000, plannedChannel: "Mercari")
        phone.valueHistory = [ValuePoint(date: monthsAgo(23), value: 159_800), ValuePoint(date: monthsAgo(4), value: 98_000)]
        phone.warrantyUntil = days(18, from: today)
        phone.warrantyNote = "AppleCare+"

        a.items = [console, chargers, z6, headphones, x100v, lens, mac, phone,
                   ds, osmo, a7c, power, gopro, tele1, dyson, tele2, jeans]

        a.installments = [
            // The phone above, ¥159,800 over 24 months from the month after
            // it was bought: ¥6,666 first, then ¥6,658.
            Installment(name: "iPhone 16 Pro", lender: "Shop credit", principal: 159_800, months: 24,
                        firstAmount: 6_666, firstDate: Finance.date(day: 15, in: monthsAgo(22)), itemID: phone.id, payFrom: "SMBC bank"),
        ]

        // MARK: Spending

        // Kobe Coffee is always the same corner of Shinjuku.
        let coffee = (35.6905, 139.7036), sunmart = (35.6581, 139.6975)
        func spend(_ d: Int, _ amount: Int, _ merchant: String, _ cat: String, _ acct: String,
                   at place: (Double, Double)? = nil, business: Bool? = nil, review: Bool = false,
                   source: TransactionSource = .manual, hour: Int = 12) {
            var x = Transaction(date: ago(d, hour), amount: -amount, kind: .spend, account: acct, merchant: merchant,
                                category: cat, source: source)
            if let place { x.latitude = place.0; x.longitude = place.1 }
            x.needsReview = review
            x.business = business
            t.append(x)
        }
        // What selling costs besides the things themselves.
        for d in stride(from: 62, through: 6, by: -14) { spend(d, 1_320, "Daiso 渋谷", "Packaging", "PayPay") }
        spend(44, 1_980, "Amazon", "Packaging", "Rakuten Card")
        spend(38, 4_680, "Amazon", "Tools and supplies", "Rakuten Card")
        spend(11, 2_180, "Yodobashi Camera", "Tools and supplies", "SMBC Card")
        // Home.
        for d in stride(from: 68, through: 8, by: -10) { spend(d, 650, "Kobe Coffee 新宿三丁目", "Eating out", "PayPay", at: coffee, hour: 9) }
        for d in stride(from: 66, through: 3, by: -7) { spend(d, 2_480 + (d % 3) * 610, "Sunmart 渋谷道玄坂店", "Groceries", "Rakuten Card", at: sunmart, hour: 19) }
        for d in stride(from: 63, through: 9, by: -9) { spend(d, 420, "Tokyo Metro", "Transport", "PayPay", business: false, hour: 8) }
        for d in stride(from: 58, through: 16, by: -14) { spend(d, 890, "Hanamaru Udon", "Eating out", "PayPay", hour: 13) }
        spend(46, 2_380, "Nishi Pharmacy", "Household", "SMBC Card")
        spend(33, 4_200, "Toho Cinemas", "Fun", "SMBC Card", hour: 20)
        spend(4, 8_000, "Yakiniku Kinta 新宿", "Eating out", "Rakuten Card", hour: 20)
        spend(jcbClosed + 3, 36_200, "Bic Camera 新宿", "Household", "JCB Card W")
        spend(jcbClosed + 18, 38_400, "Costco 川崎", "Groceries", "JCB Card W")
        // Two nobody has marked: it could be a box for the stock or a gift, so
        // Reports asks. The other is the udon below, with no category yet.
        spend(7, 3_480, "Amazon", "Other", "Rakuten Card")
        // Three from Apple Pay this week, waiting in To review: two with the
        // category the shop's last spend suggests, so the row shows its guess,
        // but no account — a tap the app knows all of is booked done
        // (decision #42), so each waits for what it really waits for.
        spend(1, 420, "Tokyo Metro", "Transport", "", business: false, review: true, source: .applePay, hour: 8)
        spend(2, 2_380, "Nishi Pharmacy", "Household", "", review: true, source: .applePay)
        spend(3, 890, "Hanamaru Udon", "", "PayPay", review: true, source: .applePay, hour: 13)
        // From a statement, matched to the card and the shop's category: all
        // there, waiting only for a look, so To review can take it with a
        // swipe, "Looks right" (decision #48).
        spend(2, 1_180, "Yoshinoya 渋谷店", "Eating out", "SMBC Card", review: true, source: .statement)

        // MARK: Money moved

        for d in [50, 20] {
            t.append(Transaction(date: ago(d), amount: 30_000, kind: .move, account: "SMBC bank", toAccount: "PayPay", merchant: "チャージ"))
        }
        // The α7C II's money withdrawn to the bank days later, less Mercari's
        // fee: the balance left is the newer sales still waiting there.
        let withdrawn = days(6, from: sold(1, 22))
        t.append(Transaction(date: withdrawn, amount: 199_800, kind: .move, account: "Mercari", toAccount: "SMBC bank", merchant: "振込申請"))
        t.append(Transaction(date: withdrawn, amount: -200, kind: .spend, account: "Mercari", merchant: "振込手数料",
                             category: "Selling fees", business: true))
        a.transactions = t
        // Salary, bills, card payments and plan debits as if confirmed on
        // their day, all but the last week's: those wait under Money › Fixed
        // costs › To confirm.
        let lastWeek = days(-7, from: today)
        a.transactions = t + Finance.duePostings(a, through: today, windowDays: 400).filter { $0.date < lastWeek }

        a.rules = [
            Rule(contains: "Sunmart", category: "Groceries", account: "Rakuten Card"),
            Rule(latitude: coffee.0, longitude: coffee.1, placeName: "Kobe Coffee 新宿三丁目", category: "Eating out", account: "PayPay"),
            Rule(contains: "Daiso", category: "Packaging"),
            Rule(contains: "Metro", category: "Transport"),
            Rule(contains: "Amazon", ask: true),
            Rule(contains: "Camera", category: "Other", belongingOver: 30_000),
        ]
        a.rates = ["VND": 169.3, "USD": 0.0068]
        a.household = Household(partnerName: "Linh", partnerState: "", sharedAccounts: ["SMBC bank"])

        // Monthly readings, one missing on purpose: a month the app was not
        // opened in has none, and the chart has to survive the gap.
        // Worked back from the book's own figures today, a steady climb a
        // month with a wobble, so this month's reading continues the line
        // instead of jumping from a typed guess.
        let reading = Finance.snapshot(a, today: today)
        a.snapshots = (1...9).reversed().compactMap { back -> CashSnapshot? in
            guard back != 6 else { return nil }
            let d = cal.date(byAdding: .month, value: -back, to: cal.dateInterval(of: .month, for: today)!.start)!
            return CashSnapshot(date: d, cash: reading.cash - back * 12_000, cardDebt: reading.cardDebt,
                                installmentDebt: reading.installmentDebt + back * 6_658,
                                netWorth: reading.netWorth - back * 38_000 + (back % 2) * 9_000)
        }
        return a
    }
}
