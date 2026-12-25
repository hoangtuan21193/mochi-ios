import Foundation

/// What the Stock list and a thing's page read, and the lines said before a
/// sale is changed.
extension Store {
    func tradeSheet(_ item: Item) -> Finance.TradeSheet { Finance.tradeSheet(item, data) }

    /// "Rakuten Card · Linh": what paid for it, and whose that is once the
    /// book has more than one person.
    func paidWith(_ item: Item) -> String {
        let ownerID = data.cards.first { $0.name == item.cardName }?.ownerID
            ?? data.wallets.first { $0.name == item.cardName }?.ownerID
        let whose = data.owners.count > 1 ? ownerID.flatMap { owner(id: $0)?.name } : nil
        return metaLine(item.cardName, whose ?? "")
    }

    /// The account the sale's money went into; nil when none was booked.
    func saleLandedIn(_ item: Item) -> String? {
        guard let sale = item.sale else { return nil }
        return transactions.first { t in
            guard t.kind == .income, t.itemID == item.id, t.amount > 0 else { return false }
            // A sale from before the id was kept is found by the item, unless
            // an earlier sale of it came back.
            return sale.incomeID.map { $0 == t.id } ?? (item.pastSales ?? []).isEmpty
        }?.account
    }

    /// What taking the thing back does, said before the button.
    func returnOutcome(_ item: Item, on date: Date, postage: Int, from account: String) -> String {
        guard let sale = item.sale else { return "" }
        let day = date.formatted(.dateTime.day().month(.abbreviated))
        var parts: [String] = []
        if let landed = saleLandedIn(item), sale.received > 0 {
            parts.append(String(localized: "It is in stock again, and \(format(sale.received)) goes back out of \(landed) on \(day)."))
        } else {
            parts.append(String(localized: "It is in stock again. No sale money was booked, so none goes back."))
        }
        if postage > 0, !account.isEmpty {
            parts.append(String(localized: "The \(format(postage)) of postage leaves \(account) as a business expense."))
        }
        return parts.joined(separator: " ")
    }

    /// What giving `amount` back leaves the sale with, said before the button.
    func refundOutcome(_ item: Item, amount: Int, on date: Date) -> String {
        guard let sale = item.sale else { return "" }
        var after = item
        after.sale?.refund = amount == 0 ? nil : amount
        let left = tradeSheet(after)
        let made = left.profit < 0 ? String(localized: "a loss of \(format(-left.profit))")
                                   : String(localized: "profit \(format(left.profit))")
        if Finance.stage(sale) != .done {
            return String(localized: "\(sale.channel) will pay \(format(left.arrives)) · \(made)")
        }
        guard let landed = saleLandedIn(item) else {
            return String(localized: "Recorded on the item only. No account changes · \(made)")
        }
        if amount == 0 { return String(localized: "The refund is taken off, and \(landed) gets it back · \(made)") }
        let day = date.formatted(.dateTime.day().month(.abbreviated))
        return String(localized: "\(format(amount)) leaves \(landed) on \(day) · \(made)")
    }
}
