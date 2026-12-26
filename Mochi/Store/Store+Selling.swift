import Foundation

/// Recording a sale, following it, and taking it back. Every figure is a
/// `Finance` call; this file only writes. docs/design/seller-pivot.md.
extension Store {

    // MARK: - Opening an older book

    /// The first time a build for sellers opens a book: a copy as it was is
    /// kept, then the costs of selling join its spending categories. Nothing
    /// typed is changed, moved or removed.
    func openSellerBook() {
        guard data.sellerBook != true else { return }
        if !isEmptyBook { keepTimedCopy() }
        var list = data.spendingCategories ?? SpendingCategory.defaults
        list.insert(contentsOf: SpendingCategory.missingSelling(from: list), at: 0)
        data.spendingCategories = list
        data.sellerBook = true
        save()
    }

    // MARK: - Parts of one purchase

    /// Every row one purchase paid for, `item` as given included.
    func lotParts(of item: Item) -> [Item] {
        guard let lot = item.lotID else { return [item] }
        return [item] + data.items.filter { $0.lotID == lot && $0.id != item.id }
    }

    /// Before a part of a purchase is unlinked: the transaction goes on
    /// paying for the parts that stay, for what they cost.
    func handPurchaseOn(from gone: Item) {
        guard gone.lotID != nil, var list = data.transactions else { return }
        let rest = lotParts(of: gone).filter { $0.id != gone.id }
        guard let heir = rest.first(where: { !$0.isSold }) ?? rest.first,
              let ix = list.firstIndex(where: { t in
                  t.kind == .asset && (t.itemID == gone.id || rest.contains { $0.id == t.itemID }) }) else { return }
        if list[ix].itemID == gone.id { list[ix].itemID = heir.id }
        // Money read from a receipt or a card really left, all of it.
        if list[ix].purchaseGoesWithItem { list[ix].amount += gone.cost }
        data.transactions = list
    }

    // MARK: - Selling

    /// Confirming a sale records what it fetched, on the day it sold, and
    /// books the money as income in the account it landed in. Nothing is
    /// booked for a point channel (points are never cash), for no account, or
    /// for a day before the book kept transactions, whose balances were typed
    /// with the sale already in them.
    ///
    /// With orders followed, the income waits for `paidOn`: until the
    /// marketplace pays, the money is not there to pay a card with.
    ///
    /// `count` of a row that holds more sells that many and leaves the rest;
    /// `price`, `fee` and `postage` are for what sold. Returns the sold row's id.
    @discardableResult
    func sell(_ item: Item, channelName: String, price: Int? = nil, into wallet: String? = nil, on date: Date = .now,
              count: Int? = nil, fee: Int? = nil, postage: Int? = nil) -> String? {
        guard let start = data.items.firstIndex(where: { $0.id == item.id }), !data.items[start].isSold else { return nil }
        var ix = start
        if let count, let cut = Finance.split(data.items[start], selling: count) {
            data.items[start] = cut.rest
            data.items.insert(cut.sold, at: start)
            // Undoing the import that wrote the row takes both parts.
            if let b = data.importBatches?.firstIndex(where: { $0.itemIDs.contains(item.id) }) {
                data.importBatches?[b].itemIDs.append(cut.sold.id)
            }
            ix = start
        }
        let selling = data.items[ix]
        let listed = price ?? selling.estimatedPrice
        let net = saleNet(selling, channelName: channelName, price: listed, fee: fee, postage: postage)
        var sale = SaleRecord(price: listed, channel: channelName, net: net, date: date, shipping: postage ?? shipping(selling))
        let account = saleBooksInto(wallet, channelName: channelName, net: net, on: date)
        let isPoints = channel(named: channelName)?.isPoints == true
        if data.tracksOrders == true, !isPoints, !Finance.isLegacy(date, data) {
            sale.tracked = true
            sale.payInto = account
        } else if let account {
            sale.incomeID = bookIncome(net, item: selling, channel: channelName, into: account, on: date)
        }
        // A thing that sold is not being kept.
        if selling.keep { sale.wasKept = true }
        data.items[ix].sale = sale
        data.items[ix].keep = false
        log(date: date, label: selling.name, detail: String(localized: "Sold · \(channelName)"), amount: net, kind: "x")
        save()
        return selling.id
    }

    /// What the sale leaves, with the fee and postage as typed when they were.
    func saleNet(_ item: Item, channelName: String, price: Int, fee: Int? = nil, postage: Int? = nil) -> Int {
        var copy = item
        if let postage { copy.shippingFee = postage }
        guard let fee, channel(named: channelName)?.isPoints != true else {
            return netProceeds(copy, channelName: channelName, price: price)
        }
        return price - fee - shipping(copy)
    }

    private func bookIncome(_ amount: Int, item: Item, channel: String, into account: String, on date: Date) -> String {
        let t = Transaction(date: date, amount: amount, kind: .income, account: account,
                            merchant: channel, note: item.name, itemID: item.id)
        data.transactions = (data.transactions ?? []) + [t]
        return t.id
    }

    private func bookRefund(_ amount: Int, item: Item, channel: String, from account: String, on date: Date) -> String {
        let t = Transaction(date: date, amount: -amount, kind: .income, account: account,
                            merchant: channel, note: String(localized: "Refund: \(item.name)"), itemID: item.id)
        data.transactions = (data.transactions ?? []) + [t]
        return t.id
    }

    /// The account a sale's money is booked in, or nil when none is.
    private func saleBooksInto(_ wallet: String?, channelName: String, net: Int, on date: Date) -> String? {
        guard let wallet, !wallet.isEmpty, net != 0,
              channel(named: channelName)?.isPoints != true,
              !Finance.isLegacy(date, data) else { return nil }
        return wallet
    }

    /// What confirming the sale will do, said before the button.
    func saleOutcome(_ item: Item, channelName: String, price: Int, into wallet: String, on date: Date,
                     count: Int? = nil, fee: Int? = nil, postage: Int? = nil) -> String {
        let part = count.flatMap { Finance.split(item, selling: $0)?.sold } ?? item
        let net = saleNet(part, channelName: channelName, price: price, fee: fee, postage: postage)
        let day = date.formatted(.dateTime.day().month(.abbreviated))
        if channel(named: channelName)?.isPoints == true {
            return String(localized: "\(format(net)) in points on \(day). Add them to the point wallet yourself; no account changes.")
        }
        let result = net - part.cost
        let profit = result < 0 ? String(localized: "a loss of \(format(-result))") : String(localized: "profit \(format(result))")
        if saleBooksInto(wallet, channelName: channelName, net: net, on: date) != nil {
            if data.tracksOrders == true {
                return String(localized: "\(format(net)) lands in \(wallet) once \(channelName) pays · \(profit)")
            }
            if net < 0 { return String(localized: "Fees and postage take \(format(-net)) out of \(wallet) on \(day) · \(profit)") }
            return String(localized: "\(format(net)) lands in \(wallet) on \(day) · \(profit)")
        }
        if Finance.isLegacy(date, data) {
            return String(localized: "Sold before the book kept transactions: recorded on the item only · \(profit)")
        }
        return String(localized: "Recorded on the item only; pick an account to book the money · \(profit)")
    }

    // MARK: - Following an order

    /// Moves a followed sale to its next step on `date`. Paid is the step
    /// that books the money, into `account` when the sale has none of its own.
    /// The income is the whole net, and a refund given before it a line of
    /// its own, as `refundSale` writes one after it: netted into the income,
    /// a refund typed again was taken off twice.
    func advanceSale(_ item: Item, on date: Date = .now, into account: String? = nil) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }), var sale = data.items[ix].sale else { return }
        switch Finance.stage(sale) {
        case .toShip: sale.shippedOn = date
        case .shipped: sale.completedOn = date
        case .awaitingMoney:
            sale.paidOn = date
            if let account { sale.payInto = account }
            if let account = payoutAccount(sale), sale.net != 0 {
                sale.incomeID = bookIncome(sale.net, item: data.items[ix], channel: sale.channel, into: account, on: date)
                if let refund = sale.refund, refund > 0 {
                    sale.refundID = bookRefund(refund, item: data.items[ix], channel: sale.channel, from: account, on: date)
                }
            }
        case .done: return
        }
        data.items[ix].sale = sale
        save()
    }

    /// The account a followed sale is paid into, while the book still has it.
    func payoutAccount(_ sale: SaleRecord) -> String? {
        sale.payInto.flatMap { accountNames.contains($0) ? $0 : nil }
    }

    /// Whether the next step is the money arriving and nothing says where:
    /// none was picked, or its account was deleted since. Asked then, or the
    /// money would leave "waiting" and reach no account.
    func asksPayoutAccount(_ sale: SaleRecord) -> Bool {
        Finance.stage(sale) == .awaitingMoney && sale.received != 0 && payoutAccount(sale) == nil && !data.wallets.isEmpty
    }

    /// Followed sales whose money is still to come into this account.
    func salesWaiting(for account: String) -> Int {
        data.items.filter { i in i.sale.map { Finance.stage($0) != .done && $0.payInto == account } ?? false }.count
    }

    /// Takes back the last step, and the money with it if that was Paid. A
    /// refund stays said on the sale and is booked again when it is paid.
    func stepSaleBack(_ item: Item) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }), var sale = data.items[ix].sale,
              sale.tracked == true else { return }
        if sale.paidOn != nil {
            sale.paidOn = nil
            let gone = [sale.incomeID, sale.refundID].compactMap { $0 }
            data.transactions?.removeAll { gone.contains($0.id) }
            sale.incomeID = nil
            sale.refundID = nil
        } else if sale.completedOn != nil { sale.completedOn = nil }
        else { sale.shippedOn = nil }
        data.items[ix].sale = sale
        save()
    }

    func setTracksOrders(_ on: Bool) { data.tracksOrders = on ? true : nil; save() }

    /// Put up for sale, or taken down.
    func setListed(_ item: Item, _ listed: Bool, on date: Date = .now) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }) else { return }
        data.items[ix].listedOn = listed ? date : nil
        save()
    }

    // MARK: - Taking a sale back

    /// What undoing the sale gives back, said beside the button.
    func unsellOutcome(_ item: Item) -> String {
        let income = saleTransactions(of: item)
        guard let first = income.first else {
            return String(localized: "The item goes back on sale. No account changes.")
        }
        let total = income.reduce(0) { $0 + $1.amount }
        return String(localized: "The item goes back on sale and \(format(total)) comes back out of \(first.account).")
    }

    /// The money this sale booked, and gave back. A sale from before the id
    /// was kept is found the old way, by the item.
    private func saleTransactions(of item: Item) -> [Transaction] {
        guard let sale = item.sale else { return [] }
        let ids = [sale.incomeID, sale.refundID].compactMap { $0 }
        let past = Set((item.pastSales ?? []).flatMap { [$0.incomeID, $0.refundID] }.compactMap { $0 })
        return transactions.filter { t in
            guard t.kind == .income, t.itemID == item.id, !past.contains(t.id) else { return false }
            return sale.incomeID == nil ? past.isEmpty : ids.contains(t.id)
        }
    }

    /// The sale never happened: a slip. For a thing that came back, `returnSale`.
    func unsell(_ item: Item) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }),
              let sale = data.items[ix].sale else { return }
        let gone = Set(saleTransactions(of: data.items[ix]).map(\.id))
        data.transactions?.removeAll { gone.contains($0.id) }
        data.items[ix].sale = nil
        if sale.wasKept == true { data.items[ix].keep = true }
        log(label: item.name, detail: String(localized: "Sale undone · \(sale.channel)"), amount: -sale.received, kind: "x")
        rejoin(at: ix)
        save()
    }

    /// A part sold off a purchase and taken back joins the row it came from,
    /// so selling and undoing leaves the book as it was.
    private func rejoin(at ix: Int) {
        let part = data.items[ix]
        guard let lot = part.lotID, (part.pastSales ?? []).isEmpty,
              let home = data.items.firstIndex(where: { $0.lotID == lot && $0.id != part.id && !$0.isSold }) else { return }
        data.items[home].quantity = data.items[home].units + part.units
        data.items[home].buyPrice += part.buyPrice
        if let c = part.purchaseCosts { data.items[home].purchaseCosts = (data.items[home].purchaseCosts ?? 0) + c }
        data.items[home].pointsEarned += part.pointsEarned
        data.items[home].estimatedPrice += part.estimatedPrice
        if let list = data.transactions {
            data.transactions = list.map { var t = $0; if t.itemID == part.id { t.itemID = data.items[home].id }; return t }
        }
        data.items.remove(at: ix)
        for b in (data.importBatches ?? []).indices { data.importBatches?[b].itemIDs.removeAll { $0 == part.id } }
    }

    /// The buyer sent it back. The thing is in stock again, the sale is kept
    /// under `pastSales`, and what was paid out goes back on `date`. Postage
    /// for the way back is a cost of selling.
    func returnSale(_ item: Item, on date: Date = .now, returnPostage: Int = 0, from account: String = "") {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }), var sale = data.items[ix].sale else { return }
        if let paid = saleTransactions(of: data.items[ix]).first(where: { $0.amount > 0 }), sale.received > 0 {
            var back = Transaction(date: date, amount: -sale.received, kind: .income, account: paid.account,
                                   merchant: sale.channel, note: String(localized: "Returned: \(item.name)"), itemID: item.id)
            back.id = UUID().uuidString
            data.transactions?.append(back)
            sale.incomeID = paid.id
            sale.refundID = sale.refundID ?? back.id
        }
        if returnPostage > 0, !account.isEmpty {
            var t = Transaction(date: date, amount: -returnPostage, kind: .spend, account: account,
                                merchant: sale.channel, category: "Postage",
                                note: String(localized: "Return of \(item.name)"))
            t.business = true
            data.transactions = (data.transactions ?? []) + [t]
        }
        sale.returnedOn = date
        data.items[ix].pastSales = (data.items[ix].pastSales ?? []) + [sale]
        data.items[ix].sale = nil
        data.items[ix].listedOn = nil
        log(date: date, label: item.name, detail: String(localized: "Returned · \(sale.channel)"), amount: -sale.received, kind: "x")
        save()
    }

    /// Some of the price given back while the buyer keeps the thing. Typed
    /// again it replaces the last figure; 0 takes it away.
    func refundSale(_ item: Item, amount: Int, on date: Date = .now) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }), var sale = data.items[ix].sale,
              amount >= 0, amount <= max(0, sale.net) else { return }
        if let id = sale.refundID { data.transactions?.removeAll { $0.id == id }; sale.refundID = nil }
        let paid = saleTransactions(of: data.items[ix]).first { $0.amount > 0 }
        sale.refund = amount == 0 ? nil : amount
        if amount > 0, let paid {
            sale.incomeID = paid.id
            sale.refundID = bookRefund(amount, item: item, channel: sale.channel, from: paid.account, on: date)
        }
        data.items[ix].sale = sale
        log(date: date, label: item.name, detail: String(localized: "Refund · \(sale.channel)"), amount: -amount, kind: "x")
        save()
    }

    // MARK: - Business or personal

    /// Runs a change that takes away what a spend's mark came from (its fixed
    /// cost, its category) and writes the mark onto the spends that would
    /// lose it: a month already made must not turn richer over a tidy-up.
    func keepingMarks(_ change: () -> Void) {
        let said = transactions.map { ($0.id, Finance.isBusiness($0, data)) }
        change()
        for (id, was) in said where was != nil {
            guard let ix = data.transactions?.firstIndex(where: { $0.id == id }),
                  Finance.isBusiness(data.transactions![ix], data) != was else { continue }
            data.transactions?[ix].business = was
        }
    }

    func setBusiness(_ t: Transaction, _ business: Bool?) {
        guard let ix = data.transactions?.firstIndex(where: { $0.id == t.id }) else { return }
        data.transactions?[ix].business = business
        save()
    }

    // MARK: - Figures for the screens

    func businessResult(for period: Finance.Period) -> Finance.BusinessResult { Finance.businessResult(data, for: period) }
    var businessThisMonth: Finance.BusinessResult {
        let c = Calendar.book.dateComponents([.year, .month], from: .now)
        return businessResult(for: .month(year: c.year!, month: c.month!))
    }
    var businessLastMonth: Finance.BusinessResult {
        let c = Calendar.book.dateComponents([.year, .month], from: Calendar.book.date(byAdding: .month, value: -1, to: .now)!)
        return businessResult(for: .month(year: c.year!, month: c.month!))
    }
    func businessByMonth(year: Int) -> [Finance.MonthResult] { Finance.businessByMonth(data, year: year) }
    func channelResults(for period: Finance.Period) -> [Finance.ChannelResult] { Finance.channelResults(data, for: period) }
    func businessExpenses(for period: Finance.Period) -> [(category: String, amount: Int, count: Int)] {
        Finance.businessExpenses(data, for: period)
    }
    func unsaidSpends(for period: Finance.Period) -> [Transaction] { Finance.unsaidSpends(data, for: period) }
    func isBusiness(_ t: Transaction) -> Bool? { Finance.isBusiness(t, data) }
    var stockSummary: Finance.StockSummary { Finance.stockSummary(data) }
    var sellerToDo: Finance.SellerToDo { Finance.sellerToDo(data) }
    var awaitingPayout: Int { Finance.awaitingPayout(data) }
    var tracksOrders: Bool { data.tracksOrders == true }
    func stock(_ filter: Finance.StockFilter, period: Finance.Period = .all, sort: Finance.ItemSort = .newest,
               search: String = "") -> [Item] {
        Finance.stock(data, filter: filter, period: period, sort: sort, search: search)
    }
    func daysInStock(_ item: Item) -> Int { Finance.daysInStock(item, today: .now) }
    func isStale(_ item: Item) -> Bool { Finance.isStale(item, today: .now) }
}
