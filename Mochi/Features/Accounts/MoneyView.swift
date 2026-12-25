import SwiftUI

/// The Money tab: what you have, what moved, what the cards and plans take,
/// and what comes every month. One screen with four parts, so a question
/// about money never needs a guess at which tab holds it.
struct MoneyView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var addWallet = false
    @State private var addCard = false
    @State private var addPoint = false
    @State private var addPlan = false
    /// One sheet slot for the whole screen. Six separate `.sheet` modifiers on
    /// the same view do not reliably coexist — the later ones win and the rest
    /// silently never present.
    @State private var sheet: WalletSheet?

    enum WalletSheet: Identifiable {
        case plan(Installment), recurring(Recurring)
        case pointWallet(PointWallet?), transfer(from: Wallet?)

        var id: String {
            switch self {
            case .plan(let p): return "i\(p.id)"
            case .recurring(let r): return "r\(r.id)"
            case .pointWallet(let p): return "p\(p?.id ?? "new")"
            case .transfer(let w): return "t\(w?.id ?? "")"
            }
        }
    }

    // add-wallet form
    @State private var wName = ""; @State private var wBal = 0; @State private var wOwner = "me"
    @State private var wMarketplace = false; @State private var wPayoutTo = ""
    @State private var wPayoutFee = 0; @State private var wPayoutDays: Int?
    // add-card form
    @State private var newCard = NewCardDraft()
    // add-point-wallet form
    @State private var ptName = ""; @State private var ptPoints = 0; @State private var ptNote = ""
    @State private var ptAnywhere = false; @State private var ptYenPerPoint = 0.0
    // add-plan form
    @State private var pName = ""; @State private var pLender = ""
    @State private var pMonths: Int?; @State private var pFirst = 0; @State private var pMonthly = 0
    @State private var pStartYear = Calendar.book.component(.year, from: .now)
    @State private var pStartMonth = Calendar.book.component(.month, from: .now)
    @State private var pDay: Int?
    @State private var pItemID: String? = nil
    @State private var pPayFrom = ""

    /// The transaction beside the list holds a change; leaving Transactions
    /// takes it away, so that asks first, as picking another row does.
    @State private var paneDirty = false
    @State private var pendingPart: Router.MoneyPart?
    @State private var openNetWorth = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The screen's measured width: whether Transactions splits.
    @State private var width: CGFloat?
    /// A card opens as a page, read first; its form is a button on it.
    @State private var openCard: CreditCard?
    /// An account opens as a page too, with its month on it (decision #52).
    @State private var openWallet: Wallet?
    #if DEBUG
    /// The `-open networth` route fires once; without this, Back from Net
    /// worth landed on Wallet, which pushed Net worth again.
    @State private var didRoute = false
    #endif

    var body: some View {
        NavigationStack {
            Group {
                // Transactions brings its own scroll views, and its own ⊕: on
                // a wide screen its list and the row opened scroll apart.
                if router.moneyPart == .transactions {
                    TransactionsView { parts }
                        .onPreferenceChange(PaneDirtyKey.self) { paneDirty = $0 }
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            if sizeClass == .regular { ListDetailHeading("Money") }
                            VStack(alignment: .leading, spacing: 12) {
                                if !split { parts }
                                switch router.moneyPart {
                                case .cards: cardsPart
                                case .fixed: RecurringSection(leadingWidth: headWidth) { if split { parts } }
                                default: accountsPart
                                }
                            }
                            .padding(.horizontal, Organic.Space.gutter).padding(.bottom, Organic.Space.gutter)
                        }
                    }
                    .addButton()
                }
            }
            .background(Organic.bg)
            .navigationTitle("Money")
            .navigationBarTitleDisplayMode(.large)
            // No bar at regular width, as on Home and Stock: with it on three
            // parts and off on Transactions, the switch jumped under the finger.
            .listDetailTitle(sizeClass == .regular)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .navigationDestination(isPresented: $openNetWorth) { NetWorthView() }
            .navigationDestination(item: $openCard) { CardDetailView(card: $0) }
            .navigationDestination(item: $openWallet) { WalletDetailView(wallet: $0) }
            // Asked for from another tab: the page left open gives way.
            .onChange(of: router.moneyVisit) { openNetWorth = false; openCard = nil; openWallet = nil }
            #if DEBUG
            // Debug-only: `-open networth`, `-open card` and `-open wallet` land on those pages for design-check.
            .onAppear {
                guard !didRoute else { return }
                didRoute = true
                switch UserDefaults.standard.string(forKey: "open") {
                case "networth": openNetWorth = true
                // `-open card`: the first card's page; `-open wallet`, the first account's.
                case "card": openCard = store.cardLines.first?.card
                case "wallet": openWallet = store.accountNotes.first?.wallet
                default: break
                }
            }
            #endif
            .sheet(item: $sheet) { which in
                switch which {
                case .plan(let p): InstallmentSheetView(plan: p)
                case .recurring(let r): RecurringSheetView(entry: r)
                case .pointWallet(let p): PointWalletEditorView(pointWallet: p)
                case .transfer(let w): TransferSheet(withdrawing: w)
                }
            }
        }
    }

    private var split: Bool { ListDetail<EmptyView, EmptyView>.splits(sizeClass, width: width) }
    /// The width of the column the head stands in where the screen has two:
    /// Transactions' list's, less its margins, on every part.
    private var headWidth: CGFloat? {
        split ? width.map { ListDetail<EmptyView, EmptyView>.listWidth(for: $0) - 2 * Organic.Space.gutter } : nil
    }

    /// Over every part, so switching between them never moves the switch.
    private var parts: some View {
        VStack(alignment: .leading, spacing: Organic.Space.l) {
            head
            partTabs
        }
    }

    /// The two figures the tab is opened for: what there is, and what the
    /// cards take from it next.
    private var head: some View {
        let debits = store.cardDebits
        let left = store.leftAfterCards
        return TileGrid {
            Tile(label: "Money you have", value: store.format(store.holdings.total), sub: String(localized: "Accounts and marketplaces"))
            Tile(label: "Cards take next", value: store.format(store.cardDebitsTotal),
                 sub: debits.isEmpty ? String(localized: "No statement is due")
                    : String(localized: "By \(store.cardsHorizon.formatted(.dateTime.day().month(.abbreviated))) · \(store.format(left)) left"),
                 subColor: left < 0 && !debits.isEmpty ? Organic.a700 : Organic.n600)
        }
    }

    private var partTabs: some View {
        SegmentedTabs(options: Router.MoneyPart.allCases,
                      selection: Binding(get: { router.moneyPart }, set: { p in
                          if paneDirty, router.moneyPart == .transactions, p != .transactions { pendingPart = p } else { router.moneyPart = p }
                      })) { p in
            switch p { case .accounts: "Accounts"; case .transactions: "Transactions"; case .cards: "Cards"; case .fixed: "Fixed costs" }
        }
        .confirmationDialog("Discard changes?",
                            isPresented: Binding(get: { pendingPart != nil }, set: { if !$0 { pendingPart = nil } }),
                            titleVisibility: .visible, presenting: pendingPart) { p in
            Button("Discard", role: .destructive) { paneDirty = false; router.moneyPart = p }
            Button("Keep editing", role: .cancel) {}
        }
    }

    // MARK: - Accounts

    private var accountsPart: some View {
        let notes = store.accountNotes
        let others = notes.filter { !$0.wallet.isMarketplace }
        let markets = notes.filter(\.wallet.isMarketplace)
        return AdaptiveColumns(spacing: 12, leadingWidth: headWidth) {
            if split { parts }
            SectionHeader(title: "Bank and cash",
                          subtitle: "\(store.format(held(.accounts))) · money that pays the bills",
                          isOpen: addWallet) { addWallet.toggle() }
            if addWallet { addWalletForm }
            Card(padding: .list) {
                if others.isEmpty {
                    EmptyNote("No accounts yet. Add the bank accounts, marketplace balances and cash you actually hold.")
                }
                ForEach(others) { n in accountRow(n, first: n.id == others.first?.id, in: others) }
            }
            if !markets.isEmpty || store.awaitingPayout > 0 {
                SectionHeader(title: "Marketplaces", subtitle: "\(store.format(held(.marketplace))) · not spendable until withdrawn")
                Card(padding: .list) {
                    ForEach(markets) { n in
                        accountRow(n, first: n.id == markets.first?.id, in: others)
                        // Under the row: beside it, the line saying where it
                        // goes and by when was left a word's width.
                        if n.balance > 0 {
                            HStack {
                                Spacer()
                                MiniButton(title: "Withdraw") { sheet = .transfer(from: n.wallet) }
                            }
                            .padding(.bottom, Organic.Space.row)
                        }
                    }
                    if store.awaitingPayout > 0 {
                        RowButton(first: markets.isEmpty, padded: false, action: { router.openStock(filter: .sold) }) {
                            ListRow(title: String(localized: "Waiting to be paid"),
                                    sub: String(localized: "Sold, and the marketplace has not paid yet · not counted above"),
                                    value: store.format(store.awaitingPayout), valueColor: Organic.n600,
                                    mark: LeadMark(glyph: .symbol("hourglass"), tint: Organic.n200, ink: Organic.n700), chevron: true)
                        }
                    }
                }
            }
            if notes.count > 1 {
                SecondaryButton(title: "Move money", icon: "arrow.left.arrow.right", style: .outlined) { sheet = .transfer(from: nil) }
            }
        } trailing: {
            SectionHeader(title: "Points", subtitle: "\(store.format(store.spendablePoints)) in net worth · never cash",
                          isOpen: addPoint) { addPoint.toggle() }
            if addPoint { addPointForm }
            Card(padding: .list) {
                if store.data.pointWallets.isEmpty {
                    EmptyNote("Store credit and shop points live here, deliberately outside your cash.")
                }
                ForEach(store.data.pointWallets) { p in
                    RowButton(first: p.id == store.data.pointWallets.first?.id, padded: false, action: { sheet = .pointWallet(p) }) {
                        // Points that are not in net worth are greyed: listed, not counted.
                        ListRow(title: p.name, sub: pointLine(p), value: String(localized: "\(store.pointBalance(p).formatted()) pt"),
                                valueColor: p.spendAnywhere == true ? Organic.text : Organic.n600,
                                mark: LeadMark(glyph: .initials(p.name), tint: Organic.n200, ink: Organic.n700))
                    }
                }
            }
            Card(padding: .list) {
                RowButton(first: true, padded: false, action: { openNetWorth = true }) {
                    ListRow(title: String(localized: "Net worth"), sub: String(localized: "Assets less everything owed"),
                            value: store.format(store.netWorth.total), chevron: true)
                }
            }
        }
    }

    private func held(_ source: Finance.HoldingSource) -> Int {
        store.holdings.parts.first { $0.source == source }?.amount ?? 0
    }

    private func accountRow(_ n: Finance.AccountNote, first: Bool, in others: [Finance.AccountNote]) -> some View {
        RowButton(first: first, padded: false, action: { openWallet = n.wallet }) {
            ListRow(title: ownerTitle(n.wallet.name, owner: n.wallet.ownerID), sub: AccountWords.line(n, store),
                    value: store.format(n.balance), valueSub: AccountWords.deadline(n),
                    mark: LeadMark(glyph: .initials(n.wallet.name), tint: markColor(n, in: others).opacity(0.14), ink: markColor(n, in: others)),
                    subLines: nil)
                .opacity(n.balance == 0 ? 0.45 : 1)
        }
    }

    /// "SMBC bank · Tuấn" once the book has more than one owner; one owner
    /// is everyone, and naming them on every row says nothing. The user's
    /// own accounts go unnamed for the same reason: only others are named.
    private func ownerTitle(_ name: String, owner id: String) -> String {
        guard store.data.owners.count > 1, id != "me",
              let o = store.data.owners.first(where: { $0.id == id }) else { return name }
        return "\(name) · \(o.name)"
    }

    /// A marketplace is the accent; the others take the chart colours in turn.
    private func markColor(_ n: Finance.AccountNote, in others: [Finance.AccountNote]) -> Color {
        if n.wallet.isMarketplace { return Organic.accent }
        let palette = [Organic.s700, Organic.info, Organic.chartColor(5), Organic.chartColor(2), Organic.chartColor(7)]
        return palette[(others.firstIndex { $0.id == n.id } ?? 0) % palette.count]
    }

    private func pointLine(_ p: PointWallet) -> String {
        if p.spendAnywhere == true {
            return String(localized: "Usable anywhere · in net worth at \(store.format(Finance.value(ofPoints: 1, in: p)))")
        }
        // The note adds to "tied to one shop" rather than replacing it: that
        // is the reason the points are left out of net worth.
        return p.note.isEmpty ? String(localized: "Tied to one shop · not in net worth")
                              : String(localized: "Tied to one shop · \(p.note) · not in net worth")
    }


    // MARK: - Cards and plans

    private var cardsPart: some View {
        let lines = store.cardLines
        let totals = store.cardTotals
        let plans = store.installmentsByUrgency
        return AdaptiveColumns(spacing: 12, leadingWidth: headWidth) {
            if split { parts }
            SectionHeader(title: "Credit cards", subtitle: "To pay \(store.format(totals.statement)) · not billed yet \(store.format(totals.unbilled))",
                          isOpen: addCard) { addCard.toggle(); if addCard { addPlan = false } }
            if addCard { NewCardForm(draft: $newCard) { _ in newCard = NewCardDraft(); addCard = false } }
            Card(padding: .list) {
                if lines.isEmpty {
                    EmptyNote("No cards yet. Add one and type in what its statement says; items you buy on it are listed under it.")
                }
                ForEach(lines) { l in
                    RowButton(first: l.id == lines.first?.id, padded: false, action: { openCard = l.card }) {
                        ListRow(title: ownerTitle(l.card.name, owner: l.card.ownerID), sub: cardLine(l),
                                value: store.format(l.statement), valueSub: l.unbilled > 0 ? String(localized: "+\(store.format(l.unbilled)) later") : nil,
                                valueColor: l.statement > 0 ? Organic.a700 : Organic.n600,
                                mark: LeadMark(glyph: .symbol("creditcard"), tint: Organic.alertSoft, ink: Organic.a700))
                    }
                }
            }

            HelpText("What you buy on a card shows as not billed yet until it closes.")
        } trailing: {
            // Shopping credit: fixed sum, fixed months, 0%. The thing it
            // bought may already be sold — the debit keeps coming.
            SectionHeader(title: "Instalment plans",
                          subtitle: "\(store.format(store.installmentDebt)) still to pay · \(store.format(store.installmentDebitsThisMonth)) in \(Date.now.monthInSentence())",
                          isOpen: addPlan) { addPlan.toggle(); if addPlan { addCard = false } }
            if addPlan { addPlanForm }
            Card(padding: .list) {
                if plans.isEmpty {
                    EmptyNote("No plans yet. Add anything bought on shopping credit — the months left and the total still owed are worked out from the dates.")
                }
                ForEach(plans) { plan in
                    RowButton(first: plan.id == plans.first?.id, padded: false, action: { sheet = .plan(plan) }) {
                        ListRow(title: plan.name, sub: planLine(plan), value: store.format(plan.remaining()),
                                valueSub: plan.isSettled() ? nil : String(localized: "left"),
                                valueColor: plan.isSettled() ? Organic.n600 : Organic.a700,
                                mark: LeadMark(glyph: .symbol("shippingbox"), tint: Organic.infoSoft, ink: Organic.info))
                            .opacity(plan.isSettled() ? 0.45 : 1)
                    }
                }
            }

        }
    }

    /// "Due Tue 13 Oct from MUFG"; a card with nothing open says so. Never
    /// "Paid": schedules do not book themselves (decision #40), and a day
    /// still ahead read as settled.
    private func cardLine(_ l: Finance.CardLine) -> String {
        guard l.statement > 0 else { return String(localized: "Nothing to pay on this statement") }
        let day = l.due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        if let from = l.card.payFrom { return String(localized: "Due \(day) from \(from)") }
        return String(localized: "Due \(day)")
    }

    /// "5 of 18 paid · ¥26,000 on Mon, Dec 28 from SMBC" — "paid" because the
    /// plan's own page counts months left. A date, as cardLine
    /// gives: the next debit moves off a weekend or holiday, and "on the 28th"
    /// read as the plan's day when the plan says the 27th.
    private func planLine(_ plan: Installment) -> String {
        guard let next = plan.nextDue() else { return String(localized: "Paid off · \(store.format(plan.principal)) over \(plan.months) months") }
        let day = next.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        var line = String(localized: "\(plan.paidCount()) of \(plan.months) paid · \(store.format(next.amount)) on \(day)")
        if let from = plan.payFrom { line += String(localized: " from \(from)") }
        return line
    }

    private var addPointForm: some View {
        Card {
            Text("New point wallet").font(Organic.title).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                FormField("Name (MapCamera points, Rakuten points…)", text: $ptName)
                HStack(spacing: 8) {
                    MoneyField("Points now", value: $ptPoints, unit: .suffix("pt"))
                    FormField("Note (expires monthly…)", text: $ptNote)
                }
                PointReachFields(anywhere: $ptAnywhere, yenPerPoint: $ptYenPerPoint)
                if let problem = store.accountNameProblem(ptName) {
                    HelpText(verbatim: problem, tone: .warning)
                } else {
                    Text(verbatim: pointPreview(newPointWallet))
                        .font(Organic.meta).foregroundStyle(Organic.n600)
                }
                HStack {
                    Spacer()
                    AddPill {
                        guard !ptName.isEmpty, !store.isAccountNameTaken(ptName) else { return }
                        store.addPointWallet(newPointWallet)
                        ptName = ""; ptPoints = 0; ptNote = ""; ptAnywhere = false; ptYenPerPoint = 0; addPoint = false
                    }
                    .disabled(ptName.trimmingCharacters(in: .whitespaces).isEmpty || store.isAccountNameTaken(ptName))
                }
            }
        }
    }

    private var newPointWallet: PointWallet {
        PointWallet(name: ptName, points: ptPoints, note: ptNote,
                    spendAnywhere: ptAnywhere ? true : nil,
                    yenPerPoint: PointReachFields.stored(ptYenPerPoint, anywhere: ptAnywhere))
    }

    // MARK: - Inline forms

    private var addWalletForm: some View {
        let targets = store.payoutTargets(for: nil)
        return Card {
            Text("New account").font(Organic.title).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                FormField("Account name (SMBC, PayPay…)", text: $wName)
                MoneyField("Balance now", value: $wBal)
                if store.data.owners.count > 1 {
                    ChipPicker(label: "Owner", options: store.data.owners.map(\.name),
                               selection: ownerName(wOwner)) { wOwner = ownerID(named: $0) ?? wOwner }
                }
                PayoutFields(targets: targets, isMarketplace: $wMarketplace, payoutTo: $wPayoutTo,
                             fee: $wPayoutFee, days: $wPayoutDays)
                if let problem = store.accountNameProblem(wName) {
                    HelpText(verbatim: problem, tone: .warning)
                } else {
                    Text(verbatim: PayoutFields.preview(newWallet, format: store.format))
                        .font(Organic.meta).foregroundStyle(Organic.n600)
                }
                HStack {
                    Spacer()
                    AddPill {
                        guard !wName.isEmpty, store.addWallet(newWallet) else { return }
                        wName = ""; wBal = 0; wMarketplace = false; wPayoutTo = ""; wPayoutFee = 0; wPayoutDays = nil
                        addWallet = false
                    }
                    .disabled(wName.trimmingCharacters(in: .whitespaces).isEmpty || store.isAccountNameTaken(wName))
                }
            }
        }
    }

    private var newWallet: Wallet {
        var w = Wallet(name: wName, balance: wBal, ownerID: wOwner)
        PayoutFields.apply(to: &w, isMarketplace: wMarketplace, payoutTo: wPayoutTo,
                           fee: wPayoutFee, days: wPayoutDays, targets: store.payoutTargets(for: nil))
        return w
    }

    private func pointPreview(_ p: PointWallet) -> String {
        p.spendAnywhere == true
            ? String(localized: "Counts in net worth: \(p.points.formatted()) pt at \(store.format(Finance.value(ofPoints: p.points, in: p))).")
            : String(localized: "Tied to one shop: listed, not in net worth. Type the balance in from the shop’s app.")
    }

    /// The form read back as the lender printed it, so the preview line and Add
    /// work from the same figures.
    private var pSchedule: InstallmentSchedule {
        InstallmentSchedule(months: pMonths ?? 0, firstAmount: pFirst,
                            monthly: pMonthly, startYear: pStartYear, startMonth: pStartMonth,
                            payDay: pDay ?? 0)
    }

    /// The five lines a Japanese shopping-credit confirmation prints, in its
    /// order: 分割支払回数, 初回お支払金額, 2回目以降お支払金額, お支払期間 and
    /// 毎月のお支払日. The total borrowed is their sum, so it is shown, not asked.
    private var addPlanForm: some View {
        Card {
            Text("New instalment plan").font(Organic.title)
            HelpText("Copy the lender’s confirmation line by line: payments (分割支払回数), first payment, the amount every month after it, the month it starts and the day it is debited (毎月のお支払日).")
                .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                FormField("What it bought", text: $pName)
                HStack(spacing: 8) {
                    FormField("Lender (Orico, Jaccs…)", text: $pLender)
                    NumberField("Payments", value: $pMonths, count: 3).frame(width: 120)
                }
                HStack(spacing: 8) {
                    MoneyField("First payment", value: $pFirst)
                    MoneyField("Then each month", value: $pMonthly)
                }
                HStack(spacing: 8) {
                    FormField { MonthPicker(label: "Starts", year: $pStartYear, month: $pStartMonth) }
                    NumberField("Payment day", value: $pDay).frame(width: 120)
                }
                if !store.data.items.isEmpty { itemLinkPicker }
                if !store.data.wallets.isEmpty {
                    PaidFromPicker(options: store.data.wallets.map(\.name), selection: $pPayFrom)
                }
                if let problem = store.accountNameProblem(pName) {
                    HelpText(verbatim: problem, tone: .warning)
                } else {
                    Text(verbatim: planPreview).font(Organic.meta).foregroundStyle(Organic.n600)
                }
                HStack {
                    Spacer()
                    AddPill {
                        guard !pName.trimmingCharacters(in: .whitespaces).isEmpty, !store.isAccountNameTaken(pName),
                              var plan = pSchedule.plan(name: pName, lender: pLender, itemID: pItemID)
                        else { return }
                        plan.payFrom = pPayFrom.isEmpty ? nil : pPayFrom
                        store.addInstallment(plan)
                        pName = ""; pLender = ""; pMonths = nil; pFirst = 0; pMonthly = 0; pPayFrom = ""
                        pStartYear = Calendar.book.component(.year, from: .now)
                        pStartMonth = Calendar.book.component(.month, from: .now)
                        pDay = nil; pItemID = nil; addPlan = false
                    }
                    .disabled(pName.trimmingCharacters(in: .whitespaces).isEmpty || store.isAccountNameTaken(pName) || pSchedule.plan(name: pName) == nil)
                }
            }
        }
    }

    /// Says what the typed schedule adds up to before Add, so a mistyped month
    /// or a missing day is caught here and not in the totals.
    private var planPreview: String {
        guard let plan = pSchedule.plan(name: pName) else { return pSchedule.missingHint ?? "" }
        let line = String(localized: "Borrows \(store.format(plan.principal)) · first payment \(plan.firstDate.formatted(.dateTime.day().month(.abbreviated).year())) · last \(plan.endDate.formatted(.dateTime.month(.abbreviated).year())) · \(plan.paidCount()) already paid by today")
        // Without an account the debits are in the household's forecast but
        // in no account's, so no move is ever suggested for them.
        return pPayFrom.isEmpty ? line : metaLine(line, String(localized: "debited from \(pPayFrom)"))
    }

    /// Optional link to the item this plan paid for. A menu, not chips: a book
    /// with forty items would otherwise be forty chips.
    private var itemLinkPicker: some View {
        let linked = store.data.items.first { $0.id == pItemID }
        return InlineMenu(label: "Item", value: linked.map { Text(verbatim: $0.name) } ?? Text("Not linked")) {
            Button("Not linked") { pItemID = nil }
            ForEach(store.data.items.sorted { !$0.isSold && $1.isSold }) { item in
                Button {
                    pItemID = item.id
                    if pName.isEmpty { pName = item.name }
                } label: {
                    Text(item.isSold ? "\(item.name) (sold)" : item.name)
                }
            }
        }
    }

    /// `ChipPicker` selects by name; wallets and cards store the owner's id.
    /// These two translate at the edge so the stored value stays the id.
    private func ownerName(_ id: String) -> String {
        store.data.owners.first { $0.id == id }?.name ?? ""
    }

    private func ownerID(named name: String) -> String? {
        store.data.owners.first { $0.name == name }?.id
    }
}
