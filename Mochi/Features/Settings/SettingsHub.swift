import SwiftUI

/// Settings itself: every screen that is not a tab, grouped by what it is
/// for, then this book's configuration — rows only, each opening its page.
struct SettingsHub: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    /// On a wide screen Settings is a menu beside the page it opened, as in
    /// the iPad's own Settings (decision #41): a row picks the page instead
    /// of pushing it.
    var selection: Binding<SettingsPage>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Organic.Space.l) {
            // Selling first: these are what every profit figure is worked out
            // by. Accounts and cards themselves are the Money tab.
            ListHeading(title: "Selling")
            Card(padding: .list) {
                page(.channels, store.data.channels.isEmpty ? String(localized: "Mercari, Rakuma, a trade-in counter, and their fees")
                                    : store.data.channels.map(\.name).joined(separator: " · "), "storefront", 0)
                page(.selling, String(localized: "Order steps, postage, withdrawal fee, target profit"), "tag", 3)
            }
            ListHeading(title: "Accounts and people")
            Card(padding: .list) {
                page(.owners, String(localized: "Who a card or account belongs to"), "person.2", 4)
                link(.household, !CloudSync.isEnabled ? String(localized: "Not available yet") : store.household.partnerName.isEmpty ? String(localized: "Share the book with your partner") : metaLine(store.household.partnerName, store.household.partnerState.isEmpty ? String(localized: "not invited yet") : store.household.partnerStatus),
                     "house.and.flag", 3, enabled: CloudSync.isEnabled) { HouseholdView() }
            }
            ListHeading(title: "Capture and alerts")
            Card(padding: .list) {
                link(.capture, String(localized: "Apple Pay and card emails, without typing"), "bolt.badge.automatic", 2) { AutomaticCaptureView() }
                link(.rules, String(localized: "\(store.rules.count) rules"), "wand.and.stars", 4) { RulesView() }
                link(.categories, String(localized: "\(store.spendingCategories.count) names, each business or personal"), "square.grid.2x2", 1) { SpendingCategoriesView() }
                link(.notifications, String(localized: "Card payments, orders to ship, old stock"), "bell", 1) { NotificationsView() }
            }
            ListHeading(title: "Your data and the app")
            Card(padding: .list) {
                link(.yourData, String(localized: "Backups, export and import"), "lock.shield", 2) { YourDataView() }
                link(.assistant, ReceiptReader.modelAvailable ? String(localized: "On your device · Apple Intelligence") : String(localized: "Questions about your sales and money"),
                     "bubble.left.and.text.bubble.right", 0) { AssistantView() }
                page(.general, String(localized: "Language, currency and safety reserve"), "globe", 5)
                page(.data, store.isEmptyBook ? String(localized: "Load a sample book")
                           : store.importHistory.isEmpty ? String(localized: "Erase everything")
                           : String(localized: "Undo an import, or erase everything"), "externaldrive", 1)
            }
        }
    }

    /// A row of this book's configuration: its page is one of `SettingsConfigPage`'s, titled
    /// here because on a wide screen the menu beside it already names it.
    private func page(_ page: SettingsPage, _ sub: String, _ symbol: String, _ color: Int) -> some View {
        link(page, sub, symbol, color) {
            SettingsConfigPage(page: page)
                .navigationTitle(page.title)
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    @ViewBuilder
    private func link<D: View>(_ page: SettingsPage, _ sub: String, _ symbol: String, _ color: Int,
                               enabled: Bool = true,
                               @ViewBuilder destination: @escaping () -> D) -> some View {
        let label = HStack(spacing: Organic.Space.l) {
            // Greyed with its title, as a disabled `ToggleRow` is: a tile in
            // full colour read as a row that opens.
            LeadMark(glyph: .symbol(symbol), tint: Organic.chartColor(color).opacity(0.14), ink: Organic.chartColor(color), size: 32)
                .opacity(enabled ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).font(Organic.row).foregroundStyle(enabled ? Organic.text : Organic.n600)
                Text(verbatim: sub).font(Organic.caption).foregroundStyle(Organic.n600).lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                    .multilineTextAlignment(.leading)
            }
            Spacer()
            if selection == nil && enabled {
                Image(systemName: "chevron.right").font(Organic.glyph).foregroundStyle(Organic.n500)
            }
        }
        .padding(.vertical, Organic.Space.row)
        .contentShape(Rectangle())
        Group {
            // Shown and shut while it cannot work: Household with iCloud
            // sharing off opened a page whose every control did nothing
            // (decision #45).
            if !enabled {
                label.accessibilityElement(children: .combine)
            } else if let selection {
                Button { selection.wrappedValue = page } label: { label }
                    .openInDetail(selection.wrappedValue == page)
            } else {
                NavigationLink(destination: destination) { label }
            }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Hairline() }
    }
}

/// A page of Settings: the screens the hub opens, then this book's
/// configuration (`SettingsConfigPage`).
enum SettingsPage: Hashable {
    case capture, rules, categories, notifications, household, yourData, assistant
    case channels, selling, general, owners, data

    var title: LocalizedStringKey {
        switch self {
        case .capture: "Automatic capture"
        case .rules: "Rules"
        case .categories: "Spending categories"
        case .notifications: "Notifications"
        case .household: "Household"
        case .yourData: "Your data"
        case .assistant: "Ask Mochi"
        case .general: "General"
        case .channels: "Places you sell"
        case .selling: "Orders and costs"
        case .owners: "Owners"
        case .data: "Start over"
        }
    }
}

/// Spending categories: the names expenses are grouped by, and whether each is
/// a cost of selling. A category in use can be removed; its transactions then
/// wait for a new one.
struct SpendingCategoriesView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var deleting: SpendingCategory?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                HelpText("Business spends come off your net profit; personal ones never do. A mark on the spend itself wins over its category.")
                Card {
                    HStack { FormField("New category", text: $name); AddPill { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { store.addSpendingCategory(SpendingCategory(name: n, colorIndex: store.spendingCategories.count % 7)) }; name = "" }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
                }
                Card(padding: .list) {
                    ForEach(Array(store.spendingCategories.enumerated()), id: \.element.id) { i, c in
                        HStack {
                            ListRow(title: SpendingCategory.shown(c.name), mark: LeadMark(glyph: .symbol(c.symbol), tint: Organic.chartColor(c.colorIndex).opacity(0.16), ink: Organic.chartColor(c.colorIndex)))
                            DropdownPill(value: Text(Self.mark(c.business)), compact: true) {
                                ForEach([true, false, nil] as [Bool?], id: \.self) { choice in
                                    Button { store.setBusiness(c, choice) } label: {
                                        if choice == c.business { Label(Self.mark(choice), systemImage: "checkmark") } else { Text(Self.mark(choice)) }
                                    }
                                }
                            }
                            .accessibilityLabel(Text("\(SpendingCategory.shown(c.name)), business or personal"))
                            .accessibilityValue(Text(Self.mark(c.business)))
                            RemoveButton(label: String(localized: "Remove \(SpendingCategory.shown(c.name))")) { deleting = c }
                        }
                        .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    }
                }
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .pageTitle("Spending categories")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete \(SpendingCategory.shown(deleting?.name ?? ""))?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete", role: .destructive) {
                if let deleting { store.deleteSpendingCategory(deleting) }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            let n = deleting.map { store.transactionsUsing(spendingCategory: $0.name) } ?? 0
            let r = deleting.map { store.rulesUsing(spendingCategory: $0.name) } ?? 0
            Text(n > 0 ? "\(n) transactions lose this category; Expenses counts them as Other until they get a new one."
                       : "No transaction uses it.")
            + (r > 0 ? Text(verbatim: " ") + Text("\(r) rule(s) stop filling it in.") : Text(verbatim: ""))
        }
    }

    /// nil is a category that can be either (a train fare): the spend asks.
    private static func mark(_ business: Bool?) -> LocalizedStringKey {
        switch business {
        case true?: "Business"
        case false?: "Personal"
        case nil: "Ask each time"
        }
    }
}
