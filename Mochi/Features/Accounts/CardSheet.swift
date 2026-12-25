import SwiftUI

// MARK: - Card: edit, delete

struct CardSheetView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let card: CreditCard

    @State private var name = ""
    @State private var dueDay: Int?
    @State private var closingDay: Int?
    @State private var debt = 0
    @State private var ownerID = "me"
    @State private var payFrom = ""
    @State private var last4 = ""
    @State private var confirmingDelete = false
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [name, dueDay, closingDay, debt, ownerID, payFrom, last4] }

    /// The card as it stands now, so the sheet keeps up with edits.
    private var live: CreditCard { store.data.cards.first { $0.id == card.id } ?? card }

    var body: some View {
        // With "Paid from" set the payment is offered under Money › Fixed costs ›
        // To confirm on the due day (decision #40). The figures and the
        // charges are on the card's page (`CardDetailView`); this is the form
        // its Edit card opens.
        SheetScaffold(verbatimTitle: live.name, isDirty: baseline.isDirty(draft)) {
            editBlock
            // At the foot, away from Save: the two sat one under the other.
            DeleteButton(title: "Delete card") { confirmingDelete = true }
                .padding(.top, 4)
        }
        .onAppear {
            name = live.name; dueDay = live.dueDay
            closingDay = live.closingDay
            debt = store.cycle(for: live).statementAmount; ownerID = live.ownerID
            payFrom = live.payFrom ?? ""; last4 = live.last4 ?? ""
            baseline.mark(draft)
        }
        .alert("Delete \(live.name)?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { store.deleteCard(live); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(live.debt > 0
                 ? "It still carries \(store.format(live.debt)) of debt, which will disappear from your totals."
                 : "What you bought on it stays in the book but loses the card link.")
        }
    }

    // MARK: edit

    private var editBlock: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                FormField("Card name", text: $name)
                if let problem = store.accountNameProblem(name, except: live.id) {
                    HelpText(verbatim: problem, tone: .warning)
                }
                HStack(spacing: 8) {
                    NumberField("Payment day", value: $dueDay)
                    NumberField("Closing day", value: $closingDay)
                }
                MoneyField("Last statement", value: $debt)
                HelpText("Type what the statement says when it differs from what the book added up; the book adds up the next one itself from the charges on this card.")
                NumberField("Last 4 digits (for receipts)", digits: $last4, count: 4)
                if store.data.wallets.isEmpty {
                    HelpText("Add an account to pay it from, and each statement is offered to confirm on its due day.")
                } else {
                    PaidFromPicker(options: store.data.wallets.map(\.name), selection: $payFrom)
                    HelpText(payFrom.isEmpty ? (store.data.wallets.count == 1 ? "Turn it on, and on each due day the payment waits in Money › Fixed costs › To confirm." : "Pick the account the statement is paid from, and on each due day the payment waits in Money › Fixed costs › To confirm.")
                                             : "Each statement waits in Money › Fixed costs › To confirm; booking it is a move, not spending.")
                }
                OwnerPicker(selection: $ownerID)
                if let problem = fieldProblem {
                    HelpText(verbatim: problem, tone: .warning)
                } else {
                    Text(verbatim: preview).font(Organic.meta).foregroundStyle(Organic.n600)
                }
                PrimaryButton(title: "Save") {
                    guard !name.trimmingCharacters(in: .whitespaces).isEmpty, !store.isAccountNameTaken(name, except: live.id), fieldProblem == nil,
                          let due = dayOfMonth(dueDay) else { return }
                    var copy = live
                    copy.name = name
                    copy.dueDay = due
                    copy.debt = debt
                    copy.ownerID = ownerID
                    copy.payFrom = payFrom.isEmpty ? nil : payFrom
                    copy.last4 = last4.isEmpty ? nil : last4
                    copy.closingDay = dayOfMonth(closingDay)
                    store.updateCard(copy, oldName: live.name)
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || store.isAccountNameTaken(name, except: live.id) || fieldProblem != nil)
            }
        }
    }

    private var fieldProblem: String? { Self.fieldProblem(due: dueDay, closing: closingDay, last4: last4) }

    /// What Save is about to write, read back: the statement, its day, the
    /// cycle and where it is paid from.
    private var preview: String {
        var parts = [String(localized: "\(store.format(debt)) on the statement, due on the \(ordinal(dayOfMonth(dueDay) ?? 1))")]
        if let c = dayOfMonth(closingDay) {
            parts.append(Self.closes(on: c))
        } else {
            parts.append(String(localized: "without a closing day, new charges can’t be told from the statement"))
        }
        return parts.joined(separator: " · ")
    }

    /// "closes on the 15th", and day 31 as the end of the month (月末締め):
    /// the engine closes a 31 on each month's last day, so "the 31st" beside
    /// "Statement closed Nov 30" named two different days.
    static func closes(on day: Int, capitalised: Bool = false) -> String {
        if day >= 31 {
            return capitalised ? String(localized: "Closes at the end of the month") : String(localized: "closes at the end of the month")
        }
        return capitalised ? String(localized: "Closes on the \(ordinal(day))") : String(localized: "closes on the \(ordinal(day))")
    }

    /// The one line said under the card's fields when Save cannot take them:
    /// a day outside 1–31 or a card number that is not four digits. They
    /// used to be clamped or dropped without a word, and a closing day of
    /// 32 quietly switched the card to having none. A blank closing day or
    /// number is allowed; a blank due day is not.
    static func fieldProblem(due: Int?, closing: Int?, last4: String) -> String? {
        if dayOfMonth(due) == nil { return String(localized: "Type the day it is paid: days run 1–31.") }
        if closing != nil, dayOfMonth(closing) == nil {
            return String(localized: "Closing days run 1–31. Leave it blank if you do not know it.")
        }
        if !last4.isEmpty, last4.count != 4 { return String(localized: "Type all 4 digits, or leave it blank.") }
        return nil
    }
}
