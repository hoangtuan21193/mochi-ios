import Foundation
import Observation

/// Single source of truth. Everything the UI reads is derived here so the
/// numbers can never disagree between screens.
@Observable
final class Store {
    var data: AppData

    /// The one book the app, Siri and the widgets' writer share. The app's
    /// scene holds it too, so an intent sees exactly what the screens show.
    static let shared = Store()

    /// Set by the "Scan a receipt" intent; the app opens the camera when it
    /// comes to the front.
    var pendingCapture = false
    /// Set by the Buy advice shortcut, read when the app comes forward.
    var pendingBuyAdvice = false

    /// Set when a write to disk fails. Settings shows it — a silent failure
    /// here means the user is typing into a book that is not being kept.
    var saveError: String?

    private let fileName = "mochi.json"

    /// A fresh install starts empty: no wallets, cards, items or owners beyond
    /// "Me". Sales channels are configuration rather than data, so the common
    /// Japanese marketplaces are pre-filled; they are editable in Settings.
    init(data: AppData = .empty) {
        self.data = data
        load()
        // A book that could not be read is left on disk as it is until the
        // user acts: starting the ledger here would write the empty book over
        // it at once, and the next launch would open that without a word.
        guard !loadFailed else { return }
        startLedgerIfNeeded()
        openSellerBook()
        if !isEmptyBook { takeMonthlySnapshotIfDue() }
    }

    // MARK: - Money helpers

    var currency: Currency { Currency(rawValue: data.currency) ?? .jpy }

    func format(_ amount: Int) -> String { currency.format(amount) }
    /// "+¥1,000" / "-¥1,000": a flow or a change, not a balance.
    func signed(_ amount: Int) -> String { currency.signed(amount) }
    func short(_ amount: Int) -> String { currency.short(amount) }
    func shortWithSymbol(_ amount: Int) -> String { currency.shortWithSymbol(amount) }

    func setCurrency(_ c: Currency) {
        data.currency = c.rawValue
        save()
    }

    // MARK: - Language

    var language: AppLanguage { AppLanguage(rawValue: data.language) ?? .system }

    /// The language the process actually launched in, so Settings can say
    /// whether a change is still waiting on a restart.
    static let launchLanguage: AppLanguage = overriddenLanguage()

    /// The override this app has written, if any. Read from the app's own
    /// domain only: `UserDefaults.standard` would fall through to the device's
    /// global `AppleLanguages`, and "Follow device" would then read as "English".
    private static func overriddenLanguage() -> AppLanguage {
        guard let bundleID = Bundle.main.bundleIdentifier,
              let own = UserDefaults.standard.persistentDomain(forName: bundleID),
              let first = (own["AppleLanguages"] as? [String])?.first else { return .system }
        return AppLanguage(rawValue: String(first.prefix(2))) ?? .system
    }

    var languageNeedsRestart: Bool { language != Store.launchLanguage }

    /// Writes the per-app language override iOS reads at launch. Nothing in
    /// the running process changes; the next launch comes up in the new
    /// language — strings, dates and numbers alike.
    func setLanguage(_ l: AppLanguage) {
        data.language = l.rawValue
        writeLanguageOverride(l)
        save()
    }

    /// Two keys, not one. `AppleLanguages` picks which .lproj the strings come
    /// from; `Locale.current` — month names, digit grouping — is built from
    /// `AppleLocale` and ignores the first. Setting only the language gave
    /// Vietnamese titles over English dates. The region stays the device's:
    /// a Vietnamese speaker in Japan still wants Japan's conventions.
    private func writeLanguageOverride(_ l: AppLanguage) {
        let defaults = UserDefaults.standard
        if let id = l.localeIdentifier {
            let region = Locale.current.region?.identifier ?? "JP"
            defaults.set([id], forKey: "AppleLanguages")
            defaults.set("\(id)_\(region)", forKey: "AppleLocale")
        } else {
            defaults.removeObject(forKey: "AppleLanguages")
            defaults.removeObject(forKey: "AppleLocale")
        }
    }

    /// The book carries the choice; `AppleLanguages` is only a cache of it in
    /// this install. A restored book, or one saved before the setting had any
    /// effect, has to push its choice into the cache or "next launch" would
    /// never arrive.
    private func syncLanguageOverride() {
        let cached = Store.overriddenLanguage()
        let localeMissing = language != .system
            && UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLocale"] == nil
        if cached != language || localeMissing { writeLanguageOverride(language) }
    }

    func channel(named name: String) -> SalesChannel? {
        data.channels.first { $0.name == name }
    }

    func owner(id: String) -> Owner? { data.owners.first { $0.id == id } }

    /// Item arithmetic lives in `Finance` so a test can run it on a made-up
    /// book; these keep the call sites the views already use.
    func shipping(_ item: Item) -> Int { Finance.shipping(item, data) }
    func commission(_ item: Item, channelName: String, price: Int? = nil) -> Int {
        Finance.commission(item, channelName: channelName, price: price, data)
    }
    func netProceeds(_ item: Item, channelName: String, price: Int? = nil) -> Int {
        Finance.netProceeds(item, channelName: channelName, price: price, data)
    }
    func expectedProfit(_ item: Item, channelName: String, price: Int? = nil) -> Int {
        Finance.expectedProfit(item, channelName: channelName, price: price, data)
    }
    /// The price to list `item` at on `channel` to make `targetProfit`; nil
    /// when the channel's cut leaves nothing.
    func listPrice(_ item: Item, shipping: Int, targetProfit: Int, on channel: SalesChannel) -> Int? {
        Finance.listPrice(buyPrice: item.cost, shipping: shipping, targetProfit: targetProfit,
                          channel: channel, pointRate: item.pointRateOverride)
    }
    /// The points the same sale would credit; 0 on a cash channel.
    func expectedPoints(_ item: Item, channelName: String, price: Int? = nil) -> Int {
        Finance.expectedPoints(item, channelName: channelName, price: price, data)
    }
    func pointBonus(_ item: Item, channelName: String, price: Int) -> Int {
        Finance.pointBonus(item, channelName: channelName, price: price, data)
    }

    /// What an item made, or is expected to make, in cash: the sale as it was
    /// recorded once it is sold, its planned channel's payout while it is not.
    /// The one place a row works out an item's profit, so no screen does the
    /// subtraction itself and none of them can disagree.
    func profit(_ item: Item) -> Int { Finance.profit(item, data) }

    // MARK: - Derived totals

    // Every figure below is a `Finance` call. Four questions, four numbers,
    // never folded into one: cash today, safe to spend, this month's flow,
    // net worth. See Finance.swift for the rules that stop double counting.

    var unsold: [Item] { Finance.unsold(data) }
    var forSale: [Item] { Finance.forSale(data) }
    var keeping: [Item] { unsold.filter { $0.keep } }

    /// Every wallet is cash. Points are not.
    var cash: Int { Finance.cashNow(data) }
    /// Typed statements still owed. A statement whose due day has passed (known
    /// closing day) is treated as paid.
    var debt: Int { Finance.cardDebt(data) }
    /// Charged on a card, on no statement yet: this month's stock and bills.
    var unbilledCharges: Int { Finance.unbilledCharges(data) }

    var liquidation: Int { Finance.liquidation(data) }
    /// Things kept to use, at their worth: net worth's own line for them.
    var keptAtWorth: Int { Finance.keptAtWorth(data) }
    /// What Track as a belonging says before Save.
    func belongingEffect(of t: Transaction, worth: Int, toResell: Bool) -> Finance.BelongingEffect {
        Finance.belongingEffect(transaction: t, worth: worth, toResell: toResell, data)
    }
    var inventoryCost: Int { Finance.inventoryCost(data) }
    var expectedProfit: Int { Finance.unrealizedProfit(data) }
    /// What the stock would pay back in points, for the stock planned to go to
    /// a point channel. Reported beside `liquidation`, never inside it.
    var pointsFromSelling: Int { Finance.pointsFromSelling(data) }

    /// The figures the Wallet sections add up to, so a total under a list is
    /// the same arithmetic wherever it appears.
    var pointsHeld: Int { Finance.pointsHeld(data) }
    var typedCardDebt: Int { Finance.typedCardDebt(data) }
    var monthlyCommitments: (income: Int, bills: Int) { Finance.monthlyCommitments(data) }

    /// Assets − liabilities, if everything were sold and settled. Long-term
    /// health; not the headline.
    var netWorth: Finance.NetWorth { Finance.netWorth(data) }

    var horizon: Finance.Horizon { Finance.Horizon.stored(data.horizon) }
    func setHorizon(_ h: Finance.Horizon) { data.horizon = h.storedValue; save() }

    /// The forecast's cash walk to the horizon. No longer on any screen
    /// (decision #36); the moves and Coming up still start from its cash.
    var safeToSpend: Finance.SafeToSpend { Finance.safeToSpend(data, horizon: horizon) }

    /// The money you have: bank, cash and marketplace balances.
    var holdings: Finance.Holdings { Finance.holdings(data) }
    /// What the cards take this round, and what is left once they are paid.
    var cardsDue: Int { Finance.cardsDue(data, today: .now) }
    var leftAfterCards: Int { Finance.leftAfterCards(data, today: .now) }

    /// What moves cash between now and the horizon, soonest first.
    var upcoming: [Finance.ScheduledEvent] { Finance.events(data, from: .now, to: horizon.end(data, today: .now)) }
    /// The same movements as the list reads them: cards on one line, plans on
    /// one line, everything else on its own.
    var upcomingLines: [Finance.EventGroup] {
        Finance.upcomingLines(data, from: .now, to: horizon.end(data, today: .now))
    }
    var forecast: Finance.Forecast { Finance.projectedCashBalance(data, to: horizon.end(data, today: .now)) }
    /// The same movements as a payment schedule: one row a day, running
    /// balance, so Overview can say what is still missing and by when.
    var paymentsDue: [Finance.DueDay] {
        Finance.paymentsDue(data, to: horizon.end(data, today: .now))
    }
    /// "Rakuten Card and SMBC Card on 26 Dec: ¥142,300. Cash left once the
    /// cards are paid: ¥125,834." — what is paid next, every name of the day
    /// under the day's one amount, and the figure Home shows under its cards.
    /// Ask Mochi and Siri say it alike. The running balance of the day is not
    /// said: it leaves marketplace money out until it is withdrawn, and read
    /// as contradicting Home.
    func nextPaymentLine(_ day: Finance.DueDay) -> String {
        let paid = String(localized: "\(day.names.formatted(.list(type: .and))) on \(day.date.formatted(.dateTime.day().month(.abbreviated))): \(format(-day.amount)).")
        return [paid, cardsLeftLine.map { $0 + "." }].compactMap { $0 }.joined(separator: " ")
    }
    /// nil while no card is due this round.
    var cardsLeftLine: String? {
        cardsDue > 0 ? String(localized: "Cash left once the cards are paid: \(format(leftAfterCards))") : nil
    }

    /// "Bank and cash after: ¥X" for one day of `paymentsDue`, naming what
    /// that figure counts as coming in first — the payment
    /// notification says it in one sentence, without the rows that show it.
    func balanceAfterLine(_ day: Finance.DueDay) -> String {
        let after = String(localized: "Bank and cash after: \(format(day.balanceAfter))")
        let income = Finance.incomeCounted(through: day.date, data)
        guard !income.isEmpty else { return after + "." }
        let named = income.map {
            String(localized: "\($0.label) on \($0.date.formatted(.dateTime.day().month(.abbreviated))) (\(format($0.amount)))")
        }.joined(separator: ", ")
        return String(localized: "\(after), counting \(named).")
    }
    /// How much more cash has to be found before the horizon, and by when.
    /// Measured against the safety reserve (decision #45): the reserve is
    /// the floor the household means to keep, so going under it is short.
    var shortfall: (amount: Int, from: Date)? { Finance.shortfall(paymentsDue, reserve: data.safetyBuffer) }

    /// Month by month, oldest first — what Stats draws.
    func history(months: Int = 12) -> [Finance.MonthPoint] { Finance.history(data, months: months) }
    func summary(for period: Finance.Period) -> Finance.PeriodSummary { Finance.summary(data, for: period) }
    var yearsWithActivity: [Int] { Finance.yearsWithActivity(data) }
    var monthsWithActivity: [Finance.Period] { Finance.monthsWithActivity(data) }

    /// The inventory as a screen reads it: filtered and ordered in one place,
    /// so no view sorts a list itself.
    func items(status: Finance.ItemStatus, period: Finance.Period, sort: Finance.ItemSort,
               search: String = "") -> [Item] {
        Finance.items(data, status: status, period: period, sort: sort, search: search)
    }
    func daysHeld(_ item: Item) -> Int? { Finance.daysHeld(item) }
    /// Days of cover left on an item's warranty (below 0 once it has ended); nil with none recorded.
    func warrantyDaysLeft(_ item: Item, today: Date = .now) -> Int? {
        item.warrantyUntil.map { Finance.warrantyDaysLeft(until: $0, today: today) }
    }

    /// "Ended", "120 days", "1 year 6 months".
    func warrantyLeftLine(_ item: Item, today: Date = .now) -> String {
        guard let until = item.warrantyUntil, let days = warrantyDaysLeft(item, today: today) else { return "" }
        if days < 0 { return String(localized: "Ended") }
        let left = Finance.warrantyLeft(until: until, today: today)
        guard left.years > 0 else { return String(localized: "\(days) days") }
        return [String(localized: "\(left.years) years"), left.months > 0 ? String(localized: "\(left.months) months") : nil]
            .compactMap { $0 }.joined(separator: " ")
    }
    func cycle(for card: CreditCard) -> Finance.CardCycle { Finance.cycle(for: card, data) }

    /// Nothing of the user's own yet. The ¥0 marketplace wallets a fresh
    /// install seeds do not count — they are configuration wearing a wallet's
    /// clothes.
    /// Nothing typed into the book yet. Every list that holds money or a plan
    /// counts: a book of ¥0 wallets and a month of transactions is a real
    /// book, and "Load a sample book" would write over it.
    var isEmptyBook: Bool {
        data.wallets.allSatisfy { $0.balance == 0 } && data.cards.isEmpty
            && data.items.isEmpty && installments.isEmpty
            && (data.transactions ?? []).isEmpty && (data.recurring ?? []).isEmpty
            && data.loans.isEmpty && (data.investments ?? []).isEmpty && data.pointWallets.isEmpty
            && (data.goals ?? []).isEmpty && (data.budgets ?? []).isEmpty
    }

    // MARK: - Instalment plans

    var installments: [Installment] { data.installments ?? [] }

    /// Plans still owing, soonest debit first. Settled ones trail so they
    /// stop competing with the ones that still cost money.
    var installmentsByUrgency: [Installment] {
        installments.sorted {
            let a = $0.isSettled(), b = $1.isSettled()
            if a != b { return !a }
            let da = $0.nextDue()?.date ?? .distantFuture, db = $1.nextDue()?.date ?? .distantFuture
            if da != db { return da < db }
            return $0.remaining() > $1.remaining()
        }
    }

    var openInstallments: [Installment] { installments.filter { !$0.isSettled() } }

    /// Everything still owed across every plan — the figure that grows quietly
    /// when several things were each bought on sixty months.
    var installmentDebt: Int { Finance.installmentRemaining(data) }
    /// The debt part of that: fee not yet accrued is a cost to come, not owed.
    var installmentPrincipal: Int { Finance.installmentPrincipal(data) }

    /// What the plans will debit next month, added together.
    var installmentMonthly: Int { installments.reduce(0) { $0 + ($1.nextDue()?.amount ?? 0) } }

    func installment(for item: Item) -> Installment? {
        installments.first { $0.itemID == item.id }
    }

    /// false, and nothing added, when the name is already an account's: a
    /// plan's debits are moves into its name (`Finance.duePostings`).
    @discardableResult
    func addInstallment(_ plan: Installment) -> Bool {
        var plan = plan
        plan.name = plan.name.trimmingCharacters(in: .whitespaces)
        guard !plan.name.isEmpty, !isAccountNameTaken(plan.name) else { return false }
        var list = installments
        list.append(plan)
        data.installments = list
        log(date: plan.firstDate, label: plan.name,
            detail: metaLine(String(localized: "Instalment plan"), plan.lender,
                             String(localized: "\(plan.months) months")),
            amount: 0, kind: "x")
        save()
        return true
    }

    /// A rename carries the debits already booked into the plan with it.
    func updateInstallment(_ plan: Installment) {
        var plan = plan
        plan.name = plan.name.trimmingCharacters(in: .whitespaces)
        guard !plan.name.isEmpty, let ix = installments.firstIndex(where: { $0.id == plan.id }),
              !isAccountNameTaken(plan.name, except: plan.id) else { return }
        let oldName = installments[ix].name
        var list = installments
        list[ix] = plan
        data.installments = list
        renameAccount(oldName, to: plan.name)
        save()
    }

    func deleteInstallment(_ plan: Installment) {
        var list = installments
        list.removeAll { $0.id == plan.id }
        data.installments = list
        log(label: plan.name, detail: String(localized: "Instalment plan removed"), amount: 0, kind: "x")
        save()
    }

    /// "in 5 days" / "tomorrow" / "today" — urgency reads faster than a date.
    /// Counted to the date printed beside it (a card's `statementDue`), which
    /// the business calendar has already moved off a weekend.
    func dueLabel(_ date: Date) -> String {
        switch Finance.daysUntil(date, today: .now) {
        case 0: return String(localized: "due today")
        case 1: return String(localized: "due tomorrow")
        case let n: return String(localized: "in \(n) days")
        }
    }

    /// The same for a day of the month not yet on any card (the new-card
    /// form): counted to the business day the debit would leave.
    func dueLabel(day: Int) -> String { dueLabel(Finance.nextDebit(day: day, today: .now)) }


    // MARK: - Items

    // Since the book keeps transactions (decision #12, replacing #1), buying a
    // belonging books an asset on the account that paid, and a sale books
    // income in the account it landed in. Before `ledgerStart` neither moves
    // anything: those balances were typed with the purchase already in them.

    func addItem(_ item: Item) {
        data.items.insert(item, at: 0)
        bookPurchase(of: item)
        log(date: item.boughtOn, label: item.name, detail: metaLine(String(localized: "Bought"), item.cardName),
            amount: -item.cost, kind: "x")
        save()
    }

    func update(_ item: Item) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }) else { return }
        var item = item
        if item.estimatedPrice != data.items[ix].estimatedPrice {
            var history = item.valueHistory ?? []
            history.append(ValuePoint(date: .now, value: item.estimatedPrice))
            item.valueHistory = history
        }
        let before = data.items[ix]
        data.items[ix] = item
        syncPurchase(of: item, was: before)
        save()
    }

    /// What goes with items taken out of the book, by deleting one or by
    /// undoing the import that wrote them. The plan that paid stays — the
    /// debt does not leave with the record — but no longer points at them.
    func unlinkItems(_ gone: Set<String>) {
        guard !gone.isEmpty else { return }
        data.installments = data.installments?.map { var p = $0; if let id = p.itemID, gone.contains(id) { p.itemID = nil }; return p }
        if let list = data.transactions { data.transactions = Transaction.unlinking(list, gone: gone) }
    }

    /// The record goes. A purchase typed with the item goes with it; money
    /// the book learned of from outside, and a sale's payout, stay, because
    /// they happened whether or not the item is tracked.
    func deleteItem(_ item: Item) {
        guard let ix = data.items.firstIndex(where: { $0.id == item.id }) else { return }
        let gone = data.items.remove(at: ix)
        handPurchaseOn(from: gone)
        unlinkItems([item.id])
        log(label: item.name, detail: String(localized: "Item deleted"), amount: 0, kind: "x")
        save()
    }

    /// What deleting the item does to the money, said before the button.
    func deleteItemOutcome(_ item: Item) -> String {
        let lot = lotParts(of: item)
        if lot.count > 1, let t = (data.transactions ?? []).first(where: { t in
            t.kind == .asset && lot.contains { $0.id == t.itemID } }) {
            return t.purchaseGoesWithItem
                ? String(localized: "Its \(format(item.cost)) share of the purchase on \(t.account) comes out of the book. The other parts stay.")
                : String(localized: "Only this part goes. The purchase on \(t.account) and its other parts stay.")
        }
        let linked = (data.transactions ?? []).filter { $0.itemID == item.id }
        var parts: [String] = []
        for t in linked where t.kind == .asset {
            parts.append(t.purchaseGoesWithItem
                ? String(localized: "The \(format(-t.amount)) purchase on \(t.account) comes out of the book.")
                : String(localized: "The \(format(-t.amount)) spend on \(t.account) stays, back in To review."))
        }
        for t in linked where t.kind == .income {
            parts.append(String(localized: "The sale's \(format(t.amount)) stays in \(t.account)."))
        }
        if (data.installments ?? []).contains(where: { $0.itemID == item.id }) {
            parts.append(String(localized: "Its instalment plan stays in Money — the lender is still owed either way."))
        }
        return parts.isEmpty ? String(localized: "Only the record goes. No account changes.") : parts.joined(separator: " ")
    }

    // MARK: - Wallets

    /// false, and nothing added, when the name is already an account's.
    @discardableResult
    func addWallet(_ wallet: Wallet) -> Bool {
        guard !isAccountNameTaken(wallet.name) else { return false }
        data.wallets.append(wallet)
        save()
        return true
    }

    /// Accounts are joined to their transactions, bills and plans by name, so
    /// two of one name would share every transaction and could never be
    /// pulled apart again. Compared trimmed and ignoring case, across
    /// wallets, cards, point wallets and plans. `id` is the account being
    /// edited, which may keep its own name — even one another account shares
    /// already (an old or merged book), or that account could not be saved
    /// at all, not even for a balance correction, until it was renamed.
    func isAccountNameTaken(_ name: String, except id: String? = nil) -> Bool {
        let key = Store.accountKey(name)
        guard !key.isEmpty else { return false }
        let all: [(id: String, name: String)] =
            data.wallets.map { ($0.id, $0.name) } + data.cards.map { ($0.id, $0.name) }
            + data.pointWallets.map { ($0.id, $0.name) } + (data.installments ?? []).map { ($0.id, $0.name) }
        if let id, all.contains(where: { $0.id == id && Store.accountKey($0.name) == key }) { return false }
        return all.contains { $0.id != id && Store.accountKey($0.name) == key }
    }

    /// The one line said under a name field when the name cannot be used.
    func accountNameProblem(_ name: String, except id: String? = nil) -> String? {
        isAccountNameTaken(name, except: id)
            ? String(localized: "\(name.trimmingCharacters(in: .whitespaces)) is already an account. Two with one name would share every transaction.")
            : nil
    }

    private static func accountKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
    }

    /// `wallet.balance` here is what the user typed as the balance today. The
    /// opening figure stays; the difference is booked as an adjustment, so the
    /// transactions still explain the rest.
    func updateWallet(_ wallet: Wallet, oldName: String) {
        guard let ix = data.wallets.firstIndex(where: { $0.id == wallet.id }),
              !isAccountNameTaken(wallet.name, except: wallet.id) else { return }
        let delta = Finance.balanceAdjustment(for: data.wallets[ix], typed: wallet.balance, data)
        var kept = wallet
        kept.balance = data.wallets[ix].balance
        data.wallets[ix] = kept
        if oldName != wallet.name { renameAccount(oldName, to: wallet.name) }
        if delta != 0 {
            addTransaction(Transaction(date: .now, amount: delta, kind: .adjustment, account: wallet.name,
                                       note: String(localized: "Balance corrected")), applyRules: false)
        }
        if delta != 0 {
            log(label: wallet.name, detail: String(localized: "Balance corrected"), amount: delta,
                kind: delta > 0 ? "in" : "out")
        }
        save()
    }

    /// What named the wallet — a card or plan paid from it, a bill, a
    /// rule, a marketplace paying out to it — is unlinked, so nothing is
    /// posted from an account that is not there. Its transactions stay.
    func deleteWallet(_ wallet: Wallet) {
        data.wallets.removeAll { $0.id == wallet.id }
        renameAccount(wallet.name, to: "")
        log(label: wallet.name, detail: String(localized: "Wallet removed"), amount: -wallet.balance, kind: "out")
        save()
    }

    /// Wallet to wallet. The source loses the full amount, the destination
    /// receives amount − fee (¥210 for a Mercari/Rakuma bank withdrawal).
    /// A fee as large as the amount would book a move backwards.
    func transfer(from: String, to: String, amount: Int, fee: Int, on date: Date = .now) {
        guard !from.isEmpty, !to.isEmpty, from != to, amount > 0, fee >= 0, fee < amount else { return }
        let isPayout = data.wallets.contains { $0.name == from && $0.isMarketplace }
        var list = data.transactions ?? []
        list.append(Transaction(date: date, amount: Finance.transferArrives(amount: amount, fee: fee), kind: .move, account: from, toAccount: to,
                                merchant: String(localized: "Transfer")))
        if fee > 0 {
            list.append(Transaction(date: date, amount: -fee, kind: .spend, account: from,
                                    merchant: String(localized: "Transfer fee"),
                                    // Taking money off a marketplace is a cost of selling.
                                    category: isPayout ? "Selling fees" : "Other", business: isPayout ? true : nil))
        }
        data.transactions = list
        let detail = fee > 0 ? String(localized: "\(from) → \(to) · fee \(format(fee))") : "\(from) → \(to)"
        log(label: String(localized: "Wallet transfer"), detail: detail, amount: amount, kind: "x")
        save()
    }

    // MARK: - Point wallets

    func addPointWallet(_ pw: PointWallet) {
        guard !isAccountNameTaken(pw.name) else { return }
        data.pointWallets.append(pw)
        save()
    }

    /// `pw.points` here is the balance typed today, as the row shows it. The
    /// transactions booked to the wallet stay with it through a rename, and
    /// the opening figure is set so they still add up to what was typed.
    func updatePointWallet(_ pw: PointWallet, oldName: String) {
        guard let ix = data.pointWallets.firstIndex(where: { $0.id == pw.id }),
              !isAccountNameTaken(pw.name, except: pw.id) else { return }
        if oldName != pw.name { renameAccount(oldName, to: pw.name) }
        var kept = pw
        kept.points = pw.points - Finance.effect(on: pw.name, data)
        data.pointWallets[ix] = kept
        save()
    }

    func deletePointWallet(_ pw: PointWallet) {
        data.pointWallets.removeAll { $0.id == pw.id }
        save()
    }

    // MARK: - Cards

    /// A card added with a balance already on it books that balance as an
    /// opening entry, so the activity log explains where the debt came from.
    func addCard(_ card: CreditCard) {
        var card = card
        card.name = card.name.trimmingCharacters(in: .whitespaces)
        guard !card.name.isEmpty, !isAccountNameTaken(card.name) else { return }
        card.statementDate = Finance.cycle(for: card, data).lastClosing
        data.cards.append(card)
        if card.debt > 0 {
            log(label: card.name, detail: String(localized: "Card added · opening balance"), amount: -card.debt, kind: "out")
        }
        save()
    }

    /// Renaming a card carries the items bought on it, so their purchases stay
    /// attached to the debt they created.
    func updateCard(_ card: CreditCard, oldName: String) {
        var card = card
        card.name = card.name.trimmingCharacters(in: .whitespaces)
        guard !card.name.isEmpty, let ix = data.cards.firstIndex(where: { $0.id == card.id }),
              !isAccountNameTaken(card.name, except: card.id) else { return }
        let old = data.cards[ix]
        let delta = card.debt - Finance.cycle(for: old, data).statementAmount
        if delta != 0, card.closingDay == nil, data.ledgerStart != nil {
            // Without a closing day the figure typed is what the card owes now,
            // today's charges included; the cycle adds those on top again.
            // Today's charges still carry the old name until renameAccount
            // below, so they are measured under it.
            var probe = card
            probe.name = old.name
            (card.debt, card.statementDate) = Finance.owedToday(probe, owed: card.debt, data)
        } else if delta != 0 {
            // A figure typed now is the statement that closed last, as of now.
            card.statementDate = Finance.cycle(for: card, data).lastClosing
        } else if card.closingDay != old.closingDay {
            // Only the closing day changed: the shown figure is the book's own
            // sum under the old closing, so the anchor is rebuilt for the new
            // one rather than saved as typed.
            (card.debt, card.statementDate) = Finance.reanchored(old, closingDay: card.closingDay, data)
        } else {
            // The figure shown was the book's own sum, saved untouched: nothing
            // was typed. Without a closing day that sum is the typed debt plus
            // the charges since, and storing it as the debt counted those
            // charges a second time on every save.
            card.debt = old.debt
            card.statementDate = old.statementDate
        }
        data.cards[ix] = card
        if oldName != card.name { renameAccount(oldName, to: card.name) }
        if delta != 0 {
            log(label: card.name, detail: String(localized: "Debt corrected"), amount: delta, kind: delta > 0 ? "out" : "in")
        }
        save()
    }

    /// Items bought on a deleted card keep their history but lose the link —
    /// their purchase can no longer add to a debt that does not exist.
    func deleteCard(_ card: CreditCard) {
        data.cards.removeAll { $0.id == card.id }
        // A bill that rode on this card now leaves cash on its own day.
        renameAccount(card.name, to: "")
        log(label: card.name, detail: String(localized: "Card removed"), amount: 0, kind: "x")
        save()
    }

    // MARK: - Owners

    /// Pickers find an owner by name, so a second "Mai" could never be
    /// chosen. Compared as account names are: trimmed, case and width folded.
    func isOwnerNameTaken(_ name: String, except id: String? = nil) -> Bool {
        let key = Store.accountKey(name)
        return !key.isEmpty && data.owners.contains { $0.id != id && Store.accountKey($0.name) == key }
    }

    /// false, and nothing saved, for a blank name or one another owner has.
    @discardableResult
    func addOwner(_ owner: Owner) -> Bool {
        var owner = owner
        owner.name = owner.name.trimmingCharacters(in: .whitespaces)
        guard !owner.name.isEmpty, !isOwnerNameTaken(owner.name) else { return false }
        data.owners.append(owner)
        save()
        return true
    }

    @discardableResult
    func updateOwner(_ owner: Owner) -> Bool {
        var owner = owner
        owner.name = owner.name.trimmingCharacters(in: .whitespaces)
        guard !owner.name.isEmpty, !isOwnerNameTaken(owner.name, except: owner.id),
              let ix = data.owners.firstIndex(where: { $0.id == owner.id }) else { return false }
        data.owners[ix] = owner
        save()
        return true
    }

    /// "Me" is structural — the drawdown splits mine / on behalf by it — and an
    /// owner still holding cards or wallets cannot be removed without orphaning
    /// them. Returns the reason it refused, or nil on success.
    @discardableResult
    /// Why an owner cannot be deleted yet; nil when it can. Asked before the
    /// confirming alert, so the alert never offers a delete that is refused.
    func ownerDeleteRefusal(_ owner: Owner) -> String? {
        if owner.id == "me" { return String(localized: "\"Me\" cannot be removed.") }
        let cards = data.cards.filter { $0.ownerID == owner.id }.count
        let wallets = data.wallets.filter { $0.ownerID == owner.id }.count
        if cards + wallets > 0 {
            return String(localized: "\(owner.name) still holds \(cards) cards and \(wallets) wallets. Move or delete those first.")
        }
        return nil
    }

    func deleteOwner(_ owner: Owner) -> String? {
        if let why = ownerDeleteRefusal(owner) { return why }
        data.owners.removeAll { $0.id == owner.id }
        save()
        return nil
    }

    // MARK: - Channels

    /// Items name their planned channel, and pickers resolve a name to the
    /// first channel that has it: a second "Mercari" could never be picked.
    func isChannelNameTaken(_ name: String, except id: String? = nil) -> Bool {
        let key = Store.accountKey(name)
        return !key.isEmpty && data.channels.contains { $0.id != id && Store.accountKey($0.name) == key }
    }

    /// false, and nothing saved, for a blank name or one another channel has.
    @discardableResult
    func addChannel(_ ch: SalesChannel) -> Bool {
        var ch = ch
        ch.name = ch.name.trimmingCharacters(in: .whitespaces)
        guard !ch.name.isEmpty, !isChannelNameTaken(ch.name) else { return false }
        data.channels.append(ch)
        save()
        return true
    }

    /// Sales made through this channel, the ones that came back included.
    func sales(through ch: SalesChannel) -> Int {
        data.items.reduce(0) { n, i in n + (([i.sale].compactMap { $0 }) + (i.pastSales ?? [])).filter { $0.channel == ch.name }.count }
    }

    /// Refuses (false) a rename onto another channel's name, which would
    /// merge their items with no way to pull them apart; and money turned to
    /// points, or back, once anything sold there: a sale is told by its
    /// channel, so its cash profit would become a loss overnight.
    @discardableResult
    func updateChannel(_ ch: SalesChannel, oldName: String) -> Bool {
        var ch = ch
        ch.name = ch.name.trimmingCharacters(in: .whitespaces)
        guard !ch.name.isEmpty, !isChannelNameTaken(ch.name, except: ch.id),
              let ix = data.channels.firstIndex(where: { $0.id == ch.id }),
              ch.isPoints == data.channels[ix].isPoints || sales(through: data.channels[ix]) == 0 else { return false }
        data.channels[ix] = ch
        if oldName != ch.name {
            for i in data.items.indices where data.items[i].plannedChannel == oldName {
                data.items[i].plannedChannel = ch.name
            }
            // A sale finds its channel by name: left on the old one, a points
            // sale would read as cash profit and a payout's account be forgotten.
            for i in data.items.indices where data.items[i].sale?.channel == oldName {
                data.items[i].sale?.channel = ch.name
            }
            for i in data.items.indices {
                data.items[i].pastSales = data.items[i].pastSales?.map { var s = $0; if s.channel == oldName { s.channel = ch.name }; return s }
            }
            if var txs = data.transactions {
                for i in txs.indices where txs[i].kind == .income && txs[i].itemID != nil && txs[i].merchant == oldName {
                    txs[i].merchant = ch.name
                }
                data.transactions = txs
            }
            // Undo of an import removes the channels it made by name.
            if var batches = data.importBatches {
                for j in batches.indices {
                    batches[j].createdChannels = batches[j].createdChannels?.map { $0 == oldName ? ch.name : $0 }
                }
                data.importBatches = batches
            }
        }
        save()
        return true
    }

    /// Sold belongings paid in points through this channel. Without the
    /// channel their points would be read as cash profit, so it cannot go.
    func pointsSales(through ch: SalesChannel) -> Int {
        guard ch.isPoints else { return 0 }
        return data.items.filter { $0.sale?.channel == ch.name }.count
    }

    func deleteChannel(_ ch: SalesChannel) {
        guard pointsSales(through: ch) == 0 else { return }
        data.channels.removeAll { $0.id == ch.id }
        save()
    }

    // MARK: - Categories

    func addCategory(_ category: Category) {
        guard !data.categories.contains(where: { $0.name == category.name }) else { return }
        data.categories.append(category)
        save()
    }

    /// Items name their category, so a rename carries them along. false, and
    /// nothing saved, when another category already has the name: the two
    /// sets of items could not be told apart afterwards.
    @discardableResult
    func saveCategory(_ category: Category) -> Bool {
        var category = category
        category.name = category.name.trimmingCharacters(in: .whitespaces)
        guard !category.name.isEmpty, !isCategoryNameTaken(category.name, except: category.id) else { return false }
        if let ix = data.categories.firstIndex(where: { $0.id == category.id }) {
            let old = data.categories[ix].name
            data.categories[ix] = category
            if old != category.name {
                for i in data.items.indices where data.items[i].categoryName == old {
                    data.items[i].categoryName = category.name
                }
            }
        } else {
            data.categories.append(category)
        }
        save()
        return true
    }

    func isCategoryNameTaken(_ name: String, except id: String? = nil) -> Bool {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        return !key.isEmpty && data.categories.contains { $0.id != id && $0.name.lowercased() == key }
    }

    /// Names used by items that are not categories yet — what an import leaves
    /// behind when the sheet names something this book has never had.
    var looseCategoryNames: [String] {
        let defined = Set(data.categories.map(\.name))
        let used = data.items.map(\.categoryName).filter { !$0.isEmpty }
        return Array(Set(used).subtracting(defined)).sorted()
    }

    func deleteCategory(_ category: Category) {
        data.categories.removeAll { $0.id == category.id }
        for i in data.items.indices where data.items[i].categoryName == category.name {
            data.items[i].categoryName = ""
        }
        save()
    }

    // MARK: - Recurring

    var recurring: [Recurring] { data.recurring ?? [] }
    /// Incomes first, then bills, each by day of month.
    var recurringByDay: [Recurring] {
        recurring.sorted {
            if $0.isIncome != $1.isIncome { return $0.isIncome }
            return $0.day < $1.day
        }
    }
    /// Names a bill can be paid by: every wallet, then every card. A card-paid
    /// bill rides on the card's statement instead of leaving cash on its day.
    var payers: [String] { data.wallets.map(\.name) + data.cards.map(\.name) }
    func isCard(_ name: String) -> Bool { data.cards.contains { $0.name == name } }

    func addRecurring(_ r: Recurring) {
        var list = recurring
        list.append(r)
        data.recurring = list
        save()
    }

    func updateRecurring(_ r: Recurring) {
        guard var list = data.recurring, let ix = list.firstIndex(where: { $0.id == r.id }) else { return }
        list[ix] = r
        data.recurring = list
        save()
    }

    func deleteRecurring(_ r: Recurring) {
        keepingMarks { data.recurring?.removeAll { $0.id == r.id } }
        save()
    }

    /// Bills, transactions, cards, plans, belongings, investments, rules and
    /// marketplaces point at an account by name; a rename carries them all
    /// along. Renaming to "" unlinks all but the transactions, which keep the
    /// name they were booked on (they happened there), and a marketplace's
    /// payout account.
    func renameAccount(_ old: String, to new: String) {
        guard !old.isEmpty, old != new else { return }
        let linked: String? = new.isEmpty ? nil : new
        if var list = data.recurring {
            for i in list.indices where list[i].paidBy == old { list[i].paidBy = new }
            data.recurring = list
        }
        // Belongings carry the name they were paid from — a card, or a wallet
        // when a spend was made one — and editing one rewrites its purchase
        // onto that name.
        for i in data.items.indices where data.items[i].cardName == old { data.items[i].cardName = new }
        for i in data.items.indices where data.items[i].sale?.payInto == old { data.items[i].sale?.payInto = linked }
        for i in data.cards.indices where data.cards[i].payFrom == old { data.cards[i].payFrom = linked }
        if var plans = data.installments {
            for i in plans.indices where plans[i].payFrom == old { plans[i].payFrom = linked }
            data.installments = plans
        }
        if var list = data.investments {
            for i in list.indices where list[i].paidBy == old { list[i].paidBy = new }
            data.investments = list
        }
        // A marketplace whose bank went stays a marketplace — its balance is
        // still not spendable — so only a rename moves its payout.
        if let linked {
            for i in data.wallets.indices where data.wallets[i].payoutTo == old { data.wallets[i].payoutTo = linked }
        }
        if var list = data.rules {
            for i in list.indices where list[i].account == old { list[i].account = linked }
            data.rules = list
        }
        if var shared = data.household?.sharedAccounts, shared.contains(old) {
            shared = shared.compactMap { $0 == old ? linked : $0 }
            data.household?.sharedAccounts = shared
        }
        guard !new.isEmpty else { return }
        if var list = data.transactions {
            for i in list.indices {
                if list[i].account == old { list[i].account = new }
                if list[i].toAccount == old { list[i].toAccount = new }
            }
            data.transactions = list
        }
    }

    func setSafetyBuffer(_ amount: Int) { data.safetyBuffer = max(0, amount); save() }

    // MARK: - Snapshots

    /// One per month, taken when the app opens: the only way "richer or poorer
    /// than last month" can be answered from typed balances. Nothing to type.
    func takeMonthlySnapshotIfDue(today: Date = .now) {
        let cal = Calendar.book
        var list = data.snapshots ?? []
        if list.contains(where: { cal.isDate($0.date, equalTo: today, toGranularity: .month) }) { return }
        list.append(Finance.snapshot(data, today: today))
        if list.count > 36 { list.removeFirst(list.count - 36) }
        data.snapshots = list
        save()
    }

    // MARK: - Repayments booked before loans left the app

    /// A repayment's transaction changed to `newValue` (nil: deleted). The
    /// loan gets back what the repayment took and loses the new figure, and
    /// its history line follows, so the cash and the loan never disagree.
    func adjustRepayment(event id: String, to newValue: Int?) {
        guard let ix = data.loans.firstIndex(where: { $0.history.contains { $0.id == id } }),
              let ex = data.loans[ix].history.firstIndex(where: { $0.id == id }),
              let was = data.loans[ix].history[ex].value else { return }
        // Capped at what is owed once this repayment is given back: the
        // event keeps what the loan really lost, so a later edit or delete
        // returns exactly that and never more than was owed.
        let now = min(max(0, newValue ?? 0), data.loans[ix].amount + was)
        data.loans[ix].amount = data.loans[ix].amount + was - now
        if newValue == nil {
            data.loans[ix].history.remove(at: ex)
        } else {
            data.loans[ix].history[ex].value = now
            // In the loan's own money: the book's symbol would mislabel another.
            let code = data.loans[ix].currency
            data.loans[ix].history[ex].amount = code == currency.code ? format(now) : Currency.foreign(Double(now), code: code)
        }
    }

    // MARK: - Ledger

    func log(date: Date = .now, label: String, detail: String, amount: Int, kind: String) {
        data.ledger.insert(LedgerEntry(date: date, label: label, detail: detail,
                                       amount: amount, kind: kind), at: 0)
        if data.ledger.count > 500 { data.ledger.removeLast(data.ledger.count - 500) }
    }

    // MARK: - Demo data / reset

    func loadDemoData() {
        // Whatever was here is kept first, as Erase keeps it.
        keepTimedCopy()
        data = .sample
        // After a failed load the unreadable file is already kept twice (the
        // rescue copy and the timed copy above): the sample takes its place
        // as Erase does, or nothing typed into it would ever be written.
        loadFailed = false
        lastWritten = nil
        // The sample starts 70 days back: its salary, bills, card payments
        // and plan debits are booked as if confirmed on their day, all but
        // the last week's, which wait under Money › Fixed costs › To confirm.
        let lastWeek = Calendar.book.date(byAdding: .day, value: -7, to: .now)!
        for t in Finance.duePostings(data, through: .now, windowDays: 400) where t.date < lastWeek {
            confirmSchedule(t)
        }
        // This month's reading, as a launch on a real book takes it, so the
        // net worth line ends at today's figure.
        takeMonthlySnapshotIfDue()
        save()
    }

    /// Erase means erase: back to the fresh-install book, which is empty.
    /// The book as it stood is kept first as a timed copy: today's daily copy
    /// was taken before today's first change, so it is not the book being erased.
    func resetEverything() {
        keepTimedCopy()
        data = .empty
        loadFailed = false
        lastWritten = nil
        save()
        // As a fresh install does on its first launch: without a start date
        // every purchase and sale would be taken as from before the ledger
        // and book nothing until the next launch.
        startLedgerIfNeeded()
    }

    // MARK: - Export

    enum ExportFormat: String, CaseIterable { case tsv, csv }
    enum ExportScope: String, CaseIterable { case all, forSale, sold }

    /// One header per cell `exportText` writes: a postage cell with no header
    /// once put every later value under the name of the one before it, and a
    /// re-import read the postage as the sold price.
    static let exportColumns = ["Name", "Category", "Status", "Date", "Buy", "Bought from",
                                "Card", "Worth", "Channel", "Shipping", "Sold price", "Sold date", "Net",
                                "Profit", "Accessories", "Condition", "Attributes",
                                // Last: a sheet with no header row is read in this order.
                                "Quantity", "Purchase costs", "Lot"]

    /// Everything an import can read, in reading order. One more than Export
    /// writes: Points comes in from a sheet but is not exported, and leaving
    /// it out here made the screen say a column was ignored when it had in
    /// fact been read.
    static let importColumns = ["Name", "Category", "Status", "Date", "Buy", "Bought from",
                                "Card", "Points", "Worth", "Channel", "Shipping",
                                "Sold price", "Sold date", "Net", "Profit",
                                "Accessories", "Condition", "Attributes",
                                "Quantity", "Purchase costs", "Lot"]

    func exportText(format: ExportFormat, scope: ExportScope) -> String {
        // POSIX: a phone set to 和暦 wrote the year as 8, which Import reads back as year 8.
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "d/M/yyyy"
        let rows = data.items.filter {
            switch scope {
            case .all: return true
            case .sold: return $0.isSold
            case .forSale: return !$0.isSold && !$0.keep
            }
        }
        let sep = format == .csv ? "," : "\t"
        func cell(_ v: Any) -> String {
            let s = String(describing: v)
            if format == .csv, s.contains(where: { ",\"\n".contains($0) }) {
                return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            return s.replacingOccurrences(of: "\t", with: " ")
        }
        let body = rows.map { i -> String in
            let net = i.sale?.received ?? netProceeds(i, channelName: i.plannedChannel)
            let status = i.isSold ? "sold" : (i.keep ? "to use" : "to sell")
            let cells: [Any] = [i.name, i.categoryName, status, df.string(from: i.boughtOn),
                                i.buyPrice, i.boughtFrom, i.cardName, i.estimatedPrice, i.plannedChannel,
                                // What was typed or paid, never the Settings default: written
                                // out, a default would come back fixed on the item.
                                (i.sale?.shipping ?? i.shippingFee).map { "\($0)" } ?? "",
                                i.sale?.price ?? "", i.sale.map { df.string(from: $0.date) } ?? "",
                                net, net - i.cost, i.accessories, i.condition,
                                i.attributes.map { "\($0[0])=\($0.count > 1 ? $0[1] : "")" }.joined(separator: "; "),
                                i.quantity ?? "", i.purchaseCosts ?? "", i.lotID ?? ""]
            return cells.map(cell).joined(separator: sep)
        }
        return ([Store.exportColumns.joined(separator: sep)] + body).joined(separator: "\n")
    }

    // MARK: - Persistence (one local file, daily copies beside it)

    /// Application Support is not created for you on iOS. Writing into it
    /// without creating it first fails silently — which is how a book of
    /// finances quietly resets itself on every launch.
    private var localURL: URL? {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        if !fm.fileExists(atPath: dir.path) {
            do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
            catch { saveError = String(localized: "Could not create the data folder: \(error.localizedDescription)"); return nil }
        }
        return dir.appendingPathComponent(fileName)
    }

    /// True after `load` could not read the file. Nothing is written while it
    /// holds — not a typed spend, a shortcut, a shared page or the day's
    /// rates — so mochi.json stays the file that failed, for a fixed build to
    /// open. Restoring a copy, importing a book or erasing clears it; the
    /// rescue copy is kept besides, in case one bad build is followed by another.
    private(set) var loadFailed = false
    /// What the file on disk holds, so a save that changes nothing (a form
    /// re-emitting the value it was given) does not write or make a daily copy.
    private var lastWritten: Data?

    func save() {
        guard !loadFailed, let url = localURL else { return }
        do {
            let blob = try JSONEncoder().encode(data)
            guard blob != lastWritten else { return }
            keepDailyCopy(of: url)
            try blob.write(to: url, options: .atomic)
            lastWritten = blob
            publishWidgetSnapshot()
            publishShareSnapshot()
            if !loadFailed { saveError = nil }
        } catch {
            saveError = String(localized: "Could not save: \(error.localizedDescription)")
        }
    }

    func load() {
        guard let url = localURL, FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let blob = try Data(contentsOf: url)
            data = try JSONDecoder().decode(AppData.self, from: blob)
            lastWritten = blob
            loadFailed = false
            syncLanguageOverride()
        } catch {
            // A corrupt or older file must not be lost: copy it aside before
            // anything can overwrite it, keep the in-memory book, say so.
            // Stamped to the second, never reused: a rescue left from an
            // earlier failure must not stop this one being kept.
            loadFailed = true
            let folder = url.deletingLastPathComponent()
            let name = Store.rescueName(for: (try? Data(contentsOf: url)) ?? Data(), in: folder)
            let rescue = folder.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: rescue.path) {
                try? FileManager.default.copyItem(at: url, to: rescue)
            }
            saveError = String(localized: "Saved data could not be read, so this is an empty book and nothing is saved until you restore an earlier copy or erase. The old file is kept as \(name). \(error.localizedDescription)")
        }
    }

    // MARK: - Backups

    /// One copy of the book per day it changed, kept for `backupDays`. Taken
    /// from the file *before* the first write of the day, so yesterday's book
    /// survives anything today does to it — a bad build, a slip, a bad import.
    /// There is no cloud here: the app has no iCloud container, and a toggle
    /// that pretended otherwise cost a book once.
    private let backupDays = 30

    private var backupsDirectory: URL? {
        guard let dir = localURL?.deletingLastPathComponent() else { return nil }
        let folder = dir.appendingPathComponent("backups", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    /// For the copy taken right before a restore: the day already has its
    /// copy, and that one is what is being gone back to.
    private static let stampFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return f
    }()
    /// For a rescued unreadable book, which must never land on an old one.
    private static let secondFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f
    }()

    /// The rescue file for an unreadable book: the one already holding these
    /// bytes when there is one, so a book that fails on every launch is kept
    /// once, not once a launch; otherwise a new name stamped to the second.
    static func rescueName(for blob: Data, in folder: URL, now: Date = .now) -> String {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names.sorted() where name.hasPrefix("mochi.unreadable") && name.hasSuffix(".json") {
            if (try? Data(contentsOf: folder.appendingPathComponent(name))) == blob { return name }
        }
        return "mochi.unreadable-\(secondFormat.string(from: now)).json"
    }

    private func keepDailyCopy(of file: URL) {
        guard let folder = backupsDirectory, FileManager.default.fileExists(atPath: file.path) else { return }
        let today = folder.appendingPathComponent("mochi-\(Store.dayFormat.string(from: .now)).json")
        var newDay = false
        if !FileManager.default.fileExists(atPath: today.path) {
            try? FileManager.default.copyItem(at: file, to: today)
            newDay = true
        }
        for old in Store.backupsToDrop(backups, days: backupDays) { try? FileManager.default.removeItem(at: old.url) }
        if newDay { pruneReceipts() }
    }

    /// Timed copies kept, apart from the daily ones.
    static let timedCopies = 10

    /// The copies past what is kept, from a list newest first. Daily and
    /// timed copies are counted apart: a run of imports or restores, each
    /// leaving a timed copy, must not push out the 30 days.
    static func backupsToDrop(_ list: [BackupFile], days: Int = 30) -> [BackupFile] {
        Array(list.filter { !$0.timed }.dropFirst(days)) + Array(list.filter(\.timed).dropFirst(timedCopies))
    }

    struct BackupFile: Identifiable {
        var id: String { url.lastPathComponent }
        let url: URL
        let day: Date
        /// true for the copy taken just before a restore; it carries a time.
        let timed: Bool
        let bytes: Int
        var label: String {
            timed ? day.formatted(date: .abbreviated, time: .shortened) : day.formatted(date: .abbreviated, time: .omitted)
        }
    }

    /// Newest first.
    var backups: [BackupFile] {
        guard let folder = backupsDirectory,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.compactMap { name -> BackupFile? in
            guard name.hasPrefix("mochi-"), name.hasSuffix(".json") else { return nil }
            let stem = String(name.dropFirst(6).dropLast(5))
            let timed = Store.stampFormat.date(from: stem)
            guard let day = timed ?? Store.dayFormat.date(from: stem) else { return nil }
            let url = folder.appendingPathComponent(name)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            return BackupFile(url: url, day: day, timed: timed != nil, bytes: size)
        }
        .sorted { $0.day > $1.day }
    }

    /// Replaces the book with the file at `url`. The book as it stands is
    /// copied into today's backup first, so a wrong pick can be undone the
    /// same way. false when the file is not a Mochi book.
    @discardableResult
    func replaceBook(with url: URL) -> Bool {
        guard let decoded = readBookFile(url) else { return false }
        keepTimedCopy()
        data = decoded
        loadFailed = false
        lastWritten = nil
        syncLanguageOverride()
        save()
        // A version-1 file has no ledger start; it starts today, as at launch.
        startLedgerIfNeeded()
        return true
    }

    /// A book or an exported part of one, read from a file picked or opened
    /// from outside. nil when it is not a Mochi book.
    func readBookFile(_ url: URL) -> AppData? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let blob = try? Data(contentsOf: url),
              let keys = (try? JSONSerialization.jsonObject(with: blob) as? [String: Any])?.keys else { return nil }
        // Every key of a book is optional, so any JSON object would decode as
        // an empty one; without one of these it is someone else's file.
        guard !Set(keys).isDisjoint(with: ["items", "wallets", "cards", "schemaVersion", "exportedGroups"]) else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: blob)
    }

    /// A file opened from outside is copied into Documents/Inbox; that copy is
    /// ours to drop once the sheet showing it is closed, or every opening
    /// leaves one behind. Not on reading it: the sheet may read it again, and
    /// a file dropped before the user decided was gone if they cancelled.
    func dropInboxCopy(_ url: URL) {
        guard url.pathComponents.suffix(2).first == "Inbox" else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Takes `groups` from an exported file, replacing or merging each
    /// (`BookTransfer.apply`). The book as it stands is kept as a timed copy
    /// first, so Earlier copies can put it back.
    func importBook(_ file: AppData, groups: Set<BookGroup>, mode: BookImportMode) {
        guard !groups.isEmpty else { return }
        keepTimedCopy()
        data = BookTransfer.apply(file, to: data, groups: groups, mode: mode)
        loadFailed = false
        lastWritten = nil
        syncLanguageOverride()
        save()
        // A book that failed to load, merged into, still has no ledger start.
        startLedgerIfNeeded()
    }

    /// The book on disk, copied to a backup stamped to the minute. A second
    /// import or restore in the same minute keeps the first copy: that one
    /// is the book from before either, which is what a slip needs back.
    /// Import a statement takes one too.
    func keepTimedCopy() {
        guard let current = localURL, let folder = backupsDirectory,
              FileManager.default.fileExists(atPath: current.path) else { return }
        let stamp = folder.appendingPathComponent("mochi-\(Store.stampFormat.string(from: .now)).json")
        guard !FileManager.default.fileExists(atPath: stamp.path) else { return }
        try? FileManager.default.copyItem(at: current, to: stamp)
    }

    /// The book, or the chosen groups of it, as a file to hand to the share
    /// sheet: Files, AirDrop, iCloud Drive. `.mochi`, so the phone it lands
    /// on offers to open it in Mochi. nil if it cannot be written.
    func exportBookFile(groups: Set<BookGroup> = Set(BookGroup.allCases)) -> URL? {
        guard let blob = try? JSONEncoder().encode(BookTransfer.export(data, groups: groups)) else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("mochi-book-\(Store.dayFormat.string(from: .now)).\(Store.bookExtension)")
        do { try blob.write(to: url, options: .atomic) } catch { return nil }
        return url
    }

    /// Declared in Info.plist as com.hoangtuan.mochi.book.
    static let bookExtension = "mochi"
}
