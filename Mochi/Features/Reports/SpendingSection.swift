import SwiftUI

/// Where a period's money went, the business's first: four figures, the shares
/// by category, shop or place drawn three ways, what went into stock instead,
/// and six months side by side. Stock bought is kept out of the total and said
/// so underneath: it is a cost when it sells. Every figure comes from `Finance.spendingSummary`;
/// docs/design/spending.md.
struct SpendingSection: View {
    @Environment(Store.self) private var store
    /// Any day inside the period on screen.
    @Binding var date: Date
    /// Set to open the page that sorts a period's unmarked spends.
    @Binding var sorting: DateInterval?
    /// How long a period is, and how the shares are drawn, are the reader's
    /// habit rather than the book's, so they live in the app's defaults.
    @AppStorage("spending.period") private var period: Finance.SpendingPeriod = .month
    @AppStorage("spending.chart") private var chart: ChartStyle = .ring
    @AppStorage("spending.scope") private var scope: Finance.SpendingScope = .business
    @State private var split: Finance.SpendingSplit = .categories

    enum ChartStyle: String, CaseIterable { case ring, columns, flow }

    /// The flow follows the whole income, salary and sales alike, so it is only
    /// true of all the spending: a business's expenses drawn out of a salary
    /// would leave most of it "left over".
    private var charts: [ChartStyle] { scope == .all ? ChartStyle.allCases : [.ring, .columns] }
    private var shown: ChartStyle { charts.contains(chart) ? chart : .ring }

    /// A pay period chosen before the salary was deleted falls back to the month.
    private var current: Finance.SpendingPeriod { store.spendingPeriods.contains(period) ? period : .month }

    var body: some View {
        let sum = store.spendingSummary(current, containing: date, by: split, scope: scope)
        return VStack(alignment: .leading, spacing: Organic.Space.l) {
            FilterChips(options: Finance.SpendingScope.allCases, selection: $scope) { s in
                switch s { case .business: Text("Business"); case .personal: Text("Personal"); case .all: Text("All") }
            }
            HStack {
                PeriodStepper(title: title(sum.interval), back: { date = sum.previousInterval.start },
                              forward: store.nextSpendingInterval(current, after: sum.interval).map { next in { date = next.start } })
                Spacer()
                if store.spendingPeriods.count > 1 {
                    DropdownPill(value: Text(periodName(current)), compact: true) {
                        ForEach(store.spendingPeriods, id: \.self) { p in
                            Button { period = p } label: {
                                if p == current { Label { Text(periodName(p)) } icon: { Image(systemName: "checkmark") } } else { Text(periodName(p)) }
                            }
                        }
                    }
                }
            }
            TileGrid(spread: true) {
                Tile(label: "Spent", value: store.format(sum.spent))
                Tile(label: "Against \(comparedName(sum))", value: sum.change.map(store.signed) ?? "—",
                     sub: sum.change == nil ? String(localized: "Nothing booked then") : nil,
                     // Nothing to compare is drawn neutral: green would say "good".
                     valueColor: sum.change.map { $0 <= 0 ? Organic.s700 : Organic.a700 } ?? Organic.n600)
                Tile(label: "Largest", value: sum.largest?.shown(by: split) ?? "—",
                     sub: sum.largest.map { String(localized: "\($0.percent)% of spending") })
                Tile(label: "Per day", value: store.format(sum.perDay), sub: String(localized: "\(sum.days) days"))
            }
            // In All they are counted; on either side they are what is missing.
            if scope != .all { UnsaidBanner(unsaid: sum.unsaid) { sorting = sum.interval } }
            // Wide screens: the chart and the six months on the left, the
            // list of shares beside the chart (decision #41). A phone keeps
            // the list in the chart's card, then the aside and the months.
            AdaptiveColumns {
                whereItWent(sum)
                trend.onlyWhen(twoColumns: true)
            } trailing: {
                if !sum.shares.isEmpty {
                    Card { shareList(sum) }.onlyWhen(twoColumns: true)
                }
                aside(sum)
                trend.onlyWhen(twoColumns: false)
            }
        }
    }

    @ViewBuilder private func aside(_ sum: Finance.SpendingSummary) -> some View {
        // The value lost is what is owned today, a month of it: beside a past
        // month, a year or a pay period it would be read as that period's loss
        // (the current year and pay period contain today too, so the month
        // itself is asked for). Only a loss belongs beside spending; a gain is
        // not money spent. Things kept to use are nobody's business expense.
        let lost = scope != .business && current == .month && sum.interval.contains(.now) ? store.keptMonthlyCost : 0
        let lines: [AsideStrip.Line] =
            (sum.belongingBuys > 0 ? [.init(label: boughtLabel, value: store.format(sum.belongingBuys))] : [])
            + (lost > 0 ? [.init(label: "Value your own things lost this month", value: store.format(lost))] : [])
        if !lines.isEmpty { AsideStrip(lines: lines) }
    }

    private var boughtLabel: LocalizedStringKey {
        switch scope {
        case .business: "Bought for stock · not in the total"
        case .personal: "Bought to keep · not in the total"
        case .all: "Bought for stock or to keep · not in the total"
        }
    }

    // MARK: - Where it went

    private func whereItWent(_ sum: Finance.SpendingSummary) -> some View {
        let shares = sum.shares.map { ChartShare(id: $0.name, name: $0.shown(by: split), amount: $0.amount, color: Organic.chartColor($0.colorIndex), symbol: $0.symbol) }
        return Card {
          VStack(alignment: .leading, spacing: 14) {
            // The switch beside the name where it fits on one line; in a
            // column half a foldable's inner screen wide it broke its words
            // ("Categ ories"), so it drops under the name there.
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Where it went").font(Organic.title)
                    Spacer()
                    splitTabs.fixedSize()
                }
                VStack(alignment: .leading, spacing: Organic.Space.m) {
                    Text("Where it went").font(Organic.title)
                    splitTabs
                }
            }
            if shares.isEmpty {
                switch scope {
                case .business: EmptyNote("No business expenses in this period. Boxes, monthly fees and other costs marked Business show here.")
                case .personal: EmptyNote("No personal spending in this period.")
                case .all: EmptyNote("Nothing spent in this period yet.")
                }
            } else {
                switch shown {
                case .ring:
                    ShareRing(shares: ChartShare.ring(sum.shares, by: split), total: store.format(sum.spent))
                case .columns:
                    ShareColumns(shares: Array(shares.prefix(7)), short: store.short)
                    caption(columnsLine(sum.interval))
                case .flow:
                    flow(sum, shares: shares)
                }
                IconSegments(options: charts, selection: Binding(get: { shown }, set: { chart = $0 })) { c in
                    switch c { case .ring: "chart.pie"; case .columns: "chart.bar.xaxis"; case .flow: "arrow.triangle.branch" }
                } label: { c in
                    switch c { case .ring: "Show as ring"; case .columns: "Show as columns"; case .flow: "Show as flow" }
                }
                .frame(maxWidth: .infinity)
              shareList(sum).onlyWhen(twoColumns: false)
            }
          }
        }
    }

    private var splitTabs: some View {
        SegmentedTabs(options: Finance.SpendingSplit.allCases, selection: $split, compact: true) { s in
            switch s { case .categories: "Categories"; case .shops: "Shops"; case .places: "Places" }
        }
    }

    /// The shares by name, under the chart on a phone and beside it on a
    /// wide screen.
    private func shareList(_ sum: Finance.SpendingSummary) -> some View {
        let f = Finance.folded(sum.shares, showing: ChartShare.ringLimit)
        return VStack(spacing: 0) {
            ForEach(Array(f.top.enumerated()), id: \.element.id) { i, s in
                ShareLine(name: s.shown(by: split), amount: store.format(s.amount), percent: s.percent,
                          color: Organic.chartColor(s.colorIndex),
                          fraction: Double(s.amount) / Double(max(sum.largest?.amount ?? 1, 1)))
                    // Under the chart every line has its rule; at the head of
                    // a card of its own the first needs none.
                    .modifier(ShareRule(first: i == 0))
            }
            // The ring's last slice, named: the list adds up to the total too.
            if let rest = f.rest {
                ShareLine(name: String(localized: "\(f.restCount) more"), amount: store.format(rest.amount), percent: rest.percent,
                          color: ChartShare.restColor,
                          fraction: Double(rest.amount) / Double(max(sum.largest?.amount ?? 1, 1)))
                    .modifier(ShareRule(first: false))
            }
        }
    }

    @ViewBuilder
    private func flow(_ sum: Finance.SpendingSummary, shares: [ChartShare]) -> some View {
        let f = store.incomeFlow(in: sum.interval, shares: sum.shares)
        if f.income == 0, f.refunded {
            EmptyNote("No income is left in \(shortName(sum.interval)) after refunds to buyers, so there is nothing to follow. The ring and the columns still show where it went.")
        } else if f.income == 0 {
            EmptyNote("No income booked in \(shortName(sum.interval)), so there is nothing to follow. The ring and the columns still show where it went.")
        } else {
            let sources = [FlowChart.Node(name: String(localized: "Income"), value: store.format(f.income), amount: f.income, color: Organic.text)]
                + (f.fromSavings > 0 ? [FlowChart.Node(name: String(localized: "From what you had"), value: store.format(f.fromSavings), amount: f.fromSavings, color: Organic.n500)] : [])
            let targets = f.top.map { FlowChart.Node(name: $0.shown(by: split), value: store.format($0.amount), amount: $0.amount, color: Organic.chartColor($0.colorIndex)) }
                + (f.rest.map { [FlowChart.Node(name: String(localized: "\(f.restCount) more"), value: store.format($0.amount), amount: $0.amount, color: Organic.chartColor($0.colorIndex))] } ?? [])
                + (f.leftOver > 0 ? [FlowChart.Node(name: String(localized: "Left over"), value: store.format(f.leftOver), amount: f.leftOver, color: Organic.n500)] : [])
            FlowChart(sources: sources, targets: targets)
            caption(flowLine(sum.interval))
        }
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text).font(Organic.caption).foregroundStyle(Organic.n600)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    // MARK: - Six months

    private var trend: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text("Last six months").font(Organic.title)
                Spacer()
                Text("Tap a month to see it").font(Organic.caption).foregroundStyle(Organic.n600)
            }
            MonthBars(bars: store.monthlySpending(scope: scope).map { .init(month: $0.month, amount: $0.amount) },
                      selected: date, short: store.short) { m in
                period = .month
                date = m
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Words for a period

    private func periodName(_ p: Finance.SpendingPeriod) -> LocalizedStringKey {
        switch p { case .month: "Month"; case .payPeriod: "Pay period"; case .year: "Year" }
    }

    /// "September 2026", "25 Sep – 24 Oct", "2026".
    private func title(_ i: DateInterval) -> String {
        switch current {
        case .month: return i.start.formatted(.dateTime.month(.wide).year())
        case .year: return i.start.formatted(.dateTime.year())
        case .payPeriod: return lastDayRange(i)
        }
    }

    /// The period on its own, inside a sentence: "September", "2026".
    private func shortName(_ i: DateInterval) -> String {
        switch current {
        case .month: return i.start.monthInSentence()
        case .year: return i.start.formatted(.dateTime.year())
        case .payPeriod: return lastDayRange(i)
        }
    }

    /// "Nov 1 – Nov 24"; with the year once a day is not in this one
    /// ("Jan 1 – Dec 24, 2025"), so last year's dates do not read as this year's.
    private func lastDayRange(_ i: DateInterval) -> String {
        let cal = Calendar.book
        let last = cal.date(byAdding: .day, value: -1, to: i.end)!
        let year = cal.component(.year, from: .now)
        let startYear = cal.component(.year, from: i.start), lastYear = cal.component(.year, from: last)
        let dayMonth = Date.FormatStyle.dateTime.day().month(.abbreviated)
        guard startYear != year || lastYear != year else {
            return "\(i.start.formatted(dayMonth)) – \(last.formatted(dayMonth))"
        }
        let from = startYear == lastYear ? i.start.formatted(dayMonth) : i.start.formatted(dayMonth.year())
        return "\(from) – \(last.formatted(dayMonth.year()))"
    }

    /// "Against Nov 1 – Nov 24" while this period runs (the same number of
    /// days), else "Against November", "the last pay period", "2025".
    private func comparedName(_ sum: Finance.SpendingSummary) -> String {
        sum.comparedInterval == sum.previousInterval ? previousName(sum.previousInterval) : lastDayRange(sum.comparedInterval)
    }

    private func previousName(_ i: DateInterval) -> String {
        switch current {
        case .payPeriod: return String(localized: "the last pay period")
        default: return shortName(i)
        }
    }

    private func columnsLine(_ i: DateInterval) -> String {
        let name = shortName(i)
        switch split {
        case .categories: return String(localized: "\(name), one column a category. Names and shares are in the list below.")
        case .shops: return String(localized: "\(name), one column a shop. Names and shares are in the list below.")
        case .places: return String(localized: "\(name), one column a place. Names and shares are in the list below.")
        }
    }

    private func flowLine(_ i: DateInterval) -> String {
        String(localized: "\(shortName(i))’s income, followed to where it went. What you bought to sell or keep is not in it.")
    }
}

/// The rule over a line of shares: every line under the chart, all but the
/// first in a card of its own beside it.
private struct ShareRule: ViewModifier {
    let first: Bool
    @Environment(\.inTwoColumns) private var inTwoColumns
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) { if !(first && inTwoColumns) { Hairline() } }
    }
}

extension ChartShare {
    /// How many shares a ring names before the others become one slice.
    static let ringLimit = 8
    static let restColor = Organic.n400

    /// A ring's slices: the largest shares and all the others as one, so the
    /// slices add up to the total in the hole.
    static func ring(_ shares: [Finance.Share], by split: Finance.SpendingSplit) -> [ChartShare] {
        let f = Finance.folded(shares, showing: ringLimit)
        return f.top.map { ChartShare(id: $0.name, name: $0.shown(by: split), amount: $0.amount, color: Organic.chartColor($0.colorIndex), symbol: $0.symbol) }
            + (f.rest.map { [ChartShare(id: "", name: String(localized: "\(f.restCount) more"), amount: $0.amount, color: restColor)] } ?? [])
    }
}

extension Finance.Share {
    /// The name as a chart writes it: the engine's own words translated, a
    /// shop or a place as it is in the book.
    func shown(by split: Finance.SpendingSplit) -> String {
        switch split {
        case .categories: SpendingCategory.shown(name)
        case .shops: name == "Unnamed" ? String(localized: "Unnamed") : name
        case .places: name == "No place kept" ? String(localized: "No place kept") : name
        }
    }
}
