import Foundation
import UIKit
import ImageIO

/// Transactions and the schedules that post them. Every figure is still a `Finance` call; this file only writes.
extension Store {

    // MARK: - Starting and keeping the ledger

    /// A book from before transactions starts keeping them today. Its balances
    /// become the openings and nothing already typed is counted again.
    func startLedgerIfNeeded(today: Date = .now) {
        guard data.ledgerStart == nil else { return }
        let start = Calendar.book.startOfDay(for: today)
        data.ledgerStart = start
        data.postedThrough = Calendar.book.date(byAdding: .day, value: -1, to: start)
        if data.transactions == nil { data.transactions = [] }
        if data.spendingCategories == nil { data.spendingCategories = SpendingCategory.defaults }
        data.schemaVersion = max(data.schemaVersion, 2)
        save()
    }

    /// Salary, bills, card payments and plan debits whose day has come and that are not in the book yet, oldest first.
    /// Nothing is booked on its own: a schedule is a plan, and a balance moves
    /// only once the user confirms the money moved (decision #40).
    var schedulesToConfirm: [Transaction] {
        Finance.duePostings(data, through: .now).sorted { $0.date < $1.date }
    }

    /// Books one schedule the user says happened, as the day's transaction.
    /// Offered again it would be skipped: an occurrence books once, even
    /// after its date was corrected (`Finance.scheduleSlackDays`).
    func confirmSchedule(_ t: Transaction) {
        guard let id = t.scheduleID, !Finance.isBooked(id, on: t.date, Finance.bookedSchedules(data)) else { return }
        addTransaction(t, applyRules: false)
    }

    /// Investments left the app, but one paid for while they were in it is
    /// still in the file with its holding: editing or deleting that payment
    /// moves the holding by the same (`sign` 1 adds, −1 takes back), so an
    /// older build reads a book that agrees with itself. Found by the
    /// schedule's id, never by name; "this year" moves only for a payment
    /// dated this year.
    private func applyToInvestment(_ t: Transaction, sign: Int, today: Date = .now) {
        guard t.kind == .move, let id = t.scheduleID, var invs = data.investments,
              let ix = invs.firstIndex(where: { $0.id == id }) else { return }
        let delta = sign * t.amount
        invs[ix].value = max(0, invs[ix].value + delta)
        invs[ix].contributed = max(0, invs[ix].contributed + delta)
        if Calendar.book.isDate(t.date, equalTo: today, toGranularity: .year) {
            invs[ix].contributedThisYear = max(0, invs[ix].contributedThisYear + delta)
        }
        data.investments = invs
    }

    // MARK: - Transactions

    var transactions: [Transaction] { data.transactions ?? [] }
    var spendingCategories: [SpendingCategory] { data.spendingCategories ?? SpendingCategory.defaults }
    var reviewCount: Int { transactions.filter(\.needsReview).count }
    var reviewQueue: Finance.ReviewQueue { Finance.reviewQueue(data) }
    func days(_ list: [Transaction]) -> [Finance.TransactionDay] { Finance.days(list) }

    /// Adds one, filling the category and account from a rule when the user
    /// left them for the book to decide.
    func addTransaction(_ t: Transaction, applyRules: Bool = true) {
        var t = t
        if applyRules { fill(&t) }
        var list = data.transactions ?? []
        list.append(t)
        data.transactions = list
        log(date: t.date, label: logLabel(t), detail: t.category, amount: t.amount, kind: logKind(t))
        save()
    }

    /// A move is between your own places: logged as one, never as money in.
    private func logKind(_ t: Transaction) -> String { t.kind == .move ? "x" : (t.amount < 0 ? "out" : "in") }
    private func logLabel(_ t: Transaction) -> String { t.merchant.isEmpty ? t.kind.rawValue : t.merchant }

    func updateTransaction(_ t: Transaction) {
        guard var list = data.transactions, let ix = list.firstIndex(where: { $0.id == t.id }) else { return }
        var t = t
        // A form opened before the bill was split holds a copy without its
        // split; saving it must not turn the IOUs into money nobody owes.
        if t.splitID == nil, t.myShare == nil {
            t.splitID = list[ix].splitID
            t.myShare = list[ix].myShare
        }
        if t.loanEventID == nil { t.loanEventID = list[ix].loanEventID }
        let before = list[ix]
        // The shares were typed against the old bill: a new amount or kind
        // leaves them adding up to nothing, so the split is taken back and
        // the editor says so before Save.
        if let sid = before.splitID, before.amount != t.amount || before.kind != t.kind || t.kind != .spend {
            unsplit(sid)
            t.splitID = nil
            t.myShare = nil
        }
        list[ix] = t
        data.transactions = list
        // A loan repayment typed again moves the loan by the difference.
        if let ev = t.loanEventID, before.amount != t.amount { adjustRepayment(event: ev, to: abs(t.amount)) }
        // An edited investment payment moves its holding by the difference:
        // the old figure comes off and the new one goes on, so a later delete
        // takes back what is there and no more.
        if before.amount != t.amount || before.date != t.date || before.kind != t.kind {
            applyToInvestment(before, sign: -1)
            applyToInvestment(t, sign: 1)
        }
        if before.amount != t.amount || before.account != t.account || before.kind != t.kind || before.toAccount != t.toAccount {
            log(date: t.date, label: logLabel(t), detail: String(localized: "Changed from \(format(before.amount))"),
                amount: t.amount - before.amount, kind: logKind(t))
        }
        save()
    }

    /// Takes the transaction and anything it created with it: the IOUs of a
    /// split, what a confirmed investment payment added to the holding, and
    /// what a loan repayment took off the loan. The book's stored copy is the one undone, so a form
    /// opened before a split still takes the split's IOUs with it.
    func deleteTransaction(_ t: Transaction) {
        let t = transactions.first { $0.id == t.id } ?? t
        data.transactions?.removeAll { $0.id == t.id }
        if let split = t.splitID { unsplit(split) }
        // A repayment's money is back in the wallet, so the loan is owed again.
        if let ev = t.loanEventID { adjustRepayment(event: ev, to: nil) }
        // Its payment raised the holding; without it the holding would stay raised.
        applyToInvestment(t, sign: -1)
        // The receipt photo stays: a copy from Earlier copies may bring the
        // transaction back, and the photo is not in the copy. It goes once
        // neither the book nor any kept copy refers to it (`pruneReceipts`).
        log(date: t.date, label: logLabel(t), detail: String(localized: "Deleted"), amount: -t.amount, kind: logKind(t))
        save()
    }

    /// "Looks right" on a row in To review: the guess is taken as it is.
    /// Does nothing to a row that still has a gap (`Finance.canSettleAsIs`).
    func settleAsIs(_ t: Transaction) {
        guard let now = transactions.first(where: { $0.id == t.id }), Finance.canSettleAsIs(now, data) else { return }
        markReviewed(now)
    }

    func canSettleAsIs(_ t: Transaction) -> Bool { Finance.canSettleAsIs(t, data) }

    func markReviewed(_ t: Transaction, category: String? = nil) {
        var t = t
        t.needsReview = false
        if let category { t.category = category }
        updateTransaction(t)
    }

    /// The rule for this shop or place, applied only where the user left a
    /// field empty: what they chose always wins over a rule. The mark from
    /// the last visit comes after it, and only when neither the fixed cost
    /// nor the category says: written on the spend it would beat both, on an
    /// Apple Pay tap or a card email with nobody looking.
    func fill(_ t: inout Transaction) {
        applyRule(to: &t)
        if t.kind == .spend, Finance.isBusiness(t, data) == nil { t.business = Finance.businessGuess(merchant: t.merchant, data) }
    }

    private func applyRule(to t: inout Transaction) {
        guard let r = Finance.rule(for: t.merchant, latitude: t.latitude, longitude: t.longitude, data) else { return }
        if t.category.isEmpty, !r.ask { t.category = r.category }
        if t.account.isEmpty, let a = r.account { t.account = a }
        if t.merchant.isEmpty { t.merchant = r.placeName }
    }

    /// The accounts a transaction can be on: wallets first, then cards.
    var accountNames: [String] { data.wallets.map(\.name) + data.cards.map(\.name) }

    func balance(of wallet: Wallet) -> Int { Finance.balance(of: wallet, data) }

    // MARK: - Belongings and their purchase

    /// A belonging bought since the book kept transactions was paid for from
    /// somewhere: that is booked as an asset purchase, so the card or wallet
    /// moves and Spending does not.
    func bookPurchase(of item: Item) {
        guard !item.cardName.isEmpty, !Finance.isLegacy(item.boughtOn, data) else { return }
        var list = data.transactions ?? []
        list.append(Transaction(date: item.boughtOn, amount: -item.cost, kind: .asset,
                                account: item.cardName, merchant: item.boughtFrom, note: item.name,
                                itemID: item.id, receiptFile: item.receiptFile))
        data.transactions = list
    }

    /// Keeps the booked purchase in step with an edited item. An item with
    /// no purchase booked (an import is records only) gets one only when the
    /// edit is to what paid or what it cost: fixing its name must not move a
    /// card's figures.
    func syncPurchase(of item: Item, was before: Item) {
        let paymentEdited = item.cardName != before.cardName || item.cost != before.cost
        if leavesPurchase(item, was: before) {
            // One part of a purchase the account did not pay for after all:
            // its share comes off, the other parts stay paid for, and it is a
            // thing of its own from here.
            handPurchaseOn(from: before)
            if let ix = data.items.firstIndex(where: { $0.id == item.id }) { data.items[ix].lotID = nil }
            return
        }
        guard var list = data.transactions else {
            if paymentEdited { bookPurchase(of: item) }
            return
        }
        // One purchase was paid from one account: naming another on a part
        // names it for them all.
        if item.cardName != before.cardName, let lot = item.lotID, bookedPurchase(of: item) != nil {
            for i in data.items.indices where data.items[i].lotID == lot { data.items[i].cardName = item.cardName }
        }
        let lot = lotParts(of: item)
        if let paid = bookedPurchase(of: item), let ix = list.firstIndex(where: { $0.id == paid.id }) {
            // Only an edit that cleared the payment takes the purchase out. An
            // item whose account was deleted under it has an empty name too,
            // and its purchase stays, as the deleted account's other
            // transactions do — renaming the item used to drop it.
            if item.cardName.isEmpty, !before.cardName.isEmpty { list.remove(at: ix) } else {
                // Parts sold off earlier were paid for by this same purchase.
                if paymentEdited || lot.count == 1 { list[ix].amount = -paidCost(of: item, changing: false) }
                list[ix].date = item.boughtOn
                if !item.cardName.isEmpty { list[ix].account = item.cardName }
                // The shop and note stay editable on the row (the transaction
                // editor offers them), so only an edit to the item's own shop
                // or name is carried over them.
                if item.boughtFrom != before.boughtFrom { list[ix].merchant = item.boughtFrom }
                if item.name != before.name { list[ix].note = item.name }
            }
            data.transactions = list
        } else if paymentEdited {
            bookPurchase(of: item)
        }
    }

    /// The transaction that paid for `item`, whichever part of the purchase
    /// it is linked to.
    private func bookedPurchase(of item: Item) -> Transaction? {
        let ids = Set(lotParts(of: item).map(\.id))
        return transactions.first { $0.kind == .asset && $0.itemID.map(ids.contains) == true }
    }

    /// Whether saving clears the account on one part of a booked purchase
    /// that still has others.
    private func leavesPurchase(_ item: Item, was before: Item) -> Bool {
        item.cardName.isEmpty && !before.cardName.isEmpty && lotParts(of: before).count > 1 && bookedPurchase(of: before) != nil
    }

    /// What one purchase comes to over its parts. `changing`: the account is
    /// being named for every part. Otherwise a part no account paid for (a
    /// sheet's) is left out, unless none has one: their account was deleted.
    private func paidCost(of item: Item, changing: Bool) -> Int {
        let lot = lotParts(of: item)
        let paid = lot.filter { !$0.cardName.isEmpty }
        return (changing || paid.isEmpty ? lot : paid).reduce(0) { $0 + $1.cost }
    }

    /// What saving the belonging does to the accounts, said before the
    /// button. Follows `bookPurchase` and `syncPurchase` exactly, so the line
    /// cannot promise a booking that saving does not make.
    func purchaseOutcome(of item: Item, was before: Item?, onPlan: Bool = false) -> String {
        let booked = bookedPurchase(of: item)
        if item.cardName.isEmpty {
            if let booked, let before, leavesPurchase(item, was: before) {
                return booked.purchaseGoesWithItem
                    ? String(localized: "Its \(format(before.cost)) share of the purchase on \(booked.account) comes out of the book. The other parts stay.")
                    : String(localized: "The purchase on \(booked.account) stays, for the other parts alone.")
            }
            if let booked, before?.cardName.isEmpty == false {
                return String(localized: "The \(format(-booked.amount)) purchase on \(booked.account) comes out of the book.")
            }
            if booked != nil { return String(localized: "Only the record changes. No account moves.") }
            return onPlan ? String(localized: "The plan pays for it, so no account changes now.")
                          : String(localized: "No account pays for it, so no account changes.")
        }
        let books: Bool
        if booked != nil {
            books = true
        } else if let before {
            books = (item.cardName != before.cardName || item.cost != before.cost)
                && !Finance.isLegacy(item.boughtOn, data)
        } else {
            books = !Finance.isLegacy(item.boughtOn, data)
        }
        guard books else {
            return Finance.isLegacy(item.boughtOn, data)
                ? String(localized: "Bought before the book kept transactions: only the record is saved.")
                : String(localized: "Only the record changes. No account moves.")
        }
        let day = item.boughtOn.formatted(.dateTime.day().month(.abbreviated))
        if booked != nil, let before, lotParts(of: item).count > 1 {
            let edited = item.cardName != before.cardName || item.cost != before.cost
            let total = edited ? paidCost(of: item, changing: item.cardName != before.cardName) : -(booked?.amount ?? 0)
            return String(localized: "\(format(total)) leaves \(item.cardName) on \(day), for every part of this purchase")
        }
        return String(localized: "\(format(item.cost)) leaves \(item.cardName) on \(day)")
    }

    var accountsByOwner: [Finance.OwnerAccounts] { Finance.accountsByOwner(data) }
    func usualPurchaseAccount(shop: String, owner: String) -> String {
        Finance.usualPurchaseAccount(shop: shop, owner: owner, data)
    }
    func saleAccount(channelName: String) -> String { Finance.saleAccount(channelName: channelName, data) }
    func costIfSoldNow(_ item: Item, channelName: String) -> Int {
        Finance.costIfSoldNow(item, channelName: channelName, data)
    }

    /// Turns a line of a receipt into a belonging: the item, and the
    /// transaction that paid for it switched from spend to asset.
    /// `linePrice`: the receipt line the item is. When the receipt paid for
    /// more than that line, only the line becomes the asset and the rest is
    /// kept as a spend of its own (`Finance.receiptSplit`) — the other things
    /// bought were still spending, and are not the item's cost.
    func makeBelonging(from t: Transaction, name: String, worth: Int, points: Int, toResell: Bool, linePrice: Int? = nil) -> Item {
        let share = Finance.receiptSplit(total: -t.amount, line: linePrice)
        var item = Item(name: name, boughtOn: t.date, buyPrice: share.item, boughtFrom: t.merchant,
                        cardName: t.account, pointsEarned: points, estimatedPrice: worth,
                        plannedChannel: data.channels.first?.name ?? "")
        item.receiptFile = t.receiptFile
        item.boughtToResell = toResell
        item.keep = !toResell
        item.valueHistory = [ValuePoint(date: t.date, value: worth)]
        data.items.insert(item, at: 0)
        var tx = t
        tx.kind = .asset
        tx.itemID = item.id
        tx.category = ""
        tx.amount = -share.item
        // A belonging needs no category, so only a missing figure keeps it
        // in To review.
        if tx.amount != 0 { tx.needsReview = false }
        var rest: Transaction?
        if share.rest > 0 {
            var r = t
            r.id = UUID().uuidString
            r.amount = -share.rest
            r.note = String(localized: "The rest of the receipt with \(name)")
            // The photo stays with the belonging: deleting this spend must
            // not take the item's receipt with it.
            r.receiptFile = nil
            r.needsReview = r.needsReview || r.category.isEmpty
            if let paid = t.foreignAmount, t.amount != 0 {
                // The foreign figure shared the same way, cents kept.
                let part = (paid * Double(share.item) / Double(-t.amount) * 100).rounded() / 100
                tx.foreignAmount = part
                r.foreignAmount = paid - part
            }
            rest = r
        }
        var list = data.transactions ?? []
        let isNew = !list.contains { $0.id == t.id }
        if let ix = list.firstIndex(where: { $0.id == t.id }) { list[ix] = tx } else { list.append(tx) }
        if let rest { list.append(rest) }
        data.transactions = list
        if isNew { log(date: tx.date, label: name, detail: tx.merchant, amount: tx.amount, kind: "out") }
        if let rest { log(date: rest.date, label: rest.merchant.isEmpty ? name : rest.merchant, detail: rest.category, amount: rest.amount, kind: "out") }
        save()
        return item
    }

    // MARK: - Bills split before sharing left the app

    /// Takes back exactly what one split added to each person: their share
    /// off what they owe and its line off their history. A person's loan goes
    /// only when that share was all there was to it — money lent before the
    /// split stays owed.
    func unsplit(_ splitID: String) {
        for ix in data.loans.indices.reversed() {
            guard let e = data.loans[ix].history.firstIndex(where: { $0.id == splitID }) else { continue }
            let event = data.loans[ix].history[e]
            // Books from before `value` kept only the printed figure.
            let share = event.value ?? Int(event.amount.filter(\.isNumber)) ?? 0
            data.loans[ix].history.remove(at: e)
            data.loans[ix].amount = max(0, data.loans[ix].amount - share)
            if data.loans[ix].amount == 0 && data.loans[ix].history.isEmpty { data.loans.remove(at: ix) }
        }
    }

    /// Who shares a split bill, as its IOUs say.
    func splitPeople(_ t: Transaction) -> [String] {
        guard let id = (transactions.first { $0.id == t.id } ?? t).splitID else { return [] }
        return data.loans.filter { $0.history.contains { $0.id == id } }.map(\.person)
    }

    // MARK: - Categories and rules

    func addSpendingCategory(_ c: SpendingCategory) {
        var list = spendingCategories
        guard !list.contains(where: { $0.name == c.name }) else { return }
        list.append(c)
        data.spendingCategories = list
        save()
    }

    func deleteSpendingCategory(_ c: SpendingCategory) {
        keepingMarks {
            var list = spendingCategories
            list.removeAll { $0.id == c.id }
            data.spendingCategories = list
            if var txs = data.transactions {
                for i in txs.indices where txs[i].category == c.name { txs[i].category = "" }
                data.transactions = txs
            }
        }
        // A rule left naming the category would settle Apple Pay taps under a
        // name that no longer exists, so they would never reach To review.
        if var rs = data.rules {
            for i in rs.indices where rs[i].category == c.name { rs[i].category = "" }
            rs.removeAll { $0.category.isEmpty && $0.account == nil && !$0.ask && $0.belongingOver == nil }
            data.rules = rs
        }
        save()
    }

    func rulesUsing(spendingCategory name: String) -> Int {
        rules.filter { $0.category == name }.count
    }

    var rules: [Rule] { data.rules ?? [] }

    /// Adds a rule and fills in the transactions already in the book that it
    /// matches and the user has not categorised.
    func addRule(_ r: Rule) {
        var list = rules
        list.append(r)
        data.rules = list
        if var txs = data.transactions {
            for i in txs.indices where txs[i].category.isEmpty && txs[i].kind == .spend {
                if Finance.rule(for: txs[i].merchant, latitude: txs[i].latitude, longitude: txs[i].longitude, data)?.id == r.id {
                    txs[i].category = r.category
                }
            }
            data.transactions = txs
        }
        save()
    }

    func deleteRule(_ r: Rule) {
        data.rules?.removeAll { $0.id == r.id }
        save()
    }

    /// A category chosen for the same shop this many times is worth a rule.
    /// A shop a rule already covers is not offered one: a place rule matches
    /// by where, not by name, so the name alone would miss it and the rule
    /// would be offered twice.
    func suggestedRule(for merchant: String) -> Rule? {
        guard !merchant.isEmpty, Finance.rule(for: merchant, data) == nil else { return nil }
        let key = Finance.searchKey(merchant).letters
        if !key.isEmpty, rules.contains(where: { !$0.placeName.isEmpty && Finance.searchKey($0.placeName).letters == key }) { return nil }
        let atShop = transactions.filter { $0.merchant == merchant }
        if atShop.contains(where: { t in
            t.latitude != nil && t.longitude != nil
                && Finance.rule(for: t.merchant, latitude: t.latitude, longitude: t.longitude, data) != nil
        }) { return nil }
        let same = atShop.filter { !$0.category.isEmpty }
        guard same.count >= 3, let top = Dictionary(grouping: same, by: \.category).max(by: { $0.value.count < $1.value.count }),
              top.value.count >= 3 else { return nil }
        return Rule(contains: merchant, category: top.key)
    }

    // MARK: - Settings

    func answerStillUsing(_ r: Recurring, keep: Bool) {
        var r = r
        r.lastAsked = .now
        if !keep { r.active = false }
        updateRecurring(r)
    }

    func setRate(_ code: String, _ rate: Double) {
        var r = data.rates ?? [:]
        r[code] = rate
        data.rates = r
        save()
    }

    var notificationPrefs: NotificationPrefs { data.notifications ?? NotificationPrefs() }
    func setNotificationPrefs(_ p: NotificationPrefs) { data.notifications = p; save() }

    var household: Household { data.household ?? Household() }
    func setHousehold(_ h: Household) { data.household = h; save() }

    func finishCheckin() { data.lastCheckin = .now; save() }

    // MARK: - Figures the new screens read

    var thisMonth: DateInterval { Calendar.book.dateInterval(of: .month, for: .now)! }
    /// How many of this month's spends a rule filled in and still stand as it set them.
    func ruleUsesThisMonth(_ rule: Rule) -> Int { Finance.ruleUses(rule, in: thisMonth, data) }
    var lastMonth: DateInterval {
        let start = Calendar.book.date(byAdding: .month, value: -1, to: thisMonth.start)!
        return Calendar.book.dateInterval(of: .month, for: start)!
    }
    func spending(in interval: DateInterval) -> Int { Finance.spending(data, in: interval) }
    func spendingByCategory(in interval: DateInterval) -> [Finance.Share] { Finance.spendingByCategory(data, in: interval) }
    func spendingByMerchant(in interval: DateInterval) -> [Finance.Share] { Finance.spendingByMerchant(data, in: interval) }
    func monthlySpending(months: Int = 6) -> [Finance.MonthSpend] { Finance.monthlySpending(data, months: months) }
    func belongingBuys(in interval: DateInterval) -> Int { Finance.belongingBuys(data, in: interval) }
    func spendingSummary(_ p: Finance.SpendingPeriod, containing date: Date, by split: Finance.SpendingSplit) -> Finance.SpendingSummary {
        Finance.spendingSummary(data, p, containing: date, by: split)
    }
    func nextSpendingInterval(_ p: Finance.SpendingPeriod, after i: DateInterval) -> DateInterval? {
        Finance.nextSpendingInterval(data, p, after: i)
    }
    func incomeFlow(in interval: DateInterval, shares: [Finance.Share]) -> Finance.IncomeFlow {
        Finance.incomeFlow(data, in: interval, shares: shares)
    }
    /// Pay period is a choice only when there is a payday to count from.
    var spendingPeriods: [Finance.SpendingPeriod] {
        Finance.payday(data) == nil ? [.month, .year] : Finance.SpendingPeriod.allCases
    }
    func flow(in interval: DateInterval) -> Finance.Flow { Finance.flow(data, in: interval) }
    func transactions(in interval: DateInterval?, filter: Finance.TransactionFilter = .all, search: String = "") -> [Transaction] {
        Finance.transactions(data, in: interval, filter: filter, search: search)
    }
    /// What the Apple Pay or card email automation last booked, for
    /// Settings › Automatic capture to say whether its setup works.
    func captureStatus(_ source: TransactionSource) -> Finance.CaptureStatus { Finance.captureStatus(source, data) }
    var belongingsMonthlyCost: Int { Finance.belongingsMonthlyCost(data) }

    /// A month's real cost said the right way round: something worth more
    /// than was paid is gaining, not "costing -¥374".
    func monthlyCostLine(_ cost: Int) -> String {
        cost > 0 ? String(localized: "Costing \(format(cost)) a month")
            : cost < 0 ? String(localized: "Gaining \(format(-cost)) a month")
            : String(localized: "Holding its value")
    }

    /// The same for a row's figure: "¥2,400/mo", "+¥374/mo".
    func perMonth(_ cost: Int) -> String {
        cost < 0 ? String(localized: "+\(format(-cost))/mo") : String(localized: "\(format(cost))/mo")
    }
    var belongingsWorth: Int { Finance.belongingsWorth(data) }
    func realCostPerMonth(_ item: Item) -> Int? { Finance.realCostPerMonth(item) }
    var subscriptions: [Recurring] { Finance.subscriptions(data).sorted { Finance.nextOccurrence($0, after: .now) < Finance.nextOccurrence($1, after: .now) } }
    var subscriptionsMonthly: Int { Finance.subscriptionsMonthly(data) }
    func recurringDue(month: Date) -> [Finance.RecurringDue] { Finance.recurringDue(data, month: month) }
    /// The calendar: each fixed item on the day its money moves, from whichever month it was typed for.
    func recurringCalendar(month: Date) -> [Int: [Finance.RecurringDue]] { Finance.recurringCalendar(data, month: month) }
    var pausedRecurring: [Recurring] { Finance.pausedRecurring(data) }
    func recurringTotals(month: Date) -> Finance.RecurringTotals { Finance.recurringTotals(recurringDue(month: month)) }
    func cashAfterPlan(sale: SaleRecord, plan: Installment) -> Int { Finance.cashAfterPlan(sale: sale, plan: plan, today: .now) }
    func balanceAdjustment(for wallet: Wallet, typed: Int) -> Int { Finance.balanceAdjustment(for: wallet, typed: typed, data) }
    func place(near lat: Double, _ lon: Double) -> Finance.Place? { Finance.place(near: lat, lon, data) }

    // MARK: - Receipts on disk

    /// Photos live beside the book, never inside it.
    private var receiptsDirectory: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let folder = dir.appendingPathComponent("receipts", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    /// Saves the photo and returns the file name a transaction keeps.
    func saveReceipt(_ image: UIImage) -> String? {
        guard let folder = receiptsDirectory, let jpeg = image.jpegData(compressionQuality: 0.7) else { return nil }
        let name = "\(UUID().uuidString).jpg"
        do { try jpeg.write(to: folder.appendingPathComponent(name), options: .atomic) } catch { return nil }
        return name
    }

    /// The same, joined under or over an earlier part of the receipt, with
    /// the drawing and the JPEG made off the main thread: a full camera photo
    /// takes long enough to stall Check and save while it is typed in.
    /// The earlier part's file is left for the caller to delete.
    func saveReceipt(_ image: UIImage, joining earlier: String?, earlierAbove: Bool) async -> String? {
        guard let folder = receiptsDirectory else { return nil }
        let earlierURL = earlier.map { folder.appendingPathComponent($0) }
        return await Task.detached(priority: .userInitiated) { () -> String? in
            var photo = image
            if let earlierURL, let first = UIImage(contentsOfFile: earlierURL.path) {
                photo = earlierAbove ? ReceiptReader.stacked(first, image) : ReceiptReader.stacked(image, first)
            }
            guard let jpeg = photo.jpegData(compressionQuality: 0.7) else { return nil }
            let name = "\(UUID().uuidString).jpg"
            do { try jpeg.write(to: folder.appendingPathComponent(name), options: .atomic) } catch { return nil }
            return name
        }.value
    }

    /// A receipt photo made small on the way off the disk, off the main
    /// thread: Check and save draws a thumbnail and a side picture, and
    /// decoding the full camera JPEG on every redraw made typing lag.
    func receiptImage(_ name: String, maxPixels: Int) async -> UIImage? {
        guard let url = receiptsDirectory?.appendingPathComponent(name) else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceShouldCacheImmediately: true,
                                            kCGImageSourceThumbnailMaxPixelSize: maxPixels]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(UIImage.init(cgImage:))
        }.value
    }

    func receiptImage(_ name: String) -> UIImage? {
        guard let url = receiptsDirectory?.appendingPathComponent(name) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    func receiptURL(_ name: String) -> URL? { receiptsDirectory?.appendingPathComponent(name) }

    func deleteReceipt(_ name: String) {
        guard let url = receiptsDirectory?.appendingPathComponent(name) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Drops receipt photos that nothing can show again: not this book, not
    /// a kept copy (daily, timed or the unreadable rescue), since a restore
    /// brings back the rows but not the photos. A photo less than a day old
    /// is left alone: Check and save keeps it before its spend is booked.
    /// Taken once a day, with the daily copy, off the main thread.
    func pruneReceipts() {
        guard !loadFailed, let folder = receiptsDirectory,
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let inUse = Set((data.transactions ?? []).compactMap(\.receiptFile) + data.items.compactMap(\.receiptFile))
        let rescues = ((try? FileManager.default.contentsOfDirectory(atPath: support.path)) ?? [])
            .filter { $0.hasPrefix("mochi.unreadable") }.map { support.appendingPathComponent($0) }
        let copies = backups.map(\.url) + rescues
        let cutoff = Date.now.addingTimeInterval(-86_400)
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            let names = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
                .filter { $0.hasSuffix(".jpg") && !inUse.contains($0) }
            guard !names.isEmpty else { return }
            let blobs = copies.compactMap { try? Data(contentsOf: $0) }
            for name in names {
                let url = folder.appendingPathComponent(name)
                guard let made = (try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
                      made < cutoff else { continue }
                let key = Data(name.utf8)
                if blobs.contains(where: { $0.range(of: key) != nil }) { continue }
                try? fm.removeItem(at: url)
            }
        }
    }

    var receiptFiles: [URL] {
        guard let folder = receiptsDirectory,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.filter { $0.hasSuffix(".jpg") }.map { folder.appendingPathComponent($0) }
    }
}
