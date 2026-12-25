import SwiftUI

/// Transactions: every account in one list, a month at a time, grouped by
/// day with the day's total. Money's second part: it sits in Money's
/// `NavigationStack`, under the switch between the parts (`header`).
struct TransactionsView<Header: View>: View {
    @ViewBuilder let header: Header
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var month = Date.now
    @State private var filter: Finance.TransactionFilter = .all
    @State private var search = ""
    @State private var searching = false
    /// The row open: beside the list where it splits, a sheet on a phone, a
    /// page over the list on a wide screen too narrow to split (a foldable's inner
    /// screen upright). One selection for all three, so folding, unfolding or
    /// turning the screen keeps the transaction that was open.
    @State private var open: Transaction?
    /// The form beside the list holds a change; picking another row asks first.
    @State private var paneDirty = false
    /// The row picked while the pane was dirty, held while "Discard changes?" is up.
    @State private var pending: Transaction?
    @State private var importing = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The size class as it is now, for a binding's setter that runs after a
    /// fold or unfold and would otherwise read the one it was made under.
    @State private var regular = false
    /// The screen's measured width: whether the list splits (`ListDetail.splits`).
    @State private var width: CGFloat?
    private var split: Bool { ListDetail<EmptyView, EmptyView>.splits(sizeClass, width: width) }

    private var interval: DateInterval { Calendar.book.dateInterval(of: .month, for: month)! }

    var body: some View {
        Group {
            if split {
                // Wide screens: the list and the row it opened, side by
                // side, so checking ten rows is ten taps and no sheet
                // (decision #41).
                ListDetail {
                    ScrollView {
                        VStack(spacing: 0) {
                            ListDetailHeading("Money") { scanButton; searchButton; statementButton }
                            content
                        }
                    }
                    // The search filters the list alone, so its dock sits
                    // under the list: across both columns it covered the
                    // open transaction's buttons.
                    .safeAreaInset(edge: .bottom) { searchDock }
                } detail: {
                    if let t = open, let live = store.data.transactions?.first(where: { $0.id == t.id }) {
                        TransactionEditor(existing: live).id(live.id)
                            .environment(\.closePane, { open = nil })
                    } else {
                        // The month in brief until a row is picked; it
                        // opens Reports › Expenses, which has it in full.
                        MonthSpendingOverview(month: month) { router.openReports(part: .expenses, containing: month) }
                    }
                }
                .onPreferenceChange(PaneDirtyKey.self) { paneDirty = $0 }
                .confirmationDialog("Discard changes?",
                                    isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                                    titleVisibility: .visible) {
                    Button("Discard", role: .destructive) {
                        paneDirty = false
                        if let next = pending { open = next }
                        pending = nil
                    }
                    Button("Keep editing", role: .cancel) { pending = nil }
                }
            } else {
                let page = openAsPage
                ScrollView {
                    VStack(spacing: 0) {
                        if sizeClass == .regular {
                            ListDetailHeading("Money") { scanButton; searchButton; statementButton }
                        }
                        content
                    }
                }
                .accessibilityHidden(page != nil)
                // Too narrow to split at regular width: the row is a page of
                // its own over the list, the pane's form with its Close row.
                // Drawn here and not pushed: unfolding turned it into a
                // column in the middle of the push or its pop, which then
                // stopped half way across both.
                .overlay {
                    if let page {
                        TransactionEditor(existing: page).id(page.id)
                            .environment(\.closePane, { open = nil })
                            .background(Organic.bg)
                    }
                }
            }
        }
        .toolbar {
            // Scanning first: it is how most rows get here. Typing one starts
            // from the ⊕. The magnifier is filled while a query is in force.
            // At regular width the heading in the page carries them instead.
            if sizeClass != .regular {
                OwnChromeItem { scanButton }
                OwnChromeItem { searchButton }
                OwnChromeItem { statementButton }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !split, openAsPage == nil { searchDock }
        }
        .addButton(addPlace)
        // A phone opens the row as a sheet. A get that turns nil because
        // the screen now splits is not a dismissal: `open` moves beside
        // the list instead of closing.
        .sheet(item: Binding(get: { sizeClass == .regular ? nil : open },
                             set: { if $0 == nil { closeIfStill() } })) { t in
            TransactionEditor(existing: t)
        }
        .sheet(isPresented: $importing) { ImportStatementView().formSheet(wide: sizeClass == .regular) }
        // A route set before the tab was first drawn is taken on appear;
        // one set while it is on screen, on change. Either way only once.
        .onAppear(perform: takeRoute)
        .onChange(of: router.transactionsRoute) { _, _ in takeRoute() }
        // The pane's edit is not carried when the row moves out of it.
        .onChange(of: split) { _, now in if !now { paneDirty = false } }
        .onChange(of: sizeClass, initial: true) { _, now in regular = now == .regular }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// The row open as a page of its own: regular width, too narrow to split.
    private var openAsPage: Transaction? {
        guard sizeClass == .regular, !split, let open else { return nil }
        return store.data.transactions?.first { $0.id == open.id }
    }

    /// Off a transaction that is open: it is a page, with its own buttons.
    private var addPlace: AddButtonPlace {
        if openAsPage != nil { return .hidden }
        return split && open != nil ? .list(ListDetail<EmptyView, EmptyView>.listWidth(for: width ?? 0)) : .screen
    }

    /// The sheet going away clears `open` only when the user closed it.
    /// Unfolding takes it away too, and the binding that hears it was made
    /// under the old size class: clearing then closed the transaction the
    /// column or the page was about to show (A1). The check waits a turn and
    /// reads the size class as it is now.
    private func closeIfStill() {
        DispatchQueue.main.async { if !regular { open = nil } }
    }

    private var scanButton: some View {
        IconButton(symbol: "text.viewfinder", label: "Scan a receipt") { router.capture = .scan }
    }

    private var searchButton: some View {
        IconButton(symbol: "magnifyingglass", label: "Search", filled: !search.isEmpty) {
            searching.toggle(); if !searching { search = "" }
        }
    }

    private var statementButton: some View {
        IconButton(symbol: "doc", label: "Import a statement") { importing = true }
    }

    @ViewBuilder private var searchDock: some View {
        if searching {
            SearchDock("Shop, note or amount", text: $search) { searching = false; search = "" }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Organic.Space.l) {
            header
            // Rows from every month under a month to step through would
            // say they are from it.
            if !everyMonth {
                HStack {
                    MonthStepper(month: $month)
                    Spacer()
                }
            }
            list
        }
        .padding(.horizontal, Organic.Space.gutter).padding(.bottom, Organic.Space.gutter)
    }

    /// A phone opens the row as a sheet, a narrow wide screen as a page; a
    /// split one beside the list, after asking when that would throw away an
    /// edit in the pane.
    private func pick(_ t: Transaction) {
        guard split else { open = t; return }
        if paneDirty, open != nil, open?.id != t.id { pending = t } else { open = t }
    }

    private func takeRoute() {
        guard let route = router.transactionsRoute else { return }
        filter = route.filter
        search = ""
        // Beside the list an open row hides nothing; as a page it covers it.
        if !split { open = nil }
        router.transactionsRoute = nil
    }

    // MARK: - List

    /// A search covers every month, and so do the two filters that are work
    /// to clear: their counts are of the whole book, and a row left over
    /// from last month would be counted and never shown.
    private var everyMonth: Bool { !search.isEmpty || filter == .review || filter == .unsaid }

    /// Splitting left the app, so its filter is offered only to a book that
    /// has a bill split before.
    private var filters: [Finance.TransactionFilter] {
        Finance.TransactionFilter.allCases.filter { f in f != .split || store.transactions.contains { $0.myShare != nil } }
    }

    private var list: some View {
        let rows = store.transactions(in: everyMonth ? nil : interval, filter: filter, search: search)
        let flow = store.flow(in: interval)
        let queue = store.reviewQueue
        return VStack(alignment: .leading, spacing: Organic.Space.l) {
            // The month's in and out under All; under a filter or a search it
            // counted the whole month above three rows, so it says the rows.
            Group {
                if filter == .all && search.isEmpty {
                    Text("\(flow.count) transactions · in \(store.format(flow.income)) · out \(store.format(flow.out))")
                } else if !everyMonth {
                    Text("\(rows.count) shown")
                } else {
                    Text("\(rows.count) shown · all months")
                }
            }
                .font(Organic.caption).foregroundStyle(Organic.n600)
                .padding(.top, -6)
            FilterChips(options: filters, selection: $filter) { f in filterLabel(f) }
            if queue.count > 0 && filter != .review {
                Button { filter = .review } label: {
                    Banner(text: reviewLine(queue), action: "Review", symbol: "wave.3.right", tone: .warn)
                }
                .buttonStyle(.plain)
            }
            if rows.isEmpty {
                Card { EmptyNote(emptyNote) }
            }
            ForEach(store.days(rows)) { day in
                VStack(alignment: .leading, spacing: 6) {
                    ListHeading(title: "\(dayTitle(day.day))",
                                trailing: store.signed(day.total))
                    Card(padding: .list) {
                        ForEach(Array(day.rows.enumerated()), id: \.element.id) { i, t in
                            // The form beside the list holds its own copy: a mark
                            // made on the row would be undone by its Save.
                            let inPane = open?.id == t.id && split
                            VStack(spacing: 0) {
                                Button { pick(t) } label: { TransactionRow(t: t) }
                                    .buttonStyle(.plain)
                                    .contextMenu { if !inPane { markMenu(t) } }
                                if !inPane, filter == .review || filter == .unsaid, canMark(t), store.isBusiness(t) == nil {
                                    askMark(t)
                                }
                            }
                                .openInDetail(inPane)
                                // To review: swipe right to take the guess
                                // ("Transport?") as it is, without opening it.
                                .swipeAction("Looks right", symbol: "checkmark",
                                             enabled: filter == .review && store.canSettleAsIs(t)) {
                                    withAnimation { store.settleAsIs(t) }
                                }
                                .overlay(alignment: .top) { if i > 0 { Hairline() } }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Business or personal

    /// Income, moves and stock bought are never a cost of selling or not.
    private func canMark(_ t: Transaction) -> Bool { t.kind == .spend || t.kind == .refund }

    /// Asked right under a row nobody has marked, so a list of them is
    /// cleared a tap each without opening any.
    private func askMark(_ t: Transaction) -> some View {
        HStack(spacing: Organic.Space.m) {
            Text("Business or personal?").font(Organic.caption).foregroundStyle(Organic.n600)
            Spacer(minLength: Organic.Space.m)
            MiniButton(title: "Business") { withAnimation { store.setBusiness(t, true) } }
            MiniButton(title: "Personal") { withAnimation { store.setBusiness(t, false) } }
        }
        .padding(.bottom, Organic.Space.row)
    }

    /// The same choice on any spend, a long press away.
    @ViewBuilder private func markMenu(_ t: Transaction) -> some View {
        if canMark(t) {
            let now = store.isBusiness(t)
            Button { store.setBusiness(t, true) } label: {
                if now == true { Label("Business", systemImage: "checkmark") } else { Text("Business") }
            }
            Button { store.setBusiness(t, false) } label: {
                if now == false { Label("Personal", systemImage: "checkmark") } else { Text("Personal") }
            }
            if t.business != nil {
                Button("Clear the mark") { store.setBusiness(t, nil) }
            }
        }
    }

    /// A day from another year, which only a list of every month reaches,
    /// says its year.
    private func dayTitle(_ d: Date) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        let thisYear = Calendar.book.isDate(d, equalTo: .now, toGranularity: .year)
        return d.formatted(thisYear ? style : style.year())
    }

    /// Where they came from, when it is one source. What is missing can be
    /// the category, the amount or the account (decision #42), so the line
    /// does not name one.
    private func reviewLine(_ q: Finance.ReviewQueue) -> LocalizedStringKey {
        switch q.source {
        case .applePay: "\(q.count) came in from Apple Pay. Check them and they’re done."
        case .email: "\(q.count) came in from card emails. Check them and they’re done."
        case .statement: "\(q.count) came in from a statement. Check them and they’re done."
        default: "\(q.count) to review. Check them and they’re done."
        }
    }

    /// A chip that has work in it carries the count, in the accent, so it
    /// reads as a to-do and not as part of the name.
    private func counted(_ name: LocalizedStringKey, _ n: Int) -> Text {
        n > 0 ? Text(name) + Text(verbatim: " \(n)").bold().foregroundStyle(Organic.accent) : Text(name)
    }

    /// Under a chip, the empty list is that chip's, not the month's: the month
    /// may be full while To review is clear.
    private var emptyNote: LocalizedStringKey {
        let name = filterName(filter)
        if search.isEmpty, filter == .review { return "Nothing to review." }
        if search.isEmpty, filter == .unsaid { return "Every spend is marked business or personal." }
        switch (filter == .all, search.isEmpty) {
        case (true, true): return "Nothing here this month. Scan a receipt, type a spend or import a statement."
        case (true, false): return "Nothing matches that."
        case (false, true): return "Nothing in \(name) this month."
        case (false, false): return "Nothing in \(name) matches that."
        }
    }

    private func filterName(_ f: Finance.TransactionFilter) -> String {
        switch f {
        case .all: return String(localized: "All")
        case .review: return String(localized: "To review")
        case .uncategorised: return String(localized: "No category")
        case .unsaid: return String(localized: "Not marked")
        case .belongings: return String(localized: "Purchases")
        case .split: return String(localized: "Split")
        }
    }

    private func filterLabel(_ f: Finance.TransactionFilter) -> Text {
        switch f {
        case .all: return Text("All")
        case .review: return counted("To review", store.reviewQueue.count)
        case .uncategorised: return counted("No category", store.reviewQueue.uncategorised)
        case .unsaid: return counted("Not marked", store.transactions(in: nil, filter: .unsaid).count)
        case .belongings: return Text("Purchases")
        case .split: return Text("Split")
        }
    }
}

/// One transaction: who, what for, how much, from where.
struct TransactionRow: View {
    @Environment(Store.self) private var store
    let t: Transaction
    /// Off where rows sit under day headings; on in a list with none (a
    /// card's cycle), where two equal charges on different days otherwise
    /// read as one booked twice.
    var showsDate = false
    /// Off under one account's own heading (a card's page), where its name on
    /// every row says nothing and pushes the sub onto a second line.
    var showsAccount = true

    var body: some View {
        ListRow(title: title, sub: showsDate ? metaLine(t.date.formatted(.dateTime.day().month(.abbreviated)), sub) : sub,
                value: value, valueSub: via.isEmpty ? nil : via,
                valueColor: valueColor, subColor: subColor, mark: mark)
    }

    /// A move is stored positive and is in and out at once: signed, it read
    /// "+¥20,000" beside the account it left. Its sub says which way it went.
    private var value: String {
        t.kind == .move ? store.format(abs(t.amount)) : store.signed(t.amount)
    }

    private var title: String {
        if !t.merchant.isEmpty { return t.merchant }
        switch t.kind {
        case .move: return String(localized: "Move")
        case .adjustment: return String(localized: "Correction")
        case .income: return String(localized: "Income")
        default: return t.note.isEmpty ? String(localized: "Spend") : t.note
        }
    }

    private var sub: String {
        if t.needsReview { return metaLine(String(localized: "To review"), t.category.isEmpty ? "" : SpendingCategory.shown(t.category) + "?", whose(t)) }
        switch t.kind {
        // The shop is the title; what was bought is one tap in.
        case .asset: return String(localized: "Goods bought · not an expense")
        case .move: return String(localized: "Move · \(t.account) → \(t.toAccount ?? "")")
        case .refund: return metaLine(String(localized: "Refund"), SpendingCategory.shown(t.category), whose(t))
        case .adjustment: return String(localized: "Correction · not spending")
        // Money given back to a buyer is kept as income below nothing; its
        // note says which ("Returned: …", "Refund: …").
        case .income where t.amount < 0: return t.note.isEmpty ? String(localized: "Refund") : t.note
        case .income: return metaLine(String(localized: "Income"), t.note)
        case .spend:
            var parts = [t.category.isEmpty ? String(localized: "No category") : SpendingCategory.shown(t.category)]
            if !whose(t).isEmpty { parts.append(whose(t)) }
            if let share = t.myShare { parts.append(String(localized: "your share \(store.format(share))")) }
            if let f = t.foreignAmount, let c = t.currency { parts.append(Currency.foreign(f, code: c)) }
            if t.receiptFile != nil { parts.append(String(localized: "receipt kept")) }
            // How it got here, when the right-hand line does not already say.
            else if t.source == .schedule || t.source == .recurring { parts.append(String(localized: "from Fixed costs")) }
            return parts.joined(separator: " · ")
        }
    }

    /// Whose spend it was, in a word; nothing when nobody has said.
    private func whose(_ t: Transaction) -> String {
        switch store.isBusiness(t) {
        case true?: return String(localized: "Business")
        case false?: return String(localized: "Personal")
        case nil: return ""
        }
    }

    private var via: String {
        let account = showsAccount ? t.account : ""
        switch t.source {
        case .applePay: return metaLine("Apple Pay", account)
        case .statement: return metaLine(String(localized: "Imported"), account)
        case .email: return metaLine(String(localized: "Card email"), account)
        default: return account
        }
    }

    private var valueColor: Color {
        switch t.kind {
        case .income where t.amount < 0: return Organic.text
        case .income, .refund: return Organic.s700
        case .asset, .move, .adjustment: return Organic.n600
        case .spend: return Organic.text
        }
    }

    private var subColor: Color {
        if t.needsReview { return Organic.warn }
        return t.kind == .asset ? Organic.info : Organic.n600
    }

    private var mark: LeadMark {
        if t.needsReview { return LeadMark(glyph: .initials(t.merchant.isEmpty ? "?" : t.merchant), tint: Organic.warnSoft, ink: Organic.warn) }
        switch t.kind {
        case .asset: return LeadMark(glyph: .initials(title), tint: Organic.infoSoft, ink: Organic.info)
        case .move: return LeadMark(glyph: .symbol("arrow.left.arrow.right"), tint: Organic.n200, ink: Organic.n700)
        case .adjustment: return LeadMark(glyph: .symbol("equal"), tint: Organic.n200, ink: Organic.n700)
        case .income where t.amount < 0: return LeadMark(glyph: .symbol("arrow.up.right"), tint: Organic.n200, ink: Organic.n700)
        case .income, .refund: return LeadMark(glyph: .symbol("arrow.down.left"), tint: Organic.s100, ink: Organic.s700)
        // The shop's initials in its category's colour: the colour says what
        // for, the letters say where, and a column of cart icons said neither.
        case .spend:
            guard let c = store.spendingCategories.first(where: { $0.name == t.category }) else {
                return LeadMark(glyph: .initials(title), tint: Organic.n200, ink: Organic.n700)
            }
            let color = Organic.chartColor(c.colorIndex)
            return LeadMark(glyph: .initials(title), tint: color.opacity(0.16), ink: color)
        }
    }
}
