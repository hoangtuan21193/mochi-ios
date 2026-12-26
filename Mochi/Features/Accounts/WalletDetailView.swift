import SwiftUI

// MARK: - An account, read first

/// An account's page, as a card has one (decision #52): what it holds, what
/// it is for, and this month's transactions on it. The form is a button
/// away; tapping an account used to open straight into it, and seeing what
/// one account had paid meant filtering Transactions by hand.
/// docs/design/wallet-detail.md.
struct WalletDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let wallet: Wallet

    @State private var editing = false
    @State private var withdrawing = false
    @State private var openTransaction: Transaction?
    /// A few rows, the rest one tap away, as on a card's page.
    @State private var showAll = false
    /// The month the list shows; it starts on this one.
    @State private var month = Date.now
    private static let shortList = 5

    /// The account as it stands now, so the page keeps up with an edit.
    private var live: Wallet? { store.data.wallets.first { $0.id == wallet.id } }

    var body: some View {
        let w = live ?? wallet
        let note = store.accountNotes.first { $0.wallet.id == w.id }
        ScrollView {
            AdaptiveColumns(spacing: 12) {
                if let note, !AccountWords.line(note, store).isEmpty {
                    Text(verbatim: AccountWords.line(note, store))
                        .font(Organic.value).foregroundStyle(Organic.n600)
                        .padding(.top, -8)
                }
                balanceCard(w, note: note)
                // Two columns only: on a phone the page stays as it was, and
                // the forecast is Home's; the inner screen's split left the
                // column under the balance empty (decision D3, inner-screen plan).
                ComingUpCard(comingUp: store.comingUp(of: w)).onlyWhen(twoColumns: true)
            } trailing: {
                month(w, stepping: true).onlyWhen(twoColumns: true)
                month(w, stepping: false).onlyWhen(twoColumns: false)
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
        }
        .background(Organic.bg)
        .navigationTitle(Text(verbatim: w.name))
        .navigationBarTitleDisplayMode(.large)
        .pageHeader(Text(verbatim: w.name))
        .sheet(isPresented: $editing) { WalletEditorView(wallet: w) }
        .sheet(isPresented: $withdrawing) { TransferSheet(withdrawing: w) }
        .sheet(item: $openTransaction) { t in TransactionEditor(existing: t) }
        // Deleted from its own form: there is nothing left to show.
        .onChange(of: live == nil) { _, gone in if gone { dismiss() } }
    }

    private func balanceCard(_ w: Wallet, note: Finance.AccountNote?) -> some View {
        let m = store.walletMonth(w)
        return Card {
            VStack(alignment: .leading, spacing: Organic.Space.m) {
                Text("Balance").font(Organic.valueStrong).foregroundStyle(Organic.n600)
                Text(verbatim: store.format(store.balance(of: w)))
                    .font(Organic.hero).foregroundStyle(Organic.text)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text("\(store.format(m.moneyIn)) in · \(store.format(m.moneyOut)) out this month")
                    .font(Organic.value).foregroundStyle(Organic.n600)
                if let note, let by = AccountWords.deadline(note) {
                    Text(verbatim: by.prefix(1).uppercased() + by.dropFirst())
                        .font(Organic.valueStrong).foregroundStyle(Organic.a700)
                }
                HStack(spacing: Organic.Space.m) {
                    if w.isMarketplace, store.balance(of: w) > 0 {
                        SecondaryButton(title: "Withdraw", style: .outlined) { withdrawing = true }
                    }
                    SecondaryButton(title: "Edit account", style: .outlined) { editing = true }
                }
                .padding(.top, 4)
            }
        }
    }

    /// `stepping`: a month at a time, with the arrows; otherwise this month.
    private func month(_ w: Wallet, stepping: Bool) -> some View {
        let m = store.walletMonth(w, month: stepping ? month : nil)
        let cal = Calendar.book
        let isNow = cal.isDate(m.from, equalTo: .now, toGranularity: .month)
        let shown = showAll ? m.transactions : Array(m.transactions.prefix(Self.shortList))
        return VStack(alignment: .leading, spacing: 8) {
            // A month at a time, back to the one the book started keeping
            // transactions in; never past this one.
            if stepping {
                PeriodStepper(title: m.from.formatted(.dateTime.month(.wide).year()),
                              back: m.hasEarlier ? { month = cal.date(byAdding: .month, value: -1, to: m.from)!; showAll = false } : nil,
                              forward: isNow ? nil : { month = cal.date(byAdding: .month, value: 1, to: m.from)!; showAll = false })
            } else {
                ListHeading(title: "This month")
            }
            Card(padding: .list) {
                if m.transactions.isEmpty {
                    if isNow {
                        EmptyNote("Nothing on this account this month.")
                    } else {
                        EmptyNote("Nothing on this account in \(m.from.monthInSentence(year: true)).")
                    }
                }
                ForEach(shown) { t in
                    // A move keeps its "A → B" sub: which way it went is the point.
                    Button { openTransaction = t } label: { TransactionRow(t: t, showsDate: true, showsAccount: false) }
                        .buttonStyle(.plain)
                        .overlay(alignment: .top) { if t.id != shown.first?.id { Hairline() } }
                }
                if m.transactions.count > shown.count {
                    RowButton(first: false, padded: false, action: { showAll = true }) {
                        ListRow(title: String(localized: "+ \(m.transactions.count - shown.count) more"),
                                value: String(localized: "Show"), valueColor: Organic.accent)
                    }
                }
            }
        }
    }
}

/// An account's or a card's next weeks (`Finance.comingUp`): each dated
/// thing that moves it, what the account holds after, and under them the move
/// that keeps it above zero, or else its lowest point. Nothing is drawn when
/// nothing is coming.
struct ComingUpCard: View {
    @Environment(Store.self) private var store
    let comingUp: Finance.AccountComingUp
    /// On a card's page the balance is another account's, so it is named.
    var namesAccount = false
    /// A few rows, the rest a tap away, as the transactions under it.
    @State private var showAll = false
    private static let shortList = 5

    var body: some View {
        let shown = showAll ? comingUp.rows : Array(comingUp.rows.prefix(Self.shortList))
        if !comingUp.rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ListHeading(title: "Coming up")
                Card(padding: .list) {
                    ForEach(shown) { r in
                        // On a card's page its own debits are named by what
                        // they are ("Statement"); the card's name is the page's.
                        let own = namesAccount && r.event.kind == .card
                        let day = r.event.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        ListRow(title: own ? r.event.detail : r.event.label,
                                sub: own ? day : "\(day) · \(r.event.detail)",
                                value: store.signed(r.event.amount),
                                valueSub: r.balanceAfter.map(left),
                                valueColor: r.event.amount > 0 ? Organic.s700 : Organic.text,
                                valueSubColor: (r.balanceAfter ?? 0) < 0 ? Organic.a700 : Organic.n600)
                            .overlay(alignment: .top) { if r.id != comingUp.rows.first?.id { Hairline() } }
                    }
                    if comingUp.rows.count > shown.count {
                        RowButton(first: false, padded: false, action: { showAll = true }) {
                            ListRow(title: String(localized: "+ \(comingUp.rows.count - shown.count) more"),
                                    value: String(localized: "Show"), valueColor: Organic.accent)
                        }
                    }
                    if let line = footer {
                        Text(verbatim: line.text).font(Organic.valueStrong)
                            .foregroundStyle(line.warns ? Organic.a700 : Organic.n600)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .overlay(alignment: .top) { Hairline() }
                    }
                }
            }
        }
    }

    private func left(_ balance: Int) -> String {
        guard namesAccount, let account = comingUp.account else { return String(localized: "\(store.format(balance)) left") }
        return String(localized: "\(store.format(balance)) left in \(store.accountLabel(account))")
    }

    /// The move when one is needed; else the lowest point, once something
    /// takes money out.
    private var footer: (text: String, warns: Bool)? {
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated)
        if let m = comingUp.move {
            let from = store.accountLabel(m.from)
            return (namesAccount
                ? String(localized: "Move \(store.format(m.amount)) from \(from) to \(store.accountLabel(m.to)) by \(m.deadline.formatted(day)).")
                : String(localized: "Move \(store.format(m.amount)) from \(from) by \(m.deadline.formatted(day))."), true)
        }
        guard let low = comingUp.lowest, comingUp.rows.contains(where: { $0.event.amount < 0 && $0.balanceAfter != nil }) else { return nil }
        let lowest = store.format(low.balanceAfter), on = low.date.formatted(day)
        if namesAccount, let account = comingUp.account {
            return (String(localized: "Lowest in \(store.accountLabel(account)): \(lowest) on \(on)"), low.balanceAfter < 0)
        }
        return (String(localized: "Lowest \(lowest) on \(on)"), low.balanceAfter < 0)
    }
}

/// What an account is for and what it has to do by when, in words: the row
/// on Money › Accounts and the account's own page say the same line.
enum AccountWords {
    /// What the account is for: salary lands here, it pays these, it runs
    /// short on this day; a marketplace says where and how it withdraws.
    static func line(_ n: Finance.AccountNote, _ store: Store) -> String {
        if n.wallet.isMarketplace, let to = n.wallet.payoutTo {
            let line = String(localized: "To \(to) · \(store.format(n.wallet.payoutFee ?? 0)) fee · \(n.wallet.payoutDays ?? 3) days")
            guard n.withdrawBy != nil, let debit = n.forDebit else { return line }
            // The date before the name: a long plan name is what gets cut.
            let on = debit.formatted(.dateTime.day().month(.abbreviated))
            return metaLine(line, n.forDebitName.map { String(localized: "to land before \(on), for \($0)") }
                                  ?? String(localized: "to land before \(on)"))
        }
        var parts: [String] = []
        if !n.incomes.isEmpty { parts.append(String(localized: "\(ListFormatter.localizedString(byJoining: n.incomes)) comes in here")) }
        // Two by name; a long list would push the shortfall off the row.
        if !n.pays.isEmpty {
            // Past two, the first two take a comma: the list's own "and"
            // before "and N more" read "pays A and B and 2 more".
            parts.append(n.pays.count > 2
                ? String(localized: "pays \(n.pays[0]), \(n.pays[1]) and \(n.pays.count - 2) more")
                : String(localized: "pays \(ListFormatter.localizedString(byJoining: n.pays))"))
        }
        if let short = n.shortBy, let on = n.shortOn {
            parts.append(String(localized: "\(store.format(short)) short on \(on.formatted(.dateTime.day().month(.abbreviated)))"))
        }
        // A note as a sub-line starts with a capital, whatever was typed.
        guard let first = parts.first else { return n.wallet.note.prefix(1).uppercased() + n.wallet.note.dropFirst() }
        parts[0] = first.prefix(1).uppercased() + first.dropFirst()
        return parts.joined(separator: " · ")
    }

    /// The day something has to happen by, under the balance.
    static func deadline(_ n: Finance.AccountNote) -> String? {
        if let by = n.moveBy { return String(localized: "move by \(by.formatted(.dateTime.day().month(.abbreviated)))") }
        // The verb is the point ("by Jan 21" said nothing); which debit it
        // is for sits in the sub-line, where there is room for it.
        if let by = n.withdrawBy, n.forDebit != nil {
            return String(localized: "withdraw by \(by.formatted(.dateTime.day().month(.abbreviated)))")
        }
        return nil
    }
}
