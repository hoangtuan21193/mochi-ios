import SwiftUI

/// The buyer sent it back: the day, and what the way back cost. The sale
/// itself is kept under the thing's earlier sales.
struct ReturnSaleSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: Item
    @State private var date = Date.now
    @State private var postage = 0
    @State private var account = ""

    var body: some View {
        let accounts = store.data.wallets.map(\.name) + store.data.cards.map(\.name)
        SheetScaffold(title: "Buyer returned it", isDirty: postage > 0) {
            Card {
                DateRow("Returned on", selection: $date, latest: .now)
                // With no account there is nowhere to book the postage.
                if !accounts.isEmpty {
                    MoneyField("Postage you paid for the way back", value: $postage).padding(.top, Organic.Space.m)
                    if postage > 0 {
                        ChoiceOrText(label: "Paid with", options: accounts, selection: account) { account = $0 }
                            .padding(.top, Organic.Space.l)
                    }
                }
            }
            Text(verbatim: store.returnOutcome(item, on: date, postage: postage, from: account))
                .font(Organic.meta).foregroundStyle(Organic.n600)
            PrimaryButton(title: "Put it back in stock") {
                store.returnSale(item, on: date, returnPostage: postage, from: account)
                dismiss()
            }
        }
        .onAppear { if account.isEmpty { account = store.saleLandedIn(item) ?? accounts.first ?? "" } }
    }
}

/// Some of the price given back while the buyer keeps the thing. Typed again
/// it replaces the figure from last time.
struct RefundSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: Item
    @State private var amount: Int
    @State private var date = Date.now

    init(item: Item) {
        self.item = item
        _amount = State(initialValue: item.sale?.refund ?? 0)
    }

    var body: some View {
        let before = item.sale?.refund ?? 0
        let most = item.sale?.net ?? 0
        SheetScaffold(title: "Give some money back", isDirty: amount != before) {
            Card {
                MoneyField("Given back", value: $amount)
                DateRow("On", selection: $date, latest: .now).padding(.top, Organic.Space.m)
            }
            if amount > most {
                HelpText("At most \(store.format(most)), what the sale paid. If all of it goes back, use Buyer returned it.", tone: .warning)
            } else if amount != before {
                Text(verbatim: store.refundOutcome(item, amount: amount, on: date))
                    .font(Organic.meta).foregroundStyle(Organic.n600)
            }
            PrimaryButton(title: "Save") {
                store.refundSale(item, amount: amount, on: date)
                dismiss()
            }
            .disabled(amount == before || amount > most)
        }
    }
}
