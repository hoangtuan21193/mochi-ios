import SwiftUI

// The sheets behind a wallet row: edit a wallet or a point wallet, move money
// between wallets. Adding is inline on the Wallet screen.

/// The edit / pay / delete half of Wallet. Adding was already inline on the
/// screen; everything that changes or removes an existing row lives here so the
/// list rows stay one line tall.

/// Owner chip row, shared by the wallet and card editors. Drawn only when
/// the book has more than one owner: one "Me" chip is a picker with nothing
/// to pick (rule 8).
struct OwnerPicker: View {
    @Environment(Store.self) private var store
    @Binding var selection: String
    var body: some View {
        let owners = store.data.owners
        if owners.count > 1 {
            ChipPicker(label: "Owner",
                       options: owners.map(\.name),
                       selection: owners.first { $0.id == selection }?.name ?? "",
                       onPick: { name in
                           if let o = owners.first(where: { $0.name == name }) { selection = o.id }
                       })
        }
    }
}

/// What makes a wallet a marketplace balance (decisions #28, #30): where it
/// withdraws to, what a withdrawal costs and how many business days it takes.
/// Such a balance is in net worth but pays no bill until it is withdrawn, so
/// the forecast counts it only as a withdrawal that can land in time. Without
/// these fields every Mercari balance was counted as spendable cash.
struct PayoutFields: View {
    /// The wallets it may withdraw to (`Store.payoutTargets`).
    let targets: [String]
    @Binding var isMarketplace: Bool
    @Binding var payoutTo: String
    @Binding var fee: Int
    @Binding var days: Int?

    var body: some View {
        // With nowhere to withdraw to there is nothing to switch on.
        if !targets.isEmpty {
            ToggleRow(title: Text("A marketplace balance"),
                      detail: Text("Sales wait here until they are withdrawn to a bank"),
                      isOn: Binding(get: { isMarketplace }, set: { on in
                          isMarketplace = on
                          if on, !targets.contains(payoutTo) { payoutTo = targets[0] }
                      }))
            if isMarketplace {
                // One bank is not a choice; the preview line names it.
                if targets.count > 1 {
                    ChipPicker(label: "Withdraws to", options: targets, selection: payoutTo) { payoutTo = $0 }
                }
                HStack(spacing: 8) {
                    MoneyField("Fee per withdrawal", value: $fee)
                    NumberField("Business days (3)", value: $days).frame(width: 150)
                }
            }
        }
    }

    /// Writes the three fields, or clears them when it is plain cash.
    static func apply(to w: inout Wallet, isMarketplace: Bool, payoutTo: String, fee: Int, days: Int?,
                      targets: [String]) {
        let to = targets.contains(payoutTo) ? payoutTo : (targets.first ?? "")
        guard isMarketplace, !to.isEmpty else {
            w.payoutTo = nil; w.payoutFee = nil; w.payoutDays = nil
            return
        }
        w.payoutTo = to
        w.payoutFee = max(0, fee)
        // Blank is the engine's three days; a month is the longest any
        // marketplace has taken.
        w.payoutDays = days.map { min($0, 30) }
    }

    /// The line before Add or Save.
    static func preview(_ w: Wallet, format: (Int) -> String) -> String {
        guard let to = w.payoutTo, !to.isEmpty else {
            return String(localized: "Cash that pays bills: counted in what you have.")
        }
        return String(localized: "To \(to) · \(format(w.payoutFee ?? 0)) fee · \(w.payoutDays ?? 3) days; not spendable until withdrawn")
    }
}

/// Whether points buy anything anywhere (PayPay) and what one is worth.
/// Only those count in net worth (decision #27); without the switch every
/// point wallet was "tied to one shop" and left out.
struct PointReachFields: View {
    @Binding var anywhere: Bool
    /// 0 = not typed, read as ¥1 a point.
    @Binding var yenPerPoint: Double

    var body: some View {
        ToggleRow(title: Text("Usable anywhere"),
                  detail: Text("Like PayPay points: counted in net worth. Points for one shop are not."),
                  isOn: $anywhere)
        if anywhere {
            MoneyField("Worth per point (1)", value: $yenPerPoint, fractionDigits: 2)
        }
    }

    /// nil for 1, the engine's default, and for points tied to one shop.
    static func stored(_ yenPerPoint: Double, anywhere: Bool) -> Double? {
        guard anywhere, yenPerPoint > 0, yenPerPoint != 1 else { return nil }
        return yenPerPoint
    }
}

// MARK: - Wallet

struct WalletEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let wallet: Wallet

    @State private var name = ""
    @State private var note = ""
    @State private var balance = 0
    @State private var ownerID = "me"
    @State private var confirmingDelete = false
    @State private var isMarketplace = false
    @State private var payoutTo = ""
    @State private var payoutFee = 0
    @State private var payoutDays: Int?
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [name, note, balance, ownerID, isMarketplace, payoutTo, payoutFee, payoutDays] }

    /// Where it may withdraw to. A marketplace whose bank was deleted keeps
    /// that name (`deleteWallet` leaves it, so the balance does not turn
    /// into spendable cash), and it stays on offer here until changed.
    private var targets: [String] {
        let open = store.payoutTargets(for: wallet.id)
        guard let kept = wallet.payoutTo, !kept.isEmpty, !open.contains(kept) else { return open }
        return open + [kept]
    }

    private var edited: Wallet {
        var copy = wallet
        copy.name = name; copy.note = note
        copy.balance = balance; copy.ownerID = ownerID
        PayoutFields.apply(to: &copy, isMarketplace: isMarketplace, payoutTo: payoutTo,
                           fee: payoutFee, days: payoutDays, targets: targets)
        return copy
    }

    var body: some View {
        SheetScaffold(title: "Edit account", isDirty: baseline.isDirty(draft)) {
            FormField("Account name (SMBC, PayPay…)", text: $name)
            FormField("Note (bank, not withdrawn…)", text: $note)
            MoneyField("Balance now", value: $balance)
            OwnerPicker(selection: $ownerID)
            PayoutFields(targets: targets, isMarketplace: $isMarketplace, payoutTo: $payoutTo,
                         fee: $payoutFee, days: $payoutDays)

            if let problem = store.accountNameProblem(name, except: wallet.id) {
                HelpText(verbatim: problem, tone: .warning)
            }
            let adjustment = store.balanceAdjustment(for: wallet, typed: balance)
            if adjustment != 0 {
                HelpText("Type what the bank says. The \(store.format(adjustment)) difference is booked as a correction, not as spending or income.")
            }
            Text(verbatim: PayoutFields.preview(edited, format: store.format))
                .font(Organic.meta).foregroundStyle(Organic.n600)

            PrimaryButton(title: "Save") {
                guard !name.isEmpty, !store.isAccountNameTaken(name, except: wallet.id) else { return }
                store.updateWallet(edited, oldName: wallet.name)
                dismiss()
            }
            .disabled(name.isEmpty || store.isAccountNameTaken(name, except: wallet.id))
            DeleteButton(title: "Delete account") { confirmingDelete = true }
                .padding(.top, 4)
        }
        .onAppear {
            name = wallet.name; note = wallet.note
            balance = store.balance(of: wallet); ownerID = wallet.ownerID
            isMarketplace = wallet.isMarketplace; payoutTo = wallet.payoutTo ?? ""
            payoutFee = wallet.payoutFee ?? 0; payoutDays = wallet.payoutDays
            baseline.mark(draft)
        }
        .shortSheet()
        .alert("Delete \(wallet.name)?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { store.deleteWallet(wallet); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: {
            // Followed sales still to be paid here lose the account too; the
            // page of each asks for another when its money arrives.
            let waiting = store.salesWaiting(for: wallet.name)
            Text(store.balance(of: wallet) != 0
                 ? "Its \(store.format(store.balance(of: wallet))) leaves your cash total. Cards, plans, bills and rules paid from it lose the link; its transactions stay."
                 : "Cards, plans, bills and rules paid from it lose the link; its transactions stay. This cannot be undone.")
            + (waiting > 0 ? Text(verbatim: " ") + Text("\(waiting) sales waiting for money pay into it; each will ask which account instead.") : Text(verbatim: ""))
        }
    }
}

// MARK: - Point wallet

struct PointWalletEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// nil = creating a new one.
    let pointWallet: PointWallet?

    @State private var name = ""
    @State private var note = ""
    @State private var points = 0
    @State private var anywhere = false
    @State private var yenPerPoint = 0.0
    @State private var confirmingDelete = false
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [name, note, points, anywhere, yenPerPoint] }

    var body: some View {
        SheetScaffold(title: pointWallet == nil ? "New point wallet" : "Edit point wallet", isDirty: baseline.isDirty(draft)) {
            FormField("Name (MapCamera points…)", text: $name)
            FormField("Note", text: $note)
            MoneyField("Points", value: $points, unit: .suffix("pt"))
            PointReachFields(anywhere: $anywhere, yenPerPoint: $yenPerPoint)
            if let problem = store.accountNameProblem(name, except: pointWallet?.id) {
                HelpText(verbatim: problem, tone: .warning)
            } else {
                HelpText(verbatim: anywhere
                         ? String(localized: "Counts in net worth: \(points.formatted()) pt at \(store.format(Finance.value(ofPoints: points, in: reach(PointWallet(name: name, points: points))))).")
                         : String(localized: "Tied to one shop: listed, not in net worth."))
            }

            PrimaryButton(title: pointWallet == nil ? "Add point wallet" : "Save") {
                guard !name.isEmpty, !store.isAccountNameTaken(name, except: pointWallet?.id) else { return }
                if let pointWallet {
                    var copy = reach(pointWallet)
                    copy.name = name; copy.note = note; copy.points = points
                    store.updatePointWallet(copy, oldName: pointWallet.name)
                } else {
                    store.addPointWallet(reach(PointWallet(name: name, points: points, note: note)))
                }
                dismiss()
            }
            .disabled(name.isEmpty || store.isAccountNameTaken(name, except: pointWallet?.id))
            if pointWallet != nil {
                DeleteButton(title: "Delete point wallet") { confirmingDelete = true }
                    .padding(.top, 4)
            }
        }
        .onAppear {
            if let pointWallet {
                // What the row shows: the opening figure plus what was booked since.
                name = pointWallet.name; note = pointWallet.note; points = store.pointBalance(pointWallet)
                anywhere = pointWallet.spendAnywhere == true; yenPerPoint = pointWallet.yenPerPoint ?? 0
            }
            baseline.mark(draft)
        }
        .shortSheet()
        .alert("Delete \(pointWallet?.name ?? "")?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                if let pointWallet { store.deletePointWallet(pointWallet) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(pointWallet?.spendAnywhere == true
                 ? "Its \(points.formatted()) pt leave the book and net worth. This cannot be undone."
                 : "Its \(points.formatted()) pt leave the book. This cannot be undone.")
        }
    }

    /// The two reach fields written onto a wallet.
    private func reach(_ p: PointWallet) -> PointWallet {
        var p = p
        p.spendAnywhere = anywhere ? true : nil
        p.yenPerPoint = PointReachFields.stored(yenPerPoint, anywhere: anywhere)
        return p
    }
}

/// Wallet-to-wallet move with a transfer fee (手数料). The fee starts at what
/// the From wallet says a withdrawal costs when it is a marketplace balance,
/// and at nothing otherwise: a ¥210 default booked a fee on every bank move.
struct TransferSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// A marketplace balance on its way to its bank: all of it, to where the
    /// account says it withdraws. Every field can still be changed.
    var withdrawing: Wallet? = nil
    @State private var from = ""
    @State private var to = ""
    @State private var amount = 0
    @State private var fee = 0
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [from, to, amount, fee] }

    var body: some View {
        SheetScaffold(title: withdrawing == nil ? "Move money" : "Withdraw", isDirty: baseline.isDirty(draft)) {
            ChipPicker(label: "From", options: store.data.wallets.map(\.name), selection: from) { picked in
                from = picked
                if to == picked { to = "" }
                fee = Self.fee(leaving: source)
            }
            // The account it leaves is not somewhere it can arrive.
            ChoiceOrText(label: "To", options: store.data.wallets.map(\.name).filter { $0 != from }, selection: to) { to = $0 }
            HStack(spacing: 8) {
                MoneyField("Amount", value: $amount)
                MoneyField("Transfer fee", value: $fee)
                    .frame(width: 130)
            }
            ChipPicker(options: feePresets.map(String.init), selection: String(fee),
                       display: { f in f == "0" ? Text("No fee") : Text(verbatim: store.format(Int(f) ?? 0)) }) { fee = Int($0) ?? fee }
            if let problem {
                HelpText(verbatim: problem, tone: .warning)
            } else if amount > 0 {
                HelpText(verbatim: metaLine(
                    String(localized: "\(store.format(store.transferArrives(amount: amount, fee: fee))) arrives in \(to)"),
                    fee > 0 ? String(localized: "fee \(store.format(fee))") : ""))
            } else if let source, source.isMarketplace, fee > 0 {
                HelpText(verbatim: String(localized: "The fee is what a withdrawal from \(source.name) costs, as set on that account."))
            }
            PrimaryButton(title: "Move it") {
                guard amount > 0, problem == nil else { return }
                store.transfer(from: from, to: to, amount: amount, fee: fee)
                dismiss()
            }
            .disabled(amount <= 0 || problem != nil)
        }
        .onAppear {
            if let w = withdrawing {
                from = w.name
                // The bank may have been deleted since; nowhere is then picked.
                to = store.data.wallets.first { $0.name == w.payoutTo }?.name ?? ""
                amount = max(0, store.balance(of: w))
            } else {
                from = store.data.wallets.first?.name ?? ""
                to = store.data.wallets.dropFirst().first?.name ?? ""
            }
            fee = Self.fee(leaving: source)
            baseline.mark(draft)
        }
        .shortSheet()
    }

    /// Why nothing would move: no second wallet, the same one twice, or a
    /// fee that eats the whole amount.
    private var source: Wallet? { store.data.wallets.first { $0.name == from } }

    /// A marketplace balance costs its own withdrawal fee to move; any other
    /// account is taken as free until the user types a fee.
    static func fee(leaving wallet: Wallet?) -> Int {
        guard let wallet, wallet.isMarketplace else { return 0 }
        return wallet.payoutFee ?? 0
    }

    /// No fee, the From wallet's own withdrawal fee, Rakuma's ¥210 and the
    /// ¥250 some banks charge.
    private var feePresets: [Int] {
        Array(Set([0, Self.fee(leaving: source), 210, 250])).sorted()
    }

    private var problem: String? {
        if from.isEmpty || to.isEmpty { return String(localized: "Pick an account to move from and one to move to.") }
        if from == to { return String(localized: "Pick two different accounts.") }
        if amount > 0, fee >= amount { return String(localized: "The fee takes the whole amount, so nothing would arrive.") }
        return nil
    }
}
