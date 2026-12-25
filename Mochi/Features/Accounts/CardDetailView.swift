import SwiftUI

// MARK: - A card, read first

/// A card's page: what its statement asks and when, what is charged on no
/// statement yet, and the charges themselves to hold against the statement
/// when it comes. Editing is a button away (`CardSheetView`): the page used to
/// open straight into the form, and the figure most visits are for sat above
/// a stack of fields (decision D6).
struct CardDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let card: CreditCard

    @State private var editing = false
    /// A charge opened from the list, to check or settle one waiting in To review.
    @State private var openCharge: Transaction?
    /// The list shows a few rows; the rest are one tap away, and always
    /// counted in the total under it.
    @State private var showAll = false
    private static let shortList = 5
    /// Which statement the list shows: 0 this cycle, 1 the one that closed
    /// last, and so on (calendar months for a card with no closing day).
    @State private var cyclesBack = 0

    /// The card as it stands now, so the page keeps up with an edit.
    private var live: CreditCard? { store.data.cards.first { $0.id == card.id } }

    var body: some View {
        let c = live ?? card
        ScrollView {
            AdaptiveColumns(spacing: 12) {
                subtitle(c)
                statementCard(c)
                cycleRows(c)
                // Two columns only, as on an account's page (decision D3).
                ComingUpCard(comingUp: store.comingUp(of: c), namesAccount: true).onlyWhen(twoColumns: true)
                if c.closingDay == nil {
                    HelpText("No closing day set. Until there is one the figure you type is taken as everything this card is owed today, and nothing is counted as charged since — otherwise a bill on this card would be counted twice. Set it in Edit card and the figures split properly.", tone: .warning)
                }
            } trailing: {
                charges(c, stepping: true).onlyWhen(twoColumns: true)
                charges(c, stepping: false).onlyWhen(twoColumns: false)
                HelpText("Each statement is added up from the charges here. If the printed one differs, type it in Edit card.")
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .background(Organic.bg)
        .navigationTitle(Text(verbatim: c.name))
        .navigationBarTitleDisplayMode(.large)
        .pageHeader(Text(verbatim: c.name))
        .sheet(isPresented: $editing) { CardSheetView(card: c) }
        .sheet(item: $openCharge) { t in TransactionEditor(existing: t) }
        // Deleted from its own form: there is nothing left to show.
        .onChange(of: live == nil) { _, gone in if gone { dismiss() } }
    }

    /// "Closes on the 15th · paid on the 10th from SMBC bank".
    private func subtitle(_ c: CreditCard) -> some View {
        var parts: [String] = []
        if let closing = c.closingDay { parts.append(CardSheetView.closes(on: closing, capitalised: true)) }
        parts.append(c.payFrom.map { String(localized: "paid on the \(ordinal(c.dueDay)) from \($0)") }
                     ?? String(localized: "paid on the \(ordinal(c.dueDay))"))
        let line = parts.joined(separator: " · ")
        return Text(verbatim: line.prefix(1).uppercased() + line.dropFirst())
            .font(Organic.value).foregroundStyle(Organic.n600)
            .padding(.top, -8)
    }

    // MARK: this statement

    private func statementCard(_ c: CreditCard) -> some View {
        let cy = store.cycle(for: c)
        let due = cy.statementDue.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return Card {
            VStack(alignment: .leading, spacing: Organic.Space.m) {
                Text(c.closingDay != nil
                     ? "Statement closed \(cy.lastClosing.formatted(.dateTime.day().month(.abbreviated)))"
                     : "Owed on this card")
                    .font(Organic.valueStrong).foregroundStyle(Organic.n600)
                Text(verbatim: store.format(cy.owedStatement))
                    .font(Organic.hero)
                    .foregroundStyle(cy.statementOpen && cy.owedStatement > 0 ? Organic.a700 : Organic.n600)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Group {
                    if !cy.statementOpen {
                        // With a closing day the book adds the next statement up itself;
                        // without one there is no cycle to add up, so it is typed.
                        Text(c.closingDay != nil ? "Paid on \(due). The next one is added up from the charges below."
                                                 : "Paid on \(due). Type the new statement in when it closes.")
                    } else if let from = c.payFrom {
                        Text("Leaves \(from) on \(due) · \(store.dueLabel(cy.statementDue))")
                    } else {
                        Text("Due \(due) · \(store.dueLabel(cy.statementDue))")
                    }
                }
                .font(Organic.value).foregroundStyle(Organic.n600)
                // One button: the statement figure is a field of the card's
                // form, so a second "Update statement" opened the same sheet.
                SecondaryButton(title: "Edit card", style: .outlined) { editing = true }
                    .padding(.top, 4)
            }
        }
    }

    // MARK: not billed yet, and the next statement

    private func cycleRows(_ c: CreditCard) -> some View {
        let cy = store.cycle(for: c)
        let from = store.cardCharges(for: c).firstDay
        let short = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return Card(padding: .list) {
            // Only with a closing day is there a "since" to speak of; without
            // one this row is zero by construction.
            if c.closingDay != nil {
                ListRow(title: String(localized: "Not billed yet"),
                        sub: String(localized: "Charged \(from.formatted(short)) – today · paid \(cy.unbilledDue.formatted(short))"),
                        value: store.format(cy.unbilled), valueColor: cy.unbilled > 0 ? Organic.a700 : Organic.n600)
            }
            ListRow(title: String(localized: "Next statement, likely"),
                    // The row above already says when it is paid.
                    sub: c.closingDay != nil ? String(localized: "Charges not billed yet, bills still to come and what you usually spend on it")
                                             : String(localized: "Bills still to come and what you usually spend on it · due \(cy.unbilledDue.formatted(short))"),
                    value: "≈ " + store.format(cy.projectedNext))
                .overlay(alignment: .top) { if c.closingDay != nil { Hairline() } }
        }
    }

    // MARK: charged this cycle

    /// `stepping`: back a statement at a time, with the arrows; otherwise
    /// this cycle alone, as a phone has it.
    private func charges(_ c: CreditCard, stepping: Bool) -> some View {
        let cyclesBack = stepping ? cyclesBack : 0
        let list = store.cardCharges(for: c, cyclesBack: cyclesBack)
        let short = Date.FormatStyle.dateTime.day().month(.abbreviated)
        let from = list.firstDay
        let range = list.closes.map { "\(from.formatted(short)) – \($0.formatted(short))" }
            ?? (cyclesBack == 0 ? String(localized: "since \(from.formatted(short))") : from.formatted(.dateTime.month(.wide).year()))
        let shown = showAll ? list.transactions : Array(list.transactions.prefix(Self.shortList))
        return VStack(alignment: .leading, spacing: 8) {
            if stepping {
                ListHeading(title: cyclesBack == 0 ? "Charged this cycle" : "Charged earlier")
                // A statement at a time (a month without a closing day), back
                // to when the book started keeping transactions.
                PeriodStepper(title: range,
                              back: list.hasEarlier ? { self.cyclesBack += 1; showAll = false } : nil,
                              forward: cyclesBack == 0 ? nil : { self.cyclesBack -= 1; showAll = false })
            } else {
                ListHeading(title: "Charged this cycle", trailing: range)
            }
            Card(padding: .list) {
                if list.transactions.isEmpty {
                    if cyclesBack == 0 {
                        EmptyNote("Nothing charged on this card since \(from.formatted(short)).")
                    } else {
                        EmptyNote("Nothing charged on this card in \(range).")
                    }
                }
                ForEach(shown) { t in
                    Button { openCharge = t } label: { TransactionRow(t: t, showsDate: true, showsAccount: false) }
                        .buttonStyle(.plain)
                        .overlay(alignment: .top) { if t.id != shown.first?.id { Hairline() } }
                }
                if list.transactions.count > shown.count {
                    RowButton(first: false, padded: false, action: { showAll = true }) {
                        ListRow(title: String(localized: "+ \(list.transactions.count - shown.count) more"),
                                value: String(localized: "Show"), valueColor: Organic.accent)
                    }
                }
                // With a closing day "Not billed yet" already gives this sum and
                // its payment day; a second label for one figure read as a second total.
                if !list.transactions.isEmpty, c.closingDay == nil, cyclesBack == 0 {
                    SectionTotal(label: "Charged so far", value: store.format(list.total))
                } else if !list.transactions.isEmpty, cyclesBack > 0 {
                    // An earlier window has no row above that adds it up.
                    SectionTotal(label: "Total", value: store.format(list.total))
                }
            }
        }
    }
}
