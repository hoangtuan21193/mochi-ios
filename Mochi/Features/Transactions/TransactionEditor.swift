import SwiftUI

/// Add or change one transaction. The same form reviews what a scan, Apple
/// Pay or an import brought in: every field arrives filled, and saving is
/// the confirmation. It ends, as every form does, by saying what will happen.
struct TransactionEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closePane) private var closePane

    /// Editing a transaction already in the book.
    var existing: Transaction? = nil
    /// A new one that arrives filled in (from a scan or a place).
    var prefill: Transaction? = nil

    @State private var t = Transaction(date: .now, amount: 0, kind: .spend, account: "")
    @State private var amount = 0
    @State private var foreign = false
    @State private var foreignCode = "VND"
    @State private var foreignAmount = 0.0
    @State private var rateText = ""
    @State private var confirmingDelete = false
    @State private var toStock = false
    /// The thing this purchase paid for, opened from the row that names it.
    @State private var openItem: Item?
    @State private var suggested: Rule?
    @State private var baseline = FormBaseline()
    /// The kept receipt, read off the main thread at thumbnail size: read in
    /// the body, the full JPEG was decoded again on every keystroke.
    @State private var receipt: UIImage?
    private var draft: [AnyHashable] { [t, amount, foreign, foreignCode, foreignAmount, rateText] }
    /// The kind it opened as. A new one whose kind alone was switched is
    /// nothing typed: Close asked "Discard changes?" over an empty form.
    @State private var startKind: TransactionKind = .spend
    private var dirtyDraft: [AnyHashable] {
        guard isNew else { return draft }
        var k = t
        k.kind = startKind
        return [k, amount, foreign, foreignCode, foreignAmount, rateText]
    }

    private var isNew: Bool { existing == nil }

    /// The title follows the kind picked, so income is not added under "Add a spend".
    private var newTitle: LocalizedStringKey {
        switch t.kind {
        case .income: "Add income"
        case .move: "Add a move"
        case .refund: "Add a refund"
        default: "Add a spend"
        }
    }

    var body: some View {
        SheetScaffold(title: isNew ? newTitle : "Transaction", isDirty: baseline.isDirty(dirtyDraft)) {
            if !isNew, t.needsReview {
                HelpText(reviewOrigin, tone: .warning)
            }
            Card {
                if isPurchase {
                    // The thing bought is where its price, its date and what paid
                    // for it live; this row follows it, and an edit here would
                    // be written over (or, as a spend, charged twice).
                    Text(verbatim: store.format(amount)).font(Organic.display(30))
                    HelpText("What you paid for this. Change its price, date or what paid on its own page; this follows it.")
                        .padding(.top, 4)
                    // The way to where the help line sends the user.
                    if let item = store.data.items.first(where: { $0.id == t.itemID }) {
                        Button { openItem = item } label: { ListRow(title: item.name, chevron: true) }
                            .buttonStyle(.plain)
                            .overlay(alignment: .top) { Hairline() }
                            .padding(.top, 4)
                    }
                } else {
                    // A correction is not a choice of kind: it only says how
                    // far the typed balance was from the book.
                    if t.kind != .adjustment {
                        ChipPicker(options: ["spend", "income", "move", "refund"], selection: t.kind.rawValue,
                                   display: { kindName($0) }) { t.kind = TransactionKind(rawValue: $0) ?? .spend }
                            .padding(.bottom, 8)
                    }
                    MoneyField("Amount", value: $amount, prominent: true)
                }
                if t.kind == .spend || t.kind == .refund {
                    Toggle("Paid in another currency", isOn: $foreign).font(Organic.body).tint(Organic.accent2)
                        .padding(.top, 6)
                    if foreign { foreignFields }
                }
            }
            Card {
                FormField(t.kind == .move ? "What for (optional)" : t.kind == .income ? "Who paid you" : "Shop", text: $t.merchant)
                if t.kind == .spend || t.kind == .refund {
                    ChipPicker(label: "Category", options: store.spendingCategories.map(\.name), selection: t.category,
                                   display: { Text(verbatim: SpendingCategory.shown($0)) }) { t.category = $0 }
                        .padding(.top, 8)
                    ChipPicker(label: "Business or personal?", options: ["business", "personal"],
                               selection: marked.map { $0 ? "business" : "personal" } ?? "",
                               display: { $0 == "business" ? Text("Business") : Text("Personal") }) { t.business = $0 == "business" }
                        .padding(.top, 8)
                    if marked == nil {
                        HelpText("Not marked: it stays out of your net profit until you say.").padding(.top, 4)
                    } else if t.business == nil {
                        HelpText("Filled in from the shop, the fixed cost or the category. Tap to change it for this one.").padding(.top, 4)
                    }
                }
                if !isPurchase {
                    ChoiceOrText(label: t.kind == .move ? "From" : (t.kind == .income ? "Into" : "Paid with"),
                               options: store.accountNames, selection: t.account) {
                        t.account = $0
                        // A move into the account it leaves is no move.
                        if t.toAccount == $0 { t.toAccount = nil }
                    }
                    .padding(.top, 8)
                }
                if t.kind == .move {
                    ChoiceOrText(label: "To", options: moveTargets, selection: t.toAccount ?? "") { t.toAccount = $0 }
                        .padding(.top, 8)
                }
                if !isPurchase {
                    DateRow("When", selection: $t.date, components: [.date, .hourAndMinute])
                        .padding(.top, 8)
                }
                FormField("Note", text: $t.note).padding(.top, 8)
                if let place = t.placeName {
                    Label { Text(verbatim: place) } icon: { Image(systemName: "mappin") }
                        .font(Organic.caption).foregroundStyle(Organic.n600).padding(.top, 8)
                }
            }
            if t.receiptFile != nil, let image = receipt {
                Card {
                    Text("Receipt").font(Organic.title)
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: Organic.rSmall)).padding(.top, 6)
                    Text("Kept on your device").font(Organic.caption).foregroundStyle(Organic.n600)
                }
            }
            HelpText(verbatim: preview)
            if splitChanges {
                HelpText(verbatim: String(localized: "Saving takes back the split with \(splitWith.formatted(.list(type: .and))); the whole bill counts as yours."))
            }
            PrimaryButton(title: isNew ? "Save" : (t.needsReview ? "Done" : "Save")) { save() }
                .disabled(!canSave)
            if !isNew {
                if t.kind == .spend {
                    // Written first, as Save would: the thing is made
                    // from the book's copy, without a currency the form
                    // switched off. Not confirmed here: closing the sheet
                    // without saving must leave it in To review, and
                    // Store.makeBelonging takes it out when it is saved.
                    SecondaryButton(title: "Put it in Stock") { if write(confirm: false) != nil { toStock = true } }
                }
                DeleteButton(title: "Delete") { confirmingDelete = true }
            }
        }
        .onAppear(perform: load)
        .task(id: t.receiptFile) {
            receipt = nil
            if let file = t.receiptFile { receipt = await store.receiptImage(file, maxPixels: 800) }
        }
        .alert("Delete this transaction?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { if let existing { store.deleteTransaction(existing) }; close() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The balance it changed goes back to what it was without it.")
        }
        .alert("Always put \(suggested?.contains ?? "") in \(SpendingCategory.shown(suggested?.category ?? ""))?",
               isPresented: Binding(get: { suggested != nil }, set: { if !$0 { suggested = nil; close() } })) {
            Button("Make it a rule") { if let r = suggested { store.addRule(r) }; suggested = nil; close() }
            Button("Not now", role: .cancel) { suggested = nil; close() }
        } message: {
            Text("You chose it there three times. New ones will be filled in; you can still change any of them.")
        }
        .sheet(isPresented: $toStock) {
            MakeBelongingView(transaction: store.transactions.first { $0.id == current.id } ?? current) { close() }
                .outsidePane()
        }
        .sheet(item: $openItem) { item in
            // A sheet of its own, not the pane: this form may be in one, and
            // the thing's page closes its sheet through dismiss.
            NavigationStack {
                ItemDetailView(item: item)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { openItem = nil } } }
            }
            // Measured and page-size: a default sheet on a foldable's inner
            // screen reports compact, and its page's two columns stayed one.
            .measuresPaneWidth()
            .wideSheet()
        }
    }

    /// Another currency than the book's own: a VND book is never offered VND.
    private var currencies: [String] { ["JPY", "VND", "USD", "EUR", "KRW"].filter { $0 != store.currency.code } }

    private var foreignFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            // A tap abroad can bring a currency outside the usual four; it gets its chip.
            ChipPicker(options: currencies.contains(foreignCode) || foreignCode == store.currency.code ? currencies : currencies + [foreignCode],
                       selection: foreignCode) {
                foreignCode = $0
                if let r = store.data.rates?[$0] { rateText = String(r) }
            }
            HStack(spacing: 8) {
                MoneyField("Paid", value: $foreignAmount, unit: .suffix(foreignCode), fractionDigits: Currency.fractionDigits(foreignCode))
                FormField("Per \(store.currency.symbol)1", text: $rateText, decimal: true).frame(width: 110)
            }
            if let rate = Finance.parseRate(rateText), rate > 0, foreignAmount > 0 {
                HelpText("≈ \(store.format(Finance.convert(foreignAmount, rate: rate))) at \(rateText) \(foreignCode) per \(store.currency.symbol)1 · your rate, it never changes by itself")
            } else {
                HelpText("Type the rate from your exchange or remittance slip.")
            }
        }
        .padding(.top, 6)
        // "VND" is where a new spend starts; in a VND book that is the book's
        // own money, so the first other one is picked instead.
        .onAppear { if foreignCode == store.currency.code, let first = currencies.first { foreignCode = first } }
        .onChange(of: foreignAmount) { _, _ in syncForeign() }
        .onChange(of: rateText) { _, _ in syncForeign() }
    }

    private func syncForeign() {
        if let rate = Finance.parseRate(rateText), rate > 0, foreignAmount > 0 { amount = Finance.convert(foreignAmount, rate: rate) }
    }

    private var moveTargets: [String] {
        store.accountNames.filter { $0 != t.account } + store.installments.map(\.name)
    }

    private var current: Transaction {
        var c = t
        c.amount = signedAmount
        return c
    }

    private var signedAmount: Int {
        switch t.kind {
        case .spend, .asset: return -abs(amount)
        // A correction keeps the way it went: added to the balance or taken off.
        case .adjustment: return (t.amount < 0 ? -1 : 1) * abs(amount)
        default: return abs(amount)
        }
    }

    /// What was paid for a thing is edited on the thing.
    private var isPurchase: Bool { t.kind == .asset && t.itemID != nil }

    /// The mark as saving leaves it: said here, else what the last spend at
    /// this shop was (`Store.fill` writes that on a new one), else what its
    /// fixed cost or category says.
    private var marked: Bool? {
        if let said = t.business { return said }
        if isNew, t.kind == .spend, let last = Finance.businessGuess(merchant: t.merchant, store.data) { return last }
        return store.isBusiness(t)
    }

    /// Who shares this bill, if it was split.
    private var splitWith: [String] { existing.map { store.splitPeople($0) } ?? [] }

    /// Saving takes the split back (`Store.updateTransaction`): the shares
    /// were typed against the bill as it was.
    private var splitChanges: Bool {
        guard !splitWith.isEmpty, let stored = store.transactions.first(where: { $0.id == t.id }) else { return false }
        return stored.amount != signedAmount || stored.kind != t.kind
    }

    /// A move needs somewhere to go other than where it starts.
    private var canSave: Bool {
        guard amount > 0, !t.account.isEmpty else { return false }
        if t.kind == .move { return !(t.toAccount ?? "").isEmpty && t.toAccount != t.account }
        return true
    }

    /// Where a row waiting in To review came from; the form looks like any
    /// other, and Done is what takes it out.
    private var reviewOrigin: LocalizedStringKey {
        switch t.source {
        case .applePay: "From Apple Pay, waiting in To review for a check."
        case .email: "From a card email, waiting in To review for a check."
        case .statement: "From a statement, waiting in To review for a check."
        case .scan: "From a scanned receipt, waiting in To review for a check."
        default: "Waiting in To review for a check."
        }
    }

    private var preview: String {
        let line = outcome
        // Only a line that says what saving does gets the second half.
        guard !isNew, t.needsReview, canSave else { return line }
        return metaLine(line, String(localized: "off To review"))
    }

    private var outcome: String {
        // Name only what is missing: asking for an account that is already
        // picked sends the eye looking for a field that is fine.
        // Income lands somewhere; everything else is paid from somewhere.
        if amount <= 0, t.account.isEmpty {
            return t.kind == .income ? String(localized: "Type the amount and pick where it lands.")
                                     : String(localized: "Type the amount and pick where it was paid from.")
        }
        if amount <= 0 { return String(localized: "Type the amount.") }
        if t.account.isEmpty { return t.kind == .income ? String(localized: "Pick where it lands.") : String(localized: "Pick where it was paid from.") }
        let where_ = t.account
        if t.kind == .move, !canSave { return String(localized: "Pick where it goes.") }
        switch t.kind {
        case .spend:
            if store.isCard(where_), let card = store.data.cards.first(where: { $0.name == where_ }) {
                let c = store.cycle(for: card)
                return String(localized: "\(store.format(amount)) goes on \(where_) · paid \(c.unbilledDue.formatted(.dateTime.day().month(.abbreviated)))")
            }
            return String(localized: "\(store.format(amount)) leaves \(where_) · counted in \(t.category.isEmpty ? String(localized: "no category") : SpendingCategory.shown(t.category))")
        case .income: return String(localized: "\(store.format(amount)) lands in \(where_)")
        case .move: return String(localized: "\(store.format(amount)) moves from \(where_) to \(t.toAccount ?? "…") · not spending")
        case .refund: return String(localized: "\(store.format(amount)) comes back to \(where_)")
        case .adjustment:
            return signedAmount < 0
                ? String(localized: "\(store.format(amount)) taken off \(where_) · a correction, not spending")
                : String(localized: "\(store.format(amount)) added to \(where_) · a correction, not income")
        case .asset:
            // Money does not leave a card; it goes on it, as a spend's line says.
            return store.isCard(where_)
                ? String(localized: "\(store.format(amount)) went on \(where_) for goods · not an expense")
                : String(localized: "\(store.format(amount)) left \(where_) for goods · not an expense")
        }
    }

    private func kindName(_ raw: String) -> Text {
        switch raw {
        case "income": return Text("Income")
        case "move": return Text("Move")
        case "refund": return Text("Refund")
        default: return Text("Spend")
        }
    }

    private func load() {
        if let base = existing ?? prefill {
            t = base
            amount = abs(base.amount)
            if let c = base.currency, let f = base.foreignAmount {
                foreign = true; foreignCode = c; foreignAmount = f
                rateText = base.rate.map { String($0) } ?? ""
            }
        } else {
            t.account = store.data.wallets.first?.name ?? store.accountNames.first ?? ""
        }
        // A row that came without an account (a tap the book could not
        // place) is offered only the account this shop was last paid from;
        // otherwise it stays on Choose, so Done cannot book it somewhere
        // nobody picked.
        if t.account.isEmpty { t.account = Finance.usualAccount(atShop: t.merchant, store.data) }
        startKind = t.kind
        baseline.mark(draft)
    }

    /// Open beside the list on a wide screen, closing puts the list back alone.
    private func close() {
        if let closePane { closePane() } else { dismiss() }
    }

    private func save() {
        guard let out = write(confirm: true) else { return }
        if out.kind == .spend, let r = store.suggestedRule(for: out.merchant) { suggested = r; return }
        close()
    }

    /// Writes the form to the book; `confirm` takes it out of To review.
    @discardableResult
    private func write(confirm: Bool) -> Transaction? {
        guard canSave else { return nil }
        var out = current
        if confirm { out.needsReview = false }
        if foreign, let rate = Finance.parseRate(rateText), rate > 0 {
            out.currency = foreignCode; out.foreignAmount = foreignAmount; out.rate = rate
            store.setRate(foreignCode, rate)
        } else if !foreign {
            out.currency = nil; out.foreignAmount = nil; out.rate = nil
        }
        if out.kind != .move { out.toAccount = nil }
        if out.kind != .spend && out.kind != .refund { out.business = nil }
        if isNew { store.addTransaction(out) } else { store.updateTransaction(out) }
        startKind = t.kind
        baseline.mark(draft)
        return out
    }
}

/// Puts a spend into Stock: what it bought, what that should sell for and
/// the points it earned. The money has left either way; this says it became
/// a thing to sell, or one of your own.
struct MakeBelongingView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let transaction: Transaction
    var done: () -> Void = {}
    @State private var name = ""
    @State private var worth = 0
    @State private var points = 0
    @State private var toResell = true
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [name, worth, points, toResell] }

    var body: some View {
        SheetScaffold(title: "Put it in Stock", isDirty: baseline.isDirty(draft)) {
            Card {
                Text(verbatim: metaLine(transaction.merchant, transaction.date.formatted(date: .abbreviated, time: .omitted), transaction.account))
                    .font(Organic.caption).foregroundStyle(Organic.n600)
                Text(verbatim: store.format(-transaction.amount)).font(Organic.display(30))
            }
            Card {
                FormField("What it is", text: $name, capitalises: false)
                MoneyField(toResell ? "Selling price expected" : "Worth now", value: $worth).padding(.top, 8)
                MoneyField("Points earned", value: $points, unit: .suffix("pt")).padding(.top, 8)
                HelpText("Your own figure: recent sold prices or a trade-in quote.").padding(.top, 6)
                ToggleRow(title: Text("Keep it for myself"), detail: Text("Kept under Mine, never in stock or profit"),
                          isOn: Binding(get: { !toResell }, set: { toResell = !$0 }))
            }
            Card {
                // The figures net worth will hold (`Finance.belongingEffect`):
                // to sell on counts what it would bring, not the worth typed.
                let effect = store.belongingEffect(of: transaction, worth: worth, toResell: toResell)
                Text("What this changes").font(Organic.title)
                // The spend leaves Spending whole; its amount is what comes off.
                // Net worth gains what the thing is counted at — the money left
                // when the spend was booked.
                LineRow(label: "Spending", value: store.signed(effect.spending))
                LineRow(label: "Net worth", value: store.signed(effect.netWorth),
                        tone: effect.netWorth > 0 ? .positive : .neutral,
                        total: true)
            }
            // Save is greyed until it has a name, so the line says why.
            if name.trimmingCharacters(in: .whitespaces).isEmpty {
                HelpText("Type what it is to save it.")
            } else {
                HelpText(toResell ? "It waits in Stock as not listed yet. What it cost counts in your profit when it sells."
                                  : "It goes under Mine in Stock.")
            }
            PrimaryButton(title: toResell ? "Add to stock" : "Save") {
                guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                _ = store.makeBelonging(from: transaction, name: name, worth: worth, points: points, toResell: toResell)
                dismiss(); done()
            }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear {
            // The note may say what it is; the shop never does, and a
            // thing called "Life Supermarket" was one tap away.
            name = transaction.note
            worth = -transaction.amount
            baseline.mark(draft)
        }
    }
}
