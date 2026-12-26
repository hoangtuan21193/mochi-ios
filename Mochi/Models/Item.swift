import Foundation

enum AttributeKind: String, Codable, CaseIterable {
    /// Yes/No, a fixed list, a plain number, or free text. `number` exists
    /// because things like a shutter count are a figure you read off the body,
    /// not one of four buckets someone guessed at in advance.
    case bool, options, number, text
}

struct AttributeSpec: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var kind: AttributeKind
    var options: [String] = []
    /// Shown after a number field: "shots", "%", "cycles".
    var unit: String = ""
}

extension AttributeSpec {
    private enum CodingKeys: String, CodingKey { case id, name, kind, options, unit }
    /// Hand-written so a book written before a field existed still opens: the
/// synthesised decoder throws on a missing key, defaults or not.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decodeIfPresent(AttributeKind.self, forKey: .kind) ?? .text
        options = try c.decodeIfPresent([String].self, forKey: .options) ?? []
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
    }
}

/// A category shapes an item's attribute checklist. "Other" is not stored —
/// it is the built-in empty choice.
struct Category: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var attributes: [AttributeSpec]
}

struct SaleRecord: Codable, Hashable {
    var price: Int
    var channel: String
    /// What actually arrived after fees and postage.
    var net: Int
    var date: Date
    /// What postage cost on this sale.
    var shipping: Int = 0
    /// true when this sale is followed step by step (`AppData.tracksOrders`
    /// was on). nil, every sale before that and every quick one: done the
    /// moment it was recorded.
    var tracked: Bool? = nil
    var shippedOn: Date? = nil
    /// The buyer has it and said so; the marketplace still holds the money.
    var completedOn: Date? = nil
    /// The marketplace paid. A followed sale books its income on this day.
    var paidOn: Date? = nil
    /// The account a followed sale will be paid into.
    var payInto: String? = nil
    /// The income this sale booked, so undoing it takes back that one and
    /// not an earlier sale's of the same thing.
    var incomeID: String? = nil
    /// Given back to the buyer while they kept the thing.
    var refund: Int? = nil
    var refundID: String? = nil
    /// Set on a sale in `Item.pastSales`: the day the thing came back.
    var returnedOn: Date? = nil
    /// true when the thing was kept to use until it sold, so undoing the
    /// sale keeps it again.
    var wasKept: Bool? = nil

    /// What the sale left once anything given back is taken off.
    var received: Int { net - (refund ?? 0) }
}

extension SaleRecord {
    private enum CodingKeys: String, CodingKey { case price, channel, net, date, shipping, tracked, shippedOn, completedOn, paidOn, payInto, incomeID, refund, refundID, returnedOn, wasKept }
    /// Hand-written so a book written before a field existed still opens: the
/// synthesised decoder throws on a missing key, defaults or not.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        price = try c.decode(Int.self, forKey: .price)
        channel = try c.decodeIfPresent(String.self, forKey: .channel) ?? ""
        net = try c.decodeIfPresent(Int.self, forKey: .net) ?? price
        date = try c.decode(Date.self, forKey: .date)
        shipping = try c.decodeIfPresent(Int.self, forKey: .shipping) ?? 0
        tracked = try c.decodeIfPresent(Bool.self, forKey: .tracked)
        shippedOn = try c.decodeIfPresent(Date.self, forKey: .shippedOn)
        completedOn = try c.decodeIfPresent(Date.self, forKey: .completedOn)
        paidOn = try c.decodeIfPresent(Date.self, forKey: .paidOn)
        payInto = try c.decodeIfPresent(String.self, forKey: .payInto)
        incomeID = try c.decodeIfPresent(String.self, forKey: .incomeID)
        refund = try c.decodeIfPresent(Int.self, forKey: .refund)
        refundID = try c.decodeIfPresent(String.self, forKey: .refundID)
        returnedOn = try c.decodeIfPresent(Date.self, forKey: .returnedOn)
        wasKept = try c.decodeIfPresent(Bool.self, forKey: .wasKept)
    }
}

struct Item: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var categoryName: String = ""
    /// true = keeping it, excluded from resale projections and net-cash-after-selling.
    var keep: Bool = false
    var boughtOn: Date
    var buyPrice: Int
    /// The shop it came from — MapCamera, Hardoff, a Mercari seller. Distinct
    /// from `cardName`, which is only how it was paid for.
    var boughtFrom: String = ""
    var cardName: String
    var pointsEarned: Int = 0
    var estimatedPrice: Int
    var plannedChannel: String
    var accessories: String = ""
    var condition: String = ""
    /// Ordered key/value pairs, seeded from the category and editable per item.
    var attributes: [[String]] = []
    var sale: SaleRecord? = nil
    /// Per-item override of a point channel's bonus rate, in percent.
    var pointRateOverride: Double? = nil
    /// What postage is expected to cost. nil falls back to the app-wide default
    /// — a lens in a small box is not a tripod.
    var shippingFee: Int? = nil
    /// Every worth the user typed, oldest first, so a belonging's page can
    /// draw what it lost over time. `estimatedPrice` is always the latest.
    var valueHistory: [ValuePoint]? = nil
    var warrantyUntil: Date? = nil
    /// "AppleCare+", "Maker", "Shop 5-year".
    var warrantyNote: String = ""
    /// A file name under Application Support/receipts.
    var receiptFile: String? = nil
    /// true when it was bought to sell on. Selling one's own things needs no
    /// licence; buying used goods to resell as a business does (古物商).
    var boughtToResell: Bool = false
    /// The listing it was bought from, when it came in through Share › Mochi
    /// (a Mercari item page). Kept so the same page shared again is known.
    var link: String? = nil
    /// How many were bought in this one purchase; nil is one. Every figure on
    /// the item is for all of them. Two purchases are always two items: they
    /// cost different money, on different cards (decision #58).
    var quantity: Int? = nil
    /// Paid to get it here on top of the price: postage in, an agent, a repair.
    var purchaseCosts: Int? = nil
    /// Where it is kept: "Shelf A2".
    var place: String? = nil
    /// The day it was put up for sale. nil: not listed yet.
    var listedOn: Date? = nil
    /// Shared by the parts of one purchase once some of it sold on its own.
    var lotID: String? = nil
    /// Sales that ended with the thing coming back, newest last.
    var pastSales: [SaleRecord]? = nil

    var isSold: Bool { sale != nil }
    var units: Int { max(1, quantity ?? 1) }
    /// What it took to have it: the price and what was paid to get it here.
    var cost: Int { buyPrice + (purchaseCosts ?? 0) }
}

extension Item {
    private enum CodingKeys: String, CodingKey {
        case id, name, categoryName, keep, boughtOn, buyPrice, boughtFrom, cardName, pointsEarned
        case estimatedPrice, plannedChannel, accessories, condition, attributes, sale, pointRateOverride, shippingFee
        case valueHistory, warrantyUntil, warrantyNote, receiptFile, boughtToResell, link
        case quantity, purchaseCosts, place, listedOn, lotID, pastSales
    }
    /// Hand-written so a book written before a field existed still opens: the
/// synthesised decoder throws on a missing key, defaults or not.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        categoryName = try c.decodeIfPresent(String.self, forKey: .categoryName) ?? ""
        keep = try c.decodeIfPresent(Bool.self, forKey: .keep) ?? false
        boughtOn = try c.decodeIfPresent(Date.self, forKey: .boughtOn) ?? .distantPast
        buyPrice = try c.decodeIfPresent(Int.self, forKey: .buyPrice) ?? 0
        boughtFrom = try c.decodeIfPresent(String.self, forKey: .boughtFrom) ?? ""
        cardName = try c.decodeIfPresent(String.self, forKey: .cardName) ?? ""
        pointsEarned = try c.decodeIfPresent(Int.self, forKey: .pointsEarned) ?? 0
        estimatedPrice = try c.decodeIfPresent(Int.self, forKey: .estimatedPrice) ?? 0
        plannedChannel = try c.decodeIfPresent(String.self, forKey: .plannedChannel) ?? ""
        accessories = try c.decodeIfPresent(String.self, forKey: .accessories) ?? ""
        condition = try c.decodeIfPresent(String.self, forKey: .condition) ?? ""
        attributes = try c.decodeIfPresent([[String]].self, forKey: .attributes) ?? []
        sale = try c.decodeIfPresent(SaleRecord.self, forKey: .sale)
        pointRateOverride = try c.decodeIfPresent(Double.self, forKey: .pointRateOverride)
        shippingFee = try c.decodeIfPresent(Int.self, forKey: .shippingFee)
        valueHistory = try c.decodeIfPresent([ValuePoint].self, forKey: .valueHistory)
        warrantyUntil = try c.decodeIfPresent(Date.self, forKey: .warrantyUntil)
        warrantyNote = try c.decodeIfPresent(String.self, forKey: .warrantyNote) ?? ""
        receiptFile = try c.decodeIfPresent(String.self, forKey: .receiptFile)
        boughtToResell = try c.decodeIfPresent(Bool.self, forKey: .boughtToResell) ?? false
        link = try c.decodeIfPresent(String.self, forKey: .link)
        quantity = try c.decodeIfPresent(Int.self, forKey: .quantity)
        purchaseCosts = try c.decodeIfPresent(Int.self, forKey: .purchaseCosts)
        place = try c.decodeIfPresent(String.self, forKey: .place)
        listedOn = try c.decodeIfPresent(Date.self, forKey: .listedOn)
        lotID = try c.decodeIfPresent(String.self, forKey: .lotID)
        pastSales = try c.decodeIfPresent([SaleRecord].self, forKey: .pastSales)
    }
}
