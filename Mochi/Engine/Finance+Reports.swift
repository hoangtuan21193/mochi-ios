import Foundation

/// What Reports › Profit asks beyond the result itself: which months it can
/// step to, and the trades that made and lost the most.
/// docs/design/seller-pivot.md.
extension Finance {
    /// The month or the year holding `date`. Selling has no pay period.
    static func reportPeriod(_ p: SpendingPeriod, containing date: Date) -> Period {
        let c = Calendar.book.dateComponents([.year, .month], from: date)
        return p == .year ? .year(c.year!) : .month(year: c.year!, month: c.month!)
    }

    /// The period before `i`, nil once nothing in the book is that old.
    static func previousReportInterval(_ data: AppData, _ p: SpendingPeriod, before i: DateInterval) -> DateInterval? {
        let dates = data.items.compactMap(\.sale?.date) + transactions(data).map(\.date)
        guard let first = dates.min(), first < i.start else { return nil }
        return previousSpendingInterval(data, p, before: i)
    }

    /// What sold in `period`, the most made first and the most lost first,
    /// `count` of each. Ranked on money alone, as net profit is; the points
    /// come along to be said beside it. A trade that broke even is in neither.
    static func bestAndWorstTrades(_ data: AppData, for period: Period, count: Int = 3) -> (best: [ItemTrade], worst: [ItemTrade]) {
        let trades = data.items.filter { $0.sale.map { period.contains($0.date) } ?? false }
            .map { ItemTrade(item: $0, result: trade($0, data)) }
        let best = trades.filter { $0.result.cash > 0 }.sorted { $0.result.cash > $1.result.cash }
        let worst = trades.filter { $0.result.cash < 0 }.sorted { $0.result.cash < $1.result.cash }
        return (Array(best.prefix(count)), Array(worst.prefix(count)))
    }
}
