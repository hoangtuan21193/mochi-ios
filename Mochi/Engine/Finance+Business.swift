import Foundation

/// Selling as a business: what a month really made, what is waiting to be
/// done, and where each sale stands. docs/design/seller-pivot.md.
extension Finance {

    // MARK: - Is a spend the business's

    /// Whether a spend was for the selling. What was said on the spend itself
    /// wins, then on the fixed cost that booked it, then on its category.
    /// nil when nobody said: it stays out of the result, and the result says
    /// how much that is, rather than charging the groceries to the business.
    static func isBusiness(_ t: Transaction, _ data: AppData) -> Bool? {
        guard t.kind == .spend || t.kind == .refund else { return nil }
        if let said = t.business { return said }
        if let id = t.scheduleID, let r = data.recurring?.first(where: { $0.id == id }), let said = r.business { return said }
        return (data.spendingCategories ?? SpendingCategory.defaults).first { $0.name == t.category }?.business
    }

    /// What the last spend at the same shop was marked, for the next one.
    static func businessGuess(merchant: String, _ data: AppData) -> Bool? {
        let key = searchKey(merchant)
        guard !key.isEmpty else { return nil }
        return transactions(data)
            .filter { $0.business != nil && $0.kind == .spend && searchKey($0.merchant) == key }
            .max { $0.date < $1.date }?.business
    }

    // MARK: - The result

    /// Net profit of a period and every line it is made of, so a screen can
    /// print them under each other and they add up:
    /// `sales − goods − fees − postage − refunds − expenses = profit`.
    struct BusinessResult: Equatable {
        /// What buyers paid, before anything is taken off. Point sales pay no
        /// money and are not in it.
        var sales = 0
        var goods = 0
        /// The marketplaces' cut on the sales themselves.
        var fees = 0
        var postage = 0
        /// Given back to buyers who kept the thing.
        var refunds = 0
        /// Costs of selling that belong to no one sale: boxes, a monthly fee,
        /// withdrawals, postage on a return.
        var expenses = 0
        /// Points the sold things earned, buying and selling. Beside the
        /// profit, never in it.
        var points = 0
        /// Units sold.
        var sold = 0
        /// Spends nobody has said are business or personal.
        var unsaidCount = 0
        var unsaidAmount = 0

        /// What the sales made on their own, before general expenses.
        var tradeProfit: Int { sales - goods - fees - postage - refunds }
        var profit: Int { tradeProfit - expenses }
    }

    static func businessResult(_ data: AppData, in interval: DateInterval?) -> BusinessResult {
        var r = BusinessResult()
        let holds = { (d: Date) in interval?.holds(d) ?? true }
        for item in data.items {
            guard let sale = item.sale, holds(sale.date) else { continue }
            add(item, sale, to: &r, data)
        }
        for t in transactions(data) where holds(t.date) && t.spendingAmount != 0 {
            switch isBusiness(t, data) {
            case true?: r.expenses -= t.spendingAmount
            case false?: break
            case nil: r.unsaidCount += 1; r.unsaidAmount -= t.spendingAmount
            }
        }
        return r
    }

    static func businessResult(_ data: AppData, for period: Period) -> BusinessResult {
        businessResult(data, in: period.interval)
    }

    private static func add(_ item: Item, _ sale: SaleRecord, to r: inout BusinessResult, _ data: AppData) {
        r.sold += item.units
        r.goods += item.cost
        r.postage += sale.shipping
        r.points += trade(item, data).points
        guard !soldForPoints(item, data) else { return }
        r.sales += sale.price
        // Whatever the price lost on its way that was not postage. An
        // imported sale may carry no postage of its own; it is in here then.
        r.fees += sale.price - sale.net - sale.shipping
        r.refunds += sale.refund ?? 0
    }

    struct MonthResult: Equatable, Identifiable {
        var id: Int { month }
        let month: Int
        let result: BusinessResult
    }

    /// The twelve months of a year, for the Reports columns.
    static func businessByMonth(_ data: AppData, year: Int) -> [MonthResult] {
        (1...12).map { MonthResult(month: $0, result: businessResult(data, for: .month(year: year, month: $0))) }
    }

    /// Where the sales were made, the channel that made most first. General
    /// expenses are not shared out: nobody knows whose box it was.
    struct ChannelResult: Equatable, Identifiable {
        var id: String { channel }
        let channel: String
        let result: BusinessResult
    }

    static func channelResults(_ data: AppData, for period: Period) -> [ChannelResult] {
        var by: [String: BusinessResult] = [:]
        for item in data.items {
            guard let sale = item.sale, period.contains(sale.date) else { continue }
            var r = by[sale.channel] ?? BusinessResult()
            add(item, sale, to: &r, data)
            by[sale.channel] = r
        }
        return by.map { ChannelResult(channel: $0.key, result: $0.value) }
            .sorted { $0.result.tradeProfit != $1.result.tradeProfit
                ? $0.result.tradeProfit > $1.result.tradeProfit : $0.channel < $1.channel }
    }

    /// The general expenses of a period by category, largest first.
    static func businessExpenses(_ data: AppData, for period: Period) -> [(category: String, amount: Int, count: Int)] {
        let list = transactions(data).filter { period.contains($0.date) && $0.spendingAmount != 0 && isBusiness($0, data) == true }
        return Dictionary(grouping: list) { $0.category.isEmpty ? "Other" : $0.category }
            .map { (category: $0.key, amount: -$0.value.reduce(0) { $0 + $1.spendingAmount }, count: $0.value.count) }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.category < $1.category }
    }

    /// The spends nobody has marked, newest first: what Reports asks about.
    static func unsaidSpends(_ data: AppData, for period: Period) -> [Transaction] {
        transactions(data)
            .filter { period.contains($0.date) && $0.spendingAmount != 0 && isBusiness($0, data) == nil }
            .sorted { $0.date > $1.date }
    }

    // MARK: - Where a sale stands

    enum SaleStage: String, CaseIterable { case toShip, shipped, awaitingMoney, done }

    /// Read from the days recorded, never stored: a quick sale, and every
    /// sale from before orders were followed, is done.
    static func stage(_ sale: SaleRecord) -> SaleStage {
        guard sale.tracked == true, sale.paidOn == nil else { return .done }
        if sale.completedOn != nil { return .awaitingMoney }
        return sale.shippedOn == nil ? .toShip : .shipped
    }

    /// What marketplaces still hold for followed sales: earned, not yet money.
    static func awaitingPayout(_ data: AppData) -> Int {
        data.items.reduce(0) { sum, item in
            guard let sale = item.sale, stage(sale) != .done, !soldForPoints(item, data) else { return sum }
            return sum + sale.received
        }
    }

    // MARK: - Stock

    /// Days a thing has been in stock before it is called old.
    static let staleDays = 90

    static func daysInStock(_ item: Item, today: Date) -> Int {
        let cal = Calendar.book
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: item.boughtOn), to: cal.startOfDay(for: today)).day ?? 0)
    }

    static func isStale(_ item: Item, today: Date) -> Bool {
        !item.isSold && !item.keep && daysInStock(item, today: today) > staleDays
    }

    /// What the Stock list can be narrowed to.
    enum StockFilter: String, CaseIterable {
        case inStock, unlisted, listed, stale, sold, toShip, shipped, awaitingMoney, mine
        var isSold: Bool { [.sold, .toShip, .shipped, .awaitingMoney].contains(self) }
    }

    /// The Stock list: the one place it is filtered and ordered, on top of
    /// `items`, so a chip's count and the list under it agree.
    static func stock(_ data: AppData, filter: StockFilter, period: Period = .all, sort: ItemSort = .newest,
                      search: String = "", today: Date = .now) -> [Item] {
        let status: ItemStatus = filter == .mine ? .keeping : filter.isSold ? .sold : .forSale
        let list = items(data, status: status, period: period, sort: sort, search: search)
        switch filter {
        case .inStock, .sold, .mine: return list
        case .unlisted: return list.filter { $0.listedOn == nil }
        case .listed: return list.filter { $0.listedOn != nil }
        case .stale: return list.filter { isStale($0, today: today) }
        case .toShip: return list.filter { $0.sale.map(stage) == .toShip }
        case .shipped: return list.filter { $0.sale.map(stage) == .shipped }
        case .awaitingMoney: return list.filter { $0.sale.map(stage) == .awaitingMoney }
        }
    }

    struct StockSummary: Equatable {
        /// Units, and what was paid to have them.
        let units: Int
        let cost: Int
        /// What selling them would bring after fees and postage, in cash.
        let wouldBring: Int
        let staleUnits: Int
    }

    static func stockSummary(_ data: AppData, today: Date = .now) -> StockSummary {
        let list = forSale(data)
        return StockSummary(units: list.reduce(0) { $0 + $1.units }, cost: list.reduce(0) { $0 + $1.cost },
                            wouldBring: liquidation(data),
                            staleUnits: list.filter { isStale($0, today: today) }.reduce(0) { $0 + $1.units })
    }

    /// What Home asks the seller to do, each a count of rows on the screen
    /// it opens.
    struct SellerToDo: Equatable {
        let toShip: Int
        let toConfirm: Int
        let toReview: Int
        let unlisted: Int
        let stale: Int
        var isEmpty: Bool { toShip + toConfirm + toReview + unlisted + stale == 0 }
    }

    static func sellerToDo(_ data: AppData, today: Date = .now) -> SellerToDo {
        SellerToDo(toShip: stock(data, filter: .toShip, today: today).count,
                   toConfirm: duePostings(data, through: today).count,
                   toReview: transactions(data).filter(\.needsReview).count,
                   unlisted: stock(data, filter: .unlisted, today: today).count,
                   stale: stock(data, filter: .stale, today: today).count)
    }

    // MARK: - Selling some of a purchase

    /// `item` cut in two: `sold` of its units with their share of every
    /// figure, and what stays. The shares are rounded down on the sold part
    /// and the rest stays, so the two always add up to what was paid.
    static func split(_ item: Item, selling count: Int) -> (sold: Item, rest: Item)? {
        guard count > 0, count < item.units else { return nil }
        let share = { (v: Int) in v * count / item.units }
        var sold = item, rest = item
        let lot = item.lotID ?? item.id
        sold.id = UUID().uuidString
        sold.lotID = lot; rest.lotID = lot
        sold.quantity = count; rest.quantity = item.units - count
        sold.buyPrice = share(item.buyPrice); rest.buyPrice = item.buyPrice - sold.buyPrice
        if let c = item.purchaseCosts { sold.purchaseCosts = share(c); rest.purchaseCosts = c - share(c) }
        sold.pointsEarned = share(item.pointsEarned); rest.pointsEarned = item.pointsEarned - sold.pointsEarned
        sold.estimatedPrice = share(item.estimatedPrice); rest.estimatedPrice = item.estimatedPrice - sold.estimatedPrice
        // The photo, the worth over time and earlier returns stay with the
        // row that goes on: one file must not be two rows' to delete.
        sold.valueHistory = nil; sold.pastSales = nil; sold.receiptFile = nil
        return (sold, rest)
    }
}
