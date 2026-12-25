import Foundation

/// Where a period's money went, for Reports › Expenses: the period
/// itself (a calendar month, a pay period or a year), its four figures, the
/// shares by category, shop or place, and the period's income followed to
/// where it went. docs/design/spending.md.
extension Finance {
    enum SpendingPeriod: String, CaseIterable { case month, payPeriod, year }
    enum SpendingSplit: String, CaseIterable { case categories, shops, places }
    /// Whose money it was. Business and personal leave out what nobody has
    /// marked (`unsaid`), so the two come short of All by exactly that.
    enum SpendingScope: String, CaseIterable { case business, personal, all }

    /// The book with only that side's spends and things in it, so every
    /// figure below is narrowed the same way instead of each filtering for
    /// itself. A purchase goes with the thing it bought: stock is business,
    /// what is kept to use is personal.
    static func scoped(_ data: AppData, to scope: SpendingScope) -> AppData {
        guard scope != .all else { return data }
        let business = scope == .business
        let kept = Set(data.items.filter(\.keep).map(\.id))
        var narrowed = data
        narrowed.items = data.items.filter { $0.keep != business }
        narrowed.transactions = transactions(data).filter { t in
            t.kind == .asset ? kept.contains(t.itemID ?? "") != business : isBusiness(t, data) == business
        }
        return narrowed
    }

    /// The spends of an interval nobody has marked: how many, and how much.
    struct Unsaid: Equatable {
        let count: Int
        let amount: Int
    }

    static func unsaidSpends(_ data: AppData, in interval: DateInterval) -> [Transaction] {
        unsaidSpends(data, for: .all).filter { interval.holds($0.date) }
    }

    static func unsaid(_ data: AppData, in interval: DateInterval) -> Unsaid {
        let list = unsaidSpends(data, in: interval)
        return Unsaid(count: list.count, amount: -list.reduce(0) { $0 + $1.spendingAmount })
    }

    /// What a month took off the worth of the things kept to use. Stock is
    /// left out: what it loses shows when it sells.
    static func keptMonthlyCost(_ data: AppData, today: Date = .now) -> Int {
        belongingsMonthlyCost(scoped(data, to: .personal), today: today)
    }

    /// The period of kind `p` that holds `date`. A pay period runs payday to
    /// the day before the next, from the day the salary
    /// lands (`payPeriod`); without a salary it is the calendar month.
    static func spendingInterval(_ data: AppData, _ p: SpendingPeriod, containing date: Date) -> DateInterval {
        let cal = Calendar.book
        switch p {
        case .month: return cal.dateInterval(of: .month, for: date)!
        case .year: return cal.dateInterval(of: .year, for: date)!
        case .payPeriod: return payPeriod(data, today: date)
        }
    }

    /// The one before, and the one after — nil when it has not begun yet:
    /// what was spent cannot be looked at ahead.
    static func previousSpendingInterval(_ data: AppData, _ p: SpendingPeriod, before i: DateInterval) -> DateInterval {
        spendingInterval(data, p, containing: i.start.addingTimeInterval(-1))
    }

    static func nextSpendingInterval(_ data: AppData, _ p: SpendingPeriod, after i: DateInterval, today: Date = .now) -> DateInterval? {
        i.end > today ? nil : spendingInterval(data, p, containing: i.end)
    }

    struct SpendingSummary {
        let interval: DateInterval
        let previousInterval: DateInterval
        /// What `change` is measured against: the period before, cut to as many
        /// days as this one has had while this one is still running. The whole
        /// of November against Dec 1–24 showed a large fall every December.
        let comparedInterval: DateInterval
        let spent: Int
        /// Nil when nothing was spent in the days compared: a change against
        /// an empty period is the whole figure, and says nothing.
        let change: Int?
        let shares: [Share]
        var largest: Share? { shares.first }
        let perDay: Int
        /// Days of the period gone by, today included.
        let days: Int
        let belongingBuys: Int
        /// Spends of the period on neither side, whatever the scope.
        let unsaid: Unsaid
    }

    static func spendingSummary(_ book: AppData, _ p: SpendingPeriod, containing date: Date,
                                by split: SpendingSplit, scope: SpendingScope = .all, today: Date = .now) -> SpendingSummary {
        let cal = Calendar.book
        let interval = spendingInterval(book, p, containing: date)
        let before = previousSpendingInterval(book, p, before: interval)
        let data = scoped(book, to: scope)
        let spent = spending(data, in: interval)
        var shares: [Share]
        switch split {
        case .categories: shares = spendingByCategory(data, in: interval)
        case .shops: shares = spendingByMerchant(data, in: interval)
        case .places: shares = spendingByPlace(data, in: interval)
        }
        // Rounded, not cut: 16.9% is 17%, as anyone would say it.
        for i in shares.indices { shares[i].percent = spent > 0 ? Int((Double(shares[i].amount) * 100 / Double(spent)).rounded()) : 0 }
        let lastDay = interval.holds(today) ? cal.startOfDay(for: today) : cal.date(byAdding: .day, value: -1, to: interval.end)!
        let days = max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: interval.start), to: lastDay).day ?? 0) + 1)
        let compared = interval.holds(today)
            ? DateInterval(start: before.start, end: min(before.end, cal.date(byAdding: .day, value: days, to: before.start)!))
            : before
        let previous = spending(data, in: compared)
        return SpendingSummary(interval: interval, previousInterval: before, comparedInterval: compared, spent: spent,
                               change: previous > 0 ? spent - previous : nil, shares: shares,
                               perDay: spent / days, days: days, belongingBuys: belongingBuys(data, in: interval),
                               unsaid: unsaid(book, in: interval))
    }

    /// Spending by the place kept on each transaction (a saved spot's name);
    /// what was spent with no place kept is one share of its own.
    static func spendingByPlace(_ data: AppData, in interval: DateInterval) -> [Share] {
        grouped(data, in: interval) { ($0.placeName ?? "").isEmpty ? "No place kept" : $0.placeName! }
            .sorted { $0.key < $1.key }
            .enumerated()
            .map { i, pair in
                Share(name: pair.key, amount: -pair.value.reduce(0) { $0 + $1.spendingAmount },
                      count: pair.value.count, colorIndex: i % 7)
            }
            // A share that is only a refund nets below zero: a ring, a
            // column or a flow cannot draw it, so it drops out. The
            // headline total still nets it.
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
    }

    /// The largest shares one by one and every other as one, so a chart that
    /// draws a few of them still adds up to the whole. One left over keeps its
    /// own name: "1 more" takes the same room and says less.
    static func folded(_ shares: [Share], showing n: Int) -> (top: [Share], rest: Share?, restCount: Int) {
        let others = shares.dropFirst(n)
        guard others.count > 1, let first = others.first else { return (shares, nil, 0) }
        return (Array(shares.prefix(n)),
                Share(name: "", amount: others.reduce(0) { $0 + $1.amount }, count: others.reduce(0) { $0 + $1.count },
                      colorIndex: first.colorIndex, percent: others.reduce(0) { $0 + $1.percent }),
                others.count)
    }

    /// A period's income followed to where it went: the largest shares one
    /// by one, the rest together, and what was left. Spending more than came
    /// in shows the gap as coming from what you had, never as a negative
    /// "left over". Things bought for stock or to keep are in neither side,
    /// as in the total.
    struct IncomeFlow {
        /// What came in, refunds to buyers taken off, and never below zero: a
        /// month that gave back more than it took had no income to follow.
        let income: Int
        /// Whether a refund to a buyer is what brought the income down, so an
        /// empty flow does not claim that nothing was booked.
        let refunded: Bool
        /// What spending took beyond the income.
        let fromSavings: Int
        let top: [Share]
        /// The shares after `top`, together; nil when there are none.
        let rest: Share?
        let restCount: Int
        let leftOver: Int
        var spent: Int { top.reduce(0) { $0 + $1.amount } + (rest?.amount ?? 0) }
    }

    static func incomeFlow(_ data: AppData, in interval: DateInterval, shares: [Share], showing n: Int = 3) -> IncomeFlow {
        let booked = transactions(data).filter { $0.kind == .income && interval.holds($0.date) }
        let income = max(0, booked.reduce(0) { $0 + $1.amount })
        let (top, rest, restCount) = folded(shares, showing: n)
        let spent = shares.reduce(0) { $0 + $1.amount }
        return IncomeFlow(income: income, refunded: booked.contains { $0.amount < 0 },
                          fromSavings: max(0, spent - income), top: top, rest: rest,
                          restCount: restCount, leftOver: max(0, income - spent))
    }
}
