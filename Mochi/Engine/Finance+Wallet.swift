import Foundation

/// What Money says beside each place money is kept or owed: what an
/// account is for (salary lands here, it pays that card), whether it runs
/// short and by when to move money in, when a marketplace balance has to be
/// withdrawn, what each card and plan takes next. The figures are the
/// forecast's (`events`, `accountForecast`, `transfersNeeded`), read one
/// account at a time.
extension Finance {
    /// How far ahead the Wallet looks for a gap: past the next salary and
    /// every card's next debit.
    static let walletHorizonDays = 45

    struct AccountNote: Identifiable {
        var id: String { wallet.id }
        let wallet: Wallet
        let balance: Int
        /// Regular income paid into it ("Salary").
        let incomes: [String]
        /// Cards and plans debited from it.
        let pays: [String]
        /// The first debit it cannot cover, and by how much.
        let shortBy: Int?
        let shortOn: Date?
        /// The last business day a move from another account lands in time.
        let moveBy: Date?
        /// A marketplace balance: the last day to ask for the withdrawal so it
        /// lands before `forDebit`, the last debit of the account it goes to.
        let withdrawBy: Date?
        let forDebit: Date?
        /// Whose debit `forDebit` is (a card, a plan, a bill), so the row can
        /// name it instead of a bare day of the month.
        var forDebitName: String? = nil
    }

    /// Every wallet, largest balance first.
    static func accountNotes(_ data: AppData, today: Date = .now) -> [AccountNote] {
        let cal = Calendar.book
        let end = cal.date(byAdding: .day, value: walletHorizonDays, to: today)!
        let walks = accountForecast(data, to: end, today: today)
        let moves = transfersNeeded(data, to: end, today: today)
        let list = events(data, from: today, to: end)
        return data.wallets.map { w in
            let incomes = (data.recurring ?? []).filter { $0.active && $0.isIncome && $0.paidBy == w.name }.map(\.name)
            let pays = data.cards.filter { $0.payFrom == w.name }.map(\.name)
                + (data.installments ?? []).filter { $0.payFrom == w.name && !$0.isSettled(on: today) }.map(\.name)
            let short = walks[w.name]?.first { $0.balanceAfter < 0 }
            var withdrawBy: Date?, forDebit: Date?, forDebitName: String?
            // Only a balance that would leave something once the fee is paid
            // has a day to be asked for by.
            if w.isMarketplace, balance(of: w, data) > (w.payoutFee ?? 0), let plan = withdrawal(of: w, data, events: list.filter { $0.kind != .payout }, today: today) {
                withdrawBy = plan.by; forDebit = plan.target.date; forDebitName = plan.target.label
            }
            return AccountNote(wallet: w, balance: balance(of: w, data), incomes: incomes, pays: pays,
                               shortBy: short.map { -$0.balanceAfter }, shortOn: short?.date,
                               moveBy: moves.first { $0.to == w.name }?.deadline,
                               withdrawBy: withdrawBy, forDebit: forDebit, forDebitName: forDebitName)
        }
        .sorted { $0.balance > $1.balance }
    }

    /// When a marketplace balance has to be withdrawn: asked for on `by`, in
    /// the account it withdraws to on `lands`, the business days later, and
    /// before `target`, the debit it is for.
    struct Withdrawal {
        let by: Date
        let lands: Date
        let target: ScheduledEvent
    }

    /// The one plan the forecast and Wallet's note both read, so Home and
    /// Wallet name the same day. It aims at the first debit the account
    /// cannot pay without it, else its last debit in `events` (debits before
    /// that one are paid either way). When it is too late for the debit it
    /// aims at, it is asked for today and is for the first debit after it
    /// lands; the earlier one stays short. `events` holds no payouts.
    static func withdrawal(of w: Wallet, _ data: AppData, events: [ScheduledEvent], today: Date) -> Withdrawal? {
        let day = Calendar.book.startOfDay(for: today)
        let n = w.payoutDays ?? 3
        guard w.isMarketplace, let to = w.payoutTo else { return nil }
        let mine = events.filter { $0.account == to }.sorted { $0.date < $1.date }
        let debits = mine.filter { $0.amount < 0 }
        // The first of the last day's debits, so the note names the card
        // before a bill falling the same day.
        guard let lastDay = debits.last?.date, let last = debits.first(where: { $0.date == lastDay }) else { return nil }
        var running = data.wallets.first { $0.name == to }.map { balance(of: $0, data) } ?? 0
        var short: ScheduledEvent?
        for e in mine {
            running += e.amount
            if e.amount < 0, running < 0 { short = e; break }
        }
        let target = short ?? last
        let by = BusinessCalendar.latestStart(businessDays: n, arrivingBy: target.date)
        if by >= day {
            return Withdrawal(by: by, lands: BusinessCalendar.adding(businessDays: n, to: by), target: target)
        }
        let lands = BusinessCalendar.adding(businessDays: n, to: day)
        guard let later = debits.first(where: { $0.date > lands }) else { return nil }
        return Withdrawal(by: day, lands: lands, target: later)
    }

    /// One card as Wallet lists it: the statement still to pay and when,
    /// and what is charged but not billed yet.
    struct CardLine: Identifiable {
        var id: String { card.id }
        let card: CreditCard
        let statement: Int
        let due: Date
        let unbilled: Int
    }

    /// Soonest debit first; a card with nothing to pay sinks to the bottom.
    static func cardLines(_ data: AppData, today: Date = .now) -> [CardLine] {
        data.cards.map { c in
            let cy = cycle(for: c, data, today: today)
            let open = cy.owedStatement > 0
            return CardLine(card: c, statement: cy.owedStatement, due: open ? cy.statementDue : cy.unbilledDue, unbilled: cy.unbilled)
        }
        .sorted { ($0.statement > 0 ? 0 : 1, $0.due) < ($1.statement > 0 ? 0 : 1, $1.due) }
    }

    /// What a card has been charged on no statement yet, one transaction a
    /// row, for the card's page: the list to hold against the statement when
    /// it comes. `total` is what the rows add up to, counted the way the
    /// cycle counts its charges, so a refund takes off and a payment into the
    /// card is not a row at all.
    struct CardCharges {
        /// The last closing, or without a closing day the day the typed
        /// figure was read.
        let since: Date
        /// The first day the rows can fall on, which is what a page prints
        /// ("Charged 1 Dec – today"): the day after the closing, whose own
        /// charges are on its statement, or the day the figure was read.
        let firstDay: Date
        /// The closing that ends this cycle; nil without a closing day.
        let closes: Date?
        /// Newest first.
        let transactions: [Transaction]
        let total: Int
        /// The book kept transactions before this window, so the page can
        /// step back to the one before it.
        var hasEarlier = false
    }

    /// The window is the one `cycle` reads its unbilled charges from. Without
    /// a closing day the statement is taken as closing today, so the window
    /// starts where the typed figure was read instead: those charges are on
    /// top of it (`cycle`'s `typedFrom`), and an empty list would hide them.
    ///
    /// `cyclesBack` steps the page back (decision D3 of the inner-screen
    /// plan): 1 is the statement that closed last, 2 the one before. A card
    /// without a closing day has no cycles to step through, so it steps by
    /// calendar month instead.
    static func cardCharges(for card: CreditCard, _ data: AppData, cyclesBack: Int = 0, today: Date = .now) -> CardCharges {
        let cy = cycle(for: card, data, today: today)
        let cal = Calendar.book
        var since = cy.lastClosing, first = cy.unbilledFrom
        var end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: today))!
        var closes: Date? = card.closingDay == nil ? nil : cy.nextClosing
        if cyclesBack > 0 {
            if let closingDay = card.closingDay {
                // A closing day's own charges are on the statement it closes.
                let close = date(day: closingDay, in: cal.date(byAdding: .month, value: -(cyclesBack - 1), to: cy.lastClosing)!)
                since = date(day: closingDay, in: cal.date(byAdding: .month, value: -1, to: close)!)
                first = cal.date(byAdding: .day, value: 1, to: since)!
                end = cal.date(byAdding: .day, value: 1, to: close)!
                closes = close
            } else {
                let month = cal.dateInterval(of: .month, for: cal.date(byAdding: .month, value: -cyclesBack, to: today)!)!
                since = month.start; first = month.start; end = month.end
            }
        } else if card.closingDay == nil, let start = data.ledgerStart {
            since = cal.startOfDay(for: card.statementDate ?? start)
            first = since
        }
        let rows = transactions(data)
            .filter { $0.account == card.name && $0.date >= first && $0.date < end }
            .sorted { $0.date > $1.date }
        return CardCharges(since: since, firstDay: first, closes: closes,
                           transactions: rows, total: charges(on: card, from: first, before: end, data),
                           hasEarlier: data.ledgerStart.map { first > cal.startOfDay(for: $0) } ?? false)
    }

    /// One account's month for its page (`WalletDetailView`, decision #52):
    /// every transaction that touches it since the first of the month, and
    /// what they put in and took out. A move counts on both of its ends, as
    /// `effect(on:)` counts it — a top-up from the bank is money out of the
    /// bank and into PayPay — and a correction counts too, so in less out is
    /// what the balance did this month.
    struct WalletMonth {
        let from: Date
        /// Newest first.
        let transactions: [Transaction]
        let moneyIn: Int
        let moneyOut: Int
        /// The book kept transactions before this month, so the page's
        /// stepper can go back to it.
        var hasEarlier = false
    }

    /// `month` is any day of the month to list (the page's stepper); nil, or
    /// this month, runs to today, never past it.
    static func walletMonth(_ wallet: Wallet, _ data: AppData, month: Date? = nil, today: Date = .now) -> WalletMonth {
        let cal = Calendar.book
        let shown = cal.dateInterval(of: .month, for: month ?? today)!
        let from = shown.start
        let end = min(shown.end, cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: today))!)
        let name = wallet.name
        let rows = transactions(data)
            .filter { ($0.account == name || ($0.kind == .move && $0.toAccount == name)) && $0.date >= from && $0.date < end }
            .sorted { $0.date > $1.date }
        var moneyIn = 0, moneyOut = 0
        for t in rows {
            let signed = t.kind == .move ? (t.toAccount == name ? t.amount : 0) - (t.account == name ? t.amount : 0) : t.amount
            if signed > 0 { moneyIn += signed } else { moneyOut -= signed }
        }
        return WalletMonth(from: from, transactions: rows, moneyIn: moneyIn, moneyOut: moneyOut,
                           hasEarlier: data.ledgerStart.map { from > cal.startOfDay(for: $0) } ?? false)
    }

    /// One account's next weeks on its own page (decision D3 of the
    /// inner-screen plan): each dated thing that moves it, with what it holds
    /// after, its lowest point, and the move that keeps it above zero when
    /// one is needed. The rows are the forecast's (`events`), read for one
    /// account, over the Wallet's horizon, so the page and the account's
    /// row on Wallet name the same day.
    struct AccountComingUp {
        struct Row: Identifiable {
            var id: String { event.id }
            let event: ScheduledEvent
            /// What the account walked (`account`) holds after it; nil for a
            /// charge onto a card, which moves no cash on its own day.
            let balanceAfter: Int?
        }
        /// The cash account the rows are walked through: the wallet itself,
        /// or the account a card is paid from. nil for a card paid from
        /// nowhere set.
        let account: String?
        /// Soonest first.
        let rows: [Row]
        /// The account's lowest point over the window; nil when nothing
        /// moves it.
        let lowest: AccountDay?
        /// The move that keeps it from going below zero.
        let move: TransferSuggestion?
    }

    static func comingUp(of wallet: Wallet, _ data: AppData, today: Date = .now) -> AccountComingUp {
        let end = Calendar.book.date(byAdding: .day, value: walletHorizonDays, to: today)!
        let list = events(data, from: today, to: end).filter { $0.account == wallet.name }
        return walk(wallet.name, list, data, to: end, today: today) { _ in true }
    }

    /// A card's next weeks: each debit of its statements, with what the
    /// account it is paid from holds after, and the bills that will be
    /// charged to it. A card-paid bill is not cash on its own day, so its
    /// row has no balance.
    static func comingUp(of card: CreditCard, _ data: AppData, today: Date = .now) -> AccountComingUp {
        let cal = Calendar.book
        let end = cal.date(byAdding: .day, value: walletHorizonDays, to: today)!
        let day = cal.startOfDay(for: today)
        let debits = events(data, from: today, to: end).filter { $0.kind == .card && $0.label == card.name }
        var charges: [ScheduledEvent] = []
        for r in (data.recurring ?? []) where r.active && !r.isIncome && r.paidBy == card.name {
            for date in scheduleDates(day: r.day, after: day, through: end, shift: shift(for: r, data), where: { recurs(r, on: $0) }) {
                charges.append(ScheduledEvent(date: date, label: r.name, detail: String(localized: "Charged to the card"),
                                              amount: -r.amount, kind: .bill))
            }
        }
        guard let from = card.payFrom, !from.isEmpty else {
            let rows = (debits + charges).sorted { $0.date < $1.date }.map { AccountComingUp.Row(event: $0, balanceAfter: nil) }
            return AccountComingUp(account: nil, rows: rows, lowest: nil, move: nil)
        }
        let mine = Set(debits.map(\.id))
        let walked = walk(from, events(data, from: today, to: end).filter { $0.account == from }, data, to: end, today: today) { mine.contains($0.id) }
        let rows = (walked.rows + charges.map { AccountComingUp.Row(event: $0, balanceAfter: nil) })
            .sorted { $0.event.date < $1.event.date }
        return AccountComingUp(account: from, rows: rows, lowest: walked.lowest, move: walked.move)
    }

    /// `account`'s balance through `list` (its events), keeping the rows
    /// `shows` picks; the lowest point is over every event, shown or not.
    private static func walk(_ account: String, _ list: [ScheduledEvent], _ data: AppData, to end: Date, today: Date,
                             shows: (ScheduledEvent) -> Bool) -> AccountComingUp {
        guard let w = data.wallets.last(where: { $0.name == account }), !w.isMarketplace else {
            return AccountComingUp(account: account, rows: [], lowest: nil, move: nil)
        }
        let cal = Calendar.book
        var balance = Finance.balance(of: w, data)
        var rows: [AccountComingUp.Row] = []
        var lowest: AccountDay?
        // Money in before money out on the same day, and the lowest point
        // read from each day's close, as `accountForecast` reads it: a salary
        // and a debit on one business day dipped below zero between them in
        // an unstable sort, and the page said "Lowest −¥X" in red while the
        // Wallet row and the move suggestion saw no gap.
        let sorted = list.sorted {
            let a = cal.startOfDay(for: $0.date), b = cal.startOfDay(for: $1.date)
            return a != b ? a < b : $0.amount > $1.amount
        }
        for (i, e) in sorted.enumerated() {
            balance += e.amount
            if shows(e) { rows.append(.init(event: e, balanceAfter: balance)) }
            let day = cal.startOfDay(for: e.date)
            let lastOfDay = i == sorted.count - 1 || cal.startOfDay(for: sorted[i + 1].date) != day
            guard lastOfDay else { continue }
            let total = sorted.filter { cal.startOfDay(for: $0.date) == day }.reduce(0) { $0 + $1.amount }
            if balance < (lowest?.balanceAfter ?? .max) { lowest = AccountDay(date: e.date, amount: total, balanceAfter: balance) }
        }
        let move = lowest.map { $0.balanceAfter < 0 } == true
            ? transfersNeeded(data, to: end, today: today).first { $0.to == account } : nil
        return AccountComingUp(account: account, rows: rows, lowest: lowest, move: move)
    }

    /// What every instalment plan debits inside the interval. A closed plan
    /// debits nothing, and the debits still ahead stop at what the plan still
    /// owes, as the forecast stops them — "¥0 still to pay · ¥18,658 in
    /// December" said both at once.
    static func installmentDebits(_ data: AppData, in interval: DateInterval, today: Date = .now) -> Int {
        let day = Calendar.book.startOfDay(for: today)
        return (data.installments ?? []).filter { !$0.closed }.reduce(0) { sum, p in
            var left = p.remaining(on: today)
            var total = 0
            for k in 0..<p.months where interval.holds(p.dueDate(at: k)) {
                if p.dueDate(at: k) <= day { total += p.amount(at: k); continue }
                let a = min(p.amount(at: k), left)
                total += a
                left -= a
            }
            return sum + total
        }
    }
}

extension Finance {
    /// The year's first monthly reading, which `netWorthChangeThisYear`
    /// measures from: "since January".
    static func firstReadingThisYear(_ data: AppData, today: Date = .now) -> Date? {
        let cal = Calendar.book
        let year = cal.component(.year, from: today)
        return (data.snapshots ?? []).filter { cal.component(.year, from: $0.date) == year }.map(\.date).min()
    }
}

extension Finance {
    /// Every card's statement still to pay, and what is charged on no
    /// statement yet: the Credit cards heading.
    struct CardTotals: Equatable {
        var statement = 0
        var unbilled = 0
    }

    static func cardTotals(_ data: AppData, today: Date = .now) -> CardTotals {
        cardLines(data, today: today).reduce(into: CardTotals()) {
            $0.statement += $1.statement
            $0.unbilled += $1.unbilled
        }
    }
}
