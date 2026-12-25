import SwiftUI

/// Settings, the gear on Home: rows only, on a phone as on an iPad (decision
/// D4 of .planboard/mochi-ux). Every row opens a page, in the order it matters
/// to someone who sells: the places and costs every profit figure is computed
/// by, then who the accounts belong to, what is captured and alerted, and the
/// rarely-touched. Backups, export and import are one page, Your data: a card
/// of them here as well gave two ways to one thing. An item's categories are
/// in Stock; accounts and cards are in Money — each managed where its effect
/// is visible.
struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The page open beside the menu on a wide screen.
    @State private var page: SettingsPage = .channels
    /// The screen's measured width: whether the menu splits (`ListDetail.splits`).
    @State private var width: CGFloat?

    var body: some View {
            Group {
                if ListDetail<EmptyView, EmptyView>.splits(sizeClass, width: width) {
                    ListDetail {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                if let problem = store.saveError { saveErrorCard(problem) }
                                SettingsHub(selection: $page)
                            }
                            .padding(16)
                        }
                    } detail: {
                        pageView(page)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if let problem = store.saveError { saveErrorCard(problem) }
                            SettingsHub()
                        }
                        .padding(16)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background(Organic.bg)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .pageHeader(Text("Settings"))
    }

    /// One page of a wide screen's Settings, named on a row above it: the
    /// bar keeps "Settings" over both columns (`pageTitle`).
    private func pageView(_ page: SettingsPage) -> some View {
        pageBody(page)
            .safeAreaInset(edge: .top, spacing: 0) { PaneTitle(title: page.title) }
    }

    @ViewBuilder private func pageBody(_ page: SettingsPage) -> some View {
        switch page {
        case .capture: AutomaticCaptureView()
        case .rules: RulesView()
        case .categories: SpendingCategoriesView()
        case .notifications: NotificationsView()
        case .household: HouseholdView()
        case .yourData: YourDataView()
        case .assistant: AssistantView()
        default: SettingsConfigPage(page: page).id(page)
        }
    }

    private func saveErrorCard(_ problem: String) -> some View { NotSavingCard(problem: problem) }
}

/// A failed write is the one thing in this app worth interrupting for: the
/// numbers on screen would no longer be the numbers on disk. Settings shows
/// it at its head; Home shows it in place of Start here after a book could
/// not be read, so nobody types into a book that is never written.
struct NotSavingCard<Footer: View>: View {
    let problem: String
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        Card(fill: Organic.a100) {
            Text("Not saving").font(Organic.title).foregroundStyle(Organic.a900)
            Text(verbatim: problem).font(Organic.caption).foregroundStyle(Organic.a900).padding(.top, 2)
            footer()
        }
    }
}

extension NotSavingCard where Footer == EmptyView {
    init(problem: String) { self.init(problem: problem) { EmptyView() } }
}

/// One page of this book's configuration — a push on a phone (the hub gives
/// it its title), the right column on a wide screen.
struct SettingsConfigPage: View {
    let page: SettingsPage
    @Environment(Store.self) private var store
    @State private var chName = ""
    @State private var chRate = ""
    @State private var chFixed = 0
    @State private var chIsPoints = false
    @State private var confirmingReset = false
    @State private var confirmingSample = false
    @State private var addOwner = false
    @State private var addChannel = false
    @State private var oName = ""
    /// One sheet slot. Two `.sheet` modifiers on the same view do not coexist —
    /// the later one wins and the other silently never presents.
    @State private var sheet: SettingsSheet?

    enum SettingsSheet: Identifiable {
        case channel(SalesChannel), owner(Owner), importHistory
        var id: String {
            switch self {
            case .channel(let c): return "c\(c.id)"
            case .owner(let o): return "o\(o.id)"
            case .importHistory: return "importHistory"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch page {
                case .general: generalCard; reserveCard
                case .channels: channelsCard
                case .selling: ordersCard; postageCard; withdrawalCard; targetCard
                case .owners: ownersCard
                default: dataCard
                }
            }
            .padding(16)
            .readableWidth()
        }
        .background(Organic.bg)
        .sheet(item: $sheet) { which in
            switch which {
            case .channel(let c): ChannelEditorView(channel: c)
            case .owner(let o): OwnerEditorView(owner: o)
            case .importHistory: ImportHistoryView()
            }
        }
        .alert("Erase everything?", isPresented: $confirmingReset) {
            Button("Erase", role: .destructive) { store.resetEverything() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The whole book goes: transactions, accounts, cards, stock, sales, plans and history, and Settings go back to their defaults. A timed copy is kept first under Your data › Earlier copies, so this can be undone.")
        }
        .alert("Load the sample book?", isPresented: $confirmingSample) {
            Button("Load") { store.loadDemoData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It takes the place of this book, with its accounts, places you sell and settings. The book as it is now is kept first as a timed copy under Your data › Earlier copies.")
        }
    }

    /// Language and currency: set on the first day and rarely again, but they
    /// shape every screen, so they lead this book's rows.
    private var generalCard: some View {
        Card {
            DropdownRow(label: "Language", value: Text(String(localized: store.language.name))) {
                ForEach(AppLanguage.allCases) { l in
                    Button {
                        store.setLanguage(l)
                    } label: {
                        let name = String(localized: l.name)
                        if l == store.language { Label(name, systemImage: "checkmark") } else { Text(name) }
                    }
                }
            }
            if store.languageNeedsRestart {
                HelpText("Takes effect the next time the app is opened.", tone: .warning)
                    .padding(.bottom, 6)
            }
            DropdownRow(label: "Currency", value: Text(verbatim: "\(store.currency.code) · \(store.currency.symbol)")) {
                ForEach(Currency.allCases) { c in
                    // Title and subtitle, not one long line: a menu is narrow and
                    // "VND · ₫ · Vietnamese đồng" wrapped mid-word.
                    Button {
                        store.setCurrency(c)
                    } label: {
                        Text("\(c.code) · \(c.symbol)")
                        Text(String(localized: c.name))
                        if c == store.currency { Image(systemName: "checkmark") }
                    }
                }
            }
            HelpText("Every figure in the book is shown in \(String(localized: store.currency.name)).")
        }
    }

    /// Who a card or wallet belongs to. Set once, read never — which is why it
    /// has no section on Money.
    private var ownersCard: some View {
        Group {
            // The page is already called Owners; the header is here for its
            // +, which every list keeps at its head.
            SectionHeader(subtitle: "Who a card or account belongs to", isOpen: addOwner) { addOwner.toggle() }
            if addOwner {
                Card {
                    let taken = store.isOwnerNameTaken(oName)
                    HStack(spacing: 8) {
                        FormField("Name", text: $oName)
                        AddPill {
                            guard store.addOwner(Owner(name: oName)) else { return }
                            oName = ""; addOwner = false
                        }
                        .disabled(oName.trimmingCharacters(in: .whitespaces).isEmpty || taken)
                    }
                    if taken {
                        HelpText("There is already an owner called \(oName.trimmingCharacters(in: .whitespaces)).", tone: .warning)
                            .padding(.top, 6)
                    }
                }
            }
            Card(padding: .list) {
            ForEach(store.data.owners) { o in
                RowButton(first: o.id == store.data.owners.first?.id, action: { sheet = .owner(o) }) {
                    HStack {
                        Text(o.name).font(Organic.row)
                        Spacer()
                        Text(ownerMeta(o)).font(Organic.meta).foregroundStyle(Organic.n600)
                    }
                }
            }
            }
        }
    }

    private func ownerMeta(_ o: Owner) -> LocalizedStringKey {
        let cards = store.data.cards.filter { $0.ownerID == o.id }.count
        let accounts = store.data.wallets.filter { $0.ownerID == o.id }.count
        // One key, both counts. English needs the two plurals; the catalogue
        // carries them, and a language without plurals writes one form.
        return "\(cards) cards · \(accounts) accounts"
    }

    /// Demo data and the way back out of it.
    private var dataCard: some View {
        Card {
            // The page is titled Data already; the card opens on what it holds.
            HelpText(store.isEmptyBook
                         ? "Nothing entered yet. Load a sample book to see how the screens read with real numbers in them."
                         : "Items: \(store.data.items.count) · Accounts: \(store.data.wallets.count) · Cards: \(store.data.cards.count)")
                .padding(.bottom, 8)
            if store.isEmptyBook {
                PrimaryButton(title: "Load a sample book") { confirmingSample = true }
            }
            // A book that could not be read opens empty, and Erase is one of
            // the two ways out the warning names: it stays offered then.
            if !store.isEmptyBook || store.loadFailed {
                DeleteButton(title: "Erase everything") { confirmingReset = true }
            }
            // Between "one item" and "the whole book" sits the import: dozens of
            // rows written at once, and the only thing worth undoing in bulk.
            if !store.importHistory.isEmpty {
                Button { sheet = .importHistory } label: {
                    HStack {
                        Text("Import history").font(Organic.rowValue)
                        Spacer()
                        Text("\(store.importHistory.count)")
                            .font(Organic.caption).foregroundStyle(Organic.n600)
                        Image(systemName: "chevron.right")
                            .font(Organic.captionStrong).foregroundStyle(Organic.n500)
                    }
                    .padding(.vertical, 11)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Whether a sale is a record or an order to see through. Says what each
    /// means, because it decides when the money counts.
    private var ordersCard: some View {
        Group {
            Card(padding: .list) {
                ToggleRow(title: Text("Follow each order"),
                          detail: Text("To ship → Shipped → Waiting for money → Done"),
                          isOn: Binding(get: { store.tracksOrders }, set: { store.setTracksOrders($0) }))
            }
            HelpText(store.tracksOrders
                     ? "A new sale starts at To ship. Its money reaches your account on the day the marketplace pays; its profit counts on the day it sold."
                     : "A sale is done when you record it, and its money lands in your account on that day.")
                .padding(.horizontal, 4)
            if !store.tracksOrders, store.ordersInProgress > 0 {
                HelpText("Orders already on their way (\(store.ordersInProgress)) keep their steps until they are done.")
                    .padding(.horizontal, 4)
            }
        }
    }

    /// What postage usually costs. Items can say otherwise one by one.
    private var postageCard: some View {
        Card {
            CardHeader(title: "Postage",
                       subtitle: "Filled in on each sale, where you can change it.")
                .padding(.bottom, 8)
            amountRow("Usual postage", Binding(get: { store.data.defaultShippingFee }, set: { store.setDefaultPostage($0) }))
            HStack(spacing: 5) {
                ForEach([0, 210, 850, 1000], id: \.self) { amount in
                    Button { store.setDefaultPostage(amount) } label: {
                        Chip(label: amount == 0 ? Text("Free") : Text(verbatim: store.format(amount)),
                             selected: store.data.defaultShippingFee == amount)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
        }
    }

    /// The fee sits on each marketplace balance: Mercari and Amazon do not
    /// charge the same, and one figure for all would be wrong for one of them.
    private var withdrawalCard: some View {
        Card {
            CardHeader(title: "Withdrawal fee",
                       subtitle: "What a marketplace takes each time you move its balance to your bank. Buy advice and the cards’ forecast count it.")
                .padding(.bottom, 8)
            if store.marketplaces.isEmpty {
                HelpText("No marketplace balance yet. Add one in Money › Accounts and say which bank it pays out to.")
            }
            VStack(spacing: Organic.Space.m) {
                ForEach(store.marketplaces) { w in
                    amountRow(verbatim: w.name, Binding(get: { w.payoutFee ?? 0 }, set: { store.setWithdrawalFee(w, $0) }))
                }
            }
        }
    }

    private var targetCard: some View {
        Card {
            CardHeader(title: "Target profit",
                       subtitle: "Buy advice works back from this to the most to pay. Points count towards it.")
                .padding(.bottom, 8)
            amountRow("On each item", Binding(get: { store.targetProfit }, set: { store.setTargetProfit($0) }))
        }
    }

    private func amountRow(_ label: LocalizedStringKey, _ value: Binding<Int>) -> some View {
        amountRow(Text(label), value)
    }
    private func amountRow(verbatim name: String, _ value: Binding<Int>) -> some View {
        amountRow(Text(verbatim: name), value)
    }
    private func amountRow(_ label: Text, _ value: Binding<Int>) -> some View {
        HStack {
            label.font(Organic.value)
            Spacer()
            MoneyField("0", value: value, alignment: .trailing).frame(width: 140)
        }
    }

    /// The floor the household's shortfall is measured from (decision #45):
    /// Home's verdict, the widget and the "Short by" alert warn once the
    /// payments would take the household below it.
    private var reserveCard: some View {
        Card {
            amountRow("Safety reserve", Binding(get: { store.data.safetyBuffer }, set: { store.setSafetyBuffer($0) }))
            HelpText("Mochi warns you when the payments coming would leave less than this.")
                .padding(.top, 8)
        }
    }

    /// A place you sell pays money, less its fee, or points, with a bonus.
    private var channelsCard: some View {
        Group {
            SectionHeader(subtitle: "Each sale takes the fee from here. Tap a place to change it.",
                          isOpen: addChannel) { addChannel.toggle() }
            if addChannel { Card { addChannelForm } }
            Card(padding: .list) {
            if store.data.channels.isEmpty && !addChannel {
                // A fresh book has none. Say what one is and what it does
                // before asking for it — the + alone reads as "add a thing".
                Text("""
                     Add Mercari, Rakuma, eBay or a shop’s trade-in counter. Its fee comes off each sale: Mercari keeps 10%, so a ¥10,000 sale leaves ¥9,000 before postage. A shop that pays in points is a place too.
                     """)
                    .font(Organic.value).foregroundStyle(Organic.n700)
                    .padding(.vertical, 6)
            }
            ForEach(store.data.channels) { ch in
                RowButton(first: ch.id == store.data.channels.first?.id, action: { sheet = .channel(ch) }) {
                    HStack {
                        Text(verbatim: ch.name).font(Organic.row)
                        if ch.isPoints { Badge("Points", tone: .accent) }
                        Spacer()
                        Text(verbatim: feeLine(ch)).font(Organic.valueStrong)
                    }
                }
            }
            }
        }
    }

    /// "13% + ¥50": the rate, and the flat fee when there is one.
    private func feeLine(_ ch: SalesChannel) -> String {
        let rate = "\(ch.rate.formatted())%"
        guard let fixed = ch.fixedFee, fixed > 0 else { return rate }
        return rate + " + " + store.format(fixed)
    }

    /// Name, fee, cash/point. Nothing about where money goes: that is picked
    /// per sale. The link to sold prices is on the place's own sheet.
    private var addChannelForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            FormField("Place (Mercari, Rakuma…)", text: $chName)
            HStack(spacing: 8) {
                FormField(chIsPoints ? "Bonus %" : "Fee %", text: $chRate, decimal: true)
                if !chIsPoints { MoneyField("Fixed fee", value: $chFixed) }
            }
            ChipPicker(options: ["cash", "points"], selection: chIsPoints ? "points" : "cash",
                       display: { $0 == "points" ? Text("Pays in points") : Text("Pays in money") }) { chIsPoints = $0 == "points" }
            let taken = store.isChannelNameTaken(chName)
            if taken {
                HelpText("There is already a place called \(chName.trimmingCharacters(in: .whitespaces)).", tone: .warning)
            }
            HStack {
                let rate = Finance.parseRate(chRate) ?? 0
                let valid = Finance.isValidChannelRate(rate, isPoints: chIsPoints)
                let new = SalesChannel(name: chName, rate: rate, isPoints: chIsPoints,
                                       fixedFee: chIsPoints || chFixed == 0 ? nil : chFixed)
                ChannelFeeLine(channel: new)
                Spacer()
                AddPill {
                    guard valid, store.addChannel(new) else { return }
                    chName = ""; chRate = ""; chFixed = 0; chIsPoints = false; addChannel = false
                }
                .disabled(chName.trimmingCharacters(in: .whitespaces).isEmpty || taken || !valid)
            }
        }
        .padding(.bottom, 6)
    }
}
