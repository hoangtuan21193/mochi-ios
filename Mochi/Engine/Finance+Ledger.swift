import Foundation

/// The ledger: balances worked out from transactions, what the schedules post
/// on their day, and what Spending reads. Pure like the rest
/// of `Finance` — the same book and the same day always give the same answer.
extension Finance {

    // MARK: - Transactions and balances

    static func transactions(_ data: AppData) -> [Transaction] { data.transactions ?? [] }

    /// A day before the book kept transactions. What happened then is inside
    /// the opening balances and the typed statements, so it is never counted
    /// again from a transaction or a schedule.
    static func isLegacy(_ date: Date, _ data: AppData) -> Bool {
        guard let start = data.ledgerStart else { return true }
        return date < Calendar.book.startOfDay(for: start)
    }

    /// What every transaction has done to one account, by name. A move takes
    /// from `account` and gives to `toAccount`; anything else changes
    /// `account` by its signed amount.
    static func effect(on name: String, _ data: AppData, through end: Date? = nil) -> Int {
        guard !name.isEmpty else { return 0 }
        return transactions(data).reduce(0) { sum, t in
            if let end, t.date > end { return sum }
            if t.kind == .move {
                return sum + (t.toAccount == name ? t.amount : 0) - (t.account == name ? t.amount : 0)
            }
            return sum + (t.account == name ? t.amount : 0)
        }
    }

    /// A wallet today: the balance it was given plus everything since.
    static func balance(of wallet: Wallet, _ data: AppData, through end: Date? = nil) -> Int {
        wallet.balance + effect(on: wallet.name, data, through: end)
    }

    /// What reaches the other account of a move: the amount less the bank's
    /// fee, which leaves the first account as a spend of its own. Nothing when
    /// the fee eats the amount, as `Store.transfer` then books no move.
    static func transferArrives(amount: Int, fee: Int) -> Int { max(0, amount - fee) }

    /// Both ends of a move before and after it is booked: the first account
    /// loses the whole amount (the move and its fee), the second gains what
    /// arrives. An account that is not a wallet reads as nothing held.
    struct MoveBalances: Equatable {
        let fromNow: Int, fromAfter: Int, toNow: Int, toAfter: Int
    }

    static func balancesAfterMove(from: String, to: String, amount: Int, fee: Int = 0, _ data: AppData) -> MoveBalances {
        func now(_ name: String) -> Int { data.wallets.first { $0.name == name }.map { balance(of: $0, data) } ?? 0 }
        let fromNow = now(from), toNow = now(to)
        return MoveBalances(fromNow: fromNow, fromAfter: fromNow - amount,
                            toNow: toNow, toAfter: toNow + transferArrives(amount: amount, fee: fee))
    }

    /// What a card was charged in [from, end): spending and belongings on it,
    /// less refunds, plus money moved out of it (a plan paid by card). A
    /// payment into the card is not a charge; `payments` counts those.
    /// Half-open, so a window can end at the start of the day after a closing
    /// and hold the whole closing day (`CardCycle.unbilledFrom`).
    static func charges(on card: CreditCard, from: Date, before end: Date, _ data: AppData) -> Int {
        transactions(data).reduce(0) { sum, t in
            guard t.date >= from, t.date < end else { return sum }
            if t.kind == .move { return sum + (t.account == card.name ? t.amount : 0) }
            return sum + (t.account == card.name ? -t.amount : 0)
        }
    }

    /// Everyday spending charged to a card in a window: spends and refunds
    /// that are neither a belonging nor a scheduled bill (`scheduleID`), so
    /// what the statement's living estimate stands for.
    static func livingCharges(on card: CreditCard, from: Date, before end: Date, _ data: AppData) -> Int {
        transactions(data).reduce(0) { sum, t in
            guard t.account == card.name, t.date >= from, t.date < end, t.scheduleID == nil,
                  t.kind == .spend || t.kind == .refund else { return sum }
            return sum - t.amount
        }
    }

    static func payments(to card: CreditCard, from: Date, before end: Date, _ data: AppData) -> Int {
        transactions(data).reduce(0) { sum, t in
            guard t.kind == .move, t.toAccount == card.name, t.date >= from, t.date < end else { return sum }
            return sum + t.amount
        }
    }

    /// Whether a recurring entry falls in the month of `date`. Monthly ones
    /// always do; a yearly one only in its month.
    static func recurs(_ r: Recurring, on date: Date) -> Bool {
        guard let m = r.month else { return true }
        return Calendar.book.component(.month, from: date) == m
    }

    /// How far a typed balance is from the book's figure. Booking this as an
    /// adjustment makes the two agree again.
    static func reconcile(_ wallet: Wallet, to typed: Int, _ data: AppData) -> Int {
        typed - balance(of: wallet, data)
    }

    // MARK: - Schedules to confirm

    /// How far back a schedule nobody confirmed is still offered. Older ones
    /// drop off: a salary two months unconfirmed was booked some other way,
    /// or never came, and either way the list should not grow forever.
    static let confirmWindowDays = 62

    /// How far a booked schedule's date can sit from the day it was due and
    /// still be that occurrence. A confirmed salary or bill keeps its schedule
    /// when its date is corrected in the editor; matched on the exact day, the
    /// day it left would be offered again. A week is wider than any business
    /// day shift and well short of the month between two occurrences.
    static let scheduleSlackDays = 7

    /// The days each schedule was booked on, by schedule id.
    static func bookedSchedules(_ data: AppData) -> [String: [Date]] {
        let cal = Calendar.book
        return transactions(data).reduce(into: [:]) { out, t in
            if let id = t.scheduleID { out[id, default: []].append(cal.startOfDay(for: t.date)) }
        }
    }

    /// Whether the occurrence of a schedule due on `day` is already in the book.
    static func isBooked(_ id: String, on day: Date, _ booked: [String: [Date]]) -> Bool {
        let d = Calendar.book.startOfDay(for: day)
        let slack = TimeInterval(scheduleSlackDays * 86_400)
        return booked[id]?.contains { abs($0.timeIntervalSince(d)) <= slack } ?? false
    }

    /// What the schedules would book and the book does not hold yet, day by
    /// day up to today: salary and bills from the Every month list, each
    /// card's payment on its due day, each instalment debit. Nothing is booked here or anywhere on its own — a schedule
    /// is a plan to follow, and money moves only when the user says it did
    /// (`Store.confirmSchedule`). Worked out on a copy of the book as if each
    /// were confirmed, so a card paid on the 10th sees the rent charged to it
    /// on the 5th. Nothing before `ledgerStart`, nothing older than the window,
    /// and nothing already booked (same schedule, within `scheduleSlackDays`)
    /// is offered.
    static func duePostings(_ data: AppData, through today: Date,
                            windowDays: Int = confirmWindowDays) -> [Transaction] {
        guard let start = data.ledgerStart else { return [] }
        let cal = Calendar.book
        let end = cal.startOfDay(for: today)
        let windowStart = cal.date(byAdding: .day, value: -windowDays, to: end)!
        var day = max(cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: start))!, windowStart)
        var working = data
        var out: [Transaction] = []
        let existing = bookedSchedules(data)
        var guardDays = 0
        while day < end, guardDays < 800 {
            day = cal.date(byAdding: .day, value: 1, to: day)!
            guardDays += 1
            var todays: [Transaction] = []
            func post(_ t: Transaction) {
                guard !isBooked(t.scheduleID ?? "", on: day, existing), t.amount != 0 else { return }
                todays.append(t)
            }
            let yesterday = cal.date(byAdding: .day, value: -1, to: day)!
            for r in (working.recurring ?? []) where r.active && !r.paidBy.isEmpty
                && !scheduleDates(day: r.day, after: yesterday, through: day, shift: shift(for: r, working),
                                  where: { recurs(r, on: $0) }).isEmpty {
                post(Transaction(date: day, amount: r.isIncome ? r.amount : -r.amount,
                                 kind: r.isIncome ? .income : .spend, account: r.paidBy,
                                 merchant: r.name,
                                 category: r.isIncome ? "" : SpendingCategory.forRecurring(r.category),
                                 scheduleID: r.id, source: .recurring))
            }
            for card in working.cards {
                // The due day itself may have been a weekend: the statement
                // leaves on the business day the cycle says, so ask it.
                guard let from = card.payFrom, !from.isEmpty, BusinessCalendar.isBusinessDay(day) else { continue }
                let c = cycle(for: card, working, today: yesterday)
                guard cal.isDate(c.statementDue, inSameDayAs: day) else { continue }
                // A card added after the book started has its typed figure for
                // a later closing; the cycle before it would stand that figure
                // for the older statement too and offer it a month early.
                if let anchor = statementAnchor(card, working), c.lastClosing < anchor { continue }
                post(Transaction(date: day, amount: c.owedStatement, kind: .move, account: from,
                                 toAccount: card.name, merchant: card.name,
                                 scheduleID: card.id, source: .schedule))
            }
            for plan in installments(working) where !plan.closed {
                guard let from = plan.payFrom, !from.isEmpty else { continue }
                for k in 0..<plan.months where cal.isDate(plan.dueDate(at: k), inSameDayAs: day) {
                    let amount = plan.debit(at: k)
                    guard amount > 0 else { continue }
                    post(Transaction(date: day, amount: amount, kind: .move, account: from,
                                     toAccount: plan.name, merchant: plan.lender.isEmpty ? plan.name : plan.lender,
                                     scheduleID: plan.id, source: .schedule))
                }
            }
            if !todays.isEmpty {
                working.transactions = transactions(working) + todays
                out += todays
            }
        }
        return out
    }

    // MARK: - Spending

    struct Share: Identifiable {
        var id: String { name }
        let name: String
        let amount: Int
        let count: Int
        let colorIndex: Int
        /// The category's symbol; a shop or a place has none and is drawn by its initials.
        var symbol: String? = nil
        /// Of the period's total, filled by `spendingSummary`.
        var percent: Int = 0
    }

    /// Money spent on living inside the interval, as a positive figure.
    /// Belongings, moves between your own accounts, income and adjustments
    /// are not spending; a split counts only your share.
    static func spending(_ data: AppData, in interval: DateInterval) -> Int {
        -transactions(data).filter { interval.holds($0.date) }.reduce(0) { $0 + $1.spendingAmount }
    }

    static func spendingByCategory(_ data: AppData, in interval: DateInterval) -> [Share] {
        let cats = data.spendingCategories ?? SpendingCategory.defaults
        return grouped(data, in: interval) { $0.category.isEmpty ? "Other" : $0.category }
            .map { name, list in
                Share(name: name, amount: -list.reduce(0) { $0 + $1.spendingAmount }, count: list.count,
                      colorIndex: cats.first { $0.name == name }?.colorIndex ?? 6,
                      symbol: cats.first { $0.name == name }?.symbol)
            }
            // A share that is only a refund nets below zero: a ring, a
            // column or a flow cannot draw it, so it drops out. The
            // headline total still nets it.
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
    }

    static func spendingByMerchant(_ data: AppData, in interval: DateInterval) -> [Share] {
        grouped(data, in: interval) { $0.merchant.isEmpty ? "Unnamed" : $0.merchant }
            // A dictionary's order changes from launch to launch; sorted, a
            // shop keeps its colour.
            .sorted { $0.key < $1.key }
            .enumerated()
            .map { i, pair in
                Share(name: pair.key, amount: -pair.value.reduce(0) { $0 + $1.spendingAmount },
                      count: pair.value.count, colorIndex: i % 7)
            }
            // A share that is only a refund nets below zero: a ring, a
            // column or a flow cannot draw it, so it drops out. The
            // headline total still nets it.
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
    }

    static func grouped(_ data: AppData, in interval: DateInterval,
                                by key: (Transaction) -> String) -> [String: [Transaction]] {
        Dictionary(grouping: transactions(data).filter { interval.holds($0.date) && $0.spendingAmount != 0 }, by: key)
    }

    /// What went into belongings inside the interval — shown beside Spending,
    /// never in it.
    static func belongingBuys(_ data: AppData, in interval: DateInterval) -> Int {
        -transactions(data).filter { $0.kind == .asset && interval.holds($0.date) }.reduce(0) { $0 + $1.amount }
    }

    struct MonthSpend: Identifiable {
        var id: Date { month }
        let month: Date
        let amount: Int
    }

    /// Spending month by month, oldest first, ending with this month.
    static func monthlySpending(_ data: AppData, months: Int = 6, today: Date = .now) -> [MonthSpend] {
        let cal = Calendar.book
        guard let this = cal.dateInterval(of: .month, for: today) else { return [] }
        return (0..<months).reversed().compactMap { back in
            guard let start = cal.date(byAdding: .month, value: -back, to: this.start),
                  let interval = cal.dateInterval(of: .month, for: start) else { return nil }
            return MonthSpend(month: start, amount: spending(data, in: interval))
        }
    }

    /// Transactions of one month or window, newest first — the one place a
    /// transaction list is filtered, so a list and its summary agree.
    static func transactions(_ data: AppData, in interval: DateInterval?, filter: TransactionFilter = .all,
                             search: String = "") -> [Transaction] {
        transactions(data)
            .filter { interval?.holds($0.date) ?? true }
            .filter { t in
                switch filter {
                case .all: return true
                case .review: return t.needsReview
                // The spends `businessResult` counts as not said.
                case .unsaid: return t.spendingAmount != 0 && isBusiness(t, data) == nil
                case .uncategorised: return t.kind == .spend && t.category.isEmpty
                case .belongings: return t.kind == .asset
                case .split: return t.myShare != nil
                }
            }
            .filter { matches($0, search: search) }
            .sorted { $0.date > $1.date }
    }

    /// Whether a transaction answers what was typed in Transactions' search:
    /// its shop, note, category and the accounts it moves between, so
    /// "PayPay" lists what that account paid (decision #47). Figures typed
    /// must each appear in the text or the amount.
    static func matches(_ t: Transaction, search: String) -> Bool {
        let q = searchKey(search)
        if q.isEmpty { return true }
        let name = searchKey([t.merchant, t.note, t.category, t.account, t.toAccount ?? ""].joined(separator: " "))
        for n in q.numbers where !name.numbers.contains(where: { $0.contains(n) }) && !String(abs(t.amount)).contains(n) { return false }
        return q.letters.isEmpty || name.letters.contains(q.letters)
    }

    enum TransactionFilter: String, CaseIterable { case all, review, unsaid, uncategorised, belongings, split }

    struct Flow {
        let income: Int
        let out: Int
        let count: Int
    }

    /// Money in and out of your accounts over the interval, moves left out:
    /// they are the same money changing pockets.
    static func flow(_ data: AppData, in interval: DateInterval) -> Flow {
        let list = transactions(data).filter { interval.holds($0.date) && $0.kind != .move && $0.kind != .adjustment }
        return Flow(income: list.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount },
                    out: -list.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount },
                    count: list.count)
    }

    /// One day of a transaction list: its rows, newest first as given, and
    /// what the day came to. Moves and corrections are left out of the total
    /// for the reason `flow` leaves them out.
    struct TransactionDay: Identifiable {
        var id: Date { day }
        let day: Date
        let rows: [Transaction]
        let total: Int
    }

    /// A filtered list cut into days, latest day first.
    static func days(_ list: [Transaction]) -> [TransactionDay] {
        let cal = Calendar.book
        return Dictionary(grouping: list) { cal.startOfDay(for: $0.date) }
            .map { day, rows in
                TransactionDay(day: day, rows: rows,
                               total: rows.filter { $0.kind != .move && $0.kind != .adjustment }.reduce(0) { $0 + $1.amount })
            }
            .sorted { $0.day > $1.day }
    }

    /// What is waiting for a category, and where it came from when it all
    /// came the same way — "3 came in from Apple Pay" says why they are
    /// there; a mix is only counted.
    struct ReviewQueue {
        let count: Int
        let source: TransactionSource?
        let uncategorised: Int
    }

    static func reviewQueue(_ data: AppData) -> ReviewQueue {
        let all = transactions(data)
        let waiting = all.filter(\.needsReview)
        let sources = Set(waiting.map(\.source))
        return ReviewQueue(count: waiting.count, source: sources.count == 1 ? sources.first : nil,
                           uncategorised: all.filter { $0.kind == .spend && $0.category.isEmpty }.count)
    }

    // MARK: - Pay period

    /// The month as salary sees it: from the last payday to the day before
    /// the next. With no salary entered, the calendar month.
    /// A payday is the day the money lands, not the day on the payslip: the
    /// 25th on a Saturday is paid Friday the 24th, and that Friday's spending
    /// is already the new period's (decision D8). So periods differ by a day
    /// or two; a salary on the 1st can even start a period in the month before.
    static func payPeriod(_ data: AppData, today: Date = .now) -> DateInterval {
        let cal = Calendar.book
        guard let s = payday(data) else { return cal.dateInterval(of: .month, for: today)! }
        let day = cal.startOfDay(for: today)
        // The landing days around today: a shift moves a payday back by days,
        // never a month, so the month before through two after hold both ends.
        let paydays = (-1...2).map { offset in
            BusinessCalendar.shift(date(day: s.day, in: cal.date(byAdding: .month, value: offset, to: day)!), .earlier)
        }
        let start = paydays.last { $0 <= day }!
        let end = paydays.first { $0 > start }!
        return DateInterval(start: start, end: end)
    }

    // MARK: - Belongings

    /// Whole months between two days, at least one once a month has begun.
    static func monthsHeld(from start: Date, to end: Date) -> Int {
        max(0, Calendar.book.dateComponents([.month], from: start, to: end).month ?? 0)
    }

    /// What a belonging really costs: what was paid less what it would fetch
    /// (or fetched), spread over the months it was owned. nil in its first
    /// month, when there is nothing to spread yet.
    static func realCostPerMonth(_ item: Item, today: Date = .now) -> Int? {
        let end = item.sale?.date ?? today
        let months = monthsHeld(from: item.boughtOn, to: end)
        guard months >= 1 else { return nil }
        let back = item.sale?.received ?? item.estimatedPrice
        return (item.cost - back) / months
    }

    /// What was paid less what the planned channel would bring now. Below
    /// zero the thing would make money, which a screen says as a gain rather
    /// than as a negative cost.
    static func costIfSoldNow(_ item: Item, channelName: String, _ data: AppData) -> Int {
        item.cost - netProceeds(item, channelName: channelName, data)
    }

    /// The accounts one owner can pay for a belonging from: their wallets,
    /// then their cards. Point wallets are never cash, so they are not here.
    static func purchaseAccounts(owner: String, _ data: AppData) -> [String] {
        data.wallets.filter { $0.ownerID == owner }.map(\.name)
            + data.cards.filter { $0.ownerID == owner }.map(\.name)
    }

    /// One person's accounts, for a list that says whose each one is.
    struct OwnerAccounts: Identifiable, Hashable {
        let id: String
        /// nil when the book no longer has that owner.
        let name: String?
        let wallets: [String]
        let cards: [String]
    }

    /// Every account that can pay, under its owner, in the book's order.
    /// An account whose owner is gone comes last under no name rather than
    /// not at all: it is still in the book and may still have paid.
    static func accountsByOwner(_ data: AppData) -> [OwnerAccounts] {
        let known = data.owners.map(\.id)
        func group(_ id: String, _ name: String?, _ belongs: (String) -> Bool) -> OwnerAccounts {
            OwnerAccounts(id: id, name: name,
                          wallets: data.wallets.filter { belongs($0.ownerID) }.map(\.name),
                          cards: data.cards.filter { belongs($0.ownerID) }.map(\.name))
        }
        return (data.owners.map { o in group(o.id, o.name) { $0 == o.id } }
                + [group("", nil) { !known.contains($0) }])
            .filter { !$0.wallets.isEmpty || !$0.cards.isEmpty }
    }

    /// The account a new belonging was most likely paid from: the last one
    /// that paid at this shop, else the last one that paid for any belonging,
    /// else the owner's first wallet. Only the owner's own accounts count, so
    /// a purchase on someone else's card is never proposed.
    static func usualPurchaseAccount(shop: String, owner: String, _ data: AppData) -> String {
        let mine = purchaseAccounts(owner: owner, data)
        // Items are added at the front, so of two bought the same day the
        // earlier index is the later purchase.
        let paid = data.items.enumerated()
            .filter { mine.contains($0.element.cardName) }
            .sorted { $0.element.boughtOn != $1.element.boughtOn
                ? $0.element.boughtOn > $1.element.boughtOn : $0.offset < $1.offset }
            .map(\.element)
        let key = shop.trimmingCharacters(in: .whitespaces).lowercased()
        if !key.isEmpty,
           let atShop = paid.first(where: { $0.boughtFrom.trimmingCharacters(in: .whitespaces).lowercased() == key }) {
            return atShop.cardName
        }
        return paid.first?.cardName ?? mine.first ?? ""
    }

    /// Where a sale's money lands unless the user says otherwise: the account
    /// the last sale on this channel paid into, else a wallet named after the
    /// channel (a Mercari sale lands in the Mercari balance), else the first
    /// wallet. A channel that pays in points lands in no account.
    static func saleAccount(channelName: String, _ data: AppData) -> String {
        if channel(named: channelName, data)?.isPoints == true { return "" }
        let wallets = data.wallets.map(\.name)
        if let last = (data.transactions ?? [])
            .filter({ $0.kind == .income && $0.itemID != nil && $0.merchant == channelName && wallets.contains($0.account) })
            .max(by: { $0.date < $1.date }) {
            return last.account
        }
        let key = channelName.lowercased()
        if !key.isEmpty, let named = wallets.first(where: { $0.lowercased().contains(key) }) { return named }
        return wallets.first ?? ""
    }

    /// Everything still owned, costing this much a month between them.
    static func belongingsMonthlyCost(_ data: AppData, today: Date = .now) -> Int {
        unsold(data).compactMap { realCostPerMonth($0, today: today) }.reduce(0, +)
    }

    /// A belonging picked off a receipt that paid for more: the item at its
    /// line's price, the rest still spending. No line, or one not below the
    /// total (a misread, or a slip of one thing), takes the whole receipt.
    static func receiptSplit(total: Int, line: Int?) -> (item: Int, rest: Int) {
        guard let line, line > 0, line < total else { return (total, 0) }
        return (line, total - line)
    }
    static func belongingsWorth(_ data: AppData) -> Int { unsold(data).reduce(0) { $0 + $1.estimatedPrice } }

    // MARK: - Subscriptions

    /// Subscriptions on the Every month list, soonest renewal first.
    // MARK: - Recurring, all of it

    /// What a fixed item is to the person paying it: money in, a bill that
    /// has to be paid, or a subscription that could be cancelled.
    enum RecurringKind: String, CaseIterable { case bill, subscription, income }

    static func kind(of r: Recurring) -> RecurringKind {
        if r.isIncome { return .income }
        return r.category == "subscription" ? .subscription : .bill
    }

    /// One fixed item on its day in a month.
    struct RecurringDue: Identifiable {
        let recurring: Recurring
        let date: Date
        let kind: RecurringKind
        /// The business day the money moves (`BusinessCalendar.shift`): a
        /// bank debit on a Sunday leaves on the Monday, salary on a Saturday
        /// lands on the Friday, a card-paid bill keeps its day.
        var paidOn: Date
        /// Its day has come and it is settled: confirmed into the book, or
        /// from before the book kept transactions, or with nowhere to book it.
        let done: Bool
        /// Its day has come and the user has not said it happened: it waits
        /// under To confirm and is still counted as to pay (decision #40).
        var toConfirm: Bool = false
        var id: String { recurring.id }
        /// Signed as it moves the money: income in, the rest out.
        var amount: Int { kind == .income ? recurring.amount : -recurring.amount }
        /// Whether the money moves on another day than the one typed.
        var moved: Bool { !Calendar.book.isDate(paidOn, inSameDayAs: date) }
    }

    /// Every active fixed item that falls in `month`, by date: monthly ones on
    /// their day (the 31st on a short month's last day), yearly ones only in
    /// their month. Paused ones are left out — they move no money.
    static func recurringDue(_ data: AppData, month: Date, today: Date = .now) -> [RecurringDue] {
        let cal = Calendar.book
        let start = cal.startOfDay(for: today)
        let window = cal.date(byAdding: .day, value: -confirmWindowDays, to: start)!
        let booked = bookedSchedules(data)
        return (data.recurring ?? []).filter { $0.active && recurs($0, on: month) }
            .map { r in
                let d = date(day: r.day, in: month)
                // The row keeps its day in this month; whether it has come and
                // whether it is booked go by the business day the money moves,
                // which can fall in the next or the previous month (a debit on
                // the 31st that is a Sunday leaves on the 1st).
                let moves = BusinessCalendar.shift(d, shift(for: r, data))
                // Offered for confirming exactly when `duePostings` would offer it.
                let waiting = moves <= start && !r.paidBy.isEmpty && moves > window
                    && data.ledgerStart.map { moves >= cal.startOfDay(for: $0) } == true
                    && !isBooked(r.id, on: moves, booked)
                return RecurringDue(recurring: r, date: d, kind: kind(of: r), paidOn: moves,
                                    done: moves <= start && !waiting, toConfirm: waiting)
            }
            .sorted { ($0.date, $0.recurring.name) < ($1.date, $1.recurring.name) }
    }

    /// The month's fixed items added up the way the Recurring page shows them.
    struct RecurringTotals: Equatable {
        var income = 0, bills = 0, subscriptions = 0
        /// How many lines of each kind the month holds: the tiles' subtitles,
        /// so they say what the book has rather than an example list.
        var incomeCount = 0, billCount = 0, subscriptionCount = 0
        /// Bills and subscriptions whose day has not come yet.
        var stillToPay = 0
        /// The part of `stillToPay` already waiting under To confirm, so the
        /// tile can say why it is more than the Upcoming heading's "out".
        var stillToPayWaiting = 0
        /// Income whose day has not come yet.
        var stillToCome = 0
        /// Items of any kind still to come, and what the ones gone by took.
        /// One waiting under To confirm is counted there, not here: the
        /// Upcoming heading said "4 left" above three rows.
        var leftCount = 0
        var paid = 0
        /// What the Upcoming rows add up to, out and in: the same rows
        /// `leftCount` counts. "Still to pay" keeps a bill waiting under To
        /// confirm, since it is still unpaid; the heading over the rows does
        /// not, or it said ¥95,780 out above rows that made ¥85,980.
        var upcomingOut = 0
        var upcomingIn = 0
    }

    /// A salary moved to the Friday before is `toConfirm` from that Friday
    /// (`recurringDue` judges by the business day), so nothing by id is
    /// needed here: an id-wide set hid this month's rent while last month's
    /// still waited under To confirm.
    static func recurringTotals(_ due: [RecurringDue]) -> RecurringTotals {
        var t = RecurringTotals()
        for d in due {
            switch d.kind {
            case .income: t.income += d.recurring.amount; t.incomeCount += 1
            case .bill: t.bills += d.recurring.amount; t.billCount += 1
            case .subscription: t.subscriptions += d.recurring.amount; t.subscriptionCount += 1
            }
            if d.kind != .income && !d.done { t.stillToPay += d.recurring.amount }
            if d.kind != .income && !d.done && d.toConfirm { t.stillToPayWaiting += d.recurring.amount }
            if d.kind != .income && d.done { t.paid += d.recurring.amount }
            if d.kind == .income && !d.done { t.stillToCome += d.recurring.amount }
            if !d.done && !d.toConfirm {
                t.leftCount += 1
                if d.kind == .income { t.upcomingIn += d.recurring.amount } else { t.upcomingOut += d.recurring.amount }
            }
        }
        return t
    }

    /// The Recurring calendar's month: each fixed item on the day its money
    /// moves (decision #53), as To confirm dates it. One whose business day
    /// falls in the next or the previous month is dotted there and not here:
    /// a debit typed for Thu 31 Dec, a bank holiday, leaves on Mon 4 Jan and
    /// is January's dot, and a salary typed for Sun 1 Mar lands on Fri 27 Feb.
    /// The list keeps every item in the month it was typed for.
    static func recurringCalendar(_ data: AppData, month: Date, today: Date = .now) -> [Int: [RecurringDue]] {
        let cal = Calendar.book
        let around = [-1, 0, 1].map { cal.date(byAdding: .month, value: $0, to: month)! }
        let moving = around.flatMap { recurringDue(data, month: $0, today: today) }
            .filter { cal.isDate($0.paidOn, equalTo: month, toGranularity: .month) }
        return Dictionary(grouping: moving) { cal.component(.day, from: $0.paidOn) }
            .mapValues { $0.sorted { $0.recurring.name < $1.recurring.name } }
    }

    /// Income landing on each day of the calendar, for its labels.
    static func recurringIncomeByDay(_ byDay: [Int: [RecurringDue]]) -> [Int: Int] {
        byDay.compactMapValues { items in
            let income = items.filter { $0.kind == .income }.reduce(0) { $0 + $1.recurring.amount }
            return income > 0 ? income : nil
        }
    }

    /// What each day of the calendar comes to, in less out, for a cell wide
    /// enough to say it (`Organic.calendarAmountsFrom`): a day whose items
    /// cancel out says nothing, as a day with none.
    static func recurringNetByDay(_ byDay: [Int: [RecurringDue]]) -> [Int: Int] {
        byDay.compactMapValues { items in
            let net = items.reduce(0) { $0 + ($1.kind == .income ? $1.recurring.amount : -$1.recurring.amount) }
            return net != 0 ? net : nil
        }
    }

    /// The lines paused with the chip or "I've cancelled it": they move no
    /// money, so no month lists them, and this is the one place they can be
    /// found again to resume or delete. By name.
    static func pausedRecurring(_ data: AppData) -> [Recurring] {
        (data.recurring ?? []).filter { !$0.active }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func subscriptions(_ data: AppData) -> [Recurring] {
        (data.recurring ?? []).filter { $0.active && !$0.isIncome && $0.category == "subscription" }
    }

    /// What one costs a month: a yearly one spread over twelve.
    static func monthlyEquivalent(_ r: Recurring) -> Int { r.month == nil ? r.amount : r.amount / 12 }

    static func subscriptionsMonthly(_ data: AppData) -> Int {
        subscriptions(data).reduce(0) { $0 + monthlyEquivalent($1) }
    }

    /// The next day a recurring entry lands, yearly ones in their month.
    static func nextOccurrence(_ r: Recurring, after today: Date) -> Date {
        var d = next(day: r.day, after: Calendar.book.startOfDay(for: today))
        var tries = 0
        while !recurs(r, on: d), tries < 13 { d = next(day: r.day, after: d); tries += 1 }
        return d
    }

    // MARK: - Rules and places

    /// The rule that fills in a transaction for this shop or this place: a
    /// place rule within its radius first, then the first shop rule whose
    /// words are in the merchant's name.
    static func rule(for merchant: String, latitude: Double? = nil, longitude: Double? = nil,
                     _ data: AppData) -> Rule? {
        let rules = data.rules ?? []
        if let lat = latitude, let lon = longitude {
            if let r = rules.first(where: { r in
                guard let rl = r.latitude, let ro = r.longitude else { return false }
                return distance(lat, lon, rl, ro) <= r.radius
            }) { return r }
        }
        let name = searchKey(merchant).letters
        guard !name.isEmpty else { return nil }
        return rules.first { r in
            let k = searchKey(r.contains).letters
            return !k.isEmpty && name.contains(k)
        }
    }

    /// Spends in `interval` that a rule matches and that still say what it
    /// sets: the category (when it sets one) and the account (when it sets
    /// one). A spend re-categorised by hand, or an asset bought at the same
    /// shop, matched the rule and was not its doing.
    static func ruleUses(_ rule: Rule, in interval: DateInterval, _ data: AppData) -> Int {
        transactions(data).filter { t in
            t.kind == .spend && interval.holds(t.date)
                && (rule.category.isEmpty || t.category == rule.category)
                && (rule.account.map { $0.isEmpty || $0 == t.account } ?? true)
                && Finance.rule(for: t.merchant, latitude: t.latitude, longitude: t.longitude, data)?.id == rule.id
        }.count
    }

    /// What the book already knows about an Apple Pay tap, so the Wallet
    /// automation can book it without asking. The category comes from a
    /// rule, then from the last spend at the same shop that the user looked
    /// at (one still in To review is a guess, not an answer); a rule set to
    /// ask says so and nothing is guessed. The account is the one the last
    /// tap Wallet named the same way was settled on — it beats matching the
    /// card's name, which is only a guess — and only a name still in the
    /// book, so a deleted card is not booked on. A rule's account is
    /// `Store.fill`'s, for when neither knows.
    struct TapGuess: Equatable {
        var category = ""
        var account = ""
        /// A rule for this shop says to ask every time.
        var asks = false
    }

    static func tapGuess(merchant: String, walletCard: String?, _ data: AppData) -> TapGuess {
        var g = TapGuess()
        let past = (data.transactions ?? []).filter { !$0.needsReview }.sorted { $0.date > $1.date }
        let accounts = Set(data.wallets.map(\.name) + data.cards.map(\.name))
        let rule = rule(for: merchant, data)
        if let rule {
            // A rule naming a category since deleted settles nothing: the tap
            // would be filed done under a name no list shows.
            let known = Set((data.spendingCategories ?? SpendingCategory.defaults).map(\.name))
            if rule.ask { g.asks = true } else if known.contains(rule.category) { g.category = rule.category }
        }
        let shop = searchKey(merchant).letters
        // A rule that only names the account leaves the category to history.
        if !g.asks, g.category.isEmpty, !shop.isEmpty,
           let before = past.first(where: { $0.kind == .spend && !$0.category.isEmpty && searchKey($0.merchant).letters == shop }) {
            g.category = before.category
        }
        if let card = walletCard?.trimmingCharacters(in: .whitespaces), !card.isEmpty,
           let before = past.first(where: { $0.walletCard == card && accounts.contains($0.account) }) {
            g.account = before.account
        }
        return g
    }

    /// The account the last settled spend at this shop was on, when the
    /// book still has it: what a spend told to Siri, which names no card,
    /// is paid from. Empty when the shop is new or its account is gone.
    static func usualAccount(atShop merchant: String, _ data: AppData) -> String {
        let shop = searchKey(merchant).letters
        guard !shop.isEmpty else { return "" }
        let accounts = Set(data.wallets.map(\.name) + data.cards.map(\.name))
        return (data.transactions ?? [])
            .filter { !$0.needsReview && $0.kind == .spend && accounts.contains($0.account) && searchKey($0.merchant).letters == shop }
            .max { $0.date < $1.date }?.account ?? ""
    }

    /// A tap is done on arrival only when nothing about it is a question:
    /// a figure, an account the book has, and a category nobody asked to be
    /// asked about. Anything less waits in To review.
    static func tapIsSettled(_ t: Transaction, asks: Bool) -> Bool {
        t.amount != 0 && !t.account.isEmpty && !t.category.isEmpty && !asks
    }

    /// A row in To review that "Looks right" can settle as it stands
    /// (decision #48): a figure, an account the book has, and a category the
    /// app guessed. One with a gap — no amount yet, no rate, an account the
    /// book does not know — has to be opened; accepting it would book ¥0 or
    /// a balance on nothing.
    static func canSettleAsIs(_ t: Transaction, _ d: AppData) -> Bool {
        t.needsReview && t.amount != 0 && !t.category.isEmpty
            && (d.wallets.contains { $0.name == t.account } || d.cards.contains { $0.name == t.account })
    }

    /// What an automation's last booking says about its setup
    /// (docs/design/automatic-capture.md). The automation runs where nobody
    /// sees it, so the only sign that a field was never bound in Shortcuts is
    /// the spend it left behind: a tap with no figure means Amount is not
    /// Shortcut Input › Amount, a tap with no Wallet card name means Card is
    /// not bound. Anything else that waits in To review is the book's
    /// question, not the setup's, and says which.
    struct CaptureStatus: Equatable {
        enum Waiting: Equatable { case category, account, rate, ruleAsks, look }
        enum Last: Equatable {
            case saved(amount: Int, merchant: String, category: String)
            case waiting(amount: Int, merchant: String, for: Waiting)
            case noAmount
            case noCard
        }
        /// nil: nothing has come in from it yet.
        var last: Last?
        /// How many it booked this calendar month.
        var thisMonth: Int
    }

    static func captureStatus(_ source: TransactionSource, _ data: AppData, today: Date = .now) -> CaptureStatus {
        let all = (data.transactions ?? []).filter { $0.source == source && $0.kind == .spend }
        let month = Calendar.book.dateInterval(of: .month, for: today)!
        let count = all.filter { month.holds($0.date) }.count
        guard let t = all.max(by: { $0.date < $1.date }) else { return CaptureStatus(last: nil, thisMonth: count) }
        let amount = -t.amount
        let last: CaptureStatus.Last
        if source == .applePay, t.amount == 0, t.foreignAmount == nil {
            last = .noAmount
        } else if source == .applePay, t.walletCard == nil, t.account.isEmpty {
            last = .noCard
        } else if !t.needsReview {
            last = .saved(amount: amount, merchant: t.merchant, category: t.category)
        } else {
            let why: CaptureStatus.Waiting =
                t.amount == 0 ? .rate
                : t.account.isEmpty ? .account
                : rule(for: t.merchant, data)?.ask == true ? .ruleAsks
                : t.category.isEmpty ? .category
                : .look
            last = .waiting(amount: amount, merchant: t.merchant, for: why)
        }
        return CaptureStatus(last: last, thisMonth: count)
    }

    /// A place the user has saved spending at before, near a point: the
    /// merchant, how many times, and what it usually costs. No map lookup —
    /// the book's own transactions are the only map.
    struct Place {
        let merchant: String
        let visits: Int
        let usualAmount: Int
        let category: String
        let account: String
    }

    /// A name for a spot from the book alone: a name already kept for a
    /// spend within `radius`, nearest first; otherwise the shop most often
    /// paid there. nil when nothing was ever saved near it.
    enum PlaceNameSource: Equatable { case saved, nearShop, maps }
    struct PlaceName: Equatable {
        let name: String
        let source: PlaceNameSource
    }

    static func placeName(near latitude: Double, _ longitude: Double, within radius: Double = 80,
                          _ data: AppData) -> PlaceName? {
        let named = transactions(data).compactMap { t -> (Double, String)? in
            guard let n = t.placeName, !n.isEmpty, let a = t.latitude, let o = t.longitude else { return nil }
            let d = distance(latitude, longitude, a, o)
            return d <= radius ? (d, n) : nil
        }
        if let nearest = named.min(by: { $0.0 < $1.0 }) { return PlaceName(name: nearest.1, source: .saved) }
        if let shop = place(near: latitude, longitude, within: radius, data) { return PlaceName(name: shop.merchant, source: .nearShop) }
        return nil
    }

    static func place(near latitude: Double, _ longitude: Double, within radius: Double = 80,
                      _ data: AppData) -> Place? {
        let near = transactions(data).filter { t in
            guard t.kind == .spend, let a = t.latitude, let o = t.longitude else { return false }
            return distance(latitude, longitude, a, o) <= radius
        }
        guard let top = Dictionary(grouping: near, by: \.merchant).max(by: { $0.value.count < $1.value.count }),
              !top.key.isEmpty else { return nil }
        let recent = top.value.sorted { $0.date > $1.date }
        let amounts = Dictionary(grouping: recent.prefix(12), by: \.amount).max { $0.value.count < $1.value.count }?.key ?? recent[0].amount
        return Place(merchant: top.key, visits: top.value.count, usualAmount: -amounts,
                     category: recent[0].category, account: recent[0].account)
    }

    /// Metres between two points, near enough for "the same shop".
    static func distance(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (lat2 - lat1) * .pi / 180, dLon = (lon2 - lon1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * atan2(sqrt(a), sqrt(1 - a))
    }

    // MARK: - Foreign currency

    /// A foreign amount in the book's currency at the rate the user typed.
    static func convert(_ foreign: Double, rate: Double) -> Int {
        guard rate > 0 else { return 0 }
        return Int((foreign / rate).rounded())
    }
}
