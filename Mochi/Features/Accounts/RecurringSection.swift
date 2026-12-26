import SwiftUI

/// Fixed costs: every fixed item — salary, rent, bills, subscriptions — in one
/// place, a month at a time, as a list split into what is still to come and
/// what has happened, or as a calendar. Monarch's way of showing them: one
/// list, the kind a filter rather than a separate screen, so rent and Netflix
/// sit side by side and the month's fixed money can be read at once.
/// Subscriptions keep their "still using it?" question.
struct RecurringSection<Header: View>: View {
    /// Over the first column on a wide screen (Money's own head and switch).
    var leadingWidth: CGFloat? = nil
    @ViewBuilder var header: Header
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var month = Date.now
    @State private var filter: Filter = .all
    /// List or calendar is a habit, so it is remembered.
    @AppStorage("recurring.view") private var view: Shape = .list
    @State private var day: Int?
    @State private var editing: Recurring?
    @State private var adding = false

    enum Filter: Hashable { case all, bills, subscriptions, income }
    enum Shape: String { case list, calendar }

    var body: some View {
        let due = store.recurringDue(month: month)
        let totals = Finance.recurringTotals(due)
        let shown = due.filter(matches)
        let waiting = store.schedulesToConfirm
        // Wide screens: what to do and the month's figures on the left, the
        // items themselves on the right (decision #41).
        return AdaptiveColumns(leadingWidth: leadingWidth) {
            header
            // First: it is the one thing here that asks for a tap.
            if !waiting.isEmpty { confirmCard(waiting) }
            MonthStepper(month: $month, allowsFuture: true, spread: true)
            TileGrid {
                Tile(label: "Coming in", value: store.format(totals.income),
                     sub: String(localized: "\(totals.incomeCount) payments"), valueColor: Organic.s700)
                Tile(label: "Bills", value: store.format(totals.bills), sub: String(localized: "\(totals.billCount) bills"))
                Tile(label: "Subscriptions", value: store.format(totals.subscriptions),
                     sub: String(localized: "\(totals.subscriptionCount) services"))
                Tile(label: "Still to pay", value: store.format(totals.stillToPay),
                     sub: totals.stillToPayWaiting > 0 ? String(localized: "\(store.format(totals.stillToPayWaiting)) of it to confirm")
                                                       : String(localized: "This month"))
            }
            if filter == .all || filter == .subscriptions, let ask = renewingSoon {
                renewalCard(ask)
            }
        } trailing: {
            // Two rows: side by side on a phone the switch cut the fourth
            // chip down to "I", with nothing to say more was there.
            FilterChips(options: [Filter.all, .bills, .subscriptions, .income], selection: $filter) { f in
                switch f {
                case .all: Text("All")
                case .bills: Text("Bills")
                case .subscriptions: Text("Subscriptions")
                case .income: Text("Income")
                }
            }
            SegmentedTabs(options: [Shape.list, .calendar], selection: $view, compact: true) {
                switch $0 { case .list: "List"; case .calendar: "Calendar" }
            }
            switch view {
            case .list: list(shown)
            case .calendar: calendar(store.recurringCalendar(month: month).mapValues { $0.filter(matches) }.filter { !$0.value.isEmpty })
            }
            HelpText("Subscriptions are the ones you could cancel.")
        }
        .sheet(item: $editing) { RecurringSheetView(entry: $0) }
        // A day picked in one month is not a day in the next: the 31st held
        // into a 30-day month listed the 31st's (empty) day under the 30th.
        .onChange(of: month) { day = nil }
    }

    private func matches(_ d: Finance.RecurringDue) -> Bool { matches(kind: d.kind) }

    private func matches(kind: Finance.RecurringKind) -> Bool {
        switch filter {
        case .all: return true
        case .bills: return kind == .bill
        case .subscriptions: return kind == .subscription
        case .income: return kind == .income
        }
    }

    /// A subscription renewing within four days that has not been asked
    /// about this month.
    private var renewingSoon: Recurring? {
        store.subscriptions.first { s in
            Finance.nextOccurrence(s, after: .now).timeIntervalSinceNow < 86_400 * 4
                && (s.lastAsked.map { $0.timeIntervalSinceNow < -86_400 * 25 } ?? true)
        }
    }

    /// Asked before it renews, never cancelled for you: Mochi asks, the
    /// service is cancelled where it was bought.
    private func renewalCard(_ ask: Recurring) -> some View {
        let next = Finance.nextOccurrence(ask, after: .now)
        let days = max(0, Calendar.book.dateComponents([.day], from: Calendar.book.startOfDay(for: .now), to: next).day ?? 0)
        return Card(fill: Organic.warnSoft) {
            HStack(alignment: .top, spacing: Organic.Space.m) {
                Image(systemName: "bell").font(Organic.valueStrong).foregroundStyle(Organic.warn)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(ask.name) renews \(next.formatted(.dateTime.day().month(.abbreviated))). Still using it?")
                        .font(Organic.rowValue).foregroundStyle(Organic.text)
                    // A yearly one renews once, at its yearly price.
                    Text(verbatim: (ask.month != nil
                                    ? (ask.paidBy.isEmpty ? String(localized: "\(store.format(ask.amount)) a year")
                                                          : String(localized: "\(store.format(ask.amount)) a year on \(ask.paidBy)"))
                                    : (ask.paidBy.isEmpty ? String(localized: "\(store.format(ask.amount)) a month")
                                                          : String(localized: "\(store.format(ask.amount)) a month on \(ask.paidBy)")))
                                   + ", " + (days == 1 ? String(localized: "tomorrow") : String(localized: "in \(days) days")))
                        .font(Organic.caption).foregroundStyle(Organic.n700)
                }
            }
            HStack(spacing: 8) {
                PrimaryButton(title: "Keep it") { store.answerStillUsing(ask, keep: true) }
                SecondaryButton(title: "I’ve cancelled it", style: .warm) { store.answerStillUsing(ask, keep: false) }
            }
            .padding(.top, 10)
        }
    }

    /// What has come due and the user has not said happened: salary, bills,
    /// card payments, plan debits. Nothing is booked on
    /// its own (decision #40), so a balance moves only from a tap here.
    private func confirmCard(_ items: [Transaction]) -> some View {
        VStack(alignment: .leading, spacing: Organic.Space.s) {
            ListHeading(title: "To confirm", trailing: String(localized: "\(items.count) items"))
            Card(padding: .list) {
                ForEach(Array(items.enumerated()), id: \.element.confirmKey) { i, t in
                    // At an accessibility text size the button goes under the
                    // row: beside it, the name was left a word's width and broke
                    // mid-word.
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
                        : AnyLayout(HStackLayout(spacing: Organic.Space.m))
                    layout {
                        ListRow(title: t.merchant, sub: confirmLine(t), value: store.signed(t.kind == .move ? -t.amount : t.amount),
                                valueColor: t.kind == .income ? Organic.s700 : Organic.text)
                        // "Mark paid", not "Paid": a bare "Paid" beside the row read
                        // as its state, not as the button that books it.
                        MiniButton(title: t.kind == .income ? "Received" : "Mark paid", style: .accent) {
                            withAnimation(.easeOut(duration: 0.2)) { store.confirmSchedule(t) }
                        }
                        .padding(.bottom, typeSize.isAccessibilitySize ? Organic.Space.row : 0)
                    }
                    .overlay(alignment: .top) { if i > 0 { Hairline() } }
                }
            }
            HelpText("Salary and bills are a plan until you say the money moved. Each tap books it on its day.")
        }
    }

    /// "Fri 23 Oct · into SMBC": the day it was due and the account it moves.
    private func confirmLine(_ t: Transaction) -> String {
        let day = t.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let place: String
        switch t.kind {
        case .income: place = String(localized: "into \(t.account)")
        case .move: place = String(localized: "from \(t.account)")
        default: place = store.isCard(t.account) ? String(localized: "on \(t.account)") : t.account
        }
        return day + " · " + place
    }

    @ViewBuilder private func list(_ items: [Finance.RecurringDue]) -> some View {
        // Waiting ones sit in To confirm above, not twice — `toConfirm` goes
        // by the business day, so a salary moved to the Friday before is
        // already there. The heading adds up these rows, under the filter.
        let totals = Finance.recurringTotals(items)
        let upcoming = items.filter { !$0.done && !$0.toConfirm }
        let done = items.filter(\.done)
        SectionHeader(title: "Upcoming",
                      subtitle: "\(upcoming.count) left · \(store.format(totals.upcomingOut)) out · \(store.format(totals.upcomingIn)) in",
                      isOpen: adding) { adding.toggle() }
        if adding { RecurringAddForm { adding = false } }
        if items.isEmpty {
            Card { EmptyNote("Nothing here this month. Add salary, rent, bills and subscriptions with the + above.") }
        }
        if !upcoming.isEmpty { rows(upcoming) }
        if !done.isEmpty {
            ListHeading(title: "Done this month", trailing: store.format(totals.paid))
            rows(done)
        }
        // A paused line moves no money, so no month lists it; without this
        // group it could never be resumed or deleted again.
        let paused = store.pausedRecurring.filter { filter == .all || matches(kind: Finance.kind(of: $0)) }
        if !paused.isEmpty {
            ListHeading(title: "Paused", trailing: String(localized: "\(paused.count) items"))
            Card(padding: .list) {
                ForEach(Array(paused.enumerated()), id: \.element.id) { i, r in
                    Button { editing = r } label: {
                        ListRow(title: r.name, sub: pausedDetail(r), value: store.format(r.amount),
                                valueColor: Organic.n600, chevron: true)
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .top) { if i > 0 { Hairline() } }
                }
            }
        }
    }

    /// "Subscription · the 12th": what it was and when it used to come.
    private func pausedDetail(_ r: Recurring) -> String {
        var parts: [String] = []
        switch Finance.kind(of: r) {
        case .income: parts.append(String(localized: "Income"))
        case .bill: parts.append(String(localized: "Bill"))
        case .subscription: parts.append(String(localized: "Subscription"))
        }
        if let m = r.month { parts.append(Calendar.book.monthSymbols[max(0, min(11, m - 1))]) }
        parts.append(String(localized: "the \(ordinal(r.day))"))
        return parts.joined(separator: " · ")
    }

    private func rows(_ items: [Finance.RecurringDue], kind: Bool = false) -> some View {
        Card(padding: .list) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, d in
                Button { editing = d.recurring } label: {
                    ListRow(title: d.recurring.name, sub: detail(d, kind: kind),
                            value: store.signed(d.amount),
                            valueColor: d.kind == .income ? Organic.s700 : Organic.text,
                            mark: dateMark(d, moneyDay: kind))
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { Hairline() } }
            }
        }
    }

    /// The day on a calendar leaf in the colour of its kind; today says so,
    /// and a day gone by is grey. Under the calendar the leaf is the day the
    /// money moves, the day it sits under; the list keeps the day typed.
    private func dateMark(_ d: Finance.RecurringDue, moneyDay: Bool = false) -> LeadMark {
        let cal = Calendar.book
        let day = moneyDay ? d.paidOn : d.date
        let today = cal.isDateInToday(day)
        let top = today ? String(localized: "Today") : day.formatted(.dateTime.weekday(.abbreviated))
        let ink = d.done ? Organic.n600 : tint(d.kind)
        return LeadMark(glyph: .dated(top, cal.component(.day, from: day)), tint: d.done ? Organic.n200 : ink.opacity(0.14), ink: ink, size: 40)
    }

    /// "Subscription · on Rakuten Card"; the calendar's day list also says
    /// what kind a bill is, because nothing else on it does.
    private func detail(_ d: Finance.RecurringDue, kind: Bool = false) -> String {
        let r = d.recurring
        var parts: [String] = []
        if r.business == true, d.kind != .income { parts.append(String(localized: "Business")) }
        if d.kind == .subscription { parts.append(String(localized: "Subscription")) }
        if kind && d.kind == .bill { parts.append(String(localized: "Bill")) }
        // The calendar's day list sits under the day the money moves; say the
        // day typed ("moved from Sun 20"), with its month when it was another.
        if kind && d.moved {
            let sameMonth = Calendar.book.isDate(d.date, equalTo: d.paidOn, toGranularity: .month)
            let typed = sameMonth ? d.date.formatted(.dateTime.weekday(.abbreviated).day())
                                  : d.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
            parts.append(String(localized: "moved from \(typed)"))
        }
        if let m = r.month {
            parts.append(String(localized: "yearly"))
            parts.append(Calendar.book.monthSymbols[max(0, min(11, m - 1))])
        }
        if !r.paidBy.isEmpty {
            if d.kind == .income { parts.append(String(localized: "into \(r.paidBy)")) }
            else { parts.append(store.isCard(r.paidBy) ? String(localized: "on \(r.paidBy)") : r.paidBy) }
        }
        return parts.joined(separator: " · ")
    }

    private func tint(_ k: Finance.RecurringKind) -> Color {
        switch k {
        case .income: return Organic.s700
        case .bill: return Organic.a700
        case .subscription: return Organic.chartColor(5)
        }
    }

    /// Dotted on the business day the money moves, as To confirm dates it:
    /// a bill dotted on its Sunday said nothing was due on the Monday, and
    /// one moved into the next month is that month's dot (decision #53).
    @ViewBuilder private func calendar(_ byDay: [Int: [Finance.RecurringDue]]) -> some View {
        Card {
            CalendarMonth(month: month,
                          marks: byDay.mapValues { $0.map { tint($0.kind) } },
                          labels: Finance.recurringIncomeByDay(byDay).mapValues { "+" + store.shortWithSymbol($0) },
                          net: Finance.recurringNetByDay(byDay), short: store.shortWithSymbol,
                          selected: $day)
            Hairline().padding(.top, 8)
            ChartLegend(.init("Bill", .dot, Organic.a700), .init("Subscription", .dot, Organic.chartColor(5)), .init("Income", .dot, Organic.s700))
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
        if let day {
            let picked = byDay[day] ?? []
            let date = Finance.date(day: day, in: month)
            let away = Calendar.book.dateComponents([.day], from: Calendar.book.startOfDay(for: .now), to: date).day ?? 0
            SectionHeader(title: "\(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))",
                          subtitle: "\(String(localized: "\(picked.count) items")) · \(away > 0 ? String(localized: "in \(away) days") : away == 0 ? String(localized: "today") : String(localized: "\(-away) days ago"))",
                          isOpen: adding) { adding.toggle() }
            if adding { RecurringAddForm { adding = false } }
            if picked.isEmpty { Card { EmptyNote("Nothing fixed on this day.") } } else { rows(picked, kind: true) }
        }
    }
}

/// A new fixed item: income, a bill or a subscription, its day and what pays
/// it. Ends in a line saying where the money will show up — a card-paid bill
/// surprises people, because nothing leaves on its own day.
struct RecurringAddForm: View {
    @Environment(Store.self) private var store
    let done: () -> Void
    @State private var name = ""
    @State private var amount = 0
    @State private var income = false
    @State private var dayInput: Int?
    @State private var paidBy = ""
    @State private var category = "other"
    @State private var month: Int?
    @State private var business: Bool?

    /// 0 while blank or outside 1–31: the preview then asks for the day
    /// rather than 32 quietly becoming the 31st.
    private var day: Int { dayOfMonth(dayInput) ?? 0 }

    var body: some View {
        Card {
            Text(month == nil ? (income ? "New monthly income" : "New monthly bill")
                              : (income ? "New yearly income" : "New yearly bill"))
                .font(Organic.title).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Button { income = false; if category == "salary" { category = "other" } } label: {
                        Chip(label: Text("Bill"), selected: !income, tint: Organic.a600)
                    }.buttonStyle(.plain)
                    // Income lands in a wallet; a card picked for a bill does not carry over.
                    Button { income = true; category = "salary"; if store.isCard(paidBy) { paidBy = "" } } label: {
                        Chip(label: Text("Income"), selected: income, tint: Organic.s600)
                    }.buttonStyle(.plain)
                }
                FormField(income ? "What it is (Salary)" : "What it is (Rent, Netflix…)", text: $name)
                HStack(spacing: 8) {
                    MoneyField(month == nil ? "Amount a month" : "Amount a year", value: $amount)
                    NumberField(income ? "Pay day" : "Payment day", value: $dayInput).frame(width: 110)
                }
                RepeatsPicker(month: $month)
                if !income {
                    ChipPicker(label: "Kind", options: Recurring.expenseCategories, selection: category,
                               display: { Text(Recurring.categoryName($0)) }) { category = $0 }
                    BusinessSwitch(business: $business)
                }
                if !store.payers(income: income).isEmpty {
                    ChoiceOrText(label: income ? "Lands in" : "Paid with", options: store.payers(income: income), selection: paidBy) { paidBy = $0 }
                }
                Text(preview).font(Organic.meta).foregroundStyle(Organic.n600)
                HStack {
                    Spacer()
                    AddPill {
                        guard !name.isEmpty, amount > 0, day > 0 else { return }
                        store.addRecurring(Recurring(name: name, amount: amount, kind: income ? "income" : "expense",
                                                     category: category, day: day, paidBy: paidBy, month: month,
                                                     business: income ? nil : business))
                        done()
                    }
                    .disabled(name.isEmpty || amount <= 0 || day <= 0)
                }
            }
        }
    }

    private var preview: LocalizedStringKey {
        if name.isEmpty { return "Type what it is." }
        if dayInput != nil, day == 0 { return "Days of the month run 1–31." }
        if amount <= 0 { return "Type the amount." }
        if day <= 0 { return "Type the day." }
        if let month {
            let name = RepeatsPicker.monthName(month)
            if income { return "\(store.format(amount)) arrives on the \(ordinal(day)) of \(name) each year; the forecast counts it from that day." }
            if store.isCard(paidBy) { return "Goes onto \(paidBy)’s statement after the \(ordinal(day)) of \(name); cash leaves on the card’s due day." }
            return "\(store.format(amount)) leaves cash on the \(ordinal(day)) of \(name) each year."
        }
        if income { return "\(store.format(amount)) arrives on the \(ordinal(day)); the forecast counts it from that day." }
        if store.isCard(paidBy) { return "Goes onto \(paidBy)’s next statement; cash leaves on the card’s due day, not on the \(ordinal(day))." }
        return "\(store.format(amount)) leaves cash on the \(ordinal(day)) every month."
    }
}

/// Marks a fixed cost as a cost of selling: every payment it books, past and
/// to come, then counts in net profit (`Finance.isBusiness`). Left alone it
/// stays not said, so Reports asks rather than taking a switch nobody
/// touched for an answer.
struct BusinessSwitch: View {
    @Binding var business: Bool?
    var body: some View {
        ToggleRow(title: Text("Business cost"), detail: Text("Each payment counts in your net profit, earlier ones too"),
                  isOn: Binding(get: { business == true }, set: { business = $0 }))
    }
}

private extension Transaction {
    /// The same schedule on the same day is one row, whatever id this copy
    /// of the proposal was given.
    var confirmKey: String { "\(scheduleID ?? id)@\(date.timeIntervalSince1970)" }
}
