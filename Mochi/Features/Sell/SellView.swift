import SwiftUI

/// Record a sale: which thing, where, for how much. The fee and the postage
/// fill themselves in and one button saves it (decision D6: quick by
/// default). Opened from the ⊕, or from a thing's own page with it chosen.
struct SellView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var itemID: String?
    @State private var screenshotNote: OrderFill.Note?
    @State private var search = ""
    @State private var count = 1
    @State private var channel = ""
    /// Chosen or read off the order, so another thing's plan leaves it alone.
    @State private var channelSaid = false
    @State private var price = 0
    /// nil until typed: the channel's own cut, and the usual postage, which
    /// move with the price and the place.
    @State private var typedFee: Int?
    @State private var typedPostage: Int?
    @State private var feeFocused = false
    @State private var paidInto = ""
    @State private var soldOn = Date.now
    /// The thing as it was, held once saved: it leaves the stock while the
    /// sheet is still closing, and the form would turn back into the list.
    @State private var sold: Item?
    @State private var baseline = FormBaseline()
    /// Which thing is not among them: picking one is not worth a question.
    private var typed: [AnyHashable] { [count, channel, price, typedFee, typedPostage, paidInto, soldOn] }

    init(itemID: String? = nil) { _itemID = State(initialValue: itemID) }

    /// Off the whole book and not off the stock list: a thing kept to use is
    /// not in stock, and can still be sold from its page.
    private var item: Item? { sold ?? store.data.items.first { $0.id == itemID && !$0.isSold } }

    var body: some View {
        SheetScaffold(title: "Sell", maxWidth: item == nil ? 680 : 1100, isDirty: baseline.isDirty(typed)) {
            if let item {
                // A wide sheet: the sale on the left, what it comes to on the right.
                AdaptiveColumns(spacing: Organic.Space.l) {
                    ReadScreenshotButton(selling: true, note: $screenshotNote, fill: take)
                    chosen(item)
                    sale(item)
                } trailing: {
                    money
                    result(item)
                }
            } else {
                ReadScreenshotButton(selling: true, note: $screenshotNote, fill: take)
                stockList
            }
        }
        .measuresPaneWidth()
        .onAppear {
            if let item { choose(item) }
            baseline.mark(typed)
        }
    }

    // MARK: - Which thing

    @ViewBuilder private var stockList: some View {
        let any = !store.stock(.inStock).isEmpty
        if any {
            // The order was read but not what it was for: say what is left to do.
            if price > 0 { HelpText("Sold for \(store.format(price)). Pick which one it was.") }
            SearchField("Search your stock", text: $search)
        }
        let found = store.stock(.inStock, search: search)
        Card(padding: .list) {
            if !any {
                EmptyNote("Nothing in stock yet. Add what you bought first.")
            } else if found.isEmpty {
                EmptyNote("Nothing in stock by that name.")
            }
            LazyVStack(spacing: 0) {
                ForEach(found) { item in
                    RowButton(first: item.id == found.first?.id, padded: false, action: { pick(item) }) { row(item) }
                }
            }
        }
    }

    private func row(_ item: Item, change: Bool = false) -> some View {
        ListRow(title: item.units > 1 ? "\(item.name) ×\(item.units)" : item.name,
                sub: [metaLine(String(localized: "Bought \(item.boughtOn.formatted(.dateTime.day().month(.abbreviated)))"), item.boughtFrom),
                      store.accountWithOwner(item.cardName)].filter { !$0.isEmpty }.joined(separator: "\n"),
                value: store.format(item.cost), valueSub: change ? String(localized: "Change") : nil,
                valueSubColor: Organic.accent)
    }

    private func chosen(_ item: Item) -> some View {
        Card(padding: .list) {
            // With nothing else in stock there is nothing to change to (rule 8).
            if store.stock(.inStock).contains(where: { $0.id != item.id }) {
                RowButton(first: true, padded: false, action: { itemID = nil }) { row(item, change: true) }
            } else {
                row(item)
            }
        }
    }

    /// What picking fills in is not an edit on its own either.
    private func pick(_ item: Item) {
        let untouched = !baseline.isDirty(typed)
        KeyboardDismiss.now()
        itemID = item.id
        choose(item)
        if untouched { baseline.mark(typed) }
    }

    /// Fills what the thing itself says, leaving what was typed or read.
    private func choose(_ item: Item) {
        count = 1
        if !channelSaid {
            let known = store.data.channels.map(\.name)
            sellOn(known.contains(item.plannedChannel) ? item.plannedChannel : known.first ?? "")
        }
    }

    private func sellOn(_ name: String) {
        channel = name
        paidInto = store.saleAccount(channelName: name)
    }

    // MARK: - The sale

    private var paysPoints: Bool { store.channel(named: channel)?.isPoints == true }

    private func breakdown(_ item: Item) -> Finance.SaleBreakdown {
        store.saleBreakdown(item, selling: count, channelName: channel, price: price, fee: typedFee, postage: typedPostage)
    }

    @ViewBuilder private func sale(_ item: Item) -> some View {
        let sum = breakdown(item)
        if item.units > 1 {
            FormField {
                Stepper(value: $count, in: 1...item.units) {
                    HStack {
                        Text("How many").foregroundStyle(Organic.n600)
                        Spacer()
                        Text("\(count) of \(item.units)").font(Organic.rowValue)
                    }
                }
            }
        }
        if store.data.channels.isEmpty {
            HelpText("Add the places you sell in Settings and their fee fills itself in.")
        } else {
            ChoiceOrText(label: "Sold on", options: store.data.channels.map(\.name), selection: channel) {
                channelSaid = true
                // The fee typed or read was the other place's.
                typedFee = nil
                sellOn($0)
            }
        }
        MoneyField(count > 1 ? "Price for all \(count)" : "Price", value: $price)
        HStack(alignment: .top, spacing: Organic.Space.m) {
            if !paysPoints {
                // Written back only while it is typed in: following the price
                // is not typing, and must not fix the fee where it stood.
                VStack(alignment: .leading, spacing: Organic.Space.xs) {
                    MoneyField("Fee", value: Binding<Int>(get: { sum.fee }, set: { if feeFocused { typedFee = $0 } }))
                        .onPreferenceChange(MoneyFieldFocusKey.self) { feeFocused = $0 }
                    // Under the field, whole: in the field's own small label
                    // the flat part of "Amazon 10% + ¥100" was cut off.
                    if typedFee == nil, !feeName.isEmpty { HelpText(verbatim: feeName).padding(.horizontal, 2) }
                }
            }
            MoneyField("Postage", value: Binding<Int>(get: { sum.postage }, set: { typedPostage = $0 }))
        }
    }

    /// "Mercari 10%": where the filled-in fee comes from.
    private var feeName: String {
        guard let ch = store.channel(named: channel) else { return "" }
        let rate = "\(ch.name) \(ch.rate.formatted(.number.precision(.fractionLength(0...2))))%"
        return ch.fixedFee.map { "\(rate) + \(store.format($0))" } ?? rate
    }

    @ViewBuilder private var money: some View {
        // A point channel pays no account.
        if !paysPoints {
            if store.data.wallets.count > 1 {
                MenuField(label: String(localized: "Paid into"), value: Text(verbatim: store.accountWithOwner(paidInto))) {
                    AccountMenuItems(selection: paidInto, cards: false) { paidInto = $0 }
                }
            } else {
                ChoiceOrText(label: "Paid into", options: store.data.wallets.map(\.name), selection: paidInto) { paidInto = $0 }
            }
        }
        DateRow("Date sold", selection: $soldOn, latest: .now)
    }

    // MARK: - What it comes to

    @ViewBuilder private func result(_ item: Item) -> some View {
        let sum = breakdown(item)
        if price > 0 {
            Card {
                HStack(alignment: .firstTextBaseline) {
                    Text(sum.profit < 0 ? "Loss" : "Profit").font(Organic.title)
                    Spacer()
                    Text(verbatim: store.signed(sum.profit)).font(Organic.statValue)
                        .foregroundStyle(sum.profit < 0 ? Organic.a700 : Organic.s700)
                }
                .padding(.bottom, Organic.Space.xs)
                if !sum.paysPoints {
                    LineRow(label: "Price", value: store.format(sum.price))
                    if sum.fee != 0 { LineRow(label: "Fee", value: store.signed(-sum.fee)) }
                }
                if sum.postage != 0 { LineRow(label: "Postage", value: store.signed(-sum.postage)) }
                LineRow(label: "Cost", value: store.signed(-sum.goods))
                if sum.points > 0 {
                    HelpText("+\(sum.points.formatted()) pt in points, not counted in it.").padding(.top, Organic.Space.xs)
                }
            }
            HelpText(verbatim: store.saleOutcome(item, channelName: channel, price: price, into: paidInto, on: soldOn,
                                                 count: count, fee: sum.paysPoints ? nil : sum.fee, postage: sum.postage))
        } else {
            HelpText("Type the price to see what you made.")
        }
        PrimaryButton(title: "Sold") {
            sold = item
            store.sell(item, channelName: channel, price: price, into: paidInto, on: soldOn,
                       count: count, fee: sum.paysPoints ? nil : sum.fee, postage: sum.postage)
            dismiss()
        }
        .disabled(price <= 0 || sold != nil)
    }

    // MARK: - From a screenshot

    /// The order page fills what it says and proposes the thing by its name;
    /// one it cannot tell apart is left for the user to pick.
    private func take(_ order: OrderFill) {
        if let v = order.price { price = v }
        if let v = order.fee { typedFee = v }
        if let v = order.postage { typedPostage = v }
        if let v = order.date { soldOn = v }
        if let v = order.channel, store.data.channels.contains(where: { $0.name == v }) { channelSaid = true; sellOn(v) }
        // Opened from a thing's page, or picked already: that choice stands.
        if itemID == nil, let name = order.name, let found = OrderParser.match(name, in: store.stock(.inStock)) {
            itemID = found.id
            choose(found)
        }
    }
}
