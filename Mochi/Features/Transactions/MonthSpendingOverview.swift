import SwiftUI

/// The right column of Transactions before a row is picked: the month on
/// screen in brief — where it went by category, against the month before,
/// and the shops it went to — in place of a line asking for a pick, which
/// left half the screen empty every time it opened. A way into Reports ›
/// Expenses, not a second home for its figures: the card opens it at this
/// month, and picking a row replaces it. Every figure is
/// `Finance.spendingSummary`'s.
struct MonthSpendingOverview: View {
    @Environment(Store.self) private var store
    /// Any day of the month on screen.
    let month: Date
    let openSpending: () -> Void
    /// Spending opens on the month this shows, whatever period it was left on.
    @AppStorage("spending.period") private var period: Finance.SpendingPeriod = .month
    /// And on all of it, which is what this card adds up.
    @AppStorage("spending.scope") private var scope: Finance.SpendingScope = .all

    var body: some View {
        let sum = store.spendingSummary(.month, containing: month, by: .categories)
        let shops = store.spendingSummary(.month, containing: month, by: .shops)
        let day = Calendar.book.dateComponents([.year, .month], from: month)
        let business = store.businessResult(for: .month(year: day.year!, month: day.month!))
        return ScrollView {
            Button {
                period = .month
                scope = .all
                openSpending()
            } label: {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Spending in \(sum.interval.start.monthInSentence())").font(Organic.title)
                            Spacer()
                            Text("Open ›").font(Organic.value).foregroundStyle(Organic.accent)
                        }
                        if sum.shares.isEmpty {
                            EmptyNote("Nothing spent in this period yet.")
                        } else {
                            ShareRing(shares: ChartShare.ring(sum.shares, by: .categories), total: store.format(sum.spent))
                            if let change = sum.change {
                                LineRow(label: "Against \(comparedName(sum))", value: store.signed(change),
                                        // Spending less is the good way, as on Spending.
                                        tone: change <= 0 ? .positive : .negative)
                            }
                            if business.expenses != 0 {
                                LineRow(label: "Business expenses", value: store.format(business.expenses))
                            }
                            if business.unsaidCount > 0 {
                                LineRow(label: "Not marked business or personal", value: store.format(business.unsaidAmount))
                            }
                            lines(sum.shares.prefix(5), by: .categories, largest: sum.largest?.amount)
                            if !shops.shares.isEmpty {
                                ListHeading(title: "Shops").padding(.top, 4)
                                lines(shops.shares.prefix(3), by: .shops, largest: shops.largest?.amount)
                            }
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            // Level with the list's heading across: with no bar above, the
            // card met the top edge.
            .padding(.horizontal, Organic.Space.gutter).padding(.top, Organic.Space.s)
            .padding(.bottom, Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
    }

    private func lines(_ shares: ArraySlice<Finance.Share>, by split: Finance.SpendingSplit, largest: Int?) -> some View {
        VStack(spacing: 0) {
            ForEach(shares) { s in
                ShareLine(name: s.shown(by: split), amount: store.format(s.amount), percent: s.percent,
                          color: Organic.chartColor(s.colorIndex),
                          fraction: Double(s.amount) / Double(max(largest ?? 1, 1)))
                    .overlay(alignment: .top) { Hairline() }
            }
        }
    }

    /// "November" against a month gone by; while this one runs, the same
    /// days of the last one ("Nov 1 – Nov 24"), as Spending says it.
    private func comparedName(_ sum: Finance.SpendingSummary) -> String {
        guard sum.comparedInterval != sum.previousInterval else {
            return sum.previousInterval.start.monthInSentence()
        }
        let i = sum.comparedInterval
        let last = Calendar.book.date(byAdding: .day, value: -1, to: i.end)!
        let dayMonth = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return "\(i.start.formatted(dayMonth)) – \(last.formatted(dayMonth))"
    }
}
