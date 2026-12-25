import SwiftUI
import Charts

/// Net worth: what you have against what you owe, and how that has moved
/// month by month over the stretch chosen at the top. One reading a month,
/// from the snapshots — a month the app was not opened in stays empty rather
/// than being guessed. The line is net worth alone: drawing it by type would
/// put cash over time back on screen (decision #3).
struct NetWorthView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @AppStorage("networth.range") private var range: Finance.NetWorthRange = .year

    var body: some View {
        let w = store.netWorth
        let series = store.netWorthSeries(range)
        ScrollView {
            // Wide screens: the figures and the line on the left, what they
            // are made of on the right (decision #41).
            AdaptiveColumns {
                TileGrid {
                    Tile(label: "Net worth", value: store.format(w.total), sub: String(localized: "Today"))
                    Tile(label: "Since \(series.since?.monthInSentence() ?? "—")",
                         value: series.change.map(store.signed) ?? "—",
                         sub: String(localized: "\(series.readings) monthly readings"),
                         // No change to compare is no news, not good news.
                         valueColor: series.change.map { $0 >= 0 ? Organic.s700 : Organic.a700 } ?? Organic.n600)
                    Tile(label: "Assets", value: store.format(w.assets))
                    Tile(label: "Owed", value: store.format(w.liabilities), valueColor: Organic.a700)
                }
                chart(series)
            } trailing: {
                ListHeading(title: "What you have", trailing: store.format(w.assets))
                Card(padding: .list) {
                    ListRow(title: String(localized: "Cash"), sub: accountsLine,
                            value: store.format(w.cash), mark: dot(2))
                    // Sold and not paid yet: in Assets, so it has its row.
                    if w.awaiting > 0 {
                        Button { router.openStock(filter: .sold) } label: {
                            ListRow(title: String(localized: "Waiting to be paid"), sub: String(localized: "Sold, and the marketplace has not paid yet"),
                                    value: store.format(w.awaiting), mark: dot(1))
                        }
                            .overlay(alignment: .top) { Hairline() }
                    }
                    Button { router.openStock() } label: {
                        ListRow(title: String(localized: "Stock"), sub: String(localized: "\(store.stockForCash.reduce(0) { $0 + $1.units }) things to sell, at what they’d bring"),
                                value: store.format(w.inventory), mark: dot(0))
                    }
                    .overlay(alignment: .top) { Hairline() }
                    // In Assets since decision #43, so it has its row: without
                    // it the rows add up to less than the heading.
                    if w.kept > 0 {
                        ListRow(title: String(localized: "Things you use, at worth"), value: store.format(w.kept), mark: dot(4))
                            .overlay(alignment: .top) { Hairline() }
                    }
                    // In Assets since decision #27, so it has its row: without
                    // it the rows add up to less than the heading.
                    if w.points > 0 {
                        ListRow(title: String(localized: "Points usable anywhere"), sub: spendAnywhereLine,
                                value: store.format(w.points), mark: dot(3))
                            .overlay(alignment: .top) { Hairline() }
                    }
                }
                .buttonStyle(.plain)
                ListHeading(title: "What you owe", trailing: store.format(w.liabilities))
                Card(padding: .list) {
                    ListRow(title: String(localized: "Card statements"), sub: statementsLine,
                            value: store.format(w.cardDebt), valueColor: Organic.a700)
                    ListRow(title: String(localized: "On cards, not billed yet"),
                            sub: store.largestUnbilledPurchase.map { String(localized: "Includes the \(store.format($0.buyPrice)) \($0.name)") },
                            value: store.format(w.unbilledCharges), valueColor: Organic.a700)
                        .overlay(alignment: .top) { Hairline() }
                    ListRow(title: String(localized: "Instalment plans"),
                            sub: String(localized: "\(store.openInstallments.count) plans · fees not yet due left out"),
                            value: store.format(w.installmentPrincipal), valueColor: Organic.a700)
                        .overlay(alignment: .top) { Hairline() }
                }
                if store.shopPoints > 0 {
                    HelpText("\(store.shopPoints.formatted()) pt tied to one shop are left out.")
                        .padding(.horizontal, 4)
                }
            }
            .padding(Organic.Space.gutter)
        }
        .background(Organic.bg)
        .navigationTitle("Net worth")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { OwnChromeItem { rangePicker } }
        .pageHeader(Text("Net worth")) { rangePicker }
    }

    /// As wide as a price on the axis ("¥1.25M"), at the phone's text size.
    @ScaledMetric(relativeTo: .caption2) private var axisRoom: CGFloat = 48

    private var rangePicker: some View {
        DropdownPill(value: Text(rangeName(range)), compact: true) {
            ForEach(Finance.NetWorthRange.allCases, id: \.self) { r in
                Button { range = r } label: {
                    if r == range { Label { Text(rangeName(r)) } icon: { Image(systemName: "checkmark") } } else { Text(rangeName(r)) }
                }
            }
        }
    }

    private func rangeName(_ r: Finance.NetWorthRange) -> LocalizedStringKey {
        switch r { case .year: "This year"; case .twelveMonths: "12 months"; case .all: "Every reading" }
    }

    /// "Rakuten ¥142,300 · SMBC ¥125,900": the statements still open.
    private var statementsLine: String? {
        let open = store.cardLines.filter { $0.statement > 0 }
        return open.isEmpty ? nil : open.map { "\($0.card.name) \(store.format($0.statement))" }.joined(separator: " · ")
    }

    /// Inflection markup is only applied to an AttributedString; in a plain
    /// String it printed as "^[5 account](inflect: true)". The catalogue's
    /// plural variations do work in a String, so the key carries them.
    private var accountsLine: String {
        String(localized: "\(store.data.wallets.count) accounts · from their transactions")
    }

    /// "PayPay · Rakuten": the wallets whose points count here.
    private var spendAnywhereLine: String {
        store.data.pointWallets.filter { $0.spendAnywhere == true }.map(\.name).joined(separator: " · ")
    }

    private func dot(_ i: Int) -> LeadMark {
        LeadMark(glyph: .symbol("circle.fill"), tint: .clear, ink: Organic.chartColor(i), size: 14)
    }

    /// Readings as ringed points on a line, a price on the left so the climb
    /// can be read. The one wealth line the app draws: cash alone is not wealth.
    private func chart(_ s: Finance.NetWorthSeries) -> some View {
        Card {
            Text("Over time").font(Organic.title)
            if s.readings < 2 {
                Text("One reading a month, taken when you open Mochi. The line starts once there are two.")
                    .font(Organic.value).foregroundStyle(Organic.n600).padding(.top, 6)
            } else {
                // The fill starts at the lowest reading, not at zero: a
                // climb from ¥950,000 to ¥1.26M drawn from zero is a flat line.
                let low = s.points.map(\.value).min() ?? 0, high = s.points.map(\.value).max() ?? 1
                let pad = max(1, (high - low) / 5)
                // Each unbroken run of months is its own series, so the line
                // and its fill stop at a month with no reading.
                let runs = monthRuns(s.points.map(\.month))
                Chart {
                    ForEach(Array(s.points.enumerated()), id: \.element.month) { i, p in
                        AreaMark(x: .value("Month", p.month), yStart: .value("Floor", low - pad), yEnd: .value("Net worth", p.value),
                                 series: .value("Run", runs.run[i]))
                            .foregroundStyle(Organic.infoSoft)
                            // The fill's floor is padding, not a figure: VoiceOver reads the line.
                            .accessibilityHidden(true)
                        LineMark(x: .value("Month", p.month), y: .value("Net worth", p.value), series: .value("Run", runs.run[i]))
                            .foregroundStyle(Organic.info).lineStyle(StrokeStyle(lineWidth: 2.5))
                        PointMark(x: .value("Month", p.month), y: .value("Net worth", p.value))
                            .symbol { Circle().strokeBorder(Organic.info, lineWidth: 2).background(Circle().fill(Organic.n100)).frame(width: 9, height: 9) }
                    }
                }
                .chartYScale(domain: (low - pad)...(high + pad))
                // Room at the end so the last month name is not cut, and at the
                // start for the prices: the first reading and the fill under
                // it were drawn over the lowest of them.
                .chartXScale(range: .plotDimension(startPadding: axisRoom, endPadding: 14))
                .chartYAxis {
                    // Inside the plot, over their dashed lines, as the canvas draws them:
                    // the inset preset keeps them from taking a column of their own,
                    // so the plot runs from the card's edge.
                    // Lines only where the short label says the value exactly:
                    // automatic ticks at 2.25M were labelled ¥2.2M. The label
                    // sits on the card's own fill so the line never covers it.
                    // None above the highest reading: a label in the top pad
                    // ran into the card's title.
                    AxisMarks(preset: .inset, position: .leading,
                              values: store.currency.axisValues(from: low - pad, to: high)) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundStyle(Organic.n300)
                        AxisValueLabel(anchor: .bottomLeading, horizontalSpacing: 0, verticalSpacing: 2) {
                            if let n = v.as(Int.self) {
                                Text(verbatim: store.shortWithSymbol(n)).font(Organic.meta)
                                    .padding(.horizontal, 2).background(Organic.n100)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated), anchor: .top).font(Organic.meta)
                    }
                }
                .chartHeight(180)
                .padding(.top, 8)
                Text("One reading a month, taken when you open Mochi. A month the app wasn’t opened stays empty.")
                    .font(Organic.caption).foregroundStyle(Organic.n600).padding(.top, 6)
            }
        }
    }
}
