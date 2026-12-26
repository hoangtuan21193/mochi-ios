import Foundation

/// What a form may take from a read order page. A page can be of the other
/// kind of order, in another money, or dated tomorrow by a misread digit, and
/// none of those may land in a field as if it had been typed.
struct OrderFill: Equatable {
    /// What the reading came to, said under the button.
    enum Note: Equatable {
        /// Something was filled in.
        case filled
        /// The page does not say whether it was sold or bought, so its figures
        /// may be the other side's.
        case unsure
        /// No order was found on the picture.
        case nothingRead
        /// A purchase read in the Sell form, or a sale in the Buy form.
        /// Nothing of it is filled.
        case otherKind
        /// The figures are in this money and not the book's, so they are left out.
        case foreignMoney(String)
    }

    var note: Note
    var name: String? = nil
    var price: Int? = nil
    var fee: Int? = nil
    var postage: Int? = nil
    var date: Date? = nil
    var channel: String? = nil
}

extension OrderDraft {
    /// `currency` is the book's code, "JPY".
    func fill(selling: Bool, currency book: String, today: Date) -> OrderFill {
        guard !isEmpty else { return OrderFill(note: .nothingRead) }
        if let isSale, isSale != selling { return OrderFill(note: .otherKind) }
        var f = OrderFill(note: isSale == nil ? .unsure : .filled, name: name, channel: channel)
        if let date, date <= today { f.date = date }
        if let money = currency, money != book, price != nil || fee != nil || postage != nil {
            f.note = .foreignMoney(money)
            return f
        }
        f.price = price
        // Postage on a page that may be the buyer's is what the buyer paid,
        // not what sending it cost.
        if !selling || isSale == true { f.fee = fee; f.postage = postage }
        return f
    }
}
