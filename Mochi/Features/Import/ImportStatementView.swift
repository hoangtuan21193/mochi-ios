import SwiftUI
import UniformTypeIdentifiers

/// Import a statement: PayPay's history, a card's 明細, a bank's CSV. The
/// user picks which account it is (guessed from the file's name until they
/// do); rows already in the book are left off, a top-up is a move, a bank
/// debit for a card is matched to the card so it is counted once. A move
/// that cannot be tied to an account waits in To review instead of leaving
/// for nowhere. Nothing is written until the button at the bottom.
struct ImportStatementView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var fileName = ""
    @State private var result: StatementParser.Result?
    @State private var account = ""
    /// The user picked the account: a file picked after that keeps it.
    @State private var accountPicked = false
    @State private var topUpFrom = ""
    @State private var topUpPicked = false
    @State private var includeRepeats = true
    @State private var undoing = false
    /// What the import wrote, by id, so Undo takes back exactly those.
    @State private var added: [String]?

    var body: some View {
        SheetScaffold(title: "Import a statement") {
            if let added {
                Card {
                    Verdict(text: "\(added.count) transactions added")
                    Text("Those without a category are waiting in To review.").font(Organic.value).foregroundStyle(Organic.n600)
                        .padding(.top, 4)
                }
                PrimaryButton(title: "Done") { dismiss() }
                if !added.isEmpty {
                    SecondaryButton(title: "Undo this import", icon: "arrow.uturn.backward") { undoing = true }
                }
            } else {
                Card {
                    HStack(spacing: Organic.Space.l) {
                        LeadMark(glyph: .symbol("doc.text"), tint: Organic.infoSoft, ink: Organic.info, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: fileName.isEmpty ? String(localized: "No file yet") : fileName).font(Organic.row)
                            Text("A CSV from PayPay, your card’s site or your bank · read on your device")
                                .font(Organic.caption).foregroundStyle(Organic.n600)
                        }
                    }
                    SecondaryButton(title: fileName.isEmpty ? "Choose a file" : "Choose another file", icon: "folder") { picking = true }
                        .padding(.top, 8)
                    if store.accountNames.isEmpty {
                        // Every row is booked on an account: with none, the
                        // money would land somewhere no list shows.
                        HelpText("Add the account this statement is from in Money first.", tone: .warning)
                            .padding(.top, 8)
                    } else {
                        ChoiceOrText(label: "Statement from", options: store.accountNames, selection: account) {
                            account = $0; accountPicked = true; guessSource()
                        }
                            .padding(.top, 8)
                    }
                }
                if let result, !account.isEmpty { preview(result) }
            }
        }
        .alert("Undo this import?", isPresented: $undoing) {
            Button("Undo", role: .destructive) {
                if let added { store.undoStatementImport(added) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The \(added?.count ?? 0) transactions it added leave the book; nothing else changes.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText, .tabSeparatedText, .text]) { r in
            guard case .success(let url) = r else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { return }
            // Japanese statements still come in Shift-JIS more often than not.
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .shiftJIS) ?? ""
            fileName = url.lastPathComponent
            result = StatementParser.parse(text)
            // The file's name says whose statement it is more often than not;
            // the first account only when it says nothing.
            if !accountPicked {
                let name = url.lastPathComponent
                account = store.accountNames.first { name.localizedCaseInsensitiveContains($0) }
                    ?? (name.lowercased().contains("paypay") ? store.accountNames.first { $0.localizedCaseInsensitiveContains("paypay") } : nil)
                    ?? store.accountNames.first ?? ""
            }
            guessSource()
        }
    }

    /// Top-ups' source: what last topped this account up, unless the user
    /// picked one; the only other account when there is one.
    private func guessSource() {
        guard !topUpPicked || topUpFrom == account else { return }
        topUpPicked = false
        let others = sources
        topUpFrom = StatementParser.usualSource(into: account, store.data).flatMap { others.contains($0) ? $0 : nil }
            ?? (others.count == 1 ? others[0] : "")
    }

    private var sources: [String] { store.accountNames.filter { $0 != account } }

    private func preview(_ r: StatementParser.Result) -> some View {
        let matches = StatementParser.match(r.rows, account: account, store.data)
        let bookings = Dictionary(uniqueKeysWithValues: r.rows.compactMap { row in
            StatementParser.booking(row, matches[row.id] ?? .new, account: account, topUpFrom: topUpFrom).map { (row.id, $0) }
        })
        let here = r.rows.filter { matches[$0.id] == .alreadyHere }
        let kinds = bookings.values.map(\.kind)
        let toAdd = r.rows.filter { matches[$0.id] != .alreadyHere }
        let topUps = toAdd.filter { StatementParser.needsSource($0, matches[$0.id] ?? .new) }
        // Several places it could have come from and none picked: asked,
        // not guessed, since a wrong one moves money out of the wrong account.
        let mustPick = !topUps.isEmpty && topUpFrom.isEmpty && sources.count > 1
        return VStack(alignment: .leading, spacing: Organic.Space.l) {
            TileGrid {
                Tile(label: "New", value: "\(kinds.filter { $0 == .spend || $0 == .income }.count)", sub: String(localized: "will be added"))
                Tile(label: "Already here", value: "\(here.count)", sub: String(localized: "scanned, typed or imported before"), valueColor: Organic.n600)
                Tile(label: "Moves", value: "\(kinds.filter { $0 == .move }.count)", sub: String(localized: "top-ups and card payments · not spending"), valueColor: Organic.info)
                Tile(label: "Refunds", value: "\(kinds.filter { $0 == .refund }.count)", sub: String(localized: "money back"), valueColor: Organic.s700)
            }
            if !topUps.isEmpty {
                if sources.count > 1 {
                    ChipPicker(label: "Top-ups came from", options: sources, selection: topUpFrom) { topUpFrom = $0; topUpPicked = true }
                } else {
                    HelpText(verbatim: sources.first.map { String(localized: "Top-ups came from \($0), the only other account.") }
                             ?? String(localized: "No other account to say where the top-ups came from · they wait in To review as money in."))
                }
            }
            ListHeading(title: "What comes in", trailing: "\(toAdd.count) of \(r.rows.count)")
            Card(padding: .list) {
                ForEach(Array(r.rows.prefix(40).enumerated()), id: \.element.id) { i, row in
                    ListRow(title: row.merchant.isEmpty ? String(localized: "Unnamed") : row.merchant,
                            sub: rowNote(row, matches[row.id] ?? .new),
                            value: store.signed(row.amount),
                            valueSub: row.date.formatted(.dateTime.day().month(.abbreviated)),
                            valueColor: matches[row.id] == .alreadyHere ? Organic.n500 : (row.amount > 0 ? Organic.s700 : Organic.text))
                        .opacity(matches[row.id] == .alreadyHere ? 0.55 : 1)
                        .overlay(alignment: .top) { if i > 0 { Hairline() } }
                }
            }
            if r.noAmountColumn {
                HelpText("No column with an amount was found in this file, so no row could be read. Columns read: \(r.readColumns.joined(separator: " · ")).", tone: .warning)
            }
            if !r.failures.isEmpty {
                HelpText("Lines \(r.failures.prefix(5).map(String.init).joined(separator: ", ")) had a date or an amount that could not be read and are left out.", tone: .warning)
            }
            HelpText("Rows that match something already in the book are left off, so importing the same file twice changes nothing. A top-up or a card payment is money moving between your own accounts: it is never counted as spending.")
            if mustPick {
                HelpText("Pick where the top-ups came from.", tone: .warning)
            }
            PrimaryButton(title: "Add \(toAdd.count) · skip \(here.count) already here") {
                added = store.importStatement(toAdd, matches: matches, account: account, topUpFrom: topUpFrom, source: fileName)
            }
            .disabled(mustPick || toAdd.isEmpty)
        }
    }

    private func rowNote(_ row: StatementParser.Row, _ m: StatementParser.Match) -> String {
        switch m {
        case .alreadyHere: return String(localized: "Already here · left off")
        case .twiceInFile: return String(localized: "Twice in this file · both come in")
        case .cardPayment(let card): return String(localized: "Pays \(card) · counted once, as a move")
        case .account(let other):
            return row.amount < 0 ? String(localized: "To \(other) · a move between your accounts")
                                  : String(localized: "From \(other) · a move between your accounts")
        case .new:
            // Tied to no account: it waits in To review, and says so.
            if row.kind == .move, row.amount < 0 {
                return String(localized: "\(row.note.isEmpty ? String(localized: "Money out") : row.note) · no account or card it went to · to review")
            }
            if !row.note.isEmpty { return row.note }
            let rule = Finance.rule(for: row.merchant, store.data)
            return rule.map { String(localized: "\(SpendingCategory.shown($0.category)) · by your rule") } ?? String(localized: "No category yet · to review")
        }
    }
}

extension Store {
    /// Writes an import: spending and income as they are, top-ups and card
    /// payments as moves, rules filling what they can. Anything without a
    /// category waits in To review. Returns the ids written, for Undo; the
    /// book from before is kept as a timed copy too.
    @discardableResult
    func importStatement(_ rows: [StatementParser.Row], matches: [UUID: StatementParser.Match],
                         account: String, topUpFrom: String, source: String) -> [String] {
        guard !account.isEmpty else { return [] }
        keepTimedCopy()
        var list = data.transactions ?? []
        var ids: [String] = []
        for r in rows {
            let m = matches[r.id] ?? .new
            guard let b = StatementParser.booking(r, m, account: account, topUpFrom: topUpFrom) else { continue }
            var t: Transaction
            if b.kind == .move {
                t = Transaction(date: r.date, amount: b.amount, kind: .move, account: b.account, toAccount: b.toAccount,
                                merchant: r.merchant, source: .statement)
            } else {
                t = Transaction(date: r.date, amount: b.amount, kind: b.kind, account: b.account, merchant: r.merchant,
                                note: source, source: .statement)
                fill(&t)
                t.needsReview = b.review || (t.kind == .spend && t.category.isEmpty)
            }
            list.append(t)
            ids.append(t.id)
        }
        data.transactions = list
        log(label: String(localized: "Statement import"), detail: metaLine(source, account), amount: ids.count, kind: "x")
        save()
        return ids
    }

    /// Takes back exactly what one statement import wrote, and nothing typed
    /// or confirmed since.
    func undoStatementImport(_ ids: [String]) {
        let gone = Set(ids)
        let before = data.transactions?.count ?? 0
        data.transactions?.removeAll { gone.contains($0.id) }
        let removed = before - (data.transactions?.count ?? 0)
        guard removed > 0 else { return }
        log(label: String(localized: "Statement import undone"), detail: "", amount: removed, kind: "x")
        save()
    }
}
