import SwiftUI

// MARK: - Instalment plan: progress, pay early, edit, delete

struct InstallmentSheetView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let plan: Installment

    @State private var editing = false
    @State private var confirmingDelete = false

    @State private var name = ""
    @State private var lender = ""
    @State private var months: Int?
    @State private var firstAmount = 0
    @State private var monthly = 0
    @State private var startYear = 0
    @State private var startMonth = 0
    @State private var payDay: Int?
    @State private var feeTotal = 0
    @State private var itemID: String? = nil
    @State private var closed = false
    @State private var payFrom = ""
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] {
        [name, lender, months, firstAmount, monthly, startYear, startMonth, payDay, feeTotal, itemID, closed, payFrom]
    }

    /// The plan as it stands now, so the sheet keeps up with its own payments.
    private var live: Installment { store.installments.first { $0.id == plan.id } ?? plan }
    private var linkedItem: Item? { live.itemID.flatMap { id in store.data.items.first { $0.id == id } } }

    var body: some View {
        SheetScaffold(verbatimTitle: live.name, isDirty: editing && baseline.isDirty(draft)) {
            summaryCard
            if editing { editBlock } else {
                SecondaryButton(title: "Edit plan details", style: .outlined) { editing = true }
            }
        }
        .onAppear {
            name = live.name; lender = live.lender
            let schedule = live.schedule
            months = schedule.months; firstAmount = schedule.firstAmount
            monthly = schedule.monthly
            startYear = schedule.startYear; startMonth = schedule.startMonth
            payDay = schedule.payDay
            feeTotal = live.feeTotal
            itemID = live.itemID; closed = live.closed
            payFrom = live.payFrom ?? ""
            baseline.mark(draft)
        }
        .alert("Delete \(live.name)?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { store.deleteInstallment(live); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(live.remaining() > 0
                 ? "It still owes \(store.format(live.remaining())), which will disappear from your totals."
                 : "This cannot be undone.")
        }
    }

    // MARK: summary

    private var summaryCard: some View {
        let ratio = live.paidFraction()
        return Card {
            Text(live.isSettled() ? "Paid off" : "Still owed")
                .font(Organic.caption).foregroundStyle(Organic.n600)
            Text(store.format(live.remaining()))
                .font(Organic.display(26))
                .foregroundStyle(live.isSettled() ? Organic.s700 : Organic.a800)
            ProgressBar(fraction: ratio, tint: live.isSettled() ? Organic.s500 : Organic.a500)
                .padding(.vertical, 10)

            HStack(spacing: 8) {
                Metric(label: "Borrowed", value: store.format(live.principal))
                Metric(label: "Paid so far", value: store.format(live.paid()))
                Metric(label: "Per month", value: store.format(live.regular))
            }
            HStack(spacing: 8) {
                Metric(label: "Months paid", value: "\(live.paidCount()) of \(live.months)")
                Metric(label: "Next debit", value: live.nextDue().map {
                    "\(store.format($0.amount)) · \($0.date.formatted(.dateTime.day().month(.abbreviated)))"
                } ?? "—")
                Metric(label: "Last payment", value: live.projectedEnd().formatted(.dateTime.month(.abbreviated).year()))
            }
            .padding(.top, 10)

            Text(metaLine(live.lender,
                          "first \(store.format(live.firstAmount)) on \(live.firstDate.formatted(date: .abbreviated, time: .omitted))",
                          linkedItem.map { $0.isSold ? "\($0.name) — sold" : $0.name } ?? "",
                          live.extraPaid > 0 ? "paid early \(store.format(live.extraPaid))" : ""))
                .font(Organic.meta).foregroundStyle(Organic.n600).padding(.top, 10)
            Text("Months paid are counted from the dates. With Paid from set, each debit waits in Money › Fixed costs › To confirm.")
                .font(Organic.meta).foregroundStyle(Organic.n500).padding(.top, 4)
        }
    }

    // MARK: edit

    private var typedSchedule: InstallmentSchedule {
        InstallmentSchedule(months: months ?? 0, firstAmount: firstAmount,
                            monthly: monthly, startYear: startYear, startMonth: startMonth,
                            payDay: payDay ?? 0)
    }

    /// What the typed lines add up to, so a wrong month is caught before Save.
    private var scheduleLine: String {
        guard let typed = typedSchedule.plan(name: name) else { return typedSchedule.missingHint ?? "" }
        return payFrom.isEmpty
            ? String(localized: "Borrows \(store.format(typed.principal)) · first \(typed.firstDate.formatted(.dateTime.day().month(.abbreviated).year())) · last \(typed.endDate.formatted(.dateTime.month(.abbreviated).year()))")
            : String(localized: "Borrows \(store.format(typed.principal)) · first \(typed.firstDate.formatted(.dateTime.day().month(.abbreviated).year())) · last \(typed.endDate.formatted(.dateTime.month(.abbreviated).year())) · debited from \(payFrom)")
    }

    private var editBlock: some View {
        Card {
            Text("Plan details").font(Organic.title).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                FormField("What it bought", text: $name)
                HStack(spacing: 8) {
                    FormField("Lender", text: $lender)
                    NumberField("Payments", value: $months, count: 3).frame(width: 120)
                }
                HStack(spacing: 8) {
                    MoneyField("First payment", value: $firstAmount)
                    MoneyField("Then each month", value: $monthly)
                }
                HStack(spacing: 8) {
                    FormField { MonthPicker(label: "Starts", year: $startYear, month: $startMonth) }
                    NumberField("Payment day", value: $payDay).frame(width: 120)
                }
                MoneyField("分割手数料 in total (0 at 0%)", value: $feeTotal)
                // Without it the debits reach no account's forecast, and none
                // is offered to confirm on its day (decision #40).
                if !store.data.wallets.isEmpty {
                    PaidFromPicker(options: store.data.wallets.map(\.name), selection: $payFrom)
                }
                InlineMenu(label: "Item",
                           value: store.data.items.first { $0.id == itemID }
                               .map { Text(verbatim: $0.name) } ?? Text("Not linked")) {
                    Button("Not linked") { itemID = nil }
                    ForEach(store.data.items.sorted { !$0.isSold && $1.isSold }) { item in
                        Button { itemID = item.id } label: {
                            item.isSold ? Text("\(item.name) (sold)") : Text(verbatim: item.name)
                        }
                    }
                }
                ToggleChip(label: closed ? "Marked paid off" : "Still running",
                           tint: closed ? Organic.s600 : Organic.n900) { closed.toggle() }
                // The preview comes after every field, last before the help and Save (rule 7).
                Text(verbatim: scheduleLine).font(Organic.meta).foregroundStyle(Organic.n600)
                if let problem = store.accountNameProblem(name, except: live.id) {
                    HelpText(verbatim: problem, tone: .warning)
                }
                PrimaryButton(title: "Save") {
                    guard !name.trimmingCharacters(in: .whitespaces).isEmpty, !store.isAccountNameTaken(name, except: live.id), let typed = typedSchedule.plan(name: name) else { return }
                    var copy = live
                    copy.name = name; copy.lender = lender
                    copy.principal = typed.principal
                    copy.months = typed.months
                    copy.firstAmount = typed.firstAmount
                    copy.firstDate = typed.firstDate
                    copy.payDay = typed.payDay
                    copy.feeTotal = min(max(feeTotal, 0), copy.principal)
                    copy.itemID = itemID; copy.closed = closed
                    copy.payFrom = payFrom.isEmpty ? nil : payFrom
                    store.updateInstallment(copy)
                    baseline.mark(draft)
                    editing = false
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || store.isAccountNameTaken(name, except: live.id) || typedSchedule.plan(name: name) == nil)
                DeleteButton(title: "Delete plan") { confirmingDelete = true }
            }
        }
    }
}

extension InstallmentSchedule {
    /// The one line the three plan forms show until the plan adds up: only
    /// what is still missing, since the fields above already name themselves.
    var missingHint: String? {
        switch missing {
        case .payments: String(localized: "Type the number of payments.")
        case .firstPayment: String(localized: "Type the first payment.")
        case .start: String(localized: "Pick the month it starts.")
        case .payDay: String(localized: "Type the payment day.")
        case nil: nil
        }
    }
}
