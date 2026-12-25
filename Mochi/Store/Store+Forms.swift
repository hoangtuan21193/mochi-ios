import Foundation

/// What the Buy and Sell forms read off the book.
extension Store {
    /// "JCB Card W · Linh" where the book has more than one person's accounts.
    func accountWithOwner(_ name: String) -> String {
        let groups = accountsByOwner
        guard groups.count > 1, let owner = groups.first(where: { ($0.wallets + $0.cards).contains(name) })?.name else { return name }
        return metaLine(name, owner)
    }

    func saleBreakdown(_ item: Item, selling count: Int, channelName: String, price: Int,
                       fee: Int? = nil, postage: Int? = nil) -> Finance.SaleBreakdown {
        Finance.saleBreakdown(item, selling: count, channelName: channelName, price: price, fee: fee, postage: postage, data)
    }
}
