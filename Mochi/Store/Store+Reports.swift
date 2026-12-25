import Foundation

/// What Reports reads. Every figure is a `Finance` call.
extension Store {
    func previousReportInterval(_ p: Finance.SpendingPeriod, before i: DateInterval) -> DateInterval? {
        Finance.previousReportInterval(data, p, before: i)
    }
    func bestAndWorstTrades(for period: Finance.Period) -> (best: [Finance.ItemTrade], worst: [Finance.ItemTrade]) {
        Finance.bestAndWorstTrades(data, for: period)
    }
    func spendingSummary(_ p: Finance.SpendingPeriod, containing date: Date, by split: Finance.SpendingSplit,
                         scope: Finance.SpendingScope) -> Finance.SpendingSummary {
        Finance.spendingSummary(data, p, containing: date, by: split, scope: scope)
    }
    func monthlySpending(scope: Finance.SpendingScope) -> [Finance.MonthSpend] {
        Finance.monthlySpending(Finance.scoped(data, to: scope))
    }
    var keptMonthlyCost: Int { Finance.keptMonthlyCost(data) }
    func unsaidSpends(in interval: DateInterval) -> [Transaction] { Finance.unsaidSpends(data, in: interval) }
    func unsaid(in interval: DateInterval) -> Finance.Unsaid { Finance.unsaid(data, in: interval) }
}
