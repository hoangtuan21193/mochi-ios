import SwiftUI

/// Home. Did selling make money this month, what is waiting to be done, can
/// the cards be paid, what money is there and what is still in stock: each a
/// card, each one tap from its own screen. Every number is a `Store`
/// property; the view only lays them out.
struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var move: Finance.TransferSuggestion?
    @State private var importing = false
    /// The amounts on Home hidden, for when someone can see the screen.
    /// This phone only: it is about who is looking.
    @AppStorage("home.hideAmounts") private var hideAmounts = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Organic.Space.l) {
                    header
                    if store.loadFailed, let problem = store.saveError {
                        NotSavingCard(problem: problem) {
                            NavigationLink { YourDataView() } label: {
                                Text("Open Your data").font(Organic.valueStrong).foregroundStyle(Organic.accent)
                            }
                            .padding(.top, 8)
                        }
                    } else if store.isEmptyBook {
                        startCard.readableWidth()
                    } else {
                        // Wide screens: how selling went and what to do on the
                        // left, the money and the stock on the right.
                        AdaptiveColumns {
                            // A book with accounts and nothing bought yet still
                            // has its first steps to take.
                            if store.data.items.isEmpty { startCard } else { profitCard }
                            toDo
                        } trailing: {
                            if !store.data.cards.isEmpty { cardsCard }
                            haveCard
                            if !store.data.items.isEmpty { stockCard }
                        }
                    }
                }
                .padding(.horizontal, Organic.Space.gutter).padding(.bottom, Organic.Space.gutter)
            }
            // The bar is hidden for the header above, so nothing covered the
            // status bar and the cards scrolled under the clock and battery.
            // A zero-height inset whose background fills the safe area above it.
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(maxWidth: .infinity).frame(height: 0).background(Organic.bg)
            }
            .background(Organic.bg)
            .addButton()
            .navigationTitle("Home")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $move) { MoveSuggestionView(suggestion: $0) }
            .formCover(isPresented: $importing) { ImportView() }
        }
    }

    private func short(_ d: Date) -> String { d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    /// The day over the title, the gear beside it: Home is the one screen that
    /// says what day it is, because every figure on it is "as of today".
    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(Organic.value).foregroundStyle(Organic.n600)
                Text("Home").font(Organic.screenTitle)
            }
            Spacer()
            HeaderLink(symbol: "gearshape", label: "Settings") { SettingsView() }
        }
        .padding(.top, Organic.Space.s)
    }

    /// "before the long weekend": why the move cannot wait for the day before the debit.
    private func before(_ m: Finance.TransferSuggestion) -> String {
        switch Finance.bankGap(from: m.deadline, to: m.debitDate) {
        case .none: return String(localized: "before the \(dayMonth(m.debitDate)) debit")
        case .weekend: return String(localized: "before the weekend")
        case .holiday: return String(localized: "before the holiday")
        case .longWeekend: return String(localized: "before the long weekend")
        }
    }
    /// The business day before the debit has passed (it is the weekend now):
    /// "before the weekend" would read as still ahead, so say it is today.
    private func lateLine(_ m: Finance.TransferSuggestion) -> LocalizedStringKey {
        guard let last = m.lastBusinessDay else { return "Today" }
        return "Today: the last business day before it was \(short(last))"
    }
    private func dayMonth(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated)) }

    /// The way into the screen a card is about, at the end of its first line.
    private func link(_ text: LocalizedStringKey) -> some View {
        Text(text).font(Organic.value).foregroundStyle(Organic.accent)
    }

    // MARK: - Profit this month

    /// The one hero on Home: what selling made this month, over the lines it
    /// is the sum of. Points stand beside it, never in it.
    private var profitCard: some View {
        let r = store.businessThisMonth
        let last = store.businessLastMonth
        return Button {
            // This card is this month's: Reports opens on it, not on the
            // year or the month it was last left at.
            UserDefaults.standard.set("month", forKey: "reports.period")
            router.openReports(part: .profit, containing: .now)
        } label: {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Profit in \(Date.now.monthInSentence())")
                            .font(Organic.captionStrong).foregroundStyle(Organic.n600)
                        Spacer()
                        link("Reports ›")
                    }
                    // A month with neither a sale nor a cost has no result: ¥0
                    // over a row of zeros reads as one.
                    if r.sold > 0 || r.expenses != 0 {
                        Text(verbatim: shownSigned(r.profit))
                            .font(Organic.hero).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(hideAmounts || r.profit == 0 ? Organic.text : r.profit < 0 ? Organic.a700 : Organic.s700)
                            .privacySensitive()
                    }
                    if r.sold == 0 { EmptyNote("Nothing sold yet this month.") }
                }
                VStack(spacing: 0) {
                    if r.sold > 0 {
                        LineRow(label: "Sales", value: shown(r.sales))
                        LineRow(label: "Goods", value: shownSigned(-r.goods))
                        if r.feesAndPostage != 0 { LineRow(label: "Fees and postage", value: shownSigned(-r.feesAndPostage)) }
                        if r.refunds != 0 { LineRow(label: "Refunds", value: shownSigned(-r.refunds)) }
                    }
                    if r.expenses != 0 { LineRow(label: "Business expenses", value: shownSigned(-r.expenses)) }
                }
                .privacySensitive()
                VStack(alignment: .leading, spacing: 2) {
                    if r.points > 0 { Text("+\(hideAmounts ? "••••••" : r.points.formatted()) pt in points, not counted in the profit") }
                    if last.sold > 0 || last.expenses != 0 { Text("Last month: \(shownSigned(last.profit))") }
                }
                .font(Organic.caption).foregroundStyle(Organic.n600)
                .privacySensitive()
                .padding(.top, Organic.Space.xs)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Organic.text)
    }

    // MARK: - To do

    private struct ToDo: Identifiable {
        var id: String { symbol }
        let symbol: String
        let title: String
        var sub: String? = nil
        let open: () -> Void
    }

    /// Only what there is to do: a row at zero is not one. Each opens the list
    /// its number counts.
    private var toDoRows: [ToDo] {
        let t = store.sellerToDo
        var rows: [ToDo] = []
        if t.toShip > 0 {
            rows.append(ToDo(symbol: "shippingbox", title: String(localized: "\(t.toShip) to ship")) { router.openStock(filter: .toShip) })
        }
        if t.toConfirm > 0 {
            rows.append(ToDo(symbol: "calendar.badge.checkmark", title: String(localized: "\(t.toConfirm) to confirm"),
                             sub: String(localized: "Salary, bills and debits whose day has come")) { router.openMoney(part: .fixed) })
        }
        if t.toReview > 0 {
            rows.append(ToDo(symbol: "questionmark.circle", title: String(localized: "\(t.toReview) to review"),
                             sub: String(localized: "Transactions with something to check")) { router.review() })
        }
        if t.unlisted > 0 {
            rows.append(ToDo(symbol: "tag", title: String(localized: "\(t.unlisted) not listed yet")) { router.openStock(filter: .unlisted) })
        }
        if t.stale > 0 {
            rows.append(ToDo(symbol: "clock", title: String(localized: "\(t.stale) over \(Finance.staleDays) days in stock")) { router.openStock(filter: .stale) })
        }
        return rows
    }

    @ViewBuilder
    private var toDo: some View {
        let rows = toDoRows
        ListHeading(title: "To do")
        if rows.isEmpty {
            Card { Verdict(text: "Nothing is waiting for you", positive: true) }
        } else {
            Card(padding: .list) {
                ForEach(rows) { row in
                    RowButton(first: row.id == rows.first?.id, padded: false, action: row.open) {
                        ListRow(title: row.title, sub: row.sub,
                                mark: LeadMark(glyph: .symbol(row.symbol), tint: Organic.n200, ink: Organic.n700), chevron: true)
                    }
                }
            }
        }
    }

    // MARK: - Cards this round

    /// "To pay on cards in October": one figure, the verdict per account and
    /// the move that keeps a short account from failing. No row per card:
    /// Money › Cards lists them, one tap away.
    private var cardsCard: some View {
        let debits = store.cardDebits
        let moves = store.cardMoves
        let months = Set(debits.map { Calendar.book.component(.month, from: $0.date) })
        let heading: String = months.count == 1 && debits.first != nil
            ? String(localized: "To pay on cards in \(debits[0].date.monthInSentence())")
            : String(localized: "To pay on cards by \(dayMonth(store.cardsHorizon))")
        return Card {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: heading).font(Organic.captionStrong).foregroundStyle(Organic.n600)
                    Spacer()
                    Button { router.openMoney(part: .cards) } label: {
                        link("^[\(store.data.cards.count) card](inflect: true) ›")
                    }
                    .buttonStyle(.plain)
                }
                // statValue, not hero: the profit is the one number Home is
                // about, and two heroes on a screen read as two answers.
                Text(verbatim: shown(store.cardDebitsTotal))
                    .font(Organic.statValue).lineLimit(1).minimumScaleFactor(0.6)
                    .privacySensitive()
                if !debits.isEmpty {
                    let left = store.leftAfterCards
                    LineRow(label: "Cash left once they are paid", value: shown(left),
                            tone: left < 0 ? .negative : .neutral)
                }
                switch store.cardRound {
                case .accountShort(let s, let move):
                    Verdict(text: "\(whose(s.account)) is \(shown(s.shortBy)) short on \(short(s.date))", positive: false)
                    if move == nil {
                        Text("No other account has that much to spare before then.")
                            .font(Organic.caption).foregroundStyle(Organic.n600)
                    }
                case .householdShort(let amount, let from):
                    // Measured from the safety reserve (decision #45), so the
                    // verdict says so: short while the bank still shows money.
                    if store.data.safetyBuffer > 0 {
                        Verdict(text: "Short \(shown(amount)) by \(short(from)), keeping the \(shown(store.data.safetyBuffer)) safety reserve", positive: false)
                    } else {
                        Verdict(text: "Short \(shown(amount)) by \(short(from))", positive: false)
                    }
                case .covered:
                    if !debits.isEmpty { Verdict(text: "Every account can pay its cards") }
                }
            }
            if debits.isEmpty {
                EmptyNote("No card statement is due before the next one closes.")
            }
            ForEach(moves) { m in
                Button { move = m } label: {
                    Banner(text: "Move \(shown(m.amount)) from \(whose(m.from)) to \(whose(m.to))", action: "Move ›",
                           symbol: "arrow.left.arrow.right", tone: .accent,
                           detail: m.isLate ? lateLine(m) : "By \(short(m.deadline)), \(before(m))")
                }
                .buttonStyle(.plain)
                .padding(.top, Organic.Space.s)
            }
        }
    }

    /// "Linh’s MUFG": an account someone else in the household owns, named
    /// with whose it is; your own stays its plain name.
    private func whose(_ account: String) -> String {
        guard let w = store.data.wallets.first(where: { $0.name == account }), w.ownerID != "me",
              let owner = store.owner(id: w.ownerID) else { return account }
        return String(localized: "\(owner.name)’s \(account)")
    }

    // MARK: - Money you have

    /// Accounts and marketplace balances, each on a line. Nothing owed is
    /// taken off here: the cards due are the card above, with what is left
    /// once they are paid (decision #36).
    private var haveCard: some View {
        let h = store.holdings
        let waiting = store.awaitingPayout
        return Card {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("Money you have").font(Organic.captionStrong).foregroundStyle(Organic.n600)
                    HideFiguresButton(hidden: $hideAmounts).padding(.leading, -8)
                    Spacer()
                    Button { router.openMoney(part: .accounts) } label: { link("Money ›") }
                        .buttonStyle(.plain)
                }
                // The figure itself is the bigger target: a thumb reaches for
                // the number to cover it, not for the small eye beside the label.
                Button { hideAmounts.toggle() } label: {
                    Text(verbatim: shown(h.total))
                        .font(Organic.statValue).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(Organic.text)
                        .privacySensitive()
                }
                .buttonStyle(.plain)
                .accessibilityHint(hideAmounts ? Text("Shows the amounts") : Text("Hides the amounts"))
            }
            if h.parts.isEmpty {
                EmptyNote("Nothing yet. Add an account under Money.")
            } else {
                VStack(spacing: 0) {
                    ForEach(h.parts, id: \.source) { part in
                        LineRow(label: name(part.source), value: shown(part.amount))
                    }
                }
                .privacySensitive()
            }
            if waiting != 0 {
                Hairline().padding(.vertical, Organic.Space.xs)
                LineRow(label: "Waiting to be paid", value: shown(waiting), tone: .quiet).privacySensitive()
                HelpText("Not in the total until the marketplace pays.")
            }
        }
    }

    // MARK: - Stock

    private var stockCard: some View {
        let s = store.stockSummary
        return Button { router.openStock() } label: {
            Card {
                HStack(alignment: .firstTextBaseline) {
                    Text("Stock").font(Organic.captionStrong).foregroundStyle(Organic.n600)
                    Spacer()
                    link("^[\(s.units) thing](inflect: true) ›")
                }
                if s.units == 0 {
                    EmptyNote("Nothing in stock. The + button adds what you buy.")
                } else {
                    HStack(alignment: .top, spacing: Organic.Space.l) {
                        Metric(label: "Cost", value: shown(s.cost), large: true)
                        Metric(label: "Would bring", value: shown(s.wouldBring), large: true)
                    }
                    .privacySensitive()
                    .padding(.top, Organic.Space.s)
                    HelpText("After fees and postage, at the prices you expect.")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Organic.text)
    }

    /// A figure as Home prints it: dots while the amounts are hidden, so the
    /// layout does not jump and nothing can be read off the screen.
    /// Every amount on Home goes through here, the verdicts and the move
    /// included: one readable figure defeats the button.
    private func shown(_ yen: Int) -> String {
        hideAmounts ? "••••••" : store.format(yen)
    }
    /// The same with its sign, for a result or a change.
    private func shownSigned(_ yen: Int) -> String {
        hideAmounts ? "••••••" : store.signed(yen)
    }

    private func name(_ source: Finance.HoldingSource) -> LocalizedStringKey {
        switch source {
        case .accounts: return "Bank and cash"
        case .marketplace: return "Marketplace balances"
        }
    }

    // MARK: - Start here

    /// The first steps, in the order they need each other: what pays, where it
    /// sells, then the things. A step taken shows a tick.
    private var startCard: some View {
        let hasAccount = !store.data.wallets.isEmpty || !store.data.cards.isEmpty
        return Card {
            Text("Start here").font(Organic.title)
            VStack(spacing: 0) {
                RowButton(first: true, padded: false, action: { router.openMoney(part: .accounts) }) {
                    step(1, String(localized: "Add an account or a card"),
                         String(localized: "What you buy with, and where the sales arrive"), done: hasAccount)
                }
                NavigationLink {
                    SettingsConfigPage(page: .selling)
                        .navigationTitle(SettingsPage.selling.title)
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    step(2, String(localized: "Add a place you sell"),
                         String(localized: "With the fee it takes, so each profit is right"), done: !store.data.channels.isEmpty)
                        .overlay(alignment: .top) { Hairline() }
                }
                .buttonStyle(.plain).foregroundStyle(Organic.text)
                RowButton(padded: false, action: { router.add = .buy }) {
                    step(3, String(localized: "Add what you bought"),
                         String(localized: "The + button does this from any tab"), done: false)
                }
                RowButton(padded: false, action: { importing = true }) {
                    ListRow(title: String(localized: "Or import a list"),
                            sub: String(localized: "Paste the sheet you keep now"),
                            mark: LeadMark(glyph: .symbol("square.and.arrow.down"), tint: Organic.n200, ink: Organic.n700), chevron: true)
                }
            }
            if store.isEmptyBook {
                HelpText("Settings can load a sample book if you would rather look around first.")
            }
        }
    }

    private func step(_ number: Int, _ title: String, _ sub: String, done: Bool) -> some View {
        ListRow(title: title, sub: sub,
                mark: done ? LeadMark(glyph: .symbol("checkmark"), tint: Organic.s100, ink: Organic.s700)
                           : LeadMark(glyph: .initials("\(number)"), tint: Organic.n200, ink: Organic.n700),
                chevron: true)
            .accessibilityValue(done ? Text("Done") : Text(verbatim: ""))
    }
}
