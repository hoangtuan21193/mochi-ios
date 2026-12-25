import Foundation

/// The money you have: bank and cash, and what sits in the marketplaces.
/// It is not net worth: nothing owed is taken off, and money a marketplace
/// has not paid yet (`awaitingPayout`) is beside it, never in it. The cards
/// due this round are shown with it, and what is left once they are paid.
extension Finance {
    enum HoldingSource: String, CaseIterable, Identifiable {
        /// Bank accounts and cash: every wallet that is not a marketplace balance.
        case accounts
        /// Money waiting on Mercari, ヤフオク! and the like until withdrawn.
        case marketplace
        var id: String { rawValue }
    }

    struct Holdings: Equatable {
        /// Each source with what it holds, in `HoldingSource` order;
        /// a source holding nothing is left out.
        let parts: [(source: HoldingSource, amount: Int)]
        var total: Int { parts.reduce(0) { $0 + $1.amount } }

        static func == (a: Holdings, b: Holdings) -> Bool {
            a.parts.map(\.source) == b.parts.map(\.source) && a.parts.map(\.amount) == b.parts.map(\.amount)
        }
    }

    static func holdingAmount(_ source: HoldingSource, _ data: AppData) -> Int {
        switch source {
        case .accounts: return spendableCash(data)
        case .marketplace: return data.wallets.filter(\.isMarketplace).reduce(0) { $0 + balance(of: $1, data) }
        }
    }

    static func holdings(_ data: AppData) -> Holdings {
        Holdings(parts: HoldingSource.allCases.compactMap { s in
            let a = holdingAmount(s, data)
            return a == 0 ? nil : (s, a)
        })
    }

    /// What the cards take this round: every card debit up to the end of the
    /// cards' nearest statements, the figure Home shows under what you have.
    static func cardsDue(_ data: AppData, today: Date) -> Int {
        events(data, from: today, to: Horizon.cards.end(data, today: today))
            .filter { $0.kind == .card }.reduce(0) { $0 - $1.amount }
    }

    /// What is left once this round of cards is paid (decision #44).
    /// Negative: the cards take more than that money.
    static func leftAfterCards(_ data: AppData, today: Date) -> Int {
        holdings(data).total - cardsDue(data, today: today)
    }
}
