import Foundation

extension Finance {
    /// A sale as the Sell form holds it, line by line, before it is recorded.
    /// The same figures `Store.sell` writes and Reports adds up afterwards.
    struct SaleBreakdown: Equatable {
        let price: Int
        /// 0 on a channel that pays in points.
        let fee: Int
        let postage: Int
        /// What the units sold cost, their share when only some of a row sell.
        let goods: Int
        /// Points beside the profit, never in it: those the purchase earned,
        /// and the whole payout of a point channel.
        let points: Int
        let paysPoints: Bool

        /// Cash: a point channel brings none, so only the costs are left.
        var profit: Int { (paysPoints ? 0 : price - fee) - postage - goods }
    }

    /// `fee` and `postage` nil: what the channel takes and the usual postage.
    static func saleBreakdown(_ item: Item, selling count: Int, channelName: String, price: Int,
                              fee: Int? = nil, postage: Int? = nil, _ data: AppData) -> SaleBreakdown {
        let part = split(item, selling: count)?.sold ?? item
        let paysPoints = channel(named: channelName, data)?.isPoints == true
        let payout = paysPoints ? netProceeds(part, channelName: channelName, price: price, data) : 0
        return SaleBreakdown(price: price,
                             fee: paysPoints ? 0 : fee ?? commission(part, channelName: channelName, price: price, data),
                             postage: postage ?? shipping(part, data), goods: part.cost,
                             points: part.pointsEarned + payout, paysPoints: paysPoints)
    }
}
