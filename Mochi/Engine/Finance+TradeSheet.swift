import Foundation

/// One thing's sale as a sum, for its page: every line between the price and
/// what it made, so a screen prints them under each other and they add up.
extension Finance {

    /// `price − fee − postage − refund = arrives`, `arrives − cost = profit`.
    /// Through a point channel no money arrives: `arrives` is then the points
    /// received, and `−postage − cost = profit`.
    struct TradeSheet: Equatable {
        let price: Int
        let fee: Int
        let postage: Int
        let refund: Int
        let arrives: Int
        let cost: Int
        /// In cash. The points stand beside it, never in it.
        let profit: Int
        /// What buying it earned and, through a point channel, what selling it pays.
        let points: Int
        let paysPoints: Bool
    }

    /// The sale as it was recorded, or as it would be at the typed selling
    /// price through the channel picked for it.
    static func tradeSheet(_ item: Item, _ data: AppData) -> TradeSheet {
        let points = trade(item, data).points
        if let sale = item.sale {
            let forPoints = soldForPoints(item, data)
            return TradeSheet(price: sale.price,
                              // Whatever the price lost on its way that was not
                              // postage, as `businessResult` counts it.
                              fee: forPoints ? 0 : sale.price - sale.net - sale.shipping,
                              postage: sale.shipping, refund: sale.refund ?? 0, arrives: sale.received,
                              cost: item.cost, profit: profit(item, data), points: points, paysPoints: forPoints)
        }
        let name = item.plannedChannel
        return TradeSheet(price: item.estimatedPrice, fee: commission(item, channelName: name, data),
                          // With no channel picked nothing is taken off yet (`netProceeds`).
                          postage: channel(named: name, data) == nil ? 0 : shipping(item, data),
                          refund: 0, arrives: netProceeds(item, channelName: name, data),
                          cost: item.cost, profit: profit(item, data), points: points,
                          paysPoints: sellsForPoints(item, data))
    }
}
