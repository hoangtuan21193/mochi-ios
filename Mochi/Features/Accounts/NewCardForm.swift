import SwiftUI

/// What the New credit card form holds. Kept by whoever shows the form, so
/// closing and reopening it does not lose what was typed.
struct NewCardDraft: Hashable {
    var name = ""
    var due: Int?
    var closing: Int?
    var debt = 0
    var ownerID = "me"
    var payFrom = ""
    var last4 = ""
}

/// The New credit card form: inline in Money, and inside Buy,
/// where the card that paid may not be in the book yet.
struct NewCardForm: View {
    @Environment(Store.self) private var store
    @Binding var draft: NewCardDraft
    /// Called with the name the card was saved under.
    let onAdd: (String) -> Void
    /// Where no header button closes the form, it has its own way out.
    var onCancel: (() -> Void)? = nil

    private var dueValue: Int { dayOfMonth(draft.due) ?? 0 }

    /// A card is almost never added on the day it is opened: it arrives with a
    /// balance already on it. Asking for that balance here, instead of making
    /// the user add the card and then reopen it to "correct" the debt, is the
    /// difference between one step and three.
    var body: some View {
        Card {
            Text("New credit card").font(Organic.title)
            HelpText("The statement prints both days: the payment day (お支払日) and the closing day (締め日).")
                .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                FormField("Card name (Saison, Rakuten…)", text: $draft.name)
                // One name for one figure: the card's own form calls it the
                // last statement too (A2). A new card may have none yet.
                HStack(spacing: 8) {
                    MoneyField("Last statement", value: $draft.debt)
                    NumberField("Payment day", value: $draft.due)
                }
                HelpText("No statement yet? Type what the card owes now.")
                // Asked for, not optional. Without it the book cannot tell
                // what is already on a statement from what was charged since,
                // and has to treat the typed figure as everything owed — which
                // makes the two figures on the card screen guesses.
                HStack(spacing: 8) {
                    NumberField("Closing day", value: $draft.closing)
                    NumberField("Last 4 digits", digits: $draft.last4, count: 4)
                }
                if !store.data.wallets.isEmpty {
                    PaidFromPicker(options: store.data.wallets.map(\.name), selection: $draft.payFrom)
                }
                OwnerPicker(selection: $draft.ownerID)
                if let problem = store.accountNameProblem(draft.name) ?? fieldProblem {
                    HelpText(verbatim: problem, tone: .warning)
                } else {
                    Text(verbatim: preview).font(Organic.meta).foregroundStyle(Organic.n600)
                }
                HStack(spacing: 12) {
                    Spacer()
                    if let onCancel { MiniButton(title: "Cancel", action: onCancel) }
                    AddPill {
                        guard !draft.name.trimmingCharacters(in: .whitespaces).isEmpty, !store.isAccountNameTaken(draft.name), fieldProblem == nil, dueValue > 0 else { return }
                        let name = draft.name.trimmingCharacters(in: .whitespaces)
                        store.addCard(CreditCard(name: name, dueDay: dueValue,
                                                 debt: draft.debt, ownerID: draft.ownerID,
                                                 closingDay: closingValue,
                                                 payFrom: draft.payFrom.isEmpty ? nil : draft.payFrom,
                                                 last4: draft.last4.isEmpty ? nil : draft.last4))
                        onAdd(name)
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty || store.isAccountNameTaken(draft.name) || fieldProblem != nil || dueValue <= 0)
                }
            }
        }
    }

    /// Reads the form back as the row it is about to become, so a wrong due
    /// day or a forgotten balance is caught before Add, not after.
    /// nil when the field is blank or nonsense, which is the honest answer:
    /// a card whose cycle is unknown says so rather than guessing a day.
    private var closingValue: Int? { dayOfMonth(draft.closing) }

    /// A day outside 1–31 or a short card number is said, not quietly
    /// dropped: a closing day of 32 used to turn into "no closing day".
    /// Quiet until something is typed, so an empty form opens on its
    /// preview and not on a warning.
    private var fieldProblem: String? {
        guard draft.due != nil || draft.closing != nil || !draft.last4.isEmpty else { return nil }
        return CardSheetView.fieldProblem(due: draft.due, closing: draft.closing, last4: draft.last4)
    }

    private var preview: String {
        var parts: [String] = []
        parts.append(draft.debt > 0
                     ? String(localized: "\(store.format(draft.debt)) goes onto card debt now")
                     : String(localized: "Nothing owed yet"))
        // An empty payment day is the field's own business, not the preview's.
        if dueValue > 0 { parts.append(store.dueLabel(day: dueValue)) }
        // Say what is lost by leaving it blank, before Add, not after.
        if let closing = closingValue {
            parts.append(CardSheetView.closes(on: closing))
        } else {
            parts.append(String(localized: "without a closing day, new charges can’t be told from the statement"))
        }
        if !draft.payFrom.isEmpty { parts.append(String(localized: "offered from \(draft.payFrom) to confirm on the due day")) }
        else if store.data.wallets.isEmpty { parts.append(String(localized: "add an account to pay it from")) }
        return parts.joined(separator: " · ")
    }
}
