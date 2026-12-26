import Foundation

/// The rules of selling as Settings writes them, and the sentences Ask Mochi
/// and Siri share, so one question has one answer.
extension Store {

    // MARK: - Settings

    func setDefaultPostage(_ value: Int) { data.defaultShippingFee = value; save() }

    /// Balances a marketplace holds until they are withdrawn.
    var marketplaces: [Wallet] { data.wallets.filter { $0.payoutTo != nil } }

    /// What one withdrawal from this marketplace costs.
    func setWithdrawalFee(_ wallet: Wallet, _ fee: Int) {
        guard let ix = data.wallets.firstIndex(where: { $0.id == wallet.id }) else { return }
        data.wallets[ix].payoutFee = fee
        save()
    }

    /// Whether spends in this category are the business's; nil asks on each.
    func setBusiness(_ category: SpendingCategory, _ business: Bool?) {
        var list = spendingCategories
        guard let ix = list.firstIndex(where: { $0.id == category.id }) else { return }
        list[ix].business = business
        data.spendingCategories = list
        save()
    }

    var ordersInProgress: Int { Finance.ordersInProgress(data) }

    // MARK: - Notices and the check-in

    func turningStale(after date: Date = .now) -> [Finance.StaleDay] { Finance.turningStale(data, after: date) }
    func businessResult(in interval: DateInterval) -> Finance.BusinessResult { Finance.businessResult(data, in: interval) }

    // MARK: - Answers

    /// "Did I make money this month?" in words, with the sum it comes from.
    var profitAnswer: String {
        let now = businessThisMonth, before = businessLastMonth
        let last = before.isEmpty ? nil : String(localized: "Last month was \(signed(before.profit)).")
        guard !now.isEmpty else {
            return [String(localized: "Nothing sold yet this month."), last].compactMap { $0 }.joined(separator: " ")
        }
        var out = [String(localized: "\(signed(now.profit)) so far this month: sales of \(format(now.sales)), less \(format(now.goods)) for the goods, \(format(now.feesAndPostage)) for fees and postage and \(format(now.expenses)) of business expenses.")]
        if now.refunds > 0 { out.append(String(localized: "Refunds took another \(format(now.refunds)).")) }
        if now.points > 0 { out.append(String(localized: "Points come on top: \(now.points.formatted()) pt.")) }
        if now.unsaidCount > 0 {
            out.append(String(localized: "Not marked business or personal, so left out: \(format(now.unsaidAmount))."))
        }
        if let last { out.append(last) }
        return out.joined(separator: " ")
    }
}
