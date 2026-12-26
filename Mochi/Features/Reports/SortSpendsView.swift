import SwiftUI

/// The strip Reports shows while some spends are on neither side: how many,
/// how much, and the way to sort them.
struct UnsaidBanner: View {
    let unsaid: Finance.Unsaid
    let open: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        if unsaid.count > 0 {
            Button(action: open) {
                Banner(text: "^[\(unsaid.count) spend](inflect: true), \(store.format(unsaid.amount)), not marked business or personal",
                       action: "Sort them", symbol: "questionmark.circle", tone: .warn)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Every unmarked spend of a period, each marked Business or Personal with
/// one tap. A marked row stays where it is with its side lit: a list that
/// closed up after each tap would put the next spend under the same finger,
/// and a slip could not be put right.
struct SortSpendsView: View {
    let interval: DateInterval
    @Environment(Store.self) private var store
    /// The spends there were to sort when the page opened.
    @State private var asked: Set<String>?

    var body: some View {
        let left = store.unsaid(in: interval)
        let rows = store.transactions.filter { asked?.contains($0.id) ?? false }.sorted { $0.date > $1.date }
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                Card {
                    if left.count > 0 {
                        Text("^[\(left.count) spend](inflect: true) to sort · \(store.format(left.amount))").font(Organic.title)
                    } else {
                        Verdict(text: "All sorted", positive: true)
                    }
                    HelpText("Business counts against your net profit, personal never does. The next spend at the same shop is marked the same way.")
                }
                if !rows.isEmpty {
                    Card(padding: .list) {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { t in
                                row(t).overlay(alignment: .top) { if t.id != rows.first?.id { Hairline() } }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Organic.Space.gutter).padding(.bottom, Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .navigationTitle("Sort spends")
        .navigationBarTitleDisplayMode(.inline)
        .pageHeader(Text("Sort spends"))
        .onAppear { if asked == nil { asked = Set(store.unsaidSpends(in: interval).map(\.id)) } }
    }

    private func row(_ t: Transaction) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ListRow(title: title(t),
                    sub: metaLine(t.date.formatted(.dateTime.day().month(.abbreviated)), SpendingCategory.shown(t.category), t.account),
                    value: store.signed(t.spendingAmount),
                    valueColor: t.kind == .refund ? Organic.s700 : Organic.text)
            HStack(spacing: Organic.Space.m) {
                side("Business", true, t)
                side("Personal", false, t)
            }
            .padding(.bottom, Organic.Space.l)
        }
        // The two buttons say nothing about which spend they are for.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title(t)))
    }

    /// Tapped again, the lit side is taken back and the spend is unmarked.
    private func side(_ label: LocalizedStringKey, _ business: Bool, _ t: Transaction) -> some View {
        let on = store.isBusiness(t) == business
        return Button { store.setBusiness(t, on ? nil : business) } label: { Chip(label: Text(label), selected: on) }
            .buttonStyle(.plain)
    }

    private func title(_ t: Transaction) -> String {
        if !t.merchant.isEmpty { return t.merchant }
        return t.note.isEmpty ? String(localized: "Spend") : t.note
    }
}
