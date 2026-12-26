import Foundation

/// The calculation engine: pure functions over `AppData` and a date, so every
/// figure on screen can be checked in a test with a made-up book. `Store`
/// wraps these for the views; nothing here reads the clock or the disk.
///
/// Four questions, four separate answers. Folding them into one number is what
/// made the old headline mislead — a sixty-month plan is owed, but it is not
/// owed on Friday.
///
///   cashNow          what is in the wallets today
///   safeToSpend      cash after what must be paid before a horizon
///   monthlyCashFlow  is the book richer or poorer than last month
///   netWorth         assets − liabilities, if everything were sold and settled
///
/// Rules that keep one yen from being counted twice:
///   • A card-paid bill (rent on Saison) is never a cash event on its own day.
///     It is part of that card's next statement; cash leaves on the due day.
///   • Something bought on a card to sell again is inventory (asset) and an unbilled charge
///     (liability) at once. Net worth moves only by its expected margin.
///   • An instalment debit is debt going down plus its slice of 分割手数料.
///     Only the fee is a cost; the rest was already owed.
///   • A balance is its opening figure plus every transaction on it
///     (Finance+Ledger). Paying a card is a move, never spending again.
extension DateInterval {
    /// Whether the date falls in the window, its end left out. Foundation's
    /// `contains` keeps the end, and a month's end is the next month's first
    /// midnight: a bill booked at 00:00 on the 1st counted in both months.
    func holds(_ date: Date) -> Bool { date >= start && date < end }
}

enum Finance {

    // MARK: - Cash

    /// Every wallet is cash. Points are not.
    static func cashNow(_ data: AppData) -> Int {
        data.wallets.reduce(0) { $0 + balance(of: $1, data) }
    }

    // MARK: - Items

    static func channel(named name: String, _ data: AppData) -> SalesChannel? {
        data.channels.first { $0.name == name }
    }

    /// What postage this item is expected to cost.
    static func shipping(_ item: Item, _ data: AppData) -> Int {
        item.shippingFee ?? data.defaultShippingFee
    }

    /// The marketplace's cut alone, before postage.
    static func commission(_ item: Item, channelName: String, price: Int? = nil, _ data: AppData) -> Int {
        guard let ch = channel(named: channelName, data), !ch.isPoints else { return 0 }
        return channelFee(price ?? item.estimatedPrice, ch)
    }

    /// What a cash channel keeps from a sale at `price`. Shared by the sale
    /// and Buy advice, so the advice works from the fee the sale will record.
    static func channelFee(_ price: Int, _ ch: SalesChannel) -> Int {
        // Marketplaces round their fee down (切り捨て); the epsilon keeps an
        // exact product like 2,000 × 7% from reading as 139.999….
        Int((Double(price) * ch.rate / 100 + 1e-9).rounded(.down)) + (ch.fixedFee ?? 0)
    }

    /// A rate or percentage as typed: the decimal pad gives "," in regions
    /// that write decimals with a comma (vi_VN), and `Double("0,0067")` is
    /// nil, which dropped the rate without a word. nil for blank or not a number.
    /// A Japanese keyboard types full-width digits ("１０"), which `Double`
    /// does not read either: they are folded to ASCII first.
    static func parseRate(_ text: String) -> Double? {
        let folded = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let t = folded.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
        return v
    }

    /// A cash channel's fee has to leave something of the price: at 100% no
    /// listing price can make a profit, and the sell plan divides by what is left.
    /// A point bonus has no ceiling. Neither is negative.
    static func isValidChannelRate(_ rate: Double, isPoints: Bool) -> Bool {
        rate >= 0 && (isPoints || rate < 100)
    }

    /// What a sale of `item` through `channelName` actually puts in a wallet
    /// (or in points, for a point channel).
    ///
    /// On a cash channel postage comes out of the payout, the way Mercari and
    /// Rakuma actually settle. A point channel credits its points in full and
    /// the postage is booked separately as cash leaving a wallet, because
    /// points and yen are not the same pocket.
    static func netProceeds(_ item: Item, channelName: String, price: Int? = nil, _ data: AppData) -> Int {
        let listed = price ?? item.estimatedPrice
        guard let ch = channel(named: channelName, data) else { return listed }
        if ch.isPoints {
            let rate = item.pointRateOverride ?? ch.rate
            // ¥3,000 at 15% is 3449.9999999999995 in binary: truncating it
            // lost a point. The nudge keeps the floor on the true figure.
            return Int((Double(listed) * (100 + rate) / 100 + 1e-9).rounded(.down))
        }
        // The price less the fee as `commission` rounds it: flooring the net
        // instead came out ¥1 short whenever the fee had a fraction.
        return listed - commission(item, channelName: channelName, price: listed, data) - shipping(item, data)
    }

    /// What the sale leaves in cash once the item's own cost is counted.
    ///
    /// A point sale earns no yen: the credit is points, so the cash side is the
    /// purchase and the postage going out and nothing coming back. That reads
    /// as a loss, and it is one — the trade is only worth it once the points
    /// beside it are counted, which is exactly why they are reported on their
    /// own rather than folded in here.
    static func expectedProfit(_ item: Item, channelName: String, price: Int? = nil, _ data: AppData) -> Int {
        let postage = shipping(item, data)
        guard channel(named: channelName, data)?.isPoints != true else {
            return -item.cost - postage
        }
        return netProceeds(item, channelName: channelName, price: price, data) - item.cost
    }

    /// The points that same sale would credit — nothing on a cash channel.
    static func expectedPoints(_ item: Item, channelName: String, price: Int? = nil, _ data: AppData) -> Int {
        guard channel(named: channelName, data)?.isPoints == true else { return 0 }
        return netProceeds(item, channelName: channelName, price: price, data)
    }

    /// What a point channel pays on top of the price, in points: the bonus
    /// alone, the line the sell planner shows above what you receive. 0 on a
    /// cash channel, which pays no points.
    static func pointBonus(_ item: Item, channelName: String, price: Int, _ data: AppData) -> Int {
        guard channel(named: channelName, data)?.isPoints == true else { return 0 }
        return expectedPoints(item, channelName: channelName, price: price, data) - price
    }

    /// The cash a sale leaves once the plan that paid for the item is paid
    /// off: the sale is done, the plan is not, and this is the figure that matters.
    static func cashAfterPlan(sale: SaleRecord, plan: Installment, today: Date) -> Int {
        sale.received - plan.remaining(on: today)
    }

    /// What a typed balance books as an adjustment: the gap between it and
    /// the balance the transactions add up to. 0 when they agree.
    static func balanceAdjustment(for wallet: Wallet, typed: Int, _ data: AppData) -> Int {
        typed - balance(of: wallet, data)
    }

    /// Revenue − cost − fee − postage, as recorded when the sale was confirmed.
    /// nil while the item is unsold.
    ///
    /// A sale through a point channel paid points, not yen: its cash side is
    /// the purchase and the postage, as `expectedProfit` says before the sale,
    /// and the points are counted apart (`trade`). Taking `net` as yen turned
    /// a trade-in's points into cash profit the moment it was confirmed.
    static func realizedProfit(_ item: Item, _ data: AppData) -> Int? {
        guard let sale = item.sale else { return nil }
        if soldForPoints(item, data) { return -item.cost - sale.shipping }
        return sale.received - item.cost
    }

    /// True when the item's sale went through a point channel.
    static func soldForPoints(_ item: Item, _ data: AppData) -> Bool {
        guard let sale = item.sale else { return false }
        return channel(named: sale.channel, data)?.isPoints == true
    }

    static func unsold(_ data: AppData) -> [Item] { data.items.filter { !$0.isSold } }
    static func forSale(_ data: AppData) -> [Item] { unsold(data).filter { !$0.keep } }

    /// True when an item's planned channel pays in points rather than yen — a
    /// MapCamera trade-in counter, not Mercari.
    static func sellsForPoints(_ item: Item, _ data: AppData) -> Bool {
        channel(named: item.plannedChannel, data)?.isPoints == true
    }

    /// Cash if every item marked for sale sold at its estimate through its
    /// planned channel. Items marked "keep" are excluded, and so is anything
    /// planned for a point channel: that sale pays no yen at all. Its points
    /// are `pointsFromSelling`, reported beside this figure and never inside
    /// it — added in, they would show up in net worth as money.
    static func liquidation(_ data: AppData) -> Int {
        stockForCash(data).reduce(0) { $0 + netProceeds($1, channelName: $1.plannedChannel, data) }
    }

    /// The things `liquidation` adds up: for sale, through a channel that
    /// pays cash. A count beside that figure counts these, not every unsold
    /// thing — the ones kept to use are worth nothing in it.
    static func stockForCash(_ data: AppData) -> [Item] {
        forSale(data).filter { !sellsForPoints($0, data) }
    }

    /// Things kept to use, at the worth typed for them (decision #43). A
    /// camera bought on a card to use is an asset as much as the charge is a
    /// debt; left out, net worth fell by its whole price the day it was
    /// bought. Kept apart from `liquidation`: nobody plans to sell these, so
    /// no channel's fee is taken off.
    static func keptAtWorth(_ data: AppData) -> Int {
        unsold(data).filter(\.keep).reduce(0) { $0 + max(0, $1.estimatedPrice) }
    }

    /// What tracking a spend as a belonging changes, said before Save on
    /// Track as a belonging. `belongings` is what net worth will count for
    /// the thing — its worth when kept to use, what it would bring through
    /// the first channel when bought to sell on, nothing when that channel
    /// pays in points — so the preview is the figure the app then holds.
    /// Every figure is what Save changes, not what the purchase did: the
    /// money already left when the spend was booked, so net worth rises by
    /// exactly what the thing is now counted at. The purchase's own gap
    /// (worth − price) was shown here once, under the same "What this
    /// changes" as the Spending row, and read as the effect of saving.
    struct BelongingEffect: Equatable {
        /// Taken off Spending: the spend stops being one. Negative.
        let spending: Int
        let belongings: Int
        var netWorth: Int { belongings }
    }

    static func belongingEffect(transaction t: Transaction, worth: Int, toResell: Bool, _ data: AppData) -> BelongingEffect {
        var item = Item(name: "", boughtOn: t.date, buyPrice: -t.amount, cardName: t.account,
                        estimatedPrice: worth, plannedChannel: data.channels.first?.name ?? "")
        item.keep = !toResell
        let counted: Int
        if item.keep { counted = max(0, worth) }
        else if sellsForPoints(item, data) { counted = 0 }
        else { counted = netProceeds(item, channelName: item.plannedChannel, data) }
        return BelongingEffect(spending: t.amount, belongings: counted)
    }

    /// Points the stock would pay back if it all sold through its planned
    /// channel. Only a point channel pays in points; everything planned for a
    /// cash channel contributes nothing here.
    static func pointsFromSelling(_ data: AppData) -> Int {
        forSale(data)
            .filter { sellsForPoints($0, data) }
            .reduce(0) { $0 + netProceeds($1, channelName: $1.plannedChannel, data) }
    }

    static func inventoryCost(_ data: AppData) -> Int {
        forSale(data).reduce(0) { $0 + $1.cost }
    }

    /// Margin still to be made on what is unsold.
    static func unrealizedProfit(_ data: AppData) -> Int {
        forSale(data).reduce(0) { $0 + expectedProfit($1, channelName: $1.plannedChannel, data) }
    }

    /// Points a purchase earned back (PayPay, Rakuten, MapCamera). Never cash:
    /// they sit in a point wallet the user types by hand, so they are reported
    /// beside the cash figures, never added to them. Counted on the day the
    /// item was bought, which is when the points landed.
    static func pointsEarned(_ data: AppData, in interval: DateInterval) -> Int {
        data.items.filter { interval.holds($0.boughtOn) }.reduce(0) { $0 + $1.pointsEarned }
    }

    /// Points earned on stock that has not sold yet.
    static func pointsOnStock(_ data: AppData) -> Int {
        forSale(data).reduce(0) { $0 + $1.pointsEarned }
    }

    /// Points sitting in point wallets. Never cash, and never added to it.
    /// One point wallet's balance: what was typed plus what the book has
    /// moved in or out of it since.
    static func pointBalance(_ wallet: PointWallet, _ data: AppData) -> Int {
        wallet.points + effect(on: wallet.name, data)
    }

    static func pointsHeld(_ data: AppData) -> Int {
        data.pointWallets.reduce(0) { $0 + $1.points + effect(on: $1.name, data) }
    }

    /// What the cards say they owe, added up exactly as the Wallet rows show
    /// it: the statement figure typed in against each card. `cardDebt` differs
    /// — it drops a statement whose due day has already passed on a card with a
    /// known closing day, which is right for net worth and wrong for a total
    /// that has to equal the rows above it.
    static func typedCardDebt(_ data: AppData, today: Date = .now) -> Int {
        data.cards.reduce(0) { $0 + cycle(for: $1, data, today: today).statementAmount }
    }

    /// What the monthly commitments come to, in and out, however they are paid.
    /// Paused entries are left out: nothing leaves for them.
    static func monthlyCommitments(_ data: AppData) -> (income: Int, bills: Int) {
        let active = (data.recurring ?? []).filter(\.active)
        return (active.filter(\.isIncome).reduce(0) { $0 + $1.amount },
                active.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount })
    }

    /// Profit on sales confirmed inside the interval.
    static func realizedSalesProfit(_ data: AppData, in interval: DateInterval) -> Int {
        data.items.compactMap { item -> Int? in
            guard let sale = item.sale, interval.holds(sale.date) else { return nil }
            return realizedProfit(item, data)
        }.reduce(0, +)
    }

    // MARK: - History

    /// One month of the past, as far as the book can say.
    ///
    /// `cash` and `netWorth` come from that month's `CashSnapshot` and are nil
    /// for a month the app was not installed for — the balances are typed, so
    /// there is no way to reconstruct them after the fact. Profit, points and
    /// the sale count are worked out from the items and are always known.
    struct MonthPoint: Identifiable {
        var id: Date { month }
        /// The first day of the month.
        let month: Date
        let cash: Int?
        let netWorth: Int?
        /// Profit on sales confirmed inside the month.
        let profit: Int
        /// Points the month's purchases paid back.
        let points: Int
        let soldCount: Int
    }

    /// The last `months` months, oldest first, ending with the one `today`
    /// falls in, whose balances are today's. A month with no snapshot still reports its profit and points:
    /// a gap in the balance history is not a gap in the sales history.
    static func history(_ data: AppData, months: Int = 12, today: Date = .now) -> [MonthPoint] {
        let cal = Calendar.book
        guard months > 0, let thisMonth = cal.dateInterval(of: .month, for: today) else { return [] }
        let snaps = data.snapshots ?? []
        return (0..<months).reversed().compactMap { back in
            guard let start = cal.date(byAdding: .month, value: -back, to: thisMonth.start),
                  let interval = cal.dateInterval(of: .month, for: start) else { return nil }
            // The last snapshot of the month, not the first: a book restored
            // mid-month can hold two, and the later one is the truer reading.
            // This month is read live, not from its snapshot: the snapshot is
            // taken at the month's first launch, and a point frozen there
            // disagreed with the net worth printed above the chart after every
            // spend, sale or price refresh since. Past months stay as recorded.
            let snap = back == 0
                ? snapshot(data, today: today)
                : snaps.filter { cal.isDate($0.date, equalTo: start, toGranularity: .month) }
                    .max { $0.date < $1.date }
            return MonthPoint(month: start,
                              cash: snap?.cash,
                              netWorth: snap?.netWorth,
                              profit: realizedSalesProfit(data, in: interval),
                              points: pointsEarned(data, in: interval),
                              soldCount: data.items.filter { $0.sale.map { interval.holds($0.date) } ?? false }.count)
        }
    }

    /// A window the backward-looking screens report on: one month, one whole
    /// year, or everything the book holds.
    ///
    /// The raw value is what a picker compares and what could be stored, so it
    /// stays these ASCII shapes whatever language the app is showing.
    enum Period: Hashable {
        case all
        case year(Int)
        case month(year: Int, month: Int)

        var id: String {
            switch self {
            case .all: return "all"
            case .year(let y): return "y\(y)"
            case .month(let y, let m): return "m\(y)-\(m)"
            }
        }

        static func from(id: String) -> Period? {
            if id == "all" { return .all }
            if id.hasPrefix("y"), let y = Int(id.dropFirst()) { return .year(y) }
            if id.hasPrefix("m") {
                let parts = id.dropFirst().split(separator: "-")
                if parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) {
                    return .month(year: y, month: m)
                }
            }
            return nil
        }

        /// nil for `.all`, which has no bounds — a caller that needs an
        /// interval treats nil as "no filtering".
        var interval: DateInterval? {
            let cal = Calendar.book
            switch self {
            case .all:
                return nil
            case .year(let y):
                guard let start = cal.date(from: DateComponents(year: y, month: 1, day: 1)),
                      let end = cal.date(from: DateComponents(year: y + 1, month: 1, day: 1)) else { return nil }
                return DateInterval(start: start, end: end)
            case .month(let y, let m):
                guard let start = cal.date(from: DateComponents(year: y, month: m, day: 1)),
                      let end = cal.date(byAdding: .month, value: 1, to: start) else { return nil }
                return DateInterval(start: start, end: end)
            }
        }

        /// The first day of the window, for naming it on screen.
        var start: Date? { interval?.start }

        func contains(_ date: Date) -> Bool { interval?.holds(date) ?? true }
    }

    /// Selling over a period. `.all` reports the whole book.
    struct PeriodSummary {
        let period: Period
        let soldCount: Int
        /// What the sales actually paid, after fees and postage.
        let revenue: Int
        let profit: Int
        /// Points the period's *purchases* paid back — counted on the buy
        /// date, so this fills up whether or not anything sold.
        let points: Int
        /// Days from purchase to sale, averaged over the period's sales.
        let averageDaysHeld: Int?
    }

    static func summary(_ data: AppData, for period: Period) -> PeriodSummary {
        let sold = data.items.filter { $0.sale.map { period.contains($0.date) } ?? false }
        let held = sold.compactMap { daysHeld($0) }
        let bought = data.items.filter { period.contains($0.boughtOn) }
        return PeriodSummary(period: period,
                             soldCount: sold.reduce(0) { $0 + $1.units },
                             // A point sale paid points, not money: it is in
                             // profit's points side, never in what sales paid.
                             revenue: sold.filter { !soldForPoints($0, data) }.reduce(0) { $0 + ($1.sale?.received ?? 0) },
                             profit: sold.reduce(0) { $0 + (realizedProfit($1, data) ?? 0) },
                             points: bought.reduce(0) { $0 + $1.pointsEarned },
                             averageDaysHeld: held.isEmpty ? nil : held.reduce(0, +) / held.count)
    }

    /// How long an item sat before it sold. nil while it is unsold — there is
    /// no answer yet, which is different from zero days.
    static func daysHeld(_ item: Item) -> Int? {
        guard let sale = item.sale else { return nil }
        return Calendar.book.dateComponents([.day], from: item.boughtOn, to: sale.date).day
    }

    /// Whole days of cover left on a warranty, counted from day to day in the
    /// book's calendar: 0 is the last covered day, below 0 has ended. Counting
    /// from the clock instead rounded a cover that ended 19 hours ago to 0
    /// days and showed it as still running.
    static func warrantyDaysLeft(until: Date, today: Date) -> Int {
        let cal = Calendar.book
        return cal.dateComponents([.day], from: cal.startOfDay(for: today), to: cal.startOfDay(for: until)).day ?? 0
    }

    /// The same cover as whole years and the months over them, for one that
    /// runs a year or more: 548 days said as "1 year" lost half a year.
    static func warrantyLeft(until: Date, today: Date) -> (years: Int, months: Int) {
        let cal = Calendar.book
        let left = cal.dateComponents([.year, .month], from: cal.startOfDay(for: today), to: cal.startOfDay(for: until))
        return (max(0, left.year ?? 0), max(0, left.month ?? 0))
    }

    // MARK: - Browsing the inventory

    /// Which items a list is about.
    enum ItemStatus: String, CaseIterable { case owned, forSale, keeping, sold, all }

    /// How the list is ordered. `fastest` and `slowest` only mean anything for
    /// something that has sold, so unsold items sink to the bottom under them
    /// rather than being dropped — the filter decides what is in the list, the
    /// sort only decides the order.
    enum ItemSort: String, CaseIterable {
        case newest, oldest, priceHigh, priceLow, profitHigh, profitLow, points, fastest, slowest
    }

    /// The date a list is ordered and filtered by: when it sold if it has, and
    /// when it was bought if it has not. "What did I sell in September" and
    /// "what did I buy in September" are the same question asked of the two
    /// halves of the book.
    static func listDate(_ item: Item) -> Date { item.sale?.date ?? item.boughtOn }

    /// The figure a list shows against an item: what it fetched if it sold,
    /// what it should fetch if it has not.
    static func listPrice(_ item: Item) -> Int { item.sale?.price ?? item.estimatedPrice }

    /// The inventory as a screen reads it: filtered by status, period and
    /// typed name, then ordered. One function, so the list and anything
    /// summarising it can never disagree about which items are in view.
    /// An empty `search` matches everything; the order is the chosen one
    /// either way, so searching narrows the list without reshuffling it.
    static func items(_ data: AppData, status: ItemStatus, period: Period, sort: ItemSort,
                      search: String = "") -> [Item] {
        let byStatus = data.items.filter { item in
            switch status {
            case .owned: return !item.isSold
            case .forSale: return !item.isSold && !item.keep
            case .keeping: return !item.isSold && item.keep
            case .sold: return item.isSold
            case .all: return true
            }
        }
        let inPeriod = byStatus.filter { period.contains(listDate($0)) }
        let found = inPeriod.filter { matches($0, search: search) }
        return found.sorted { a, b in
            switch sort {
            case .newest: return listDate(a) > listDate(b)
            case .oldest: return listDate(a) < listDate(b)
            case .priceHigh: return listPrice(a) > listPrice(b)
            case .priceLow: return listPrice(a) < listPrice(b)
            // The trade with its points, which is the figure each row shows.
            case .profitHigh: return trade(a, data).total > trade(b, data).total
            case .profitLow: return trade(a, data).total < trade(b, data).total
            case .points: return a.pointsEarned > b.pointsEarned
            case .fastest, .slowest:
                // Unsold last under either, and a stable order among them.
                switch (daysHeld(a), daysHeld(b)) {
                case let (x?, y?): return sort == .fastest ? x < y : x > y
                case (nil, _?): return false
                case (_?, nil): return true
                case (nil, nil): return listDate(a) > listDate(b)
                }
            }
        }
    }

    /// What an item made, or is expected to make, in cash — the figure the
    /// profit sorts use, so the order matches the number on the row.
    static func profit(_ item: Item, _ data: AppData) -> Int {
        realizedProfit(item, data) ?? expectedProfit(item, channelName: item.plannedChannel, data)
    }

    // MARK: - Searching by name

    /// What a name and a query are both reduced to before they are compared:
    /// lowercase, diacritics and full-width forms folded, everything that is
    /// not a letter or a digit dropped, then split where letters meet digits.
    /// "200mm F/2.8", "200mm f2.8" and "200mmf2.8" all come out as the letters
    /// "mmf" and the numbers ["200", "28"] — which is why any of them finds
    /// the others.
    struct SearchKey: Equatable {
        /// Every letter in order, with the gaps closed up.
        var letters = ""
        /// Each run of digits in order. On camera gear this is the part that
        /// identifies the thing: 200, 28, 5d, a7.
        var numbers: [String] = []
        var isEmpty: Bool { letters.isEmpty && numbers.isEmpty }
    }

    static func searchKey(_ text: String) -> SearchKey {
        // Punctuation goes before the split, not at it, so "f/2.8" and "f28"
        // both read as one number: nobody types the dot the same way twice.
        // Sony prints α where everyone types a: "a7c" has to find "α7C".
        let flat = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "α", with: "a")
            .filter { $0.isLetter || $0.isNumber }
        var key = SearchKey()
        var digits = ""
        for ch in flat {
            if ch.isNumber {
                digits.append(ch)
            } else {
                if !digits.isEmpty { key.numbers.append(digits); digits = "" }
                key.letters.append(ch)
            }
        }
        if !digits.isEmpty { key.numbers.append(digits) }
        return key
    }

    /// How many of `typed`'s letters appear in `name`, in order — the
    /// forgiving half of the match, and the reason "mm" typed into a name
    /// that never had one is not fatal.
    private static func overlap(_ typed: String, _ name: String) -> Int {
        var rest = Substring(name)
        var hits = 0
        for ch in typed where !rest.isEmpty {
            if let i = rest.firstIndex(of: ch) {
                hits += 1
                rest = rest[rest.index(after: i)...]
            }
        }
        return hits
    }

    /// Does this item's name answer the query? Numbers anchor the match:
    /// every number typed has to appear inside a number in the name (a
    /// one-digit one has to be a whole number of it), so a "200" never turns
    /// up a 24-70 and a "Z8" never turns up an f2.8. Letters are the hint on top of it.
    ///
    /// A typed number is a commitment, typed letters are not. With no number
    /// to anchor on, every letter has to be in the name in order — the
    /// ordinary "type the start of it" search. With a number, half the letters
    /// will do, which is what makes "200mmf2.8" find "200 f2.8": the "mm" is
    /// missing from the name and the brand is missing from the query, and
    /// nobody writes a lens down the same way twice.
    static func matches(_ item: Item, search: String) -> Bool {
        matches(nameKey: searchKey(item.name), query: searchKey(search))
    }

    /// The same match on keys already worked out, for a list searched on
    /// every keystroke: folding each name again is what made typing lag.
    static func matches(nameKey name: SearchKey, query q: SearchKey) -> Bool {
        if q.isEmpty { return true }
        // One digit is a model number ("Z8", "α7"), not part of a focal
        // length or aperture: inside a longer number it found a 70-200 f2.8
        // for "Nikon Z8" (the 8 of "28"). Longer numbers still match inside
        // one, so "200" finds a 70-200.
        for n in q.numbers where !name.numbers.contains(where: { n.count == 1 ? $0 == n : $0.contains(n) }) { return false }
        if q.letters.isEmpty { return true }
        let hits = overlap(q.letters, name.letters)
        return q.numbers.isEmpty ? hits == q.letters.count : hits * 2 >= q.letters.count
    }

    /// The months the book has anything in, newest first, so a month picker
    /// offers only months with something to show.
    static func monthsWithActivity(_ data: AppData, today: Date = .now) -> [Period] {
        let cal = Calendar.book
        var starts = Set<Date>()
        if let thisMonth = cal.dateInterval(of: .month, for: today)?.start { starts.insert(thisMonth) }
        for item in data.items {
            for date in [item.boughtOn, item.sale?.date].compactMap({ $0 }) {
                if let start = cal.dateInterval(of: .month, for: date)?.start { starts.insert(start) }
            }
        }
        return starts.sorted(by: >).compactMap { start in
            let c = cal.dateComponents([.year, .month], from: start)
            guard let y = c.year, let m = c.month else { return nil }
            return .month(year: y, month: m)
        }
    }

    /// The years the book has anything in, newest first. The picker offers only
    /// these: a year with no purchase and no sale has nothing to show, and this
    /// year is always offered so a fresh book still has something to land on.
    static func yearsWithActivity(_ data: AppData, today: Date = .now) -> [Int] {
        let cal = Calendar.book
        var years = Set([cal.component(.year, from: today)])
        for item in data.items {
            years.insert(cal.component(.year, from: item.boughtOn))
            if let sale = item.sale { years.insert(cal.component(.year, from: sale.date)) }
        }
        return years.sorted(by: >)
    }

    // MARK: - Cards

    /// Where a card is in its month. The typed `debt` is the statement that
    /// closed at `lastClosing` and is paid on `statementDue`; everything since
    /// is unbilled and lands on the statement after.
    struct CardCycle {
        let card: CreditCard
        let previousClosing: Date
        let lastClosing: Date
        let nextClosing: Date
        /// Where the unbilled charges start: the day after the last closing,
        /// since a charge made on the closing day is on the statement that
        /// closes that day. Without a closing day, the start of today.
        let unbilledFrom: Date
        /// When the typed statement is paid. In the past when it already was.
        let statementDue: Date
        /// When the charges since `lastClosing` are paid.
        let unbilledDue: Date
        /// Stock cost charged in (previousClosing, lastClosing] — inside `debt`.
        let statementStockCost: Int
        /// Stock cost charged after `lastClosing` — on no statement yet.
        let unbilledStockCost: Int
        /// Card-paid bills that fell in (previousClosing, lastClosing].
        let statementBills: Int
        /// Card-paid bills that fell in (lastClosing, today].
        let unbilledBills: Int
        /// Card-paid bills still to fall in (today, nextClosing].
        let comingBills: Int
        /// Card-paid bills that come every month, for cycles further out. A
        /// yearly one is added only to the statement its month falls on
        /// (`yearlyCardBills`), never to every month's.
        let monthlyBills: Int
        /// Whether the typed statement is still owed or already paid.
        let statementOpen: Bool
        /// The statement this cycle: the typed figure, or once a closing has
        /// passed since it was typed, what the book's own charges add up to.
        let statementAmount: Int
        /// Paid to the card since the statement closed.
        let paid: Int
        /// Everyday spending already charged since `unbilledFrom` — no stock,
        /// no scheduled bill. Part of this month's living, already in
        /// `unbilled`, so the projection only adds what is left of it.
        var unbilledLiving: Int = 0

        /// What the statement holds that is neither stock nor a bill you
        /// listed: groceries, trains, the rest of life. The book cannot see
        /// those, so it reads them off the statement and assumes next month
        /// looks the same.
        var livingEstimate: Int { max(0, statementAmount - statementStockCost - statementBills) }
        /// Charged, not yet on a statement. A liability today.
        var unbilled: Int { max(0, unbilledStockCost + unbilledBills - max(0, paid - statementAmount)) }
        /// The statement after the current one, as far as the book can tell.
        /// Living is a month's worth in all: what was already charged since
        /// the closing is in `unbilled`, so only the rest of the estimate is
        /// added. Adding the whole estimate on top counted the groceries
        /// already bought this cycle twice.
        var projectedNext: Int { unbilled + comingBills + max(0, livingEstimate - unbilledLiving) }
        /// Statements further out: bills and living only — no stock is assumed.
        var projectedSteady: Int { monthlyBills + livingEstimate }
        /// Typed debt while it is still owed; zero once its due day has passed.
        var owedStatement: Int { statementOpen ? max(0, statementAmount - paid) : 0 }
    }

    static func cycle(for card: CreditCard, _ data: AppData, today: Date = .now) -> CardCycle {
        let cal = Calendar.book
        let day = cal.startOfDay(for: today)
        let ledger = data.ledgerStart != nil
        var last: Date, prev: Date, next: Date
        if let c = card.closingDay {
            last = latest(day: c, onOrBefore: day)
            // Each closing is the closing day of its own month, clamped there
            // and not carried from `last`: a 31st that fell on Apr 30 would
            // otherwise put the closings either side on Mar 30 and May 30, and
            // a charge on Mar 31, already in March's statement, counted again.
            prev = date(day: c, in: cal.date(byAdding: .month, value: -1, to: last)!)
            next = date(day: c, in: cal.date(byAdding: .month, value: 1, to: last)!)
            // A statement whose debit was pushed past the next closing is still
            // the open one until it leaves: 31日締め 27日払い closes January's
            // statement on Jan 31, due Sat 27 Feb, which leaves Mon 1 Mar —
            // after February's closing. Moving on at Feb 28 dropped it unpaid
            // and never offered its debit.
            let prevDebit = BusinessCalendar.shift(self.next(day: card.dueDay, after: prev), .later)
            if prevDebit > day {
                next = last
                last = prev
                prev = date(day: c, in: cal.date(byAdding: .month, value: -1, to: last)!)
            }
        } else {
            // No closing day: the book cannot tell billed from unbilled, so it
            // treats the typed figure as everything charged up to today. The
            // "statement" therefore closes today, which makes both unbilled
            // windows below empty on their own — anything already charged is
            // inside `debt`, and counting it again was double-counting every
            // card-paid bill (a rent on the 5th appeared in the typed figure
            // *and* as an unbilled charge).
            last = day
            prev = cal.date(byAdding: .month, value: -1, to: day)!
            next = cal.date(byAdding: .month, value: 1, to: day)!
        }
        // With a known closing day the due date is fixed by the calendar and
        // can be in the past, meaning the typed figure was paid. Without one
        // the statement closed today, so its due day is always still ahead.
        // A debit due on a weekend or holiday leaves the next business day.
        // Without a closing day "today" is the closing, and the debit is the
        // first one that leaves after it — taken as a moved debit, not a
        // nominal day: on Sat 27 Feb the 27th's debit still leaves Mon 1 Mar,
        // and the nominal day after today (27 Mar) would skip it, so it was
        // never offered to confirm and the forecast jumped a month.
        let statementDue = card.closingDay != nil
            ? BusinessCalendar.shift(self.next(day: card.dueDay, after: last), .later)
            : nextDebit(day: card.dueDay, today: cal.date(byAdding: .day, value: 1, to: day)!)
        // The unbilled charges are paid one due day after the statement, and
        // never on the same day as it: if the statement slipped a month above,
        // they slip with it.
        let unbilledDue = BusinessCalendar.shift(self.next(day: card.dueDay, after: max(next, statementDue)), .later)

        // Items whose purchase is booked are counted through it; only items
        // without one (from before the book kept transactions, or imported)
        // are counted directly. A sale's income says nothing about how the
        // thing was paid for.
        let linked = Set(transactions(data).filter { $0.kind == .asset }.compactMap(\.itemID))
        // A part sold off a purchase was paid for by the purchase's own
        // transaction, whichever part that one is linked to.
        let linkedLots = Set(data.items.filter { linked.contains($0.id) }.compactMap(\.lotID))
        let charged = data.items.filter { $0.cardName == card.name && !linked.contains($0.id)
            && !($0.lotID.map(linkedLots.contains) ?? false) }
        func itemCost(from: Date, before end: Date) -> Int {
            charged.filter { $0.boughtOn >= from && $0.boughtOn < end }.reduce(0) { $0 + $1.cost }
        }
        // Charges are cut at the day, not the closing's midnight: 15日締め
        // puts a tap at 14:00 on the 15th on the statement closing that day.
        // Without a closing day the statement closes today, as before.
        let dayAfter = { (d: Date) in cal.date(byAdding: .day, value: 1, to: d)! }
        let cut = { (d: Date) in card.closingDay != nil ? dayAfter(d) : d }
        let end = dayAfter(day)
        // A bill on the Every month list is counted from the list only for days
        // before the book kept transactions; from then on it is posted as a
        // transaction on its day and counted there.
        let bills = (data.recurring ?? []).filter { $0.active && !$0.isIncome && $0.paidBy == card.name }
        func billsFalling(after from: Date, through to: Date, past: Bool) -> Int {
            bills.reduce(0) { sum, r in
                let hits = dates(day: r.day, after: from, through: to)
                    .filter { recurs(r, on: $0) && (!past || isLegacy($0, data)) }.count
                return sum + r.amount * hits
            }
        }

        // Without a closing day the typed figure was read on some day; what
        // was charged after it belongs on top of it.
        var typedFrom = last
        if card.closingDay == nil, ledger {
            typedFrom = cal.startOfDay(for: card.statementDate ?? data.ledgerStart!)
        }
        let inStatement = itemCost(from: cut(prev), before: cut(last)) + charges(on: card, from: cut(prev), before: cut(last), data)
        // Without a closing day today's charges are inside the statement
        // (typed figure + charges through today), so nothing is unbilled yet.
        let unbilledStart = card.closingDay != nil ? cut(last) : end
        let unbilledCost = itemCost(from: unbilledStart, before: end) + charges(on: card, from: unbilledStart, before: end, data)
        let statementBills = billsFalling(after: prev, through: last, past: true)

        // The typed figure stands until a closing after it: that statement the
        // book adds up itself from the charges in its window.
        var statement = card.debt
        var stockInStatement = inStatement
        if ledger, card.closingDay != nil {
            if let anchor = statementAnchor(card, data), last > anchor { statement = inStatement + statementBills }
        } else if ledger {
            let since = charges(on: card, from: typedFrom, before: end, data)
            statement = card.debt + since
            // Living is read off the typed figure only, never off the charges
            // after it: those are in `statement` already, and measuring them
            // against the last month instead of the same window left the typed
            // debt in the estimate for good — a ¥100,000 figure paid off in
            // September was still projected as ¥100,000 of living every month.
            // Once its due day has passed the typed figure is paid, and the
            // book has its own charges to go on, as with a closing day.
            let typedDue = BusinessCalendar.shift(self.next(day: card.dueDay, after: typedFrom), .later)
            stockInStatement = itemCost(from: cut(prev), before: cut(last)) + since
                + (typedDue <= day ? card.debt : 0)
        }
        // A payment on the closing day itself is toward that statement. When
        // the statement before it was debited after this closing (31日締め
        // 27日払い leaving Mon 1 Mar, after February's closing), that debit
        // and anything before it paid the earlier statement: counted here it
        // wiped out February's statement the day January's left.
        var paidFrom = card.closingDay == nil ? typedFrom : last
        if card.closingDay != nil {
            let earlierDebit = BusinessCalendar.shift(self.next(day: card.dueDay, after: prev), .later)
            if earlierDebit >= last, earlierDebit <= day { paidFrom = dayAfter(cal.startOfDay(for: earlierDebit)) }
        }
        let paid = payments(to: card, from: paidFrom, before: end, data)

        return CardCycle(card: card, previousClosing: prev, lastClosing: last, nextClosing: next,
                         unbilledFrom: unbilledStart,
                         statementDue: statementDue, unbilledDue: unbilledDue,
                         statementStockCost: stockInStatement, unbilledStockCost: unbilledCost,
                         statementBills: statementBills,
                         unbilledBills: billsFalling(after: last, through: day, past: true),
                         comingBills: billsFalling(after: day, through: next, past: false),
                         monthlyBills: bills.filter { $0.month == nil }.reduce(0) { $0 + $1.amount },
                         statementOpen: statementDue > day,
                         statementAmount: statement,
                         paid: paid,
                         unbilledLiving: livingCharges(on: card, from: unbilledStart, before: end, data))
    }

    /// The closing the typed figure was read for, on a card with a closing day
    /// in a book that keeps transactions. A cycle that closed before it is
    /// older than the figure, which says nothing about it.
    static func statementAnchor(_ card: CreditCard, _ data: AppData) -> Date? {
        guard let c = card.closingDay, let start = data.ledgerStart else { return nil }
        return Calendar.book.startOfDay(for: card.statementDate ?? latest(day: c, onOrBefore: start))
    }

    /// The typed statement a card keeps when only its closing day changes and
    /// no figure was typed: what is owed today stays owed, and no charge moves
    /// from one side of the closing to the other. Saving the shown figure as
    /// the debt dated at the new closing counted the charges after it twice
    /// (inside the figure and again as unbilled), and going back to no closing
    /// day dropped the ones between the old closing and today.
    static func reanchored(_ old: CreditCard, closingDay: Int?, _ data: AppData, today: Date = .now) -> (debt: Int, statementDate: Date) {
        let was = cycle(for: old, data, today: today)
        var probe = old
        probe.closingDay = closingDay
        probe.debt = 0
        if closingDay == nil {
            // Everything owed now becomes the figure as of today.
            return owedToday(probe, owed: was.owedStatement + was.unbilled, data, today: today)
        }
        // The new closing splits what was owed: the part charged after it is
        // unbilled and counted by the cycle, the rest is the statement. It
        // starts from what is owed now, not what was charged: a payment
        // between the old anchor and the new closing is in neither of the new
        // figures, and building on the gross sum dropped it. The payments
        // the new cycle will take off again are added back.
        probe.statementDate = cycle(for: probe, data, today: today).lastClosing
        let fresh = cycle(for: probe, data, today: today)
        let owed = was.owedStatement + was.unbilled + fresh.paid
        return (max(0, owed - fresh.unbilledStockCost - fresh.unbilledBills), fresh.lastClosing)
    }

    /// The typed figure, dated today, that leaves a card without a closing
    /// day owing `owed`: the cycle adds today's own charges on top of the
    /// figure and takes today's payments off it, so they are taken out here
    /// — a spend booked this morning is already inside what the card owes.
    static func owedToday(_ card: CreditCard, owed: Int, _ data: AppData, today: Date = .now) -> (debt: Int, statementDate: Date) {
        let day = Calendar.book.startOfDay(for: today)
        var probe = card
        probe.closingDay = nil
        probe.debt = 0
        probe.statementDate = day
        let fresh = cycle(for: probe, data, today: today)
        return (max(0, owed - (fresh.statementAmount - fresh.paid)), day)
    }

    /// Yearly bills paid by the card that fall in (from, to]: a statement
    /// further out holds one only in its month.
    static func yearlyCardBills(_ card: CreditCard, _ data: AppData, after from: Date, through to: Date) -> Int {
        (data.recurring ?? []).filter { $0.active && !$0.isIncome && $0.paidBy == card.name && $0.month != nil }
            .reduce(0) { sum, r in
                sum + r.amount * dates(day: r.day, after: from, through: to).filter { recurs(r, on: $0) }.count
            }
    }

    /// Typed statements still owed, across cards.
    static func cardDebt(_ data: AppData, today: Date = .now) -> Int {
        data.cards.reduce(0) { $0 + cycle(for: $1, data, today: today).owedStatement }
    }

    /// Charged on a card, on no statement yet.
    static func unbilledCharges(_ data: AppData, today: Date = .now) -> Int {
        data.cards.reduce(0) { $0 + cycle(for: $1, data, today: today).unbilled }
    }

    // MARK: - Instalments

    static func installments(_ data: AppData) -> [Installment] { data.installments ?? [] }

    /// Everything still to be paid across every plan, fee included — what will
    /// actually leave the bank.
    static func installmentRemaining(_ data: AppData, today: Date = .now) -> Int {
        installments(data).reduce(0) { $0 + $1.remaining(on: today) }
    }

    /// The debt part of what remains: the fee not yet accrued is a cost still to
    /// come, not money owed today.
    static func installmentPrincipal(_ data: AppData, today: Date = .now) -> Int {
        installments(data).reduce(0) { $0 + $1.remaining(on: today) - remainingFee($1, today: today) }
    }

    /// 分割手数料 spread evenly over the payments; this is the part still ahead.
    static func remainingFee(_ plan: Installment, today: Date = .now) -> Int {
        guard plan.months > 0, plan.feeTotal > 0 else { return 0 }
        return plan.feeTotal * plan.monthsLeft(on: today) / plan.months
    }

    /// The fee inside one debit.
    static func feePerPayment(_ plan: Installment) -> Int {
        plan.months > 0 ? plan.feeTotal / plan.months : 0
    }

    // MARK: - Schedule

    enum EventKind { case income, card, installment, bill, payout }

    /// One thing that will move cash on a day. `amount` is signed: money in
    /// is positive.
    struct ScheduledEvent: Identifiable {
        var id: String { "\(kind)-\(label)-\(date.timeIntervalSince1970)" }
        let date: Date
        /// The name of the card, plan or bill. The user's own words,
        /// shown as written.
        let label: String
        /// What kind of movement it is. Copy, so it is resolved here rather
        /// than handed to the view as a key: half the values are a lender's
        /// name, and only this side knows which is which.
        let detail: String
        let amount: Int
        let kind: EventKind
        /// The account the money leaves or lands in, when the book knows it:
        /// a card's payFrom, a bill's wallet, the account a marketplace
        /// withdraws to. nil for a card or plan with nowhere set.
        var account: String? = nil
        /// The day it was due on, when a weekend or holiday moved it.
        var movedFrom: Date? = nil
    }

    /// The nominal day `day` of the month that `rule` slid onto `date`, if a
    /// slide happened: "moved from the 10th".
    static func movedFrom(_ date: Date, day: Int, _ rule: BusinessCalendar.Shift) -> Date? {
        let cal = Calendar.book
        for offset in [0, -1, 1] {
            guard let month = cal.date(byAdding: .month, value: offset, to: date) else { continue }
            let nominal = self.date(day: day, in: month)
            if !cal.isDate(nominal, inSameDayAs: date), cal.isDate(BusinessCalendar.shift(nominal, rule), inSameDayAs: date) {
                return nominal
            }
        }
        return nil
    }

    /// Everything that will move cash in (today, end], soonest first. Card-paid
    /// bills are not listed on their own day: they are inside the card events.
    static func events(_ data: AppData, from today: Date, to end: Date) -> [ScheduledEvent] {
        let cal = Calendar.book
        let day = cal.startOfDay(for: today)
        var out: [ScheduledEvent] = []
        func add(_ date: Date, _ label: String, _ detail: String, _ amount: Int, _ kind: EventKind, _ account: String? = nil,
                 dueDay: Int? = nil, rule: BusinessCalendar.Shift = .later) {
            // What falls today has happened. A withdrawal asked for today is
            // dated the day it lands, which is always later.
            guard date > day, date <= end, amount != 0 else { return }
            out.append(ScheduledEvent(date: date, label: label, detail: detail, amount: amount, kind: kind,
                                      account: (account ?? "").isEmpty ? nil : account,
                                      movedFrom: dueDay.flatMap { movedFrom(date, day: $0, rule) }))
        }

        for card in data.cards {
            let c = cycle(for: card, data, today: today)
            add(c.statementDue, card.name, String(localized: "Statement"), -c.owedStatement, .card, card.payFrom, dueDay: card.dueDay)
            add(c.unbilledDue, card.name, String(localized: "Next statement, projected"), -c.projectedNext, .card, card.payFrom, dueDay: card.dueDay)
            // Each later statement steps from the due day as written, not from
            // the debit before it: that one may have moved past a weekend, or
            // been pulled back to Feb 28, and a month added to it keeps the
            // drift for good. A move is a few days at most, so the next due
            // day after it is still next month's.
            var due = c.unbilledDue
            // Each of those statements holds a month of charges after the
            // one being paid at `unbilledDue`, which closes at `nextClosing`.
            var close = c.nextClosing
            while true {
                due = self.next(day: card.dueDay, after: due)
                guard due <= end else { break }
                let from = close
                close = card.closingDay.map { date(day: $0, in: cal.date(byAdding: .month, value: 1, to: from)!) }
                    ?? cal.date(byAdding: .month, value: 1, to: from)!
                add(BusinessCalendar.shift(due, .later), card.name, String(localized: "Projected from bills and living"),
                    -(c.projectedSteady + yearlyCardBills(card, data, after: from, through: close)), .card, card.payFrom,
                    dueDay: card.dueDay)
            }
        }

        for plan in installments(data) where !plan.closed {
            for k in plan.paidCount(on: today)..<plan.months {
                let date = plan.dueDate(at: k)
                let amount = plan.debit(at: k)
                if date > end || amount == 0 { break }
                add(date, plan.name, plan.lender.isEmpty ? String(localized: "Instalment") : plan.lender, -amount, .installment, plan.payFrom,
                    dueDay: plan.payDay ?? cal.component(.day, from: plan.firstDate))
            }
        }

        let cardNames = Set(data.cards.map(\.name))
        for r in (data.recurring ?? []) where r.active && !cardNames.contains(r.paidBy) {
            for date in scheduleDates(day: r.day, after: day, through: end, shift: shift(for: r, data), where: { recurs(r, on: $0) }) {
                add(date, r.name, r.isIncome ? String(localized: "Income") : String(localized: "Bill"), r.isIncome ? r.amount : -r.amount, r.isIncome ? .income : .bill, r.paidBy,
                    dueDay: r.day, rule: shift(for: r, data))
            }
        }

        // A marketplace balance pays nothing until it is withdrawn, and then
        // only from the day it lands: counted from the day it is asked for,
        // a debit in between was paid by money still on its way. The plan is
        // `withdrawal`'s, which Wallet's "withdraw by" note reads too.
        let scheduled = out
        for w in data.wallets where w.isMarketplace {
            let payout = balance(of: w, data) - (w.payoutFee ?? 0)
            guard payout > 0, let to = w.payoutTo,
                  let plan = withdrawal(of: w, data, events: scheduled, today: day) else { continue }
            add(plan.lands, String(localized: "Withdraw \(w.name)"), String(localized: "Withdraw"), payout, .payout, to)
        }

        return out.sorted { $0.date < $1.date }
    }

    /// Money that pays bills today: every account except a marketplace
    /// balance, which has to be withdrawn first and comes in through
    /// `events` as a payout.
    static func spendableCash(_ data: AppData) -> Int {
        data.wallets.filter { !$0.isMarketplace }.reduce(0) { $0 + balance(of: $1, data) }
    }

    /// One line of the upcoming list: a single dated movement, or several of
    /// one kind collapsed into one.
    struct EventGroup: Identifiable {
        var id: String { "\(kind)-\(first.timeIntervalSince1970)-\(count)" }
        let kind: EventKind
        /// The soonest of them, which is where the line sorts.
        let first: Date
        /// The last of them; the same day as `first` when there is only one.
        let last: Date
        let amount: Int
        let count: Int
        /// The movement itself when this line is one of them. A collapsed line
        /// has no single name, so this is nil and the view names the kind.
        let single: ScheduledEvent?
    }

    /// The upcoming movements with cards and instalment plans collapsed to one
    /// line each.
    ///
    /// Six statements and two plan debits are eight rows saying the same thing
    /// twice over, and this list is read at a glance — the chart above it
    /// already draws every individual step. A kind collapses only when it has
    /// more than one movement in the window, so a lone card still appears
    /// under its own name.
    ///
    /// Every event lands in exactly one line, so the lines add up to exactly
    /// what the events did. Nothing is counted twice and nothing is dropped.
    static func upcomingLines(_ data: AppData, from today: Date, to end: Date) -> [EventGroup] {
        let all = events(data, from: today, to: end)
        var lines: [EventGroup] = []
        for kind in [EventKind.card, .installment] {
            let of = all.filter { $0.kind == kind }
            guard of.count > 1 else { continue }
            lines.append(EventGroup(kind: kind,
                                    first: of.map(\.date).min()!,
                                    last: of.map(\.date).max()!,
                                    amount: of.reduce(0) { $0 + $1.amount },
                                    count: of.count,
                                    single: nil))
        }
        let collapsed = Set(lines.map(\.kind))
        for e in all where !collapsed.contains(e.kind) {
            lines.append(EventGroup(kind: e.kind, first: e.date, last: e.date,
                                    amount: e.amount, count: 1, single: e))
        }
        return lines.sorted { $0.first < $1.first }
    }

    // MARK: - Horizon

    /// How far Safe to spend looks. `payday` is the next salary; with no salary
    /// entered it falls back to thirty days.
    enum Horizon: Equatable {
        /// Through the day the last of the cards' nearest statements is paid,
        /// with whatever salary lands before it: "is there enough for every
        /// card this round, and what is left over". The default.
        case cards
        case days(Int)
        case payday
        case date(Date)

        static func stored(_ raw: String) -> Horizon {
            switch raw {
            case "60d": return .days(60)
            case "30d": return .days(30)
            case "payday": return .payday
            default: return .cards
            }
        }
        var storedValue: String {
            switch self {
            case .cards: return "cards"
            case .days(60): return "60d"
            case .payday: return "payday"
            default: return "30d"
            }
        }

        func end(_ data: AppData, today: Date) -> Date {
            let cal = Calendar.book
            let day = cal.startOfDay(for: today)
            switch self {
            case .cards:
                let dues = data.cards.map { card -> Date in
                    let c = Finance.cycle(for: card, data, today: today)
                    return c.statementOpen && c.statementDue > day ? c.statementDue : c.unbilledDue
                }.filter { $0 > day }
                return dues.max() ?? cal.date(byAdding: .day, value: 30, to: day)!
            case .days(let n): return cal.date(byAdding: .day, value: n, to: day)!
            case .date(let d): return max(cal.startOfDay(for: d), day)
            case .payday:
                guard let salary = Finance.salary(data) else { return cal.date(byAdding: .day, value: 30, to: day)! }
                // The day it lands, which is earlier when the 25th is a weekend.
                return Finance.scheduleDates(day: salary.day, after: day, through: cal.date(byAdding: .day, value: 70, to: day)!,
                                             shift: .earlier, where: { Finance.recurs(salary, on: $0) }).first
                    ?? Finance.next(day: salary.day, after: day)
            }
        }
    }

    /// Charged on cards and on no statement paid by `end`: spent already,
    /// owed later. Shown under Safe to spend so the figure is not read as
    /// covering next month's statement too; never subtracted from it.
    static func chargedNotBilled(_ data: AppData, after end: Date, today: Date = .now) -> Int {
        data.cards.reduce(0) { sum, card in
            let c = cycle(for: card, data, today: today)
            return sum + (c.unbilledDue > end ? c.unbilled : 0)
        }
    }

    /// The salary line, if one is entered: the income marked "salary", else the
    /// largest income — a monthly one first. A yearly bonus sets no pay
    /// period: it would start the pay period on the bonus day every month.
    static func salary(_ data: AppData) -> Recurring? {
        let incomes = (data.recurring ?? []).filter { $0.active && $0.isIncome }
        let monthly = incomes.filter { $0.month == nil }
        let pool = monthly.isEmpty ? incomes : monthly
        return pool.first { $0.category == "salary" } ?? pool.max { $0.amount < $1.amount }
    }

    /// The salary that sets a pay period: a monthly one only. A book whose
    /// only income is a yearly bonus has no payday, so its period is the
    /// calendar month rather than one starting on the bonus day every month.
    static func payday(_ data: AppData) -> Recurring? {
        salary(data).flatMap { $0.month == nil ? $0 : nil }
    }

    // MARK: - Safe to spend

    struct SafeToSpend {
        let end: Date
        let cash: Int
        let incoming: Int
        let cards: Int
        let installments: Int
        let bills: Int
        let buffer: Int
        var committed: Int { cards + installments + bills }
        var total: Int { cash + incoming - committed - buffer }
    }

    /// Cash, plus what is confirmed to arrive before `horizon`, minus what must
    /// be paid before it, minus the buffer kept back on purpose.
    static func safeToSpend(_ data: AppData, horizon: Horizon, today: Date = .now) -> SafeToSpend {
        let end = horizon.end(data, today: today)
        // "Until payday" means what has to last until the salary lands, so
        // the salary of that very day is not counted as money to spend before it.
        let list = events(data, from: today, to: end).filter { e in
            !(horizon == .payday && e.kind == .income && Calendar.book.isDate(e.date, inSameDayAs: end))
        }
        func sum(_ kinds: Set<EventKind>) -> Int { list.filter { kinds.contains($0.kind) }.reduce(0) { $0 + abs($1.amount) } }
        return SafeToSpend(end: end, cash: spendableCash(data),
                           incoming: sum([.income, .payout]),
                           cards: sum([.card]),
                           installments: sum([.installment]),
                           bills: sum([.bill]),
                           buffer: data.safetyBuffer)
    }

    // MARK: - Payment schedule

    /// One day of the schedule: everything that moves cash that day, and what
    /// is left once it has.
    struct DueDay: Identifiable {
        var id: Date { date }
        let date: Date
        /// Signed, money in positive — a salary day is a row too, because
        /// hiding it would make the balance jump for no visible reason.
        let amount: Int
        /// What is due, in the order it comes: card and plan names.
        let names: [String]
        /// The accounts the day's money leaves or lands in, in order.
        var accounts: [String] = []
        /// How many separate movements make up the day.
        var count: Int = 1
        /// The day it was due on, when a weekend or holiday moved it.
        var movedFrom: Date? = nil
        /// Cash left at the end of the day, if everything before it happens as
        /// planned.
        let balanceAfter: Int
        /// How much more has to be in the bank by then for the day to clear.
        /// The reserve is not in this: the question is whether the payment can
        /// physically be made. `Finance.shortfall(_:reserve:)` is where the
        /// reserve counts.
        var shortfall: Int { max(0, -balanceAfter) }
    }

    /// The forecast as a payment schedule, one row a day with the running
    /// balance — so a screen can say "by the 4th you are ¥120,000 short"
    /// instead of leaving the reader to add up a list.
    static func paymentsDue(_ data: AppData, to end: Date, today: Date = .now) -> [DueDay] {
        let cal = Calendar.book
        let grouped = Dictionary(grouping: events(data, from: today, to: end)) {
            cal.startOfDay(for: $0.date)
        }
        var balance = spendableCash(data)
        var out: [DueDay] = []
        for day in grouped.keys.sorted() {
            let of = grouped[day] ?? []
            let amount = of.reduce(0) { $0 + $1.amount }
            balance += amount
            // Deduped, order kept: two events for one card on one day would
            // otherwise print its name twice.
            var names: [String] = []
            // Every movement of the day is named, money out first: a day with
            // a salary and a bill is not read as the bill paying in.
            for e in of where e.amount < 0 && !names.contains(e.label) { names.append(e.label) }
            for e in of where e.amount >= 0 && !names.contains(e.label) { names.append(e.label) }
            var accounts: [String] = []
            for e in of { if let a = e.account, !accounts.contains(a) { accounts.append(a) } }
            out.append(DueDay(date: day, amount: amount, names: names,
                              accounts: accounts, count: of.count, movedFrom: of.compactMap(\.movedFrom).first,
                              balanceAfter: balance))
        }
        return out
    }

    /// Money expected in on or before `day` — a salary, a withdrawal, a
    /// repayment — which `paymentsDue`'s running balance already counts. A
    /// one-line answer that quotes that balance has to name it, or an unbooked
    /// salary reads as money already in the bank.
    static func incomeCounted(through day: Date, _ data: AppData, today: Date = .now) -> [ScheduledEvent] {
        events(data, from: today, to: Calendar.book.startOfDay(for: day)).filter { $0.amount > 0 }
    }

    /// How much extra has to be found, and the first day the schedule goes
    /// under `reserve`. nil when every day ends at or above it.
    ///
    /// The reserve is `AppData.safetyBuffer` wherever the household is judged
    /// (decision #45): the floor typed in Settings is the line the warning
    /// keeps, so a reserve that warned about nothing was a setting with no
    /// effect. 0 asks only whether the payments can be made at all.
    ///
    /// The amount is the *worst* day, not the first: that is the sum that has
    /// to be lined up. The date is the *first*, because that is the deadline.
    static func shortfall(_ days: [DueDay], reserve: Int = 0) -> (amount: Int, from: Date)? {
        let floor = max(0, reserve)
        let short = days.filter { $0.balanceAfter < floor }
        guard let first = short.first,
              let worst = short.min(by: { $0.balanceAfter < $1.balanceAfter }) else { return nil }
        return (floor - worst.balanceAfter, first.date)
    }

    // MARK: - Forecast

    struct ForecastPoint: Identifiable {
        var id: Date { date }
        let date: Date
        let balance: Int
    }

    struct Forecast {
        let points: [ForecastPoint]
        let lowest: ForecastPoint
        let buffer: Int
        /// How far the lowest point sits under the buffer; 0 when it never does.
        var shortfall: Int { max(0, buffer - lowest.balance) }
    }

    /// Cash day by day from today to `end`, every scheduled event applied on
    /// its day.
    static func projectedCashBalance(_ data: AppData, to end: Date, today: Date = .now) -> Forecast {
        let cal = Calendar.book
        var day = cal.startOfDay(for: today)
        var balance = spendableCash(data)
        let list = events(data, from: today, to: end)
        var points = [ForecastPoint(date: day, balance: balance)]
        var lowest = points[0]
        while day < end {
            day = cal.date(byAdding: .day, value: 1, to: day)!
            balance += list.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.amount }
            let p = ForecastPoint(date: day, balance: balance)
            points.append(p)
            if p.balance < lowest.balance { lowest = p }
        }
        return Forecast(points: points, lowest: lowest, buffer: data.safetyBuffer)
    }

    // MARK: - Net worth

    struct NetWorth {
        let cash: Int
        let inventory: Int
        let cardDebt: Int
        let unbilledCharges: Int
        let installmentPrincipal: Int
        /// Points that buy anything, at their face value. Shop-tied points
        /// are not in here.
        var points: Int = 0
        /// Things kept to use, at their worth (`keptAtWorth`). Apart from
        /// `inventory`, which is the stock to sell at what it would bring.
        var kept: Int = 0
        /// Sold, and still with the marketplace (`awaitingPayout`).
        var awaiting: Int = 0
        var assets: Int { cash + awaiting + inventory + kept + points }
        var liabilities: Int { cardDebt + unbilledCharges + installmentPrincipal }
        var total: Int { assets - liabilities }
    }

    /// Everything sold at its estimate, every card and plan paid off. Rent next year is not in here: it is not owed yet.
    static func netWorth(_ data: AppData, today: Date = .now) -> NetWorth {
        NetWorth(cash: cashNow(data),
                 inventory: liquidation(data),
                 cardDebt: cardDebt(data, today: today),
                 unbilledCharges: unbilledCharges(data, today: today),
                 installmentPrincipal: installmentPrincipal(data, today: today),
                 points: spendablePointsValue(data),
                 kept: keptAtWorth(data),
                 awaiting: awaitingPayout(data))
    }

    // MARK: - Monthly cash flow

    struct MonthlyCashFlow {
        let month: DateInterval
        let income: Int
        let resaleProfit: Int
        /// Every recurring bill, however it is paid.
        let fixedBills: Int
        /// What the statements say life costs beyond the bills listed.
        let livingEstimate: Int
        /// 分割手数料 falling in the month. Principal is not a cost.
        let interest: Int
        var planned: Int { income + resaleProfit - fixedBills - livingEstimate - interest }
        /// From the snapshots, when the month has one to compare against.
        let actualCashDelta: Int?
        let actualNetWorthDelta: Int?

        /// How the month has really gone against its plan. Positive is better
        /// than planned. nil until there is a snapshot to compare against.
        ///
        /// The gap is the point of showing both: `planned` leans on the cards'
        /// `livingEstimate`, so a month that keeps landing behind plan is the
        /// app telling you that estimate is too low.
        var againstPlan: Int? { actualNetWorthDelta.map { $0 - planned } }
    }

    /// Is the book getting richer or poorer from ordinary life? Income and
    /// resale profit in, bills and living out. Paying down a card or a plan is
    /// not a cost — that money was already counted when it was owed.
    static func monthlyCashFlow(_ data: AppData, month reference: Date, today: Date = .now) -> MonthlyCashFlow {
        let cal = Calendar.book
        let month = cal.dateInterval(of: .month, for: reference)!
        let recurring = (data.recurring ?? []).filter(\.active)
        let interest = installments(data).filter { !$0.closed }.reduce(0) { sum, plan in
            let hits = (0..<plan.months).filter { month.holds(plan.dueDate(at: $0)) }.count
            return sum + hits * feePerPayment(plan)
        }
        let living = data.cards.reduce(0) { $0 + cycle(for: $1, data, today: today).livingEstimate }

        let snaps = (data.snapshots ?? []).sorted { $0.date < $1.date }
        let start = snaps.first { month.holds($0.date) }
        let isCurrent = month.holds(today)
        var cashDelta: Int? = nil, worthDelta: Int? = nil
        if let start {
            if isCurrent {
                cashDelta = cashNow(data) - start.cash
                worthDelta = netWorth(data, today: today).total - start.netWorth
            } else if let end = snaps.first(where: { $0.date >= month.end }) {
                cashDelta = end.cash - start.cash
                worthDelta = end.netWorth - start.netWorth
            }
        }
        return MonthlyCashFlow(month: month,
                               income: recurring.filter(\.isIncome).reduce(0) { $0 + $1.amount },
                               resaleProfit: realizedSalesProfit(data, in: month),
                               fixedBills: recurring.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount },
                               livingEstimate: living,
                               interest: interest,
                               actualCashDelta: cashDelta,
                               actualNetWorthDelta: worthDelta)
    }

    /// The snapshot the month should hold, taken from the book as it stands.
    static func snapshot(_ data: AppData, today: Date = .now) -> CashSnapshot {
        CashSnapshot(date: today, cash: cashNow(data),
                     cardDebt: cardDebt(data, today: today),
                     installmentDebt: installmentRemaining(data, today: today),
                     netWorth: netWorth(data, today: today).total)
    }

    // MARK: - Calendar helpers

    /// `day` of the month `reference` falls in, pulled back to the month's last
    /// day when the month is shorter (a bill on the 31st lands on Feb 28).
    static func date(day: Int, in reference: Date) -> Date {
        let cal = Calendar.book
        let interval = cal.dateInterval(of: .month, for: reference)!
        let length = cal.range(of: .day, in: .month, for: reference)!.count
        return cal.date(byAdding: .day, value: min(max(day, 1), length) - 1, to: interval.start)!
    }

    /// Most recent occurrence of `day` on or before `today` (start of day).
    static func latest(day: Int, onOrBefore today: Date) -> Date {
        let cal = Calendar.book
        let candidate = date(day: day, in: today)
        if candidate <= today { return candidate }
        return date(day: day, in: cal.date(byAdding: .month, value: -1, to: today)!)
    }

    /// First occurrence of `day` strictly after `today` (start of day).
    static func next(day: Int, after today: Date) -> Date {
        let cal = Calendar.book
        let candidate = date(day: day, in: today)
        if candidate > today { return candidate }
        return date(day: day, in: cal.date(byAdding: .month, value: 1, to: today)!)
    }

    /// The day a debit on `day` of the month next leaves, on or after today:
    /// the nominal day moved to the business day after, as `cycle(for:)` moves
    /// a card's. A debit due on a Saturday the 26th that leaves on Monday the
    /// 28th is still ahead on the 27th.
    static func nextDebit(day: Int, today: Date) -> Date {
        let start = Calendar.book.startOfDay(for: today)
        let thisRound = BusinessCalendar.shift(latest(day: day, onOrBefore: start), .later)
        if thisRound >= start { return thisRound }
        return BusinessCalendar.shift(next(day: day, after: start), .later)
    }

    /// Whole days from today to `date`, never below zero: the countdown that
    /// stands beside a printed date, so the two count to the same day.
    static func daysUntil(_ date: Date, today: Date) -> Int {
        let cal = Calendar.book
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: today), to: cal.startOfDay(for: date)).day ?? 0)
    }

    /// Every occurrence of `day` in (from, through].
    static func dates(day: Int, after from: Date, through to: Date) -> [Date] {
        var out: [Date] = []
        var d = next(day: day, after: from)
        while d <= to {
            out.append(d)
            d = next(day: day, after: d)
        }
        return out
    }

    /// The days a line on the calendar actually moves money, inside (from, to]:
    /// its nominal day each month, kept by `filter` (a yearly bill's month),
    /// then slid to a business day. The window is read a little wider first so
    /// a salary pulled back from the 1st, or a debit pushed on from the 31st,
    /// still lands inside it.
    static func scheduleDates(day: Int, after from: Date, through to: Date, shift: BusinessCalendar.Shift,
                              where filter: (Date) -> Bool = { _ in true }) -> [Date] {
        let cal = Calendar.book
        let lo = cal.date(byAdding: .day, value: -10, to: from)!
        let hi = cal.date(byAdding: .day, value: 10, to: to)!
        return dates(day: day, after: lo, through: hi).filter(filter)
            .map { BusinessCalendar.shift($0, shift) }
            .filter { $0 > from && $0 <= to }
    }

    /// Income comes the business day before; a bank debit the business day
    /// after; a bill paid by card is a charge and keeps its day.
    static func shift(for r: Recurring, _ data: AppData) -> BusinessCalendar.Shift {
        if data.cards.contains(where: { $0.name == r.paidBy }) { return .none }
        return r.isIncome ? .earlier : .later
    }

    static func occurrences(day: Int, after from: Date, through to: Date) -> Int {
        dates(day: day, after: from, through: to).count
    }
}
