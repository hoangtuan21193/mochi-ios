import Foundation
import SwiftUI

/// What a transaction does to the money. The sign of `amount` follows the
/// account: negative takes money out of it (or, on a card, adds to what the
/// card is owed), positive puts money in.
enum TransactionKind: String, Codable, CaseIterable {
    /// Money spent on living: groceries, rent, a train. The only kind Spending counts.
    case spend
    /// Salary, a sale's payout, a gift in.
    case income
    /// Money moving between two of your own places: a bank-to-PayPay top-up,
    /// paying a card, an instalment debit. Never spending, never income.
    case move
    /// Money coming back for something that was spend.
    case refund
    /// Money that became a belonging. It leaves the account like spend does,
    /// but it is not spending: the book still holds its value as an item.
    case asset
    /// The difference between what the book worked out and what the bank
    /// says, booked so the balance matches again (YNAB's reconcile).
    case adjustment
}

/// Where an entry came from, so a screen can say "from Apple Pay" and an
/// import can tell its own rows from ones typed in.
enum TransactionSource: String, Codable {
    case manual, scan, applePay, statement, recurring, schedule, split, email
}

/// One movement of money. Balances are worked out from these on top of the
/// opening balance each account was given, so a transaction is the record
/// of *why* a balance is what it is.
struct Transaction: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var date: Date
    /// In the book's currency. Negative leaves `account`. For a move this is
    /// the positive sum that goes from `account` to `toAccount`.
    var amount: Int
    var kind: TransactionKind
    /// A wallet, card or point wallet name; for a move, where it came from.
    var account: String
    /// A move's destination: a wallet, a card (paying it off) or an
    /// instalment plan's name (a debit against it).
    var toAccount: String? = nil
    var merchant: String = ""
    /// A `SpendingCategory` name. Empty for moves and adjustments.
    var category: String = ""
    var note: String = ""
    /// Set when the money was paid in another currency ("VND"). `amount` is
    /// then the yen figure at `rate`, and `foreignAmount` what was paid —
    /// with its cents: $12.50 is 12.5. Books written when this was an `Int`
    /// hold whole numbers, which decode as the same `Double`.
    var currency: String? = nil
    var foreignAmount: Double? = nil
    /// Units of `currency` per unit of the book's currency, as the user typed it.
    var rate: Double? = nil
    /// The belonging this bought or sold.
    var itemID: String? = nil
    /// The recurring entry, card or plan that posted it on its day.
    var scheduleID: String? = nil
    var source: TransactionSource = .manual
    /// Came in from Apple Pay, an import or a scan the user has not looked at.
    var needsReview: Bool = false
    /// A file name under Application Support/receipts. The photo itself is
    /// never inside the book, which would make every save megabytes.
    var receiptFile: String? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    /// What the spot is called — a place saved here before, or the area
    /// Apple Maps gave for it — kept with the spend so it is named later
    /// without asking again.
    var placeName: String? = nil
    /// When a bill is split, the share that was yours. nil means all of it.
    /// The rest is owed to you and sits in People, not in Spending.
    var myShare: Int? = nil
    /// Links the IOUs a split created, so undoing a split takes them too.
    var splitID: String? = nil
    /// Who added it, when the book is shared between two iPhones.
    var addedBy: String? = nil
    /// The shop's 登録番号 (T + 13 digits) when a receipt showed it: the same
    /// shop next time, however OCR spells its name.
    var registration: String? = nil
    /// The card or pass as Wallet named it on an Apple Pay tap ("楽天カード",
    /// "Visa ••1234"), kept so the account picked for it in To review is the
    /// one the next tap with that name lands on, without asking again.
    var walletCard: String? = nil
    /// The `LoanEvent` a repayment wrote, so deleting or changing the
    /// repayment gives the loan back exactly what it took.
    var loanEventID: String? = nil
    /// Whether this spend was for the selling (true) or for home (false).
    /// nil: not said on the spend itself; `Finance.isBusiness` then asks its
    /// fixed cost and its category.
    var business: Bool? = nil

    /// What this means for Spending: money out on living, less refunds.
    /// A split counts only the part that was yours.
    var spendingAmount: Int {
        switch kind {
        case .spend: return myShare.map { -$0 } ?? amount
        case .refund: return amount
        default: return 0
        }
    }
}

extension Transaction {
    private enum CodingKeys: String, CodingKey {
        case id, date, amount, kind, account, toAccount, merchant, category, note, currency, foreignAmount, rate
        case itemID, scheduleID, source, needsReview, receiptFile, latitude, longitude, placeName, myShare, splitID, addedBy, registration
        case walletCard, loanEventID, business
    }
    /// Every key but the essentials is optional on read: a book written by an
    /// earlier build of this very model must still open.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        date = try c.decode(Date.self, forKey: .date)
        amount = try c.decode(Int.self, forKey: .amount)
        kind = try c.decodeIfPresent(TransactionKind.self, forKey: .kind) ?? .spend
        account = try c.decodeIfPresent(String.self, forKey: .account) ?? ""
        toAccount = try c.decodeIfPresent(String.self, forKey: .toAccount)
        merchant = try c.decodeIfPresent(String.self, forKey: .merchant) ?? ""
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        currency = try c.decodeIfPresent(String.self, forKey: .currency)
        foreignAmount = try c.decodeIfPresent(Double.self, forKey: .foreignAmount)
        rate = try c.decodeIfPresent(Double.self, forKey: .rate)
        itemID = try c.decodeIfPresent(String.self, forKey: .itemID)
        scheduleID = try c.decodeIfPresent(String.self, forKey: .scheduleID)
        source = try c.decodeIfPresent(TransactionSource.self, forKey: .source) ?? .manual
        needsReview = try c.decodeIfPresent(Bool.self, forKey: .needsReview) ?? false
        receiptFile = try c.decodeIfPresent(String.self, forKey: .receiptFile)
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        placeName = try c.decodeIfPresent(String.self, forKey: .placeName)
        myShare = try c.decodeIfPresent(Int.self, forKey: .myShare)
        splitID = try c.decodeIfPresent(String.self, forKey: .splitID)
        addedBy = try c.decodeIfPresent(String.self, forKey: .addedBy)
        registration = try c.decodeIfPresent(String.self, forKey: .registration)
        walletCard = try c.decodeIfPresent(String.self, forKey: .walletCard)
        loanEventID = try c.decodeIfPresent(String.self, forKey: .loanEventID)
        business = try c.decodeIfPresent(Bool.self, forKey: .business)
    }
}

/// A heading for spending. Separate from an item's `Category`, which says
/// what a belonging *is* and carries its attributes.
struct SpendingCategory: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    /// An SF Symbol, so the category reads at a glance in a list.
    var symbol: String = "circle"
    /// Index into `Organic.chart`, so a category keeps its colour on every chart.
    var colorIndex: Int = 0
    /// true for a cost of selling, false for a household one, nil when it
    /// can be either.
    var business: Bool? = nil

    /// What a fresh book starts with. Names stay English in the book (they are
    /// identity, like a currency's symbol); screens translate the built-ins.
    /// The costs of selling. Kept apart from `defaults` because a book that
    /// already has categories is given these once (`Store.openSellerBook`).
    static let selling: [SpendingCategory] = [
        .init(name: "Packaging", symbol: "shippingbox", colorIndex: 1, business: true),
        .init(name: "Postage", symbol: "paperplane", colorIndex: 0, business: true),
        .init(name: "Selling fees", symbol: "percent", colorIndex: 2, business: true),
        .init(name: "Tools and supplies", symbol: "wrench.and.screwdriver", colorIndex: 3, business: true),
    ]

    /// The costs of selling a list has none of, by name.
    static func missingSelling(from list: [SpendingCategory]) -> [SpendingCategory] {
        selling.filter { s in !list.contains { $0.name.lowercased() == s.name.lowercased() } }
    }

    static let defaults: [SpendingCategory] = selling + [
        .init(name: "Housing", symbol: "house", colorIndex: 0, business: false),
        .init(name: "Groceries", symbol: "cart", colorIndex: 1, business: false),
        .init(name: "Eating out", symbol: "fork.knife", colorIndex: 2, business: false),
        .init(name: "Transport", symbol: "tram", colorIndex: 3),
        .init(name: "Household", symbol: "sofa", colorIndex: 4, business: false),
        .init(name: "Subscriptions", symbol: "repeat", colorIndex: 5),
        .init(name: "Fun", symbol: "sparkles", colorIndex: 8, business: false),
        .init(name: "Health", symbol: "cross.case", colorIndex: 4, business: false),
        .init(name: "Utilities", symbol: "bolt", colorIndex: 7),
        .init(name: "Other", symbol: "ellipsis.circle", colorIndex: 6),
    ]

    /// A category's name as a screen writes it. The built-in ones are English
    /// in the book and translated here; one the user typed is shown as typed.
    /// Only for drawing: what is picked, matched and saved stays the name.
    static func shown(_ name: String) -> String {
        switch name {
        case "Packaging": String(localized: "Packaging")
        case "Postage": String(localized: "Postage")
        case "Selling fees": String(localized: "Selling fees")
        case "Tools and supplies": String(localized: "Tools and supplies")
        case "Housing": String(localized: "Housing")
        case "Groceries": String(localized: "Groceries")
        case "Eating out": String(localized: "Eating out")
        case "Transport": String(localized: "Transport")
        // Its own key: "Household" alone is the people sharing the book.
        case "Household": String(localized: "category.household", defaultValue: "Household")
        case "Subscriptions": String(localized: "Subscriptions")
        case "Fun": String(localized: "Fun")
        case "Health": String(localized: "Health")
        case "Utilities": String(localized: "Utilities")
        case "Other": String(localized: "Other")
        default: name
        }
    }

    /// Where a `Recurring` bill lands when the app posts it on its day.
    static func forRecurring(_ raw: String) -> String {
        switch raw {
        case "rent": return "Housing"
        case "utility": return "Utilities"
        case "subscription": return "Subscriptions"
        case "insurance": return "Other"
        default: return "Other"
        }
    }
}

extension SpendingCategory {
    private enum CodingKeys: String, CodingKey { case id, name, symbol, colorIndex, business }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? "circle"
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        business = try c.decodeIfPresent(Bool.self, forKey: .business)
    }
}

extension Transaction {
    /// A purchase typed in by hand, with the item or on a spend turned into
    /// one, was only ever the item's: it leaves with it. One read from a
    /// receipt, Apple Pay, an email or a statement is money that really left.
    var purchaseGoesWithItem: Bool { kind == .asset && source == .manual }

    /// `list` once the items in `gone` have left the book, by deleting one,
    /// undoing an import or importing a book without them: a purchase typed
    /// with the item goes, and a scanned or tapped spend made a belonging is
    /// a spend again, waiting for a category in To review. Anything else
    /// only loses the link.
    static func unlinking(_ list: [Transaction], gone: Set<String>) -> [Transaction] {
        guard !gone.isEmpty else { return list }
        var list = list
        list.removeAll { $0.itemID.map(gone.contains) == true && $0.purchaseGoesWithItem }
        for i in list.indices where list[i].itemID.map(gone.contains) == true {
            list[i].itemID = nil
            if list[i].kind == .asset {
                list[i].kind = .spend
                list[i].needsReview = true
            }
        }
        return list
    }
}

/// A belonging's worth on one day, as the user typed it (from 持ち物査定 or a
/// trade-in quote). Kept so its page can draw what it lost, and when.
struct ValuePoint: Codable, Hashable {
    var date: Date
    var value: Int
}
