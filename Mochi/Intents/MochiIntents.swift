import AppIntents
import SwiftUI

/// Siri, Shortcuts, Spotlight and the Action button. Each intent reads the
/// same `Store` the screens do, so what Siri says is what Home shows. Money
/// figures ask for Face ID on a locked phone; adding a spend works locked and
/// waits in To review.

/// What you have, as Home heads with it (decision #36). The type keeps its
/// old name so shortcuts made with it still run.
struct SafeToSpendIntent: AppIntent {
    static let title: LocalizedStringResource = "How much do I have"
    static let description = IntentDescription("Your bank, cash and marketplace balances, and the cash left once the cards due are paid.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let store = Store.shared
        // The book in memory is an empty one: its ¥0 is not what you have.
        guard !store.loadFailed else {
            return .result(dialog: "Mochi could not open your book. Open Mochi to see why.") {
                IntentSnippet(title: String(localized: "You have"), value: "—", line: String(localized: "Mochi could not open your book. Open Mochi to see why."))
            }
        }
        let total = store.holdings.total
        let line = store.cardsDue > 0
            ? String(localized: "Cards due \(store.format(store.cardsDue)) · \(store.format(store.leftAfterCards)) cash left after")
            : String(localized: "No card due this round")
        // The phrase "How much can I spend" lands here too, so the answer
        // says both figures: what you have, and what the cards leave of the
        // money that pays them (decision #44).
        let said = store.cardsDue > 0
            ? String(localized: "You have \(store.format(total)); \(store.format(store.leftAfterCards)) of cash is left once the cards are paid.")
            : String(localized: "You have \(store.format(total)); no card is due this round.")
        return .result(dialog: "\(said)") {
            IntentSnippet(title: String(localized: "You have"), value: store.format(total), line: line)
        }
    }
}

/// Net profit so far this month, as Home and Reports work it out.
struct ProfitThisMonthIntent: AppIntent {
    static let title: LocalizedStringResource = "Profit this month"
    static let description = IntentDescription("What selling made so far this month, after goods, fees, postage and business expenses.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let store = Store.shared
        guard !store.loadFailed else {
            return .result(dialog: "Mochi could not open your book. Open Mochi to see why.") {
                IntentSnippet(title: String(localized: "Profit this month"), value: "—", line: String(localized: "Mochi could not open your book. Open Mochi to see why."))
            }
        }
        let r = store.businessThisMonth
        let line = r.isEmpty ? String(localized: "Nothing sold yet this month.")
            : String(localized: "\(r.sold) sold · sales of \(store.format(r.sales))")
        return .result(dialog: "\(store.profitAnswer)") {
            IntentSnippet(title: String(localized: "Profit this month"), value: store.signed(r.profit), line: line)
        }
    }
}

struct NextPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "What do I pay next"
    static let description = IntentDescription("The next payments and the cash left after them.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let store = Store.shared
        guard !store.loadFailed else {
            return .result(dialog: "Mochi could not open your book. Open Mochi to see why.") {
                IntentSnippet(title: String(localized: "Next payment"), value: "—", line: String(localized: "Mochi could not open your book. Open Mochi to see why."))
            }
        }
        let due = Array(store.paymentsDue.filter { $0.amount < 0 }.prefix(2))
        guard let first = due.first else {
            return .result(dialog: "Nothing is due before the cards' next debit.") {
                IntentSnippet(title: String(localized: "Next payment"), value: "—", line: String(localized: "Nothing due"))
            }
        }
        // A shortage Home warns about is said with the payment, as Ask Mochi says it.
        let said = [store.nextPaymentLine(first), store.cardRoundLine].compactMap { $0 }.joined(separator: " ")
        return .result(dialog: "\(said)") {
            IntentSnippet(title: String(localized: "Next payment"),
                          value: store.format(-first.amount),
                          line: (due.map { "\($0.date.formatted(.dateTime.day().month(.abbreviated))) · \($0.names.formatted(.list(type: .and))) \(store.format(-$0.amount))" }
                                 + [store.cardsLeftLine].compactMap { $0 }).joined(separator: "\n"))
        }
    }
}

struct AddSpendIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a spend"
    static let description = IntentDescription("Records a spend; the account and category come from your rules and past spends, or wait for you in To review.")

    @Parameter(title: "Amount") var amount: Int
    @Parameter(title: "Shop") var merchant: String?

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$amount) at \(\.$merchant)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        // Nothing is kept while the book on disk cannot be read (`Store.save`).
        guard !store.loadFailed else {
            return .result(dialog: "Mochi could not open your book, so this spend was not added. Open Mochi to see why.")
        }
        let t = store.addSpokenSpend(amount: amount, merchant: merchant)
        if t.account.isEmpty {
            return .result(dialog: "Added \(store.format(amount)). It waits in To review for the account it was paid from.")
        }
        return .result(dialog: t.needsReview
                       ? "Added \(store.format(amount)) on \(t.account). It waits in To review for a category."
                       : "Added \(store.format(amount)) to \(SpendingCategory.shown(t.category)) on \(t.account).")
    }
}

/// The Shortcuts Wallet ("Transaction" before iOS 26) automation hands over
/// what Apple Pay just charged, and with Run Immediately on it books it with
/// no one looking: the category and account come from the book's memory
/// (`Finance.tapGuess`), and a tap that leaves nothing in question is saved
/// as done. Only what the book cannot answer — a new shop, a card it has not
/// matched, a rule set to ask, no figure — waits in To review, and the
/// account picked there is remembered for the next tap on that card. With
/// Ask me on, Mochi shows the spend over whatever is on screen instead: Save
/// books it, Later (or no answer) leaves it in To review. The type keeps its
/// old name so automations made with it still run.
struct LogApplePayIntent: AppIntent {
    static let title: LocalizedStringResource = "Add an Apple Pay spend"
    static let description = IntentDescription("For the Shortcuts Wallet automation: set Amount, Merchant and Card from Shortcut Input. Wallet transaction reads whatever they leave out.")
    static let isDiscoverable = true

    /// Text, not a number: the Wallet automation's Amount is a formatted
    /// currency ("¥1,200"), and Shortcuts' own conversion of it to a number
    /// can come through as nothing. `CardEmailParser.tapAmount` reads it.
    /// Every field is optional: Shortcuts stops a Run Immediately automation
    /// to ask for a required one, and some issuers leave the merchant (or
    /// even the amount) empty, so a missing field must book, not ask.
    /// The whole transaction, connected to Shortcut Input when the action is
    /// added under the Wallet trigger (`CardEmailParser.walletInput`). As
    /// text it may be no more than the transaction's name, so the fields are
    /// what the setup asks for; they win over it when they are set.
    @Parameter(title: "Wallet transaction", description: "Shortcut Input. Mochi reads from it what Amount, Merchant and Card leave out.",
               inputConnectionBehavior: .connectToPreviousIntentResult) var input: String?
    @Parameter(title: "Amount") var amount: String?
    @Parameter(title: "Merchant") var merchant: String?
    @Parameter(title: "Card") var card: String?
    /// Off by default: an automation is there so nobody has to answer it.
    @Parameter(title: "Ask me", description: "Show each spend and ask for its category. Off books it on its own; only what Mochi can’t tell waits in To review.",
               default: false) var ask: Bool
    @Parameter(title: "Category") var category: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        // A book that could not be read is an empty one in memory: writing the
        // tap would save that over the real file.
        guard !store.loadFailed else {
            return .result(dialog: "Mochi could not open your book, so this spend was not added. Open Mochi to see why.")
        }
        // The whole Shortcut Input, whether it came in its own field or was
        // dropped into Amount: read for whatever the fields left out. An
        // Amount that is only a figure is the field and wins over the text,
        // which can hold other figures ("100円ショップ").
        let plain = self.amount.flatMap { CardEmailParser.isPlainAmount($0) ? $0 : nil }
        let texts = [input, plain == nil ? self.amount : nil].compactMap { $0 }.filter { !$0.isEmpty }
        let whole = texts.filter { $0.contains(where: \.isLetter) }.joined(separator: "\n")
        let read = CardEmailParser.walletInput(texts.joined(separator: "\n"))
        let amount = plain ?? read.amount
        let merchant = (merchant?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? read.merchant ?? ""
        let walletCard = (card ?? read.card).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
        let guess = Finance.tapGuess(merchant: merchant, walletCard: walletCard, store.data)
        var t = Transaction(date: .now, amount: 0, kind: .spend,
                            account: guess.account.isEmpty ? Finance.account(forWalletCard: walletCard, store.data) : guess.account,
                            merchant: merchant, source: .applePay)
        t.walletCard = walletCard
        // What Wallet handed over, kept on a tap that waits for a look, so a
        // shape this reading missed can be seen and taught to it.
        if !whole.isEmpty { t.note = whole }
        let shown = merchant.isEmpty ? String(localized: "Apple Pay") : merchant
        // No figure from Wallet: kept with ¥0 so the tap is not lost, and the
        // amount is typed in To review.
        guard let typed = amount, let paid = CardEmailParser.tapFigure(typed) else {
            store.fill(&t)
            if t.category.isEmpty, !guess.asks { t.category = guess.category }
            t.needsReview = true
            store.addTransaction(t, applyRules: false)
            return .result(dialog: "A spend at \(shown) is in To review with no amount: type it there. So the next one has it, set Amount to Shortcut Input › Amount in the automation.")
        }
        t.amount = -Int(paid.rounded())
        // Paid abroad: the figure is kept as charged and turned into the
        // book's at the day's rate, looked up if the book has none yet. The
        // card bills its own rate later; this is the estimate until then.
        var foreign: String?
        if let code = CardEmailParser.tapCurrency(typed), code != store.currency.code {
            foreign = code
            t.currency = code
            t.foreignAmount = paid
            // A short wait: Shortcuts stops an automation that hangs, and the
            // tap would be lost. No rate in time means To review, not nothing.
            t.rate = await store.rate(for: code, timeout: 6)
            t.amount = -(t.rate.map { Finance.convert(paid, rate: $0) } ?? 0)
        }
        let charged = foreign.map { Currency.foreign(paid, code: $0) } ?? store.format(-t.amount)
        // The card's email may have booked this tap already; only its copy is
        // the same spend — a typed or scanned one of the same figure that day
        // is another purchase. Not on an
        // unknown account: a tap wrongly skipped is lost, one booked twice
        // only waits in To review.
        let already: Transaction? = if t.account.isEmpty {
            nil
        } else if let foreign {
            Finance.sameSpend(store.data, paid: paid, currency: foreign, account: t.account, on: t.date, only: .email)
        } else {
            Finance.sameSpend(store.data, amount: -t.amount, account: t.account, on: t.date, only: .email)
        }
        if already != nil {
            return .result(dialog: "\(charged) at \(shown) is already in Mochi.")
        }
        store.fill(&t)
        if t.category.isEmpty, !guess.asks { t.category = guess.category }
        // No rate yet means no yen figure: nothing to confirm, only a rate to type.
        if let foreign, t.rate == nil {
            t.needsReview = true
            store.addTransaction(t, applyRules: false)
            return .result(dialog: "\(charged) at \(shown) is in To review. Type the \(foreign) rate there to count it.")
        }
        let line = foreign == nil ? "\(charged) at \(shown)" : "\(charged) (≈ \(store.format(-t.amount))) at \(shown)"
        guard ask else {
            // A figure picked loose out of the text is never the only source
            // of the amount: "100円ショップ" reads as ¥100.
            let loose = plain == nil && !read.amountKeyed
            t.needsReview = loose || !Finance.tapIsSettled(t, asks: guess.asks)
            if !t.needsReview, !whole.isEmpty { t.note = "" }
            store.addTransaction(t, applyRules: false)
            return .result(dialog: t.needsReview ? "\(line) is in To review." : "Saved \(line) as \(SpendingCategory.shown(t.category)).")
        }
        do {
            if t.category.isEmpty {
                // Nothing to guess from: the list straight away.
                let names = store.spendingCategories.map(\.name)
                let picked = try await $category.requestDisambiguation(among: names.map(SpendingCategory.shown), dialog: "Category for \(line)")
                t.category = names.first { SpendingCategory.shown($0) == picked } ?? picked
            } else {
                try await requestConfirmation(
                    result: .result(dialog: "\(line) on \(t.account.isEmpty ? String(localized: "Apple Pay") : t.account). Save it as \(SpendingCategory.shown(t.category))?") {
                        IntentSnippet(title: String(localized: "Just paid"), value: charged,
                                      line: "\(shown) · \(t.account)\n" + String(localized: "Category \(SpendingCategory.shown(t.category))"))
                    },
                    confirmationActionName: .custom(acceptLabel: "Save", acceptAlternatives: [],
                                                    denyLabel: "Later", denyAlternatives: []),
                    showPrompt: false)
            }
            // Answered: the question asked is settled, the rest may not be.
            t.needsReview = !Finance.tapIsSettled(t, asks: false)
            if !t.needsReview, !whole.isEmpty { t.note = "" }
            store.addTransaction(t, applyRules: false)
            return .result(dialog: t.needsReview ? "\(line) is in To review." : "Saved \(line) as \(SpendingCategory.shown(t.category)).")
        } catch {
            // Later, or no answer: kept, waiting for a look.
            t.needsReview = true
            store.addTransaction(t, applyRules: false)
            return .result(dialog: "\(line) is in To review.")
        }
    }
}

/// The Shortcuts Mail automation hands over a card's usage email. It is read
/// on the phone and becomes a spend in To review; an email that is not a
/// card spend books nothing.
struct ReadCardEmailIntent: AppIntent {
    static let title: LocalizedStringResource = "Read a card email"
    static let description = IntentDescription("For the Shortcuts Email automation: pass the email’s Subject and Body.")
    static let isDiscoverable = true

    @Parameter(title: "Subject") var subject: String
    @Parameter(title: "Body") var body: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        guard !store.loadFailed else {
            return .result(dialog: "Mochi could not open your book, so this spend was not added. Open Mochi to see why.")
        }
        guard let (t, added) = store.addCardEmail(subject: subject, body: body) else {
            return .result(dialog: "This email has no card spend Mochi can read.")
        }
        // Apple Pay booked this tap already, perhaps settled: say so, rather
        // than send the user to To review for nothing.
        guard added else { return .result(dialog: "\(store.format(-t.amount)) at \(t.merchant) is already in the book.") }
        return .result(dialog: "\(store.format(-t.amount)) at \(t.merchant) is in To review.")
    }
}

/// The Sell form from the Action button or Siri. Opened by the app's own
/// link, the way the widgets do, so `RootTabView` puts away whatever sheet is
/// up first.
struct AddSaleIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a sale"
    static let description = IntentDescription("Opens the Sell form: pick something from your stock and type what it sold for.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await UIApplication.shared.open(URL(string: "mochi://sell")!)
        return .result()
    }
}

/// Buy advice from the Action button or Siri, standing in the shop.
struct BuyAdviceIntent: AppIntent {
    static let title: LocalizedStringResource = "Buy advice"
    static let description = IntentDescription("Opens Buy advice: the most to pay and still make what you want.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Store.shared.pendingBuyAdvice = true
        return .result()
    }
}

struct ScanReceiptIntent: AppIntent {
    static let title: LocalizedStringResource = "Scan a receipt"
    static let description = IntentDescription("Opens the receipt camera.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Store.shared.pendingCapture = true
        return .result()
    }
}

/// Money lent has left the app. The type stays so a shortcut built on it
/// says so instead of breaking; nothing offers it any more.
struct WhoOwesMeIntent: AppIntent {
    static let title: LocalizedStringResource = "Who owes me"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "Mochi no longer keeps money lent. What you typed is still in your book’s file.")
    }
}

struct MochiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ProfitThisMonthIntent(), phrases: ["Profit this month in \(.applicationName)",
                                                               "Did I make money in \(.applicationName)"],
                    shortTitle: "Profit this month", systemImageName: "chart.bar")
        AppShortcut(intent: AddSaleIntent(), phrases: ["Add a sale in \(.applicationName)",
                                                       "I sold something in \(.applicationName)"],
                    shortTitle: "Add a sale", systemImageName: "tag")
        AppShortcut(intent: SafeToSpendIntent(), phrases: ["How much do I have in \(.applicationName)",
                                                           "How much can I spend in \(.applicationName)"],
                    shortTitle: "You have", systemImageName: "yensign.circle")
        AppShortcut(intent: NextPaymentIntent(), phrases: ["What do I pay next in \(.applicationName)"],
                    shortTitle: "Next payment", systemImageName: "calendar")
        AppShortcut(intent: AddSpendIntent(), phrases: ["Add a spend in \(.applicationName)"],
                    shortTitle: "Add a spend", systemImageName: "plus.circle")
        AppShortcut(intent: ScanReceiptIntent(), phrases: ["Scan a receipt in \(.applicationName)"],
                    shortTitle: "Scan receipt", systemImageName: "text.viewfinder")
        AppShortcut(intent: BuyAdviceIntent(), phrases: ["Buy advice in \(.applicationName)"],
                    shortTitle: "Buy advice", systemImageName: "lightbulb")
    }
}

/// What Siri shows under the spoken answer.
struct IntentSnippet: View {
    let title: String
    let value: String
    let line: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "MOCHI · \(title.uppercased())").font(Organic.metaStrong).foregroundStyle(Organic.n600)
            Text(verbatim: value).font(Organic.hero)
            Text(verbatim: line).font(Organic.value).foregroundStyle(Organic.n600)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
