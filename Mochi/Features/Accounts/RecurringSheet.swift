import SwiftUI

// MARK: - Recurring

/// Edit or pause one monthly line. Pausing keeps the history of what it was;
/// deleting is for a bill that is gone for good.
struct RecurringSheetView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let entry: Recurring

    @State private var name = ""
    @State private var amount = 0
    @State private var day: Int?
    @State private var paidBy = ""
    @State private var category = "other"
    @State private var active = true
    /// nil every month; 1…12 once a year in that month.
    @State private var month: Int?
    @State private var business: Bool?
    @State private var confirmingDelete = false
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [name, amount, day, paidBy, category, active, month, business] }

    private var live: Recurring { store.recurring.first { $0.id == entry.id } ?? entry }
    /// 0 while blank or outside 1–31: Save waits and the line says why,
    /// where 32 used to become the 31st without a word.
    private var dayValue: Int { dayOfMonth(day) ?? 0 }

    /// Where and when the money moves, as the form stands.
    private var dayLine: LocalizedStringKey {
        if store.isCard(paidBy) {
            return "Rides on \(paidBy)’s statement. Cash leaves on the card’s due day, so it never shows on its own day in the forecast."
        }
        if live.isIncome { return "Counted in the forecast from its day." }
        if let month {
            return "Leaves cash on the \(ordinal(dayValue)) of \(RepeatsPicker.monthName(month)) each year."
        }
        return "Leaves cash on the \(ordinal(dayValue)) every month."
    }

    var body: some View {
        SheetScaffold(verbatimTitle: live.name, isDirty: baseline.isDirty(draft)) {
            Card {
                Text(month == nil ? (live.isIncome ? "Monthly income" : "Monthly bill")
                                  : (live.isIncome ? "Yearly income" : "Yearly bill"))
                    .font(Organic.title).padding(.bottom, 8)
                VStack(alignment: .leading, spacing: 8) {
                    FormField("What it is", text: $name)
                    HStack(spacing: 8) {
                        MoneyField(month == nil ? "Amount a month" : "Amount a year", value: $amount)
                        NumberField("Day", value: $day).frame(width: 90)
                    }
                    RepeatsPicker(month: $month)
                    if !live.isIncome {
                        ChipPicker(label: "Kind", options: Recurring.expenseCategories,
                                   selection: category,
                                   display: { Text(Recurring.categoryName($0)) }) { category = $0 }
                        BusinessSwitch(business: $business)
                    }
                    if !store.payers(income: live.isIncome).isEmpty {
                        ChoiceOrText(label: live.isIncome ? "Lands in" : "Paid with", options: store.payers(income: live.isIncome), selection: paidBy) { paidBy = $0 }
                    }
                    // A labelled switch: a chip whose own words flipped read
                    // as a status badge, and said nothing of what pausing does.
                    Toggle(month == nil ? "Counted every month" : "Counted every year", isOn: $active)
                        .font(Organic.body).tint(Organic.accent)
                    if !active {
                        HelpText("Paused: left out of forecasts until it is turned back on.")
                    }
                    if dayValue == 0 {
                        HelpText("Days of the month run 1–31.", tone: .warning)
                    } else {
                        HelpText(dayLine)
                    }
                    PrimaryButton(title: "Save") {
                        guard !name.isEmpty, amount > 0, dayValue > 0 else { return }
                        var copy = live
                        copy.name = name; copy.amount = amount; copy.day = dayValue
                        copy.paidBy = paidBy; copy.category = category; copy.active = active
                        copy.month = month; copy.business = business
                        store.updateRecurring(copy)
                        dismiss()
                    }
                    .disabled(name.isEmpty || amount <= 0 || dayValue == 0)
                    DeleteButton(title: live.isIncome ? "Delete income"
                                        : live.category == "subscription" ? "Delete subscription" : "Delete bill") { confirmingDelete = true }
                }
            }
        }
        .onAppear {
            name = live.name; amount = live.amount; day = live.day
            // Income "paid into" a card was in no forecast; it is offered a
            // wallet instead, and Save clears the card.
            paidBy = live.isIncome && store.isCard(live.paidBy) ? "" : live.paidBy
            category = live.category; active = live.active; month = live.month
            business = live.business
            baseline.mark(draft)
        }
        .alert("Delete \(live.name)?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { store.deleteRecurring(live); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It leaves the forecast. Pause it instead if it only stops for a while.")
        }
    }
}

/// Every month, or once a year in a named month (Duolingo, 自動車税). Thirteen
/// options, so the picker is a dropdown.
struct RepeatsPicker: View {
    @Binding var month: Int?

    var body: some View {
        ChipPicker(label: "Repeats", options: ["0"] + (1...12).map(String.init),
                   selection: String(month ?? 0),
                   display: { $0 == "0" ? Text("Every month") : Text(verbatim: Self.monthName(Int($0) ?? 1)) }) {
            let m = Int($0) ?? 0
            month = m == 0 ? nil : m
        }
    }

    static func monthName(_ m: Int) -> String {
        Calendar.book.monthSymbols[max(0, min(11, m - 1))]
    }
}
