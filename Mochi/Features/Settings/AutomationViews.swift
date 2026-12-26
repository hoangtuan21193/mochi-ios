import SwiftUI
import UserNotifications

// MARK: - Rules

/// Rules: a shop or a place decides the category, so the same choice is not
/// made twice. What the user picks on a transaction always wins.
struct RulesView: View {
    @Environment(Store.self) private var store
    @State private var contains = ""
    @State private var category = ""
    @State private var ask = false
    @State private var deleting: Rule?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                Text("Mochi fills these in so you don’t pick them again").font(Organic.caption).foregroundStyle(Organic.n600)
                if let s = suggestion {
                    Button { store.addRule(s) } label: {
                        Banner(text: "You put \(s.contains) in \(SpendingCategory.shown(s.category)) three times. Always?", action: "Make a rule",
                               symbol: "wand.and.stars", tone: .info)
                    }
                    .buttonStyle(.plain)
                }
                ListHeading(title: "Your rules", trailing: String(localized: "used this month"))
                Card(padding: .list) {
                    if store.rules.isEmpty { EmptyNote("No rules yet. Mochi suggests one once a shop has had the same category three times.") }
                    ForEach(Array(store.rules.enumerated()), id: \.element.id) { i, r in
                        HStack {
                            ListRow(title: r.placeName.isEmpty ? String(localized: "Shop has “\(r.contains)”") : String(localized: "At \(r.placeName)"),
                                    sub: r.ask ? String(localized: "Ask every time") : metaLine(SpendingCategory.shown(r.category), r.account ?? ""),
                                    value: "\(store.ruleUsesThisMonth(r))×", valueColor: Organic.n600,
                                    mark: LeadMark(glyph: .symbol(r.latitude != nil ? "mappin" : "text.magnifyingglass"), tint: Organic.infoSoft, ink: Organic.info))
                            RemoveButton(label: String(localized: "Remove this rule")) { deleting = r }
                        }
                        .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    }
                }
                Card {
                    Text("New rule").font(Organic.title)
                    FormField("When the shop contains", text: $contains).padding(.top, 6)
                    Toggle("Ask every time", isOn: $ask).font(Organic.body).tint(Organic.accent).padding(.top, 6)
                    HelpText("For shops that sell everything, like Amazon.")
                    if !ask {
                        ChipPicker(label: "Category", options: store.spendingCategories.map(\.name), selection: category,
                                   display: { Text(verbatim: SpendingCategory.shown($0)) }) { category = $0 }
                            .padding(.top, 6)
                    }
                    HelpText("Applies to new transactions and to the ones already here without a category. Your own edits always win over a rule.")
                        .padding(.top, 6)
                    PrimaryButton(title: "Add rule") {
                        guard !contains.isEmpty, ask || !category.isEmpty else { return }
                        store.addRule(Rule(contains: contains, category: category, ask: ask))
                        contains = ""; category = ""; ask = false
                    }
                    .padding(.top, 8)
                }
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .pageTitle("Rules")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete this rule?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { r in
            Button("Delete", role: .destructive) { store.deleteRule(r); deleting = nil }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: { _ in
            Text("New spends that match it are no longer filled in. The ones it already filled keep what it set.")
        }
    }

    private var suggestion: Rule? {
        let merchants = Set(store.transactions.map(\.merchant))
        return merchants.lazy.compactMap { store.suggestedRule(for: $0) }.first
    }

}

// MARK: - Notifications

/// Local notifications: worked out on the phone, scheduled on the phone.
/// About selling and whether the cards are covered. Every one says the figure
/// and what to do; none says "you overspent".
struct NotificationsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.openURL) private var openURL
    @State private var prefs = NotificationPrefs()
    @State private var status: UNAuthorizationStatus?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                Text("Worked out on your device · nothing sent to a server").font(Organic.caption).foregroundStyle(Organic.n600)
                // iOS asks once and never again, so the question waits for a
                // tap here rather than firing as the page opens.
                if status == .notDetermined {
                    Button { Task { await allow() } } label: {
                        Banner(text: "Mochi has not been allowed to send notifications yet.", action: "Allow",
                               symbol: "bell", tone: .info)
                    }
                    .buttonStyle(.plain)
                } else if status == .denied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button { openURL(url) } label: {
                        Banner(text: "Notifications are off for Mochi in your device’s Settings.", action: "Settings",
                               symbol: "bell.slash", tone: .warn)
                    }
                    .buttonStyle(.plain)
                }
                ListHeading(title: "Selling")
                Card(padding: .list) {
                    // Nothing waits to be shipped unless orders are followed.
                    ToggleRow(title: Text("Orders to ship"),
                              detail: store.tracksOrders ? Text("The next morning at 9:00, while any are waiting")
                                                         : Text("Turn on Follow each order under Orders and costs first"),
                              isOn: $prefs.toShip, enabled: store.tracksOrders)
                    toggle("Old stock", "When something has been in stock over \(Finance.staleDays) days", $prefs.staleStock)
                    toggle("Check your prices", "Every 3 months, for what is in stock", $prefs.worthReminder)
                    toggle("Weekly check-in", "Sunday 20:00", $prefs.weeklyCheckin)
                    RowButton(padded: false, action: { router.checkin = true }) {
                        ListRow(title: String(localized: "Open this week’s check-in"), chevron: true)
                    }
                }
                ListHeading(title: "Cards and cash")
                Card(padding: .list) {
                    toggle("Card and plan payments", "3 days before · with cash left after", $prefs.payments, first: true)
                    toggle("Short of cash", "When an account will run short, and the morning a move is due", $prefs.shortfall)
                    toggle("Subscription renews", "3 days before", $prefs.subscriptions)
                }
                ListHeading(title: "Buying")
                Card(padding: .list) {
                    toggle("Large spend", "Anything over \(store.format(prefs.largeSpendOver)) · a chance to add it to stock", $prefs.largeSpend, first: true)
                    toggle("Warranty ends", "30 days before", $prefs.warranty)
                }
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .pageTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { prefs = store.notificationPrefs }
        .onChange(of: prefs) { _, p in
            // The book's copy, not the default the page drew first: loading
            // it in is not the user switching anything on.
            let old = store.notificationPrefs
            guard p != old else { return }
            store.setNotificationPrefs(p)
            // Only switching a notice on is a reason to ask iOS; switching
            // one off reschedules what is already allowed.
            let switchedOn = Self.switches.contains { !old[keyPath: $0] && p[keyPath: $0] }
            Task {
                await Notifier.schedule(for: store, ask: switchedOn)
                status = await Notifier.status()
            }
        }
        .task {
            await Notifier.schedule(for: store, ask: false)
            status = await Notifier.status()
        }
    }

    private static let switches: [KeyPath<NotificationPrefs, Bool>] =
        [\.payments, \.shortfall, \.largeSpend, \.subscriptions, \.weeklyCheckin, \.warranty, \.worthReminder,
         \.staleStock, \.toShip]

    private func allow() async {
        await Notifier.schedule(for: store, ask: true)
        status = await Notifier.status()
    }

    private func toggle(_ title: LocalizedStringKey, _ sub: LocalizedStringKey, _ on: Binding<Bool>, first: Bool = false) -> some View {
        ToggleRow(title: Text(title), detail: Text(sub), isOn: on)
            .overlay(alignment: .top) { if !first { Hairline() } }
    }
}

// MARK: - Weekly check-in

/// A minute on Sunday: what the week's selling made, whether the cards are
/// covered, what waits to be done, and the entries waiting for a category (one
/// tap each). Missing a week piles nothing up.
struct WeeklyCheckinView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let cal = Calendar.book
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now))!
        let week = DateInterval(start: cal.date(byAdding: .day, value: -7, to: end)!, end: end)
        let review = store.transactions.filter(\.needsReview).sorted { $0.date > $1.date }
        let renewing = store.subscriptions.filter { Finance.nextOccurrence($0, after: .now) < .now.addingTimeInterval(86_400 * 7) }
        let stock = stockRows
        SheetScaffold(title: "Your week") {
            result(store.businessResult(in: week), week)
            // The same sentence Home and Siri say; nothing while covered.
            if let short = store.cardRoundLine {
                Card(fill: Organic.a100) {
                    Text("Cards to pay").font(Organic.title).foregroundStyle(Organic.a900)
                    Text(verbatim: short).font(Organic.value).foregroundStyle(Organic.a900).padding(.top, 2)
                }
            }
            if !stock.isEmpty || !renewing.isEmpty {
                ListHeading(title: "To do")
                Card(padding: .list) {
                    ForEach(stock, id: \.symbol) { row in
                        RowButton(first: row.symbol == stock.first?.symbol, padded: false,
                                  action: { dismiss(); router.openStock(filter: row.filter) }) {
                            ListRow(title: row.title, mark: LeadMark(glyph: .symbol(row.symbol), tint: Organic.n200, ink: Organic.n700), chevron: true)
                        }
                    }
                    ForEach(renewing) { s in
                        ListRow(title: String(localized: "\(s.name) renews \(Finance.nextOccurrence(s, after: .now).formatted(.dateTime.day().month(.abbreviated)))"),
                                sub: String(localized: "\(store.format(s.amount)) · still using it?"),
                                mark: LeadMark(glyph: .symbol("bell"), tint: Organic.n200, ink: Organic.n700))
                            .overlay(alignment: .top) { if !stock.isEmpty || s.id != renewing.first?.id { Hairline() } }
                    }
                }
            }
            if !review.isEmpty {
                ListHeading(title: "\(review.count) to review")
                Card(padding: .list) {
                    ForEach(Array(review.prefix(8).enumerated()), id: \.element.id) { i, t in
                        VStack(alignment: .leading, spacing: 6) {
                            TransactionRow(t: t)
                            FlowRow(spacing: 6) {
                                ForEach(suggestions(for: t), id: \.self) { c in
                                    Button { store.markReviewed(t, category: c) } label: {
                                        Chip(label: Text(verbatim: SpendingCategory.shown(c)), selected: c == t.category)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.leading, 48).padding(.bottom, 8)
                        }
                        .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    }
                }
            }
            PrimaryButton(title: "Done for this week") { store.finishCheckin(); dismiss() }
            HelpText("Missed a week? Nothing piles up: next Sunday shows the same short list.")
        }
    }

    private func result(_ r: Finance.BusinessResult, _ week: DateInterval) -> some View {
        Card {
            Text("Profit \(week.start.formatted(.dateTime.day().month(.abbreviated))) – \(week.end.addingTimeInterval(-1).formatted(.dateTime.day().month(.abbreviated)))")
                .font(Organic.captionStrong).foregroundStyle(Organic.n600)
            // As Home says a month: no ¥0 for a week with neither a sale nor a
            // cost, and no row that is nothing.
            if !r.isEmpty {
                Text(verbatim: store.signed(r.profit)).font(Organic.hero)
                    .foregroundStyle(r.profit < 0 ? Organic.a700 : r.profit > 0 ? Organic.s700 : Organic.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            if r.sold == 0 { EmptyNote("Nothing sold this week.") }
            if r.sold > 0 {
                LineRow(label: "Sales", value: store.format(r.sales))
                LineRow(label: "Goods", value: store.signed(-r.goods))
                if r.feesAndPostage != 0 { LineRow(label: "Fees and postage", value: store.signed(-r.feesAndPostage)) }
            }
            if r.refunds != 0 { LineRow(label: "Refunds", value: store.signed(-r.refunds)) }
            if r.expenses != 0 { LineRow(label: "Business expenses", value: store.signed(-r.expenses)) }
        }
    }

    /// The stock Home's To do counts, under the same symbols, each with the
    /// list it opens; nothing for a count of none.
    private var stockRows: [(title: String, filter: Finance.StockFilter, symbol: String)] {
        let t = store.sellerToDo
        return (t.toShip > 0 ? [(String(localized: "\(t.toShip) to ship"), .toShip, "shippingbox")] : [])
            + (t.unlisted > 0 ? [(String(localized: "\(t.unlisted) not listed yet"), .unlisted, "tag")] : [])
            + (t.stale > 0 ? [(String(localized: "\(t.stale) over \(Finance.staleDays) days in stock"), .stale, "clock")] : [])
    }

    /// The category it is probably, then the two most used.
    private func suggestions(for t: Transaction) -> [String] {
        var out: [String] = []
        if !t.category.isEmpty { out.append(t.category) }
        let used = Dictionary(grouping: store.transactions.filter { !$0.category.isEmpty }, by: \.category)
            .sorted { $0.value.count > $1.value.count }.map(\.key)
        for c in used where !out.contains(c) && out.count < 3 { out.append(c) }
        if out.count < 3 { out += store.spendingCategories.map(\.name).filter { !out.contains($0) }.prefix(3 - out.count) }
        return out
    }
}

// MARK: - Local notifications

/// 10:00 on the next 1 January, April, July or October.
private func nextQuarter(after date: Date, _ cal: Calendar) -> Date? {
    var c = cal.dateComponents([.year, .month], from: date)
    let m = c.month ?? 1
    let start = ((m - 1) / 3 + 1) * 3 + 1
    if start > 12 { c.year = (c.year ?? 0) + 1; c.month = 1 } else { c.month = start }
    c.day = 1; c.hour = 10
    return cal.date(from: c)
}

/// Schedules what the preferences ask for, from the same figures the screens
/// show. Replaces everything it scheduled before each time. The app calls it
/// on becoming active and on leaving (`ask: false`), so payment notices keep
/// coming past the first six and carry today's amounts; only the
/// Notifications screen and a reminder button ask for permission.
enum Notifier {
    /// The shortfall last notified, so a reschedule does not say it again.
    private static let shortfallKey = "notifier.shortfall"
    /// Moves the user asked "Remind me" for: kept so a reschedule, which
    /// clears everything first, puts them back with shortfall alerts off.
    private static let movesKey = "notifier.moves"

    /// 09:00 on the move's last day, the time `schedule` uses; nil once that
    /// has passed or the move is already late, when a reminder would never come.
    static func reminderTime(for m: Finance.TransferSuggestion, now: Date = .now) -> Date? {
        guard !m.isLate,
              let at = Calendar.book.date(bySettingHour: 9, minute: 0, second: 0, of: m.deadline),
              at > now else { return nil }
        return at
    }

    /// Schedules this one move's reminder and says whether it was added:
    /// the button says "Reminder set" only when one is.
    static func remind(move m: Finance.TransferSuggestion, store: Store) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true,
              let at = reminderTime(for: m) else { return false }
        do {
            try await center.add(moveRequest(m, at: at, store: store))
        } catch { return false }
        var asked = UserDefaults.standard.stringArray(forKey: movesKey) ?? []
        if !asked.contains(m.id) { asked.append(m.id) }
        UserDefaults.standard.set(asked, forKey: movesKey)
        return true
    }

    private static func moveRequest(_ m: Finance.TransferSuggestion, at: Date, store: Store) -> UNNotificationRequest {
        let c = UNMutableNotificationContent()
        c.title = String(localized: "Move \(store.format(m.amount)) to \(m.to) today")
        c.body = String(localized: "\(m.debitLabel) takes \(store.format(m.debitAmount)) from \(m.to) on \(m.debitDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))). Move it from \(m.from).")
        let comps = Calendar.book.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        return UNNotificationRequest(identifier: "move-\(m.id)", content: c,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }

    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    @discardableResult
    static func schedule(for store: Store, ask: Bool = true) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted: Bool
        if ask {
            granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        } else {
            let status = await center.notificationSettings().authorizationStatus
            granted = status == .authorized || status == .provisional
        }
        guard granted else { return false }
        center.removeAllPendingNotificationRequests()
        let p = store.notificationPrefs
        let cal = Calendar.book
        func add(_ id: String, _ title: String, _ body: String, at date: Date) {
            guard date > .now else { return }
            let c = UNMutableNotificationContent()
            c.title = title; c.body = body
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            center.add(UNNotificationRequest(identifier: id, content: c,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)),
                       withCompletionHandler: nil)
        }
        if p.payments {
            for day in store.paymentsDue.prefix(6) where day.amount < 0 {
                let at = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day.date.addingTimeInterval(-86_400 * 3)) ?? day.date
                add("pay-\(day.id.timeIntervalSince1970)",
                    String(localized: "\(day.names.formatted(.list(type: .and))) in 3 days"),
                    String(localized: "\(store.format(-day.amount)) leaves on \(day.date.formatted(.dateTime.day().month(.abbreviated))).") + " " + store.balanceAfterLine(day),
                    at: at)
            }
        }
        // Said once per shortfall: every reschedule used to send it again a
        // minute later, the same figure each time the app came to the front.
        let shortKey = store.shortfall.map { "\($0.amount)@\(Int($0.from.timeIntervalSince1970))" }
        if p.shortfall, let s = store.shortfall, let shortKey, UserDefaults.standard.string(forKey: shortfallKey) != shortKey {
            // Measured from the reserve (decision #45), so with one set the
            // bank may still pay every payment: say which floor is missed.
            let before = s.from.formatted(.dateTime.day().month(.abbreviated))
            let reserve = store.data.safetyBuffer
            add("short", String(localized: "Short by \(store.format(s.amount))"),
                reserve > 0
                    ? String(localized: "Payments before \(before) leave less than your \(store.format(reserve)) safety reserve.")
                    : String(localized: "Payments before \(before) need that much more in the bank."),
                at: .now.addingTimeInterval(60))
            UserDefaults.standard.set(shortKey, forKey: shortfallKey)
        } else if shortKey == nil {
            UserDefaults.standard.removeObject(forKey: shortfallKey)
        }
        // A move between your own accounts, on the morning of its last day:
        // every one with shortfall alerts on, else the ones asked for.
        let moves = store.transfersNeeded
        let asked = Set(UserDefaults.standard.stringArray(forKey: movesKey) ?? [])
        for m in moves where p.shortfall || asked.contains(m.id) {
            if let at = reminderTime(for: m) { try? await center.add(moveRequest(m, at: at, store: store)) }
        }
        // A move no longer needed is forgotten.
        UserDefaults.standard.set(Array(asked.intersection(moves.map(\.id))), forKey: movesKey)
        if p.subscriptions {
            for s in store.subscriptions.prefix(10) {
                let next = Finance.nextOccurrence(s, after: .now)
                add("sub-\(s.id)", String(localized: "\(s.name) renews in 3 days"),
                    String(localized: "\(store.format(s.amount)) on \(s.paidBy). Still using it?"),
                    at: cal.date(bySettingHour: 9, minute: 0, second: 0, of: next.addingTimeInterval(-86_400 * 3)) ?? next)
            }
        }
        if p.weeklyCheckin {
            var comps = DateComponents(); comps.weekday = 1; comps.hour = 20
            let c = UNMutableNotificationContent()
            c.title = String(localized: "Your week in a minute")
            c.body = String(localized: "What selling made, what is waiting to be done, and \(store.reviewCount) to review.")
            try? await center.add(UNNotificationRequest(identifier: "checkin", content: c,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)))
        }
        if p.warranty {
            for item in store.unsold {
                guard let until = item.warrantyUntil else { continue }
                add("war-\(item.id)", String(localized: "\(item.name): cover ends in 30 days"),
                    String(localized: "Worth a check before \(until.formatted(date: .abbreviated, time: .omitted))."),
                    at: until.addingTimeInterval(-86_400 * 30))
            }
        }
        // The next morning while anything waits: opening the app puts it off
        // to the morning after, and shipping the last one stops it.
        let waiting = store.tracksOrders ? store.stock(.toShip) : []
        if p.toShip, !waiting.isEmpty,
           let next = cal.nextDate(after: .now, matching: DateComponents(hour: 9, minute: 0), matchingPolicy: .nextTime) {
            add("ship", String(localized: "Orders to ship: \(waiting.count)"),
                waiting.prefix(3).map(\.name).joined(separator: ", "), at: next)
        }
        // The next few days only: iOS keeps 64 notices an app, and coming back
        // to Mochi schedules the ones after.
        if p.staleStock {
            for day in store.turningStale().prefix(8) {
                guard let first = day.items.first else { continue }
                add("stale-\(Int(day.date.timeIntervalSince1970))",
                    day.items.count == 1 ? String(localized: "\(first.name): over \(Finance.staleDays) days in stock")
                                         : String(localized: "\(day.items.count) items have been in stock over \(Finance.staleDays) days"),
                    day.items.count == 1 ? String(localized: "It cost \(store.format(first.cost)). A lower price, or another place to sell, may move it.")
                                         : String(localized: "A lower price, or another place to sell, may move them."),
                    at: cal.date(bySettingHour: 10, minute: 0, second: 0, of: day.date) ?? day.date)
            }
        }
        // On the first of each quarter, so rescheduling does not push it on.
        let toSell = store.stockForCash.count
        if p.worthReminder, toSell > 0, let next = nextQuarter(after: .now, cal) {
            add("worth", String(localized: "Are your prices still right?"),
                String(localized: "In stock: \(toSell). Prices move: update what each would bring."),
                at: next)
        }
        return true
    }
}

// MARK: - Automatic capture

/// Settings › Automatic capture: the two Shortcuts automations that book a
/// spend with nobody typing it (decisions #32, #42). iOS lets no app make an
/// automation, so each page walks through making it, opens Shortcuts, and
/// reads the last spend it booked to say whether the setup works — the
/// automation itself runs where nobody sees it.
struct AutomaticCaptureView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                HelpText("Read on your device. Mochi never signs in to a bank or card, so nothing breaks when they change their website.")
                Card(padding: .list) {
                    row(String(localized: "Apple Pay"), .applePay, "wave.3.right", 2, first: true) { ApplePayCaptureView() }
                    row(String(localized: "Card emails"), .email, "envelope", 4, first: false) { CardEmailCaptureView() }
                }
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .pageTitle("Automatic capture")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row<D: View>(_ title: String, _ source: TransactionSource, _ symbol: String, _ color: Int, first: Bool,
                              @ViewBuilder destination: @escaping () -> D) -> some View {
        let status = store.captureStatus(source)
        let broken = status.last == .noAmount || status.last == .noCard
        return NavigationLink(destination: destination) {
            ListRow(title: title, sub: Self.overview(status, source),
                    subColor: broken ? Organic.a700 : Organic.n600,
                    mark: LeadMark(glyph: .symbol(symbol), tint: Organic.chartColor(color).opacity(0.14), ink: Organic.chartColor(color), size: 32),
                    chevron: true)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { if !first { Hairline() } }
    }

    static func overview(_ s: Finance.CaptureStatus, _ source: TransactionSource) -> String {
        switch s.last {
        case nil: String(localized: "Not used yet")
        case .noAmount: String(localized: "The last tap came without an amount")
        case .noCard: String(localized: "The last tap came without a card")
        default: String(localized: "\(s.thisMonth) this month")
        }
    }
}

/// What the last spend an automation booked says, in one line: what it was
/// saved as, what To review is asking, or which Shortcuts field to fix.
struct CaptureStatusLine: View {
    let status: Finance.CaptureStatus
    let source: TransactionSource
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        switch status.last {
        case nil:
            HelpText(source == .applePay ? "No Apple Pay tap has reached Mochi yet." : "No card email has reached Mochi yet.")
        case .noAmount:
            Verdict(text: "The last tap came without an amount: set Amount to Shortcut Input › Amount", positive: false)
        case .noCard:
            Verdict(text: "The last tap came without a card: set Card to Shortcut Input › Card or Pass", positive: false)
        case let .saved(amount, merchant, category):
            let paid = store.format(amount), shop = Self.shop(merchant), shown = SpendingCategory.shown(category)
            Verdict(text: source == .applePay ? "Last tap: \(paid) at \(shop), saved as \(shown)"
                                              : "Last email: \(paid) at \(shop), saved as \(shown)")
        case let .waiting(amount, merchant, why):
            let paid = store.format(amount), shop = Self.shop(merchant), reason = Self.reason(why)
            // It points at To review, so it opens it: a line naming a place
            // to go and no way to get there sent the user hunting for the tab.
            RowButton(first: true, padded: false, action: { router.review() }) {
                ListRow(title: source == .applePay ? String(localized: "Last tap: \(paid) at \(shop)")
                                                   : String(localized: "Last email: \(paid) at \(shop)"),
                        sub: String(localized: "In To review: \(reason)"), chevron: true)
            }
        }
    }

    private static func shop(_ merchant: String) -> String {
        merchant.isEmpty ? String(localized: "a shop Wallet did not name") : merchant
    }

    private static func reason(_ why: Finance.CaptureStatus.Waiting) -> String {
        switch why {
        case .category: String(localized: "a new shop, so pick its category once and the next one there has it")
        case .account: String(localized: "pick the card or account it was paid from")
        case .rate: String(localized: "type the exchange rate there to count it")
        case .ruleAsks: String(localized: "a rule for this shop asks every time")
        case .look: String(localized: "check what was guessed")
        }
    }
}

/// The steps of one automation in a card, then Open Shortcuts.
private struct CaptureSetup<Notes: View>: View {
    let intro: LocalizedStringKey
    let source: TransactionSource
    let steps: [(LocalizedStringKey, LocalizedStringKey?)]
    @ViewBuilder var notes: Notes
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                HelpText(intro)
                // A waiting tap is a ListRow, which pads itself; in a padded
                // card it stood twice the height of any other row.
                let status = store.captureStatus(source)
                if case .waiting = status.last {
                    Card(padding: .list) { CaptureStatusLine(status: status, source: source) }
                } else {
                    Card { CaptureStatusLine(status: status, source: source) }
                }
                ListHeading(title: "Three steps, once in Shortcuts")
                Card(padding: .list) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                        NumberedStep(number: i + 1, title: s.0, detail: s.1)
                            .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    }
                }
                PrimaryButton(title: "Open Shortcuts", icon: "arrow.up.forward.app") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
                notes
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The Wallet automation (docs/setup-xcode.md §4): Amount, Merchant and Card
/// bound from Shortcut Input, Ask me off, Run Immediately.
struct ApplePayCaptureView: View {
    var body: some View {
        CaptureSetup(intro: "Each Apple Pay payment at a till becomes a spend, through a Shortcuts automation. iOS lets no app make one, so it is made by hand.",
                     source: .applePay,
                     steps: [("Automation › + › Wallet", "Choose every card, then Run Immediately, so it never stops to ask"),
                             ("Add the action Mochi › Add an Apple Pay spend", "Leave Ask me off: it saves on its own"),
                             ("Set Amount, Merchant and Card from Shortcut Input", "Tap a field, choose Shortcut Input, then tap it again for “Amount”, “Merchant” or “Card or Pass”")]) {
            ListHeading(title: "What Mochi fills in")
            Card(padding: .list) {
                ListRow(title: String(localized: "Amount and shop"), sub: String(localized: "From Apple Wallet"))
                ListRow(title: String(localized: "Account"), sub: String(localized: "The one you picked last time for this Wallet card"))
                    .overlay(alignment: .top) { Hairline() }
                ListRow(title: String(localized: "Category"), sub: String(localized: "A rule, or what you chose at this shop last time"))
                    .overlay(alignment: .top) { Hairline() }
            }
            HelpText("With all three known the spend is saved as done. A new shop, a card Mochi has not seen or a missing amount waits in To review, and what you pick there is used next time.")
            HelpText("Paying online or in an app does not run the automation. On iOS 27 the fields appear only when the Receive block at the top takes Transactions alone.")
        }
        .navigationTitle("Apple Pay")
        .pageHeader(Text("Apple Pay"))
    }
}

/// The Email automation: a card's カード利用のお知らせ, read on the phone by
/// `CardEmailParser`.
struct CardEmailCaptureView: View {
    var body: some View {
        CaptureSetup(intro: "Cards that email you after each use become spends, each waiting in To review for a check. The email is read on your device and goes nowhere else.",
                     source: .email,
                     steps: [("Automation › + › Email", "Sender: your card’s address, then Run Immediately"),
                             ("Add the action Mochi › Read a card email", nil),
                             ("Set Subject and Body from Shortcut Input", "Tap a field, choose Shortcut Input, then tap it again for Subject or Body")]) {
            HelpText(verbatim: String(localized: "Mochi reads emails from \(CardEmailParser.issuers.map(\.name).joined(separator: ", ")), in Apple’s Mail app."))
            HelpText("If Apple Pay already booked it (same day, card and amount), it is not booked twice.")
        }
        .navigationTitle("Card emails")
        .pageHeader(Text("Card emails"))
    }
}
