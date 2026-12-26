import SwiftUI

/// Every account a form can offer, each under whose it is, for a `MenuField`:
/// Buy's Paid with, and Sell's Paid into without the cards.
struct AccountMenuItems: View {
    @Environment(Store.self) private var store
    let selection: String
    var cards = true
    let pick: (String) -> Void

    var body: some View {
        let groups = store.accountsByOwner.filter { cards || !$0.wallets.isEmpty }
        ForEach(groups) { group in
            // One person's book needs no name over the list (rule 8).
            Section {
                ForEach(group.wallets, id: \.self) { button($0, symbol: "building.columns") }
                if cards { ForEach(group.cards, id: \.self) { button($0, symbol: "creditcard") } }
            } header: {
                if groups.count > 1 {
                    if let name = group.name { Text(verbatim: name) } else { Text("No owner") }
                }
            }
        }
    }

    private func button(_ name: String, symbol: String) -> some View {
        Button { pick(name) } label: {
            Label { Text(verbatim: name) } icon: { Image(systemName: selection == name ? "checkmark" : symbol) }
        }
    }
}
