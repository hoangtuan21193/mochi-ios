import Foundation

/// What Home's first card reads: the cards' nearest debits, which account
/// each leaves, and the move that keeps a short account from failing.
extension Store {
    /// The end of the cards' nearest round of statements — Safe to spend's
    /// horizon when it is left on the default.
    var cardsHorizon: Date { Finance.Horizon.cards.end(data, today: .now) }

    /// Each card debit up to `cardsHorizon`, soonest first.
    var cardDebits: [Finance.ScheduledEvent] {
        Finance.events(data, from: .now, to: cardsHorizon).filter { $0.kind == .card }
    }
    var cardDebitsTotal: Int { cardDebits.reduce(0) { $0 - $1.amount } }
    /// The same debits a day to a line, for the Cards to pay widget.
    var cardDays: [Finance.CardDay] { Finance.cardDays(data, to: cardsHorizon) }

    /// Moves between your own accounts that keep every debit up to the
    /// horizon from failing.
    var transfersNeeded: [Finance.TransferSuggestion] {
        Finance.transfersNeeded(data, to: horizon.end(data, today: .now))
    }

    /// The same moves over the cards' round, which is what Home's first card
    /// is about — Safe to spend's horizon may stop before a card is debited.
    var cardMoves: [Finance.TransferSuggestion] { Finance.transfersNeeded(data, to: cardsHorizon) }
    /// Accounts that fail before the cards' round ends, movable or not.
    var cardShortfalls: [Finance.AccountShortfall] { Finance.accountShortfalls(data, to: cardsHorizon) }
    /// Can this round of cards be paid.
    var cardRound: Finance.CardRoundVerdict { Finance.cardRound(data, to: cardsHorizon) }

    /// Home's warning as one sentence, for answers that are not Home — Ask
    /// Mochi's "What do I pay next?" and Siri's: the same fact is said in
    /// every place it is asked about. nil while the round is covered.
    var cardRoundLine: String? {
        func day(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated)) }
        switch cardRound {
        case .covered:
            return nil
        case .accountShort(let s, let move):
            let short = String(localized: "\(accountLabel(s.account)) is \(format(s.shortBy)) short on \(day(s.date)).")
            guard let move else {
                return short + " " + String(localized: "No other account has that much to spare before then.")
            }
            return short + " " + String(localized: "Move \(format(move.amount)) from \(accountLabel(move.from)) by \(day(move.deadline)).")
        case .householdShort(let amount, let from):
            return data.safetyBuffer > 0
                ? String(localized: "Short \(format(amount)) by \(day(from)), keeping the \(format(data.safetyBuffer)) safety reserve.")
                : String(localized: "Short \(format(amount)) by \(day(from)).")
        }
    }

    /// "Linh’s MUFG": an account someone else in the household owns, named
    /// with whose it is; your own stays its plain name.
    func accountLabel(_ account: String) -> String {
        guard let w = data.wallets.first(where: { $0.name == account }), w.ownerID != "me",
              let owner = owner(id: w.ownerID) else { return account }
        return String(localized: "\(owner.name)’s \(account)")
    }

    /// Charged on cards, paid after the horizon: shown, never subtracted.
    var chargedNotBilled: Int {
        Finance.chargedNotBilled(data, after: horizon.end(data, today: .now))
    }

    /// What an account holds today, by name.
    func balance(ofAccount name: String) -> Int? {
        data.wallets.first { $0.name == name }.map { Finance.balance(of: $0, data) }
    }

    func transferArrives(amount: Int, fee: Int) -> Int { Finance.transferArrives(amount: amount, fee: fee) }

    func balancesAfterMove(from: String, to: String, amount: Int, fee: Int = 0) -> Finance.MoveBalances {
        Finance.balancesAfterMove(from: from, to: to, amount: amount, fee: fee, data)
    }
}

extension Store {
    /// Points that buy anything, at their value — the part in net worth.
    var spendablePoints: Int { Finance.spendablePointsValue(data) }
    /// Points tied to one shop, counted as points.
    var shopPoints: Int { Finance.shopPoints(data) }
    /// The things Net worth's Belongings figure is made of.
    var stockForCash: [Item] { Finance.stockForCash(data) }
    func trade(_ item: Item) -> Finance.TradeResult { Finance.trade(item, data) }
    /// What sold in a period made, cash and points apart.
    func profitWithPoints(for period: Finance.Period) -> Finance.TradeResult { Finance.profitWithPoints(data, for: period) }
}

/// Buy advice reads the book's memory: what like things sold for, what a
/// shop pays back in points, what a marketplace keeps.
extension Store {
    var targetProfit: Int { data.targetProfit ?? 10_000 }
    func setTargetProfit(_ value: Int) { data.targetProfit = value; save() }
    /// Shops the book has bought from, most used first.
    var shops: [String] { Finance.shops(data) }
    /// Channels a thing can be sold on for cash: Buy advice solves for yen.
    var cashChannels: [SalesChannel] { data.channels.filter { !$0.isPoints } }
    func pointRate(atShop shop: String) -> Double { Finance.pointRate(atShop: shop, data) }
    func buyAdvice(sellFor: Int, channel: String, postage: Int, shop: String) -> Finance.BuyAdvice {
        Finance.buyAdvice(sellFor: sellFor, channel: channel, postage: postage, shop: shop, target: targetProfit, data)
    }
}

/// A card's usage email, passed over by a Shortcuts Mail automation.
extension Store {
    /// Books the email as a spend on its card, filled from the book's memory,
    /// waiting in To review. nil when the email is not a card spend; the card
    /// is left empty for the review when the book has none, or two, that fit.
    /// `added` is false when Apple Pay had booked the tap already: nothing
    /// was written, and that spend may well be settled, not in To review.
    @discardableResult
    func addCardEmail(subject: String, body: String) -> (transaction: Transaction, added: Bool)? {
        guard let mail = CardEmailParser.parse(subject: subject, body: body) else { return nil }
        let card = CardEmailParser.card(for: mail, in: data.cards)?.name ?? ""
        // Apple Pay may have booked the same tap already: one spend, not two.
        // Only a tap on a known card is that copy — two equal emails in a day
        // are two spends, and a card nobody can name matches nothing.
        if !card.isEmpty,
           let same = Finance.sameSpend(data, amount: mail.amount, account: card, on: mail.date ?? .now, only: .applePay) {
            return (same, false)
        }
        var t = Transaction(date: mail.date ?? .now, amount: -mail.amount, kind: .spend, account: card,
                            merchant: mail.merchant, source: .email)
        fill(&t)
        t.needsReview = true
        addTransaction(t, applyRules: false)
        return (t, true)
    }
}

/// "Add a spend" from Siri: an amount and perhaps a shop, nothing else.
extension Store {
    /// The account and category come from the book's memory, as an Apple
    /// Pay tap's do (decision #42): a rule first, then the last settled spend
    /// at that shop. It is not handed the first wallet — a guess saved as
    /// settled would never be looked at again — so a spend the book cannot
    /// place waits in To review.
    @discardableResult
    func addSpokenSpend(amount: Int, merchant: String?, on date: Date = .now) -> Transaction {
        var t = Transaction(date: date, amount: -abs(amount), kind: .spend, account: "", merchant: merchant ?? "")
        fill(&t)
        let guess = Finance.tapGuess(merchant: t.merchant, walletCard: nil, data)
        if t.category.isEmpty, !guess.asks { t.category = guess.category }
        if t.account.isEmpty { t.account = Finance.usualAccount(atShop: t.merchant, data) }
        t.needsReview = !Finance.tapIsSettled(t, asks: guess.asks)
        addTransaction(t, applyRules: false)
        return t
    }
}

/// Money's lines beside each account, card and plan.
extension Store {
    var accountNotes: [Finance.AccountNote] { Finance.accountNotes(data) }
    var cardLines: [Finance.CardLine] { Finance.cardLines(data) }
    /// A card's page: what it has been charged on no statement yet.
    func cardCharges(for card: CreditCard, cyclesBack: Int = 0) -> Finance.CardCharges {
        Finance.cardCharges(for: card, data, cyclesBack: cyclesBack)
    }
    /// An account's and a card's next weeks, for their own pages.
    func comingUp(of wallet: Wallet) -> Finance.AccountComingUp { Finance.comingUp(of: wallet, data) }
    func comingUp(of card: CreditCard) -> Finance.AccountComingUp { Finance.comingUp(of: card, data) }
    /// An account's page: this month's transactions on it, in and out.
    func walletMonth(_ wallet: Wallet, month: Date? = nil) -> Finance.WalletMonth { Finance.walletMonth(wallet, data, month: month) }
    var firstReadingThisYear: Date? { Finance.firstReadingThisYear(data) }
    var installmentDebitsThisMonth: Int {
        Finance.installmentDebits(data, in: Calendar.book.dateInterval(of: .month, for: .now)!)
    }
}

extension Store {
    var cardTotals: Finance.CardTotals { Finance.cardTotals(data) }
}

extension Store {
    func pointBalance(_ wallet: PointWallet) -> Int { Finance.pointBalance(wallet, data) }
}

extension Store {
    func netWorthSeries(_ range: Finance.NetWorthRange) -> Finance.NetWorthSeries { Finance.netWorthSeries(data, range) }
    var largestUnbilledPurchase: Item? { Finance.largestUnbilledPurchase(data) }
}

/// Which accounts each form may offer, so a picker never lists a place the
/// money cannot go.
extension Store {
    /// Where a marketplace balance can be withdrawn to: the other wallets that
    /// are not marketplaces themselves. A balance paying out to itself, or to
    /// another balance that also waits on a withdrawal, would never reach an
    /// account that pays a bill.
    func payoutTargets(for walletID: String?) -> [String] {
        data.wallets.filter { $0.id != walletID && !$0.isMarketplace }.map(\.name)
    }

    /// Where a fixed item can be paid from or land in. Income lands in a
    /// wallet only: salary "paid into" a card was dropped from every forecast,
    /// because a card-paid entry is read as a charge on its statement.
    func payers(income: Bool) -> [String] { income ? data.wallets.map(\.name) : payers }
}

/// What a delete takes with it, said in its alert before the button.
extension Store {
    func transactionsUsing(spendingCategory name: String) -> Int { Finance.transactionsUsing(spendingCategory: name, data) }
    func itemsUsing(category name: String) -> Int { Finance.itemsUsing(category: name, data) }
}
