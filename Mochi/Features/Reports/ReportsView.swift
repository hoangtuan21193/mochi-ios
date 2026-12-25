import SwiftUI

/// Reports: what selling really made, and where the money went. Home says how
/// this month is doing; the months and years before it are here.
struct ReportsView: View {
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Any day inside the period on screen, the same one for both parts: the
    /// expenses looked up next are those of the profit just read.
    @State private var date = Date.now
    /// The trade opened from Profit.
    @State private var open: Item?
    /// The period whose unmarked spends are being sorted.
    @State private var sorting: DateInterval?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // No bar at regular width, as on Home and Stock.
                    if sizeClass == .regular { ListDetailHeading("Reports") }
                    VStack(alignment: .leading, spacing: Organic.Space.l) {
                        SegmentedTabs(options: Router.ReportsPart.allCases, selection: Bindable(router).reportsPart) { p in
                            switch p { case .profit: "Profit"; case .expenses: "Expenses" }
                        }
                        switch router.reportsPart {
                        case .profit: ProfitSection(date: $date, open: $open, sorting: $sorting)
                        case .expenses: SpendingSection(date: $date, sorting: $sorting)
                        }
                    }
                    .padding(.horizontal, Organic.Space.gutter).padding(.bottom, Organic.Space.gutter)
                }
            }
            .background(Organic.bg)
            .addButton()
            .navigationTitle("Reports")
            .navigationBarTitleDisplayMode(.large)
            .listDetailTitle(sizeClass == .regular)
            .navigationDestination(item: $open) { ItemDetailView(item: $0) }
            .navigationDestination(item: $sorting) { SortSpendsView(interval: $0) }
            // Asked for from another tab: the page left open gives way, and
            // the part moves to the period asked for.
            .onChange(of: router.reportsVisit, initial: true) {
                open = nil
                sorting = nil
                if let asked = router.reportsDate { date = asked; router.reportsDate = nil }
            }
        }
    }
}

/// Net profit of a month or a year and the lines it is made of, then the year
/// a column a month, where the sales were made, and the best and worst trades.
/// Money only: points are said beside it, never inside.
struct ProfitSection: View {
    @Binding var date: Date
    @Binding var open: Item?
    @Binding var sorting: DateInterval?
    @Environment(Store.self) private var store
    /// The reader's habit rather than the book's, like Expenses' own period.
    @AppStorage("reports.period") private var kind: Finance.SpendingPeriod = .month

    var body: some View {
        let period = Finance.reportPeriod(kind, containing: date)
        let interval = period.interval!
        let result = store.businessResult(for: period)
        // Wide screens: the result and the year on the left, where it was
        // made on the right (decision #41).
        AdaptiveColumns {
            stepper(interval)
            hero(result, interval)
            UnsaidBanner(unsaid: .init(count: result.unsaidCount, amount: result.unsaidAmount)) { sorting = interval }
            year
        } trailing: {
            channels(period, result)
            let trades = store.bestAndWorstTrades(for: period)
            tradeList("Made the most", trades.best)
            tradeList("Lost the most", trades.worst)
            if result.sold > 0 {
                HelpText("A sale counts on the day it sold: the price less the fee, the postage and what the thing cost you.")
                    .padding(.horizontal, 4)
            }
        }
    }

    private func stepper(_ interval: DateInterval) -> some View {
        HStack {
            PeriodStepper(title: name(interval),
                          back: store.previousReportInterval(kind, before: interval).map { i in { date = i.start } },
                          forward: store.nextSpendingInterval(kind, after: interval).map { i in { date = i.start } })
            Spacer()
            DropdownPill(value: Text(kindName(kind)), compact: true) {
                ForEach([Finance.SpendingPeriod.month, .year], id: \.self) { k in
                    Button { kind = k } label: {
                        if k == kind { Label { Text(kindName(k)) } icon: { Image(systemName: "checkmark") } } else { Text(kindName(k)) }
                    }
                }
            }
        }
    }

    private func hero(_ r: Finance.BusinessResult, _ interval: DateInterval) -> some View {
        Card {
            Text("Net profit").font(Organic.caption).foregroundStyle(Organic.n600)
            Text(verbatim: unbroken(store.signed(r.profit))).font(Organic.hero).foregroundStyle(colour(r.profit))
                .lineLimit(1).minimumScaleFactor(0.6)
            if r.sold == 0 {
                HelpText("Nothing sold in \(name(interval)). A sale counts on the day it sold.")
            }
            if r.sold > 0 || r.expenses != 0 {
                VStack(spacing: 0) {
                    if r.sold > 0 {
                        LineRow(label: "Sales", value: store.format(r.sales))
                        LineRow(label: "Goods", value: store.format(-r.goods))
                        LineRow(label: "Marketplace fees", value: store.format(-r.fees))
                        LineRow(label: "Postage", value: store.format(-r.postage))
                        if r.refunds > 0 { LineRow(label: "Refunds", value: store.format(-r.refunds)) }
                    }
                    LineRow(label: "Business expenses", value: store.format(-r.expenses))
                }
                .padding(.top, Organic.Space.s)
            }
            if r.points > 0 {
                HelpText("+\(r.points.formatted()) pt in points, not in the profit.").padding(.top, Organic.Space.xs)
            }
        }
    }

    // MARK: - The year

    @ViewBuilder private var year: some View {
        let y = Calendar.book.component(.year, from: date)
        let months = store.businessByMonth(year: y)
        let active = months.filter { $0.result.sold > 0 || $0.result.expenses != 0 }
        if !active.isEmpty {
            Card {
                Text("Net profit in \(String(y))").font(Organic.title)
                ProfitColumns(months: months.map {
                    .init(month: $0.month, total: $0.result.profit, points: 0, label: initial($0.month, y))
                })
                .padding(.top, Organic.Space.m)
                ChartLegend(.init("Profit", .bar, Organic.chartGain), .init("Loss", .bar, Organic.a700))
                    .padding(.top, Organic.Space.s)
            }
            // A year read as a year has its months' figures under the chart;
            // a month on screen has its own above.
            if kind == .year {
                ListHeading(title: "Month by month")
                Card(padding: .list) {
                    ForEach(active) { m in
                        Button { date = start(m.month, y); kind = .month } label: {
                            ListRow(title: start(m.month, y).formatted(.dateTime.month(.wide)),
                                    sub: String(localized: "\(m.result.sold) sold"),
                                    value: unbroken(store.signed(m.result.profit)),
                                    valueColor: colour(m.result.profit), chevron: true)
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .top) { if m.id != active.first?.id { Hairline() } }
                    }
                }
            }
        }
    }

    // MARK: - Where it was made

    @ViewBuilder private func channels(_ period: Finance.Period, _ r: Finance.BusinessResult) -> some View {
        let list = store.channelResults(for: period)
        if !list.isEmpty {
            ListHeading(title: "By channel", trailing: String(localized: "before business expenses"))
            Card(padding: .list) {
                ForEach(list) { c in
                    ListRow(title: c.channel.isEmpty ? String(localized: "Place not noted") : c.channel,
                            sub: metaLine(String(localized: "\(c.result.sold) sold"),
                                          // A trade-in counter pays points: ¥0 of sales would read as given away.
                                          c.result.sales > 0 ? String(localized: "sales \(store.format(c.result.sales))") : "",
                                          points(c.result.points)),
                            value: unbroken(store.signed(c.result.tradeProfit)), valueColor: colour(c.result.tradeProfit))
                        .overlay(alignment: .top) { if c.id != list.first?.id { Hairline() } }
                }
                SectionTotal(label: "Made on sales", value: unbroken(store.signed(r.tradeProfit)))
            }
        }
    }

    @ViewBuilder private func tradeList(_ title: LocalizedStringKey, _ list: [Finance.ItemTrade]) -> some View {
        if !list.isEmpty {
            ListHeading(title: title)
            Card(padding: .list) {
                ForEach(list, id: \.item.id) { t in
                    Button { open = t.item } label: {
                        ListRow(title: t.item.name,
                                sub: metaLine(String(localized: "Sold \(t.item.sale!.date.formatted(.dateTime.day().month()))"),
                                              t.item.sale!.channel, points(t.result.points)),
                                value: unbroken(store.signed(t.result.cash)),
                                valueColor: colour(t.result.cash), chevron: true)
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .top) { if t.item.id != list.first?.item.id { Hairline() } }
                }
            }
        }
    }

    // MARK: - Words

    private func points(_ n: Int) -> String { n > 0 ? String(localized: "+\(n.formatted()) pt") : "" }

    private func colour(_ amount: Int) -> Color {
        amount == 0 ? Organic.text : amount < 0 ? Organic.a700 : Organic.s700
    }

    private func kindName(_ k: Finance.SpendingPeriod) -> LocalizedStringKey { k == .year ? "Year" : "Month" }

    private func name(_ i: DateInterval) -> String {
        i.start.formatted(kind == .year ? .dateTime.year() : .dateTime.month(.wide).year())
    }

    private func start(_ month: Int, _ year: Int) -> Date {
        Calendar.book.date(from: DateComponents(year: year, month: month))!
    }

    private func initial(_ month: Int, _ year: Int) -> String { start(month, year).formatted(.dateTime.month(.narrow)) }
}

/// A signed figure that never breaks between its sign and its digits: on a
/// foldable's inner screen upright a subtitle wrapped as "cash –" / "¥46,800".
private func unbroken(_ figure: String) -> String {
    guard let first = figure.first, "+-−".contains(first) else { return figure }
    return String(first) + "\u{2060}" + figure.dropFirst()
}
