import SwiftUI

/// Stock: what was bought to sell and has not sold, what did, and what is
/// kept to use. The list is where the next listing is chosen and where a
/// to-do on Home lands, already filtered.
struct StockView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var filter: Finance.StockFilter = .inStock
    #if DEBUG
    /// The `-status` route fires once; without this, coming back from an
    /// item put the chip back to the launch argument's.
    @State private var didRoute = false
    #endif
    @State private var sort: Finance.ItemSort = .newest
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The screen's measured width: whether the list splits (`ListDetail.splits`).
    @State private var width: CGFloat?
    private var split: Bool { ListDetail<EmptyView, EmptyView>.splits(sizeClass, width: width) }
    @State private var period: Finance.Period = .all
    /// The thing open beside the list on a wide screen.
    @State private var open: Item?
    /// Which navigation stack this is; a new number starts a new one.
    @State private var stack = 0
    /// What was typed into the search field over the list. Empty matches
    /// everything. The field is always there, so the query that shortened
    /// the list is always on screen beside it.
    @State private var query = ""

    /// One sheet slot for the screen: separate `.sheet` modifiers stacked on the
    /// same view do not reliably coexist.
    @State private var sheet: StockSheet?

    enum StockSheet: String, Identifiable {
        case categories, importItems
        var id: String { rawValue }
    }

    /// Filtered and ordered by `Finance`, so nothing here sorts a list itself.
    /// A search looks through everything — in stock, sold and kept — because
    /// the thing being looked for is often on the list not picked; the mark on
    /// each row says which list it is on, and no chip is lit meanwhile.
    private var rows: [Item] {
        query.isEmpty ? store.stock(filter, period: period, sort: sort)
                      : store.items(status: .all, period: .all, sort: sort, search: query)
    }

    /// The list a filter narrows: the chip that is lit while it is on.
    private var list: Finance.StockFilter {
        switch filter {
        case .inStock, .unlisted, .listed, .stale: .inStock
        case .sold, .toShip, .shipped, .awaitingMoney: .sold
        case .mine: .mine
        }
    }

    /// Mine only while something is on it: a shop with nothing kept has no
    /// use for the word.
    private var lists: [Finance.StockFilter] {
        store.stock(.mine).isEmpty && filter != .mine ? [.inStock, .sold] : [.inStock, .sold, .mine]
    }

    /// The narrower views of the list picked. A sale's steps are there only
    /// while orders are followed, or every one of them is empty.
    private var narrower: [Finance.StockFilter] {
        switch list {
        case .inStock: [.inStock, .unlisted, .listed, .stale]
        case .sold where store.tracksOrders || filter != .sold: [.sold, .toShip, .shipped, .awaitingMoney]
        default: []
        }
    }

    private func listName(_ f: Finance.StockFilter) -> Text {
        switch f {
        case .inStock: Text("In stock \(store.stockSummary.units)")
        case .sold: Text("Sold")
        default: Text("Mine")
        }
    }

    private func narrowName(_ f: Finance.StockFilter) -> LocalizedStringKey {
        switch f {
        case .unlisted: "Not listed"
        case .listed: "Listed"
        case .stale: "Over \(Finance.staleDays) days"
        case .toShip: "To ship"
        case .shipped: "Shipped"
        case .awaitingMoney: "Waiting for money"
        default: "All"
        }
    }

    private func show(_ f: Finance.StockFilter) {
        // Picking a list ends the search across all of them.
        query = ""
        filter = f
        if list != .sold { period = .all }
        // An order that means nothing on this list gives way to the first that does.
        if !sorts.contains(sort) { sort = sorts[0] }
    }

    /// What each order means, said plainly. "Most profit" beats "profit
    /// descending" for someone deciding what to list next.
    private func sortName(_ s: Finance.ItemSort) -> LocalizedStringKey {
        switch s {
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        case .priceHigh: "Highest price"
        case .priceLow: "Lowest price"
        case .profitHigh: "Most profit"
        case .profitLow: "Biggest loss"
        case .points: "Most points"
        case .fastest: "Sold fastest"
        case .slowest: "Sold slowest"
        }
    }

    private func periodName(_ p: Finance.Period) -> LocalizedStringKey {
        switch p {
        case .all: return "Any date"
        case .year(let y): return "All of \(String(y))"
        case .month:
            guard let start = p.start else { return "" }
            return "\(start.formatted(.dateTime.month(.wide).year()))"
        }
    }

    private func monthsIn(_ year: Int) -> [Finance.Period] {
        store.monthsWithActivity.filter {
            if case .month(let y, _) = $0 { return y == year }
            return false
        }
    }

    /// A tick beside the one in force.
    @ViewBuilder
    private func menuLabel(_ title: LocalizedStringKey, chosen: Bool) -> some View {
        if chosen { Label { Text(title) } icon: { Image(systemName: "checkmark") } } else { Text(title) }
    }

    /// The lists as chips, then what narrows the one picked: its smaller chips,
    /// the dates for what has sold, and the order, named on its own menu so
    /// the list says how it is sorted without opening anything. While a name
    /// is searched for only the order is left: the search ignores the rest.
    private var browseControls: some View {
        VStack(alignment: .leading, spacing: Organic.Space.m) {
            FilterChips(options: lists, selection: Binding(get: { query.isEmpty ? list : nil },
                                                           set: { if let f = $0 { show(f) } })) { f in
                f.map(listName) ?? Text(verbatim: "")
            }
            // A followed sale's chips take a row of their own: beside two
            // menus only the first of them would show. What is in stock does
            // the same where chips and menu do not fit on one: a chip wholly
            // behind the menu gave no sign it was there.
            if query.isEmpty, list == .sold {
                if !narrower.isEmpty { narrowChips }
                HStack(spacing: Organic.Space.m) { periodMenu; Spacer(minLength: 0); sortMenu }
            } else if query.isEmpty, !narrower.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Organic.Space.m) { narrowChips; Spacer(minLength: 0); sortMenu }
                    VStack(alignment: .trailing, spacing: Organic.Space.m) { narrowChips; sortMenu }
                }
            } else {
                sortMenu.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var sortMenu: some View {
        DropdownPill(value: Text(sortName(sort)), compact: true) {
            ForEach(sorts, id: \.self) { s in
                Button { sort = s } label: { menuLabel(sortName(s), chosen: sort == s) }
            }
        }
    }

    private var narrowChips: some View {
        FilterChips(options: narrower, selection: Binding(get: { filter }, set: show)) { Text(narrowName($0)) }
    }

    /// When it sold: any date, a year, or a month something happened in.
    private var periodMenu: some View {
        DropdownPill(value: Text(periodName(period)), compact: true) {
            Button { period = .all } label: { menuLabel("Any date", chosen: period == .all) }
            ForEach(store.yearsWithActivity, id: \.self) { y in
                Menu(String(y)) {
                    Button { period = .year(y) } label: {
                        menuLabel("All of \(String(y))", chosen: period == .year(y))
                    }
                    ForEach(monthsIn(y), id: \.self) { m in
                        Button { period = m } label: { menuLabel(periodName(m), chosen: period == m) }
                    }
                }
            }
        }
    }

    /// The orders that mean something on the list shown: only what has sold
    /// sold fast or slow, and what is kept makes no profit.
    private var sorts: [Finance.ItemSort] {
        switch list {
        case .sold: return [.newest, .oldest, .profitHigh, .profitLow, .fastest, .slowest, .priceHigh, .priceLow]
        case .mine: return [.newest, .oldest, .priceHigh, .priceLow, .points]
        default: return [.newest, .oldest, .profitHigh, .profitLow, .priceHigh, .priceLow, .points]
        }
    }

    /// The figures over the list, for the list it is.
    @ViewBuilder private var tiles: some View {
        switch list {
        case .sold:
            // Added up from the figures the rows show, so the two agree.
            let r = store.businessResult(for: period)
            let held = store.summary(for: period).averageDaysHeld
            TileGrid {
                Tile(label: "Sales", value: store.format(r.sales),
                     sub: metaLine(String(localized: "\(r.sold) sold"),
                                   held.map { String(localized: "kept about \($0) days on average") } ?? ""))
                Tile(label: "Profit", value: store.signed(r.tradeProfit),
                     sub: r.points == 0 ? String(localized: "before business expenses")
                                        : String(localized: "+\(r.points.formatted()) pt in points"),
                     valueColor: r.tradeProfit < 0 ? Organic.a700 : Organic.s700)
            }
        case .mine:
            TileGrid { Tile(label: "Worth now", value: store.format(store.keptAtWorth)) }
        default:
            let s = store.stockSummary
            let points = store.pointsFromSelling
            TileGrid {
                Tile(label: "Cost", value: store.format(s.cost), sub: String(localized: "\(s.units) in stock"))
                Tile(label: "Would bring", value: store.format(s.wouldBring),
                     sub: points == 0 ? String(localized: "after fees and postage")
                                      : String(localized: "after fees and postage · +\(points.formatted()) pt"))
            }
        }
    }

    private var footnote: LocalizedStringKey {
        switch list {
        case .inStock: "Would bring is your selling price less the fee and postage of the place you plan to sell. Swipe a row right to mark it listed, then to sell it."
        case .sold: "Profit is what came in after the fee, postage and refunds, less what it cost. Points stand beside it, never in it."
        default: "Worth is your own figure. Update it from Mercari 持ち物査定 or a shop’s trade-in price; each one is kept so a thing’s page can draw what it lost."
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if split {
                    // Wide screens: the things on the left, the one opened on
                    // the right, as in Mail (decision #41). Before one is
                    // opened the right column has the totals the phone puts
                    // over the list, and the way to Buy advice.
                    ListDetail {
                        ScrollView {
                            VStack(spacing: 0) {
                                ListDetailHeading("Stock") { moreMenu }
                                browse.padding(.horizontal, 16).padding(.bottom, 16)
                            }
                        }
                    } detail: {
                        if let item = open, store.data.items.contains(where: { $0.id == item.id }) {
                            ItemDetailView(item: item).id(item.id)
                                .environment(\.closePane, { open = nil })
                        } else {
                            ScrollView {
                                // Level with the heading across: with no bar
                                // above, the first card met the top edge.
                                VStack(alignment: .leading, spacing: Organic.Space.l) { overview }
                                    .padding(.horizontal, 16).padding(.top, Organic.Space.s)
                                    .padding(.bottom, 16).readableWidth()
                            }
                        }
                    }
                } else {
                    ScrollView {
                        browse.padding(.horizontal, 16).padding(.bottom, 16)
                    }
                }
            }
            .background(Organic.bg)
            .addButton(split && open != nil ? .list(ListDetail<EmptyView, EmptyView>.listWidth(for: width ?? 0)) : .screen)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Stock")
            .listDetailTitle(split)
            .toolbar {
                // Where the list splits its heading carries them instead.
                if !split { OwnChromeItem { moreMenu } }
            }
            // One selection for both layouts: one column (a phone, a
            // foldable's inner screen upright) pushes `open`, a split screen
            // shows it beside the list, so folding, unfolding or turning a
            // foldable keeps the thing that was open. A pop forced by the
            // switch to a split leaves `open` alone.
            .navigationDestination(item: Binding(get: { split ? nil : open?.id },
                                                 set: { id in if !split, id == nil { open = nil } })) { id in
                if let item = store.data.items.first(where: { $0.id == id }) { ItemDetailView(item: item) }
            }
            .navigationDestination(isPresented: Binding(get: { router.buyAdvice }, set: { router.buyAdvice = $0 })) {
                BuyAdviceView()
            }
            #if DEBUG
            // Debug-only: `-status sold` / `-status mine` opens on that chip and
            // `-open item` on the first thing's page, so design-check can
            // capture each without taps.
            .onAppear {
                guard !didRoute else { return }
                didRoute = true
                if let f = UserDefaults.standard.string(forKey: "status").flatMap(Finance.StockFilter.init(rawValue:)) { show(f) }
                if UserDefaults.standard.string(forKey: "open") == "item" { open = rows.first }
            }
            #endif
            // A route set before the tab was first drawn is taken on appear;
            // one set while it is on screen, on change. Either way only once.
            .onAppear(perform: takeRoute)
            .onChange(of: router.stockRoute) { _, _ in takeRoute() }
        }
        .id(stack)
        // Unfolding with a thing open took its page off the stack in the same
        // moment the root under it became two columns, and the pop stopped
        // half way across them. A stack made afresh has nothing to pop.
        .onChange(of: split) { _, now in if now, open != nil, !router.buyAdvice { stack += 1 } }
        // Outside the stack, so a sheet being pasted into outlives it.
        .sheet(item: Binding(get: { sheet == .categories ? sheet : nil }, set: { sheet = $0 })) { _ in
            CategoryManagerView()
        }
        .formCover(item: Binding(get: { sheet == .importItems ? sheet : nil }, set: { sheet = $0 })) { _ in
            ImportView()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// A to-do on Home asked for a list: whatever was open here gives way to it.
    private func takeRoute() {
        guard let route = router.stockRoute else { return }
        open = nil
        period = .all
        show(route.filter)
        router.stockRoute = nil
    }

    /// Kept within reach, out of the way: looked at now and then, not every
    /// time the tab opens. Export lives in Your data.
    private var moreMenu: some View {
        IconMenu(label: "More") {
            Button { sheet = .importItems } label: { Label("Import", systemImage: "arrow.down.to.line") }
            Button { sheet = .categories } label: { Label("Categories", systemImage: "tag") }
            NavigationLink { WarrantyView() } label: { Label("Warranties", systemImage: "checkmark.shield") }
            Button { router.buyAdvice = true } label: { Label("Buy advice", systemImage: "lightbulb") }
        }
    }

    /// The right column of a wide screen before a thing is opened.
    @ViewBuilder private var overview: some View {
        tiles
        Card(padding: .list) {
            RowButton(first: true, padded: false, action: { router.buyAdvice = true }) {
                ListRow(title: String(localized: "Buy advice"),
                        sub: String(localized: "Before you buy: the most to pay and still make what you want"),
                        mark: LeadMark(glyph: .symbol("lightbulb"), ink: Organic.n600), chevron: true)
            }
        }
    }

    /// The search, the lists, what the list comes to, and the list.
    private var browse: some View {
        VStack(alignment: .leading, spacing: Organic.Space.l) {
            VStack(alignment: .leading, spacing: Organic.Space.s) {
                SearchField("Search by name", text: $query)
                if !query.isEmpty {
                    HelpText("Searching everything: in stock, sold and mine.").padding(.horizontal, 2)
                }
            }
            browseControls
            // The totals are the whole list's, so they step aside while a
            // chip or a search shows part of it.
            if !split, query.isEmpty, filter == list, !store.data.items.isEmpty { tiles }
            if rows.isEmpty {
                Card {
                    Text(emptyMessage).font(Organic.value).foregroundStyle(Organic.n600)
                }
            } else {
                // One card, a purchase to a row.
                Card(padding: .list) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, item in
                        let inPane = open?.id == item.id && split
                        // The page beside the list has the same button.
                        let step = inPane ? nil : nextStep(item)
                        Button { open = item } label: { row(item) }
                            .buttonStyle(.plain)
                            .openInDetail(inPane)
                            .swipeAction(step?.label ?? "", symbol: step?.symbol ?? "", enabled: step != nil) { step?.perform() }
                            .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    }
                }
            }
            HelpText(footnote).padding(.horizontal, 2)
        }
    }

    private struct NextStep {
        let label: LocalizedStringKey
        let symbol: String
        let perform: () -> Void
    }

    /// What a swipe does: the one thing that comes next for this row. Listed
    /// before sold, then each step of a sale that is followed. Selling opens
    /// the form, since a sale needs its price.
    private func nextStep(_ item: Item) -> NextStep? {
        if let sale = item.sale {
            let stage = Finance.stage(sale)
            return stage.nextStep.map { label in
                NextStep(label: label, symbol: stage.nextSymbol) {
                    // Nothing says where the money landed: the page asks.
                    if store.asksPayoutAccount(sale) { open = item } else { store.advanceSale(item) }
                }
            }
        }
        if item.keep { return nil }
        if item.listedOn == nil {
            return NextStep(label: "Listed", symbol: "tag") { store.setListed(item, true) }
        }
        return NextStep(label: "Sell", symbol: "banknote") { router.add = .sell(item.id) }
    }

    private var emptyMessage: LocalizedStringKey {
        if !query.isEmpty { return "No name matches what you typed." }
        if store.data.items.isEmpty {
            return "Nothing yet. The + button adds what you buy; the money leaves the account you paid with."
        }
        // A date filter is the likeliest reason a non-empty book shows nothing,
        // and saying "nothing sold yet" then would be a lie.
        if period != .all { return "Nothing here for the date you picked. Widen it to Any date to see the rest." }
        switch filter {
        case .inStock: return "Nothing in stock right now."
        case .mine: return "Nothing kept for yourself."
        case .sold: return "Nothing sold yet. Record a sale with the + button and it moves here."
        default: return "Nothing here right now."
        }
    }

    /// A purchase: when and where it was bought and what paid for it, then
    /// what it cost and whether it is up for sale. Sold, it is when and where
    /// it sold, the price, and what that made.
    private func row(_ item: Item) -> some View {
        let title = item.units > 1 ? "\(item.name) ×\(item.units)" : item.name
        let mark = LeadMark(glyph: .symbol(symbol(for: item)), tint: Organic.n200, ink: Organic.n600, size: 44,
                            corner: corner(for: item))
        let result: ListRow
        if let sale = item.sale {
            let made = store.tradeSheet(item)
            let stage = Finance.stage(sale)
            let points = made.points == 0 ? "" : String(localized: "+\(made.points.formatted()) pt")
            result = ListRow(title: title,
                             sub: lines(metaLine(String(localized: "Sold \(shortDay(sale.date))"), sale.channel),
                                        metaLine(stage == .done ? "" : stage.name, points)),
                             value: store.format(sale.price), valueSub: store.signed(made.profit),
                             valueSubColor: made.profit < 0 ? Organic.a700 : Organic.s700, mark: mark, strong: true)
        } else {
            let worth = item.keep ? String(localized: "worth \(store.format(item.estimatedPrice))") : ""
            let bought = lines(metaLine(String(localized: "Bought \(shortDay(item.boughtOn))"), item.boughtFrom),
                               metaLine(store.paidWith(item), worth))
            if item.keep {
                // No month has passed yet, so no figure: a dash where the figure
                // goes, and the line under it says when one comes.
                let cost = store.realCostPerMonth(item)
                result = ListRow(title: title, sub: bought, value: cost.map { store.perMonth($0) } ?? "—",
                                 valueSub: cost == nil ? String(localized: "from next month") : String(localized: "real cost"),
                                 valueColor: (cost ?? 0) < 0 ? Organic.s700 : Organic.text, mark: mark, strong: true)
            } else {
                let note = stockNote(item)
                result = ListRow(title: title, sub: bought, value: store.format(item.cost), valueSub: note.text,
                                 valueSubColor: note.colour, mark: mark, strong: true)
            }
        }
        return result.copyOnLongPress(item.name)
    }

    /// Under the cost: whether it is listed, or, once the list is ordered by
    /// another figure, that figure, so the order can be read off the rows.
    private func stockNote(_ item: Item) -> (text: String, colour: Color) {
        switch query.isEmpty ? sort : .newest {
        case .profitHigh, .profitLow:
            let t = store.trade(item)
            return (t.points == 0 ? String(localized: "\(store.signed(t.total)) if sold now")
                                  : String(localized: "\(store.signed(t.total)) with points"),
                    t.total < 0 ? Organic.a700 : Organic.s700)
        case .priceHigh, .priceLow:
            return (String(localized: "sells for \(store.format(item.estimatedPrice))"), Organic.n600)
        case .points:
            return (String(localized: "+\(item.pointsEarned.formatted()) pt"), Organic.n600)
        default:
            return item.listedOn == nil ? (String(localized: "Not listed"), Organic.warn) : (String(localized: "Listed"), Organic.info)
        }
    }

    private func lines(_ parts: String...) -> String { parts.filter { !$0.isEmpty }.joined(separator: "\n") }

    /// "24 Feb", with the year only when it is not this one, as every other row writes a day.
    private func shortDay(_ date: Date) -> String {
        Calendar.book.isDate(date, equalTo: .now, toGranularity: .year)
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// Which list a thing is on, as a word on its square — only in a
    /// search, which mixes them: on one list the word would repeat the chip on every row.
    private func corner(for item: Item) -> LeadMark.Corner? {
        guard !query.isEmpty else { return nil }
        if item.isSold { return .init(text: "Sold", tint: Organic.s700) }
        if item.keep { return .init(text: "Mine", tint: Organic.n700) }
        return .init(text: "In stock", tint: Organic.info)
    }

    /// A symbol for the kind of thing, read from its category's name.
    private func symbol(for item: Item) -> String {
        let n = (item.categoryName + " " + item.name).lowercased()
        if n.contains("lens") || n.contains("camera") || n.contains("body") || n.contains("カメラ") { return "camera" }
        if n.contains("mac") || n.contains("laptop") || n.contains("pc") { return "laptopcomputer" }
        if n.contains("iphone") || n.contains("phone") || n.contains("pixel") { return "iphone" }
        if n.contains("jacket") || n.contains("coat") || n.contains("shirt") || n.contains("bag") { return "tshirt" }
        if n.contains("chair") || n.contains("sofa") || n.contains("desk") { return "chair" }
        if n.contains("watch") { return "applewatch" }
        return "shippingbox"
    }
}
