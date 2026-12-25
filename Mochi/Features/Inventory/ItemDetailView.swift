import SwiftUI
import Charts

/// A thing's page, read top to bottom as a seller asks it: where it stands
/// and the next thing to do with it, what it cost, what it would make or
/// made, then everything else known about it. docs/design/seller-pivot.md.
struct ItemDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closePane) private var closePane
    let item: Item

    @State private var targetProfit = 0
    @State private var form: Form?
    @State private var asking: Question?
    /// Where a followed sale's money landed, picked when the sale has no
    /// account; "" is none.
    @State private var landedIn = ""

    /// The forms this page opens. Presented here and not through the router:
    /// the page itself can be inside a sheet (a transaction's linked item).
    private enum Form: String, Identifiable {
        case edit, sell, returned, refund
        var id: String { rawValue }
        /// Long forms take a wide screen whole; the two short ones never do.
        var isShort: Bool { self == .returned || self == .refund }
    }

    /// What is asked first, because it takes money or the record away.
    private enum Question { case delete, unsell, stepBack }

    /// Open beside the list on a wide screen, closing puts the list back alone.
    private func close() {
        if let closePane { closePane() } else { dismiss() }
    }

    /// In a wide screen's right column there is no navigation bar: the title,
    /// Close and Edit sit on a row above the page instead, and stay there
    /// while it scrolls, as a bar would.
    private func paneHeader(close: @escaping () -> Void) -> some View {
        ZStack {
            // The item's own name, so the page still says what it is once the
            // picture has scrolled away. Kept short: the buttons sit either side.
            Text(verbatim: live.name).font(Organic.title).lineLimit(1).padding(.horizontal, 64)
            HStack {
                Button("Close", action: close)
                Spacer()
                Button("Edit") { form = .edit }
            }
            .font(Organic.body).foregroundStyle(Organic.accent)
        }
        .padding(16)
        .background(Organic.bg)
    }

    private var live: Item { store.data.items.first { $0.id == item.id } ?? item }
    private var plan: Installment? { store.installment(for: live) }
    private var inStock: Bool { !live.isSold && !live.keep }

    var body: some View {
        ScrollView {
            // Wide enough: where it stands and what it cost on the left, what
            // it makes and the rest on the right.
            AdaptiveColumns {
                statusCard
                if let sale = live.sale, sale.tracked == true { stepsCard(sale) }
                costCard
                if live.keep && !live.isSold {
                    RealCostCard(item: live)
                    WorthCard(item: live)
                }
            } trailing: {
                if inStock {
                    expectedCard
                    if !store.data.channels.isEmpty { listPriceCard }
                }
                detailsCard
                earlierSalesCard
                // Cover is for a thing someone uses; stock shows it once there is some.
                if live.keep || live.warrantyUntil != nil || live.receiptFile != nil { WarrantyCard(item: live) }
                if let plan { planCard(plan) }
                DeleteButton(title: "Delete item") { asking = .delete }
            }
            .padding(closePane == nil ? .all : [.horizontal, .bottom], 16)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let closePane { paneHeader(close: closePane) }
        }
        .background(Organic.bg)
        .scrollDismissesKeyboard(.interactively)
        .modifier(PushedChrome(title: live.name, active: closePane == nil) { form = .edit })
        .formCover(item: Binding(get: { form.flatMap { $0.isShort ? nil : $0 } }, set: { form = $0 })) { which in
            if which == .sell { SellView(itemID: live.id) } else { ItemEditorView(item: live) }
        }
        .sheet(item: Binding(get: { form.flatMap { $0.isShort ? $0 : nil } }, set: { form = $0 })) { which in
            Group {
                if which == .returned { ReturnSaleSheet(item: live) } else { RefundSheet(item: live) }
            }
            .shortSheet()
        }
        .alert(question, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
               presenting: asking) { what in
            switch what {
            case .delete: Button("Delete", role: .destructive) { store.deleteItem(live); close() }
            case .unsell: Button("Undo sale", role: .destructive, action: unsell)
            case .stepBack: Button("Take it back", role: .destructive) { store.stepSaleBack(live) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { what in
            switch what {
            case .delete: Text(verbatim: store.deleteItemOutcome(live))
            case .unsell: Text(verbatim: store.unsellOutcome(live))
            case .stepBack:
                if let landed = store.saleLandedIn(live), let sale = live.sale {
                    Text("\(store.format(sale.received)) comes back out of \(landed), and the sale waits for its money again.")
                } else {
                    Text("The sale waits for its money again. No account changes.")
                }
            }
        }
        .onAppear { targetProfit = store.targetProfit }
    }

    private var question: LocalizedStringKey {
        switch asking {
        case .unsell: "Undo this sale?"
        case .stepBack: "Take back the last step?"
        default: "Delete \(live.name)?"
        }
    }

    private func unsell() {
        store.unsell(live)
        // Some of a purchase, once back, joins the row it was sold off, and
        // this page has nothing left to show.
        if !store.data.items.contains(where: { $0.id == item.id }) { close() }
    }

    private func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    // MARK: - Where it stands

    private var statusCard: some View {
        Card {
            HStack(alignment: .top, spacing: Organic.Space.m) {
                VStack(alignment: .leading, spacing: Organic.Space.xs) {
                    Text(verbatim: statusTitle).font(Organic.title)
                    Text(verbatim: statusLine).font(Organic.value)
                        .foregroundStyle(store.isStale(live) ? Organic.warn : Organic.n600)
                }
                Spacer(minLength: 0)
                if let sale = live.sale { saleMenu(sale) }
            }
            if live.isSold {
                saleSum
            } else if live.keep {
                HelpText("Kept to use: in no stock figure and no profit.").padding(.top, Organic.Space.s)
                SecondaryButton(title: "Move to stock") {
                    var copy = live; copy.keep = false; store.update(copy)
                }
                .padding(.top, Organic.Space.l)
            } else {
                HStack(spacing: Organic.Space.m) {
                    PrimaryButton(title: "Sell") { form = .sell }
                    SecondaryButton(title: live.listedOn == nil ? "Mark as listed" : "Not listed any more") {
                        store.setListed(live, live.listedOn == nil)
                    }
                }
                .padding(.top, Organic.Space.l)
            }
        }
    }

    private var statusTitle: String {
        if let sale = live.sale { return Finance.stage(sale).name }
        return live.keep ? String(localized: "Mine") : String(localized: "In stock")
    }

    private var statusLine: String {
        if let sale = live.sale {
            let held = store.daysHeld(live) ?? 0
            return metaLine(String(localized: "Sold \(shortDay(sale.date))"), sale.channel,
                            held > 1 ? String(localized: "after \(held) days") : "")
        }
        let days = store.daysInStock(live)
        let since = days == 0 ? String(localized: "bought today")
            : days == 1 ? String(localized: "bought yesterday") : String(localized: "bought \(days) days ago")
        if live.keep { return since }
        return metaLine(since, live.listedOn.map { String(localized: "listed \(shortDay($0))") }
                                ?? String(localized: "not listed yet"))
    }

    /// The ways back out of a sale. Out of sight, because a sale that went
    /// well needs none of them.
    private func saleMenu(_ sale: SaleRecord) -> some View {
        IconMenu(label: "More") {
            Button { form = .returned } label: { Label("Buyer returned it", systemImage: "arrow.uturn.backward") }
            // Points paid out cannot be given back in money.
            if sale.net > 0, !store.tradeSheet(live).paysPoints {
                Button { form = .refund } label: { Label("Give some money back", systemImage: "banknote") }
            }
            if sale.tracked == true, sale.shippedOn != nil {
                Button {
                    // Only the last step moved money, so only it asks.
                    if sale.paidOn == nil { store.stepSaleBack(live) } else { asking = .stepBack }
                } label: { Label("Take back the last step", systemImage: "arrow.backward.circle") }
            }
            Button(role: .destructive) { asking = .unsell } label: { Label("Undo the sale", systemImage: "trash") }
        }
    }

    // MARK: - What it makes

    /// What the sale made, and the sum it comes from.
    @ViewBuilder private var saleSum: some View {
        let sheet = store.tradeSheet(live)
        VStack(alignment: .leading, spacing: 2) {
            FieldLabel(sheet.profit < 0 ? "Loss" : "Profit")
            Text(verbatim: store.signed(sheet.profit)).font(Organic.hero)
                .foregroundStyle(sheet.profit < 0 ? Organic.a700 : Organic.s700)
                .lineLimit(1).minimumScaleFactor(0.6)
            pointsNote(sheet)
        }
        .padding(.vertical, Organic.Space.l)
        sumLines(sheet, arrives: live.sale.map(Finance.stage) == .done ? "Arrived" : "Will arrive")
        if let sale = live.sale, let plan, plan.remaining() > 0 {
            // The sale is done; the plan is not. Money in hand less what the
            // lender is still owed is the number that matters.
            HelpText("Still owed on the plan: \(store.format(plan.remaining())) · cash from this sale after paying it off: \(store.format(store.cashAfterPlan(sale: sale, plan: plan)))",
                     tone: .warning)
                .padding(.top, Organic.Space.m)
        }
    }

    private var expectedCard: some View {
        let sheet = store.tradeSheet(live)
        return Card {
            if live.estimatedPrice == 0 {
                CardHeader(title: "Expected profit", subtitle: "Add the price you expect to sell at, and it shows here.")
                SecondaryButton(title: "Add a selling price") { form = .edit }.padding(.top, Organic.Space.l)
            } else {
                Text(live.plannedChannel.isEmpty ? "If sold now" : "If sold on \(live.plannedChannel)")
                    .font(Organic.title).padding(.bottom, Organic.Space.s)
                sumLines(sheet, arrives: "Would arrive")
                Hairline().padding(.vertical, Organic.Space.xs)
                LineRow(label: sheet.profit < 0 ? "Expected loss" : "Expected profit", value: store.signed(sheet.profit),
                        tone: sheet.profit < 0 ? .negative : .positive, total: true)
                pointsNote(sheet)
            }
        }
    }

    /// Points stand beside the profit, never in it.
    @ViewBuilder private func pointsNote(_ sheet: Finance.TradeSheet) -> some View {
        if sheet.points != 0 { HelpText("+\(sheet.points.formatted()) pt in points", tone: .positive) }
    }

    /// The price down to what it cost, a line each. A line that is nothing is
    /// left out: "Refund ¥0" reads as something that happened.
    @ViewBuilder private func sumLines(_ s: Finance.TradeSheet, arrives: LocalizedStringKey) -> some View {
        if s.paysPoints {
            LineRow(label: "Paid in points", value: "\(s.arrives.formatted()) pt")
            if s.postage != 0 { LineRow(label: "Postage", value: store.signed(-s.postage), tone: .negative) }
        } else {
            LineRow(label: "Price", value: store.format(s.price))
            if s.fee != 0 { LineRow(label: "Fee", value: store.signed(-s.fee), tone: .negative) }
            if s.postage != 0 { LineRow(label: "Postage", value: store.signed(-s.postage), tone: .negative) }
            if s.refund != 0 { LineRow(label: "Given back", value: store.signed(-s.refund), tone: .negative) }
            LineRow(label: arrives, value: store.format(s.arrives), total: true)
        }
        LineRow(label: "Cost", value: store.signed(-s.cost), tone: .negative)
    }

    /// The same sum backwards: the price each place has to be asked for the
    /// profit wanted, with its fee, the postage and the cost earned back.
    private var listPriceCard: some View {
        Card {
            CardHeader(title: "What to list it at", subtitle: "The price that leaves the profit you want, after the fee and postage")
            MoneyField("Profit you want", value: $targetProfit).padding(.vertical, Organic.Space.m)
            ForEach(store.data.channels) { ch in
                // A channel that takes the whole price has no price to list at.
                let price = store.listPrice(live, shipping: store.shipping(live), targetProfit: targetProfit, on: ch)
                ListRow(title: ch.name, value: price.map { store.format($0) } ?? "—")
                    .overlay(alignment: .top) { if ch.id != store.data.channels.first?.id { Hairline() } }
            }
        }
    }

    // MARK: - Following the order

    private func stepsCard(_ sale: SaleRecord) -> some View {
        let stage = Finance.stage(sale)
        let steps: [(name: String, date: Date?)] = [
            (String(localized: "Sold"), sale.date),
            (String(localized: "Shipped"), sale.shippedOn),
            (String(localized: "Buyer received it"), sale.completedOn),
            (String(localized: "Money arrived"), sale.paidOn),
        ]
        return Card {
            Text("The order").font(Organic.title)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                ListRow(title: step.name, value: step.date.map(shortDay) ?? "—",
                        valueColor: step.date == nil ? Organic.n500 : Organic.text,
                        mark: LeadMark(glyph: .symbol(step.date == nil ? "circle.dotted" : "checkmark"),
                                       tint: step.date == nil ? Organic.n200 : Organic.s200,
                                       ink: step.date == nil ? Organic.n500 : Organic.s800, size: 28, round: true))
                    .overlay(alignment: .top) { if i > 0 { Hairline() } }
            }
            if let next = stage.nextStep {
                let asks = store.asksPayoutAccount(sale)
                if asks {
                    MenuField(label: String(localized: "Paid into"),
                              value: landedIn.isEmpty ? Text("No account") : Text(verbatim: store.accountWithOwner(landedIn))) {
                        AccountMenuItems(selection: landedIn, cards: false) { landedIn = $0 }
                        Button("No account") { landedIn = "" }
                    }
                    .padding(.top, Organic.Space.m)
                }
                if stage == .awaitingMoney {
                    HelpText(verbatim: payoutLine(sale, into: asks ? landedIn : store.payoutAccount(sale) ?? "")).padding(.vertical, Organic.Space.s)
                }
                PrimaryButton(title: next, icon: stage.nextSymbol) {
                    store.advanceSale(live, into: asks && !landedIn.isEmpty ? landedIn : nil)
                }
                    .padding(.top, Organic.Space.s)
            }
        }
    }

    /// The one step that moves money says so before its button.
    private func payoutLine(_ sale: SaleRecord, into account: String) -> String {
        if !account.isEmpty {
            return String(localized: "\(store.format(sale.received)) goes into \(account) today.")
        }
        return String(localized: "No account was picked for this sale, so no balance changes.")
    }

    // MARK: - What is known about it

    private var costCard: some View {
        Card {
            Text("What it cost").font(Organic.title).padding(.bottom, Organic.Space.s)
            if let extra = live.purchaseCosts, extra != 0 {
                LineRow(label: "Price", value: store.format(live.buyPrice))
                LineRow(label: "Costs to get it here", value: store.format(extra))
            }
            LineRow(label: "Cost", value: store.format(live.cost), total: true)
            if live.units > 1 { HelpText("For all \(live.units), as every figure here is.").padding(.bottom, Organic.Space.s) }
            LineRow(label: "Bought", value: metaLine(shortDay(live.boughtOn), live.boughtFrom))
            LineRow(label: "Paid with", value: paidWith)
            if live.pointsEarned > 0 {
                LineRow(label: "Points it earned", value: "+\(live.pointsEarned.formatted()) pt", tone: .positive)
            }
        }
    }

    private var paidWith: String {
        if plan != nil { return String(localized: "Instalments") }
        let paid = store.paidWith(live)
        return paid.isEmpty ? String(localized: "Not recorded") : paid
    }

    /// Category, place, condition, what came with it, and the category's own
    /// questions, a line each; nothing when nothing was typed.
    @ViewBuilder private var detailsCard: some View {
        let own: [(String, String)] = [
            (String(localized: "Category"), live.categoryName),
            (String(localized: "Quantity"), live.units > 1 ? live.units.formatted() : ""),
            (String(localized: "Where it is kept"), live.place ?? ""),
            (String(localized: "Condition"), live.condition),
            (String(localized: "Accessories"), live.accessories),
        ]
        let rows = (own + live.attributes.map { ($0.first ?? "", displayValue(for: $0)) }).filter { !$0.1.isEmpty }
        let link = live.link.flatMap(URL.init(string:))
        if !rows.isEmpty || link != nil {
            Card {
                Text("Details").font(Organic.title).padding(.bottom, Organic.Space.xs)
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(alignment: .firstTextBaseline, spacing: Organic.Space.l) {
                        Text(verbatim: row.0).font(Organic.value).foregroundStyle(Organic.n600)
                        Spacer(minLength: 0)
                        Text(verbatim: row.1).font(Organic.valueStrong).multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, Organic.Space.m)
                    .overlay(alignment: .top) { if i > 0 { Hairline() } }
                }
                if let link {
                    ExternalLinkButton(title: String(localized: "The page it was bought from"), url: link)
                        .padding(.top, Organic.Space.s)
                }
            }
        }
    }

    /// A number attribute reads with the unit its category gives it —
    /// "12,400 shots" rather than a bare figure.
    private func displayValue(for pair: [String]) -> String {
        let value = pair.count > 1 ? pair[1] : ""
        guard let spec = store.data.categories.first(where: { $0.name == live.categoryName })?
            .attributes.first(where: { $0.name == pair.first }),
              spec.kind == .number, !value.isEmpty else { return value }
        let pretty = Int(value).map { $0.formatted(.number.grouping(.automatic)) } ?? value
        return spec.unit.isEmpty ? pretty : "\(pretty) \(spec.unit)"
    }

    /// Sales that ended with the thing coming back, the latest first.
    @ViewBuilder private var earlierSalesCard: some View {
        let past = Array((live.pastSales ?? []).reversed())
        if !past.isEmpty {
            Card {
                Text("Sold before and returned").font(Organic.title)
                ForEach(Array(past.enumerated()), id: \.offset) { i, sale in
                    ListRow(title: sale.channel,
                            sub: metaLine(String(localized: "Sold \(shortDay(sale.date))"),
                                          sale.returnedOn.map { String(localized: "returned \(shortDay($0))") } ?? ""),
                            value: store.format(sale.price))
                        .overlay(alignment: .top) { if i > 0 { Hairline() } }
                }
            }
        }
    }

    /// The plan that paid for this item, read-only here. Editing and paying
    /// early live in Money, next to the other plans.
    private func planCard(_ plan: Installment) -> some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text("Instalment plan").font(Organic.rowValue)
                Spacer()
                Text(plan.isSettled() ? "Paid off" : "\(plan.monthsLeft()) months left")
                    .font(Organic.captionStrong)
                    .foregroundStyle(plan.isSettled() ? Organic.s700 : Organic.a800)
            }
            HStack(spacing: 8) {
                Metric(label: "Still owed", value: store.format(plan.remaining()))
                Metric(label: "Per month", value: store.format(plan.regular))
                Metric(label: "Ends", value: plan.projectedEnd().formatted(.dateTime.month(.abbreviated).year()))
            }
            .padding(.top, 8)
            // A plan edited in Money can carry a fee; "at 0%" is only true without one.
            Text(metaLine(plan.lender,
                          plan.feeTotal == 0 ? String(localized: "\(plan.months) months at 0%")
                                             : String(localized: "\(plan.months) months · \(store.format(plan.feeTotal)) in fees"),
                          String(localized: "edit in Money")))
                .font(Organic.meta).foregroundStyle(Organic.n600).padding(.top, 6)
        }
    }
}

extension Finance.SaleStage {
    var name: String {
        switch self {
        case .toShip: String(localized: "To ship")
        case .shipped: String(localized: "Shipped")
        case .awaitingMoney: String(localized: "Waiting for money")
        case .done: String(localized: "Sold")
        }
    }
    /// What the seller does next, as its button and its swipe say it.
    var nextStep: LocalizedStringKey? {
        switch self {
        case .toShip: "Mark as shipped"
        case .shipped: "Buyer received it"
        case .awaitingMoney: "Money arrived"
        case .done: nil
        }
    }
    var nextSymbol: String {
        switch self {
        case .toShip: "shippingbox"
        case .shipped: "hand.thumbsup"
        case .awaitingMoney, .done: "banknote"
        }
    }
}

/// What a thing kept to use really costs: what it took to have it, less
/// what it would fetch now, over the months it has been owned.
struct RealCostCard: View {
    @Environment(Store.self) private var store
    let item: Item
    var body: some View {
        let months = Finance.monthsHeld(from: item.boughtOn, to: .now)
        let cost = store.realCostPerMonth(item)
        let gained = (cost ?? 0) < 0
        Card {
            Text(gained ? "What it is gaining you" : "What it really costs you")
                .font(Organic.captionStrong).foregroundStyle(Organic.n600)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let cost {
                    Text(verbatim: store.format(abs(cost))).font(Organic.hero).foregroundStyle(gained ? Organic.s700 : Organic.text)
                    Text("a month").font(Organic.value).foregroundStyle(Organic.n600)
                } else {
                    // No month has passed yet: a dash for the figure, and when one comes.
                    Text(verbatim: "—").font(Organic.hero).foregroundStyle(Organic.text)
                    Text("real cost from next month").font(Organic.value).foregroundStyle(Organic.n600)
                }
            }
            Text(verbatim: metaLine(String(localized: "Paid \(store.format(item.cost))"),
                                    String(localized: "worth \(store.format(item.estimatedPrice)) now"),
                                    String(localized: "\(months) months")))
                .font(Organic.value).foregroundStyle(Organic.n600)
        }
    }
}

/// Worth over time, from every figure the user typed, against what was paid.
struct WorthCard: View {
    @Environment(Store.self) private var store
    let item: Item
    @State private var updating = false
    @State private var worth = 0
    var body: some View {
        let points = item.valueHistory ?? []
        Card {
            HStack {
                Text("Worth over time").font(Organic.title)
                Spacer()
                // With fewer than two the line below says what to do; a
                // count beside a worth already typed read as a contradiction.
                if points.count >= 2 {
                    Text("\(points.count) values you typed").font(Organic.caption).foregroundStyle(Organic.n600)
                }
            }
            if points.count >= 2 {
                // Room above and below what was paid and every worth, so the
                // Paid line is never on the plot's edge, where it read as a
                // gridline; it carries its figure for the same reason.
                let values = points.map(\.value) + [item.cost]
                let low = values.min() ?? 0, high = values.max() ?? 1
                let pad = max(1, (high - low) / 5)
                Chart {
                    RuleMark(y: .value("Paid", item.cost))
                        .foregroundStyle(Organic.n600).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            Text(verbatim: String(localized: "Paid \(store.shortWithSymbol(item.cost))"))
                                .font(Organic.meta).foregroundStyle(Organic.n600)
                        }
                        .accessibilityLabel(Text("Paid"))
                        .accessibilityValue(Text(verbatim: store.format(item.cost)))
                    ForEach(points, id: \.date) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Worth", p.value)).foregroundStyle(Organic.info)
                            .accessibilityLabel(Text(verbatim: p.date.formatted(.dateTime.day().month(.abbreviated).year())))
                            .accessibilityValue(Text(verbatim: store.format(p.value)))
                        PointMark(x: .value("Date", p.date), y: .value("Worth", p.value)).foregroundStyle(Organic.info)
                            .accessibilityHidden(true)
                    }
                }
                .chartYScale(domain: (low - pad)...(high + pad))
                // Dates only at the first and last reading, each anchored
                // inward: the automatic labels started at their gridline and
                // the one nearest the edge was cut ("Ju…").
                .chartXScale(range: .plotDimension(padding: 16))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine() }
                    AxisMarks(values: [points.map(\.date).min() ?? .now, points.map(\.date).max() ?? .now]) { value in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).year(),
                                       anchor: value.index == 0 ? .topLeading : .topTrailing)
                    }
                }
                .frame(height: 150).padding(.top, 8)
                ChartLegend(.init("Worth", .line, Organic.info), .init("Paid", .dashed, Organic.n600))
            } else {
                Text("Type its worth now and then — from Mercari 持ち物査定 or a trade-in quote — and the line appears.")
                    .font(Organic.value).foregroundStyle(Organic.n600).padding(.top, 4)
            }
            if updating {
                HStack { MoneyField("Worth now", value: $worth); AddPill(title: "Save") { var c = item; c.estimatedPrice = worth; store.update(c); updating = false } }
                    .padding(.top, 8)
            } else {
                SecondaryButton(title: "Update worth") { worth = item.estimatedPrice; updating = true }.padding(.top, 8)
            }
        }
    }
}

/// Cover and the receipt.
struct WarrantyCard: View {
    @Environment(Store.self) private var store
    let item: Item
    @State private var hasCover = false
    @State private var until = Date.now
    @State private var note = ""
    @FocusState private var noteFocused: Bool
    /// A thumbnail read off the main thread once per file: a full decode in
    /// `body` ran again on every change to the item.
    @State private var receipt: UIImage?
    var body: some View {
        Card {
            Text("Warranty and receipt").font(Organic.title)
            Toggle("Under warranty", isOn: $hasCover).font(Organic.body).tint(Organic.accent).padding(.top, 6)
            if hasCover {
                DateRow("Until", selection: $until)
                FormField("Cover (AppleCare+, maker, shop 5-year)", text: $note)
                    .focused($noteFocused)
                    .onSubmit(saveCover)
            }
            if item.receiptFile != nil, let img = receipt {
                Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 180)
                    .clipShape(RoundedRectangle(cornerRadius: Organic.rSmall)).padding(.top, 6)
                Text("Receipt kept on your device").font(Organic.caption).foregroundStyle(Organic.n600)
            }
        }
        .onAppear { hasCover = item.warrantyUntil != nil; until = item.warrantyUntil ?? .now; note = item.warrantyNote }
        .task(id: item.receiptFile) {
            receipt = nil
            if let file = item.receiptFile { receipt = await store.receiptImage(file, maxPixels: 600) }
        }
        .onChange(of: hasCover) { _, _ in saveCover() }
        .onChange(of: until) { _, _ in saveCover() }
        // The note is saved when it is done, not on every letter: each save
        // writes the whole book.
        .onChange(of: noteFocused) { _, focused in if !focused { saveCover() } }
        .onDisappear(perform: saveCover)
    }
    private func saveCover() {
        var c = item
        c.warrantyUntil = hasCover ? until : nil
        c.warrantyNote = note
        if c != item { store.update(c) }
    }
}

/// The title and Edit of a pushed page. In a `ListDetail` column they would
/// rename the list's own navigation bar, so there the page draws its own row.
private struct PushedChrome: ViewModifier {
    let title: String
    let active: Bool
    let edit: () -> Void
    func body(content: Content) -> some View {
        if active {
            content
                .navigationTitle(Text(verbatim: title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Edit", action: edit) } }
        } else {
            content
        }
    }
}
