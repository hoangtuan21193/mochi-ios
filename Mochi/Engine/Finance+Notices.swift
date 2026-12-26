import Foundation

/// What the notices, the check-in and Settings ask of the selling side.
extension Finance {

    /// The first day a thing counts as old stock (`isStale`), so the notice
    /// fires on the day it joins Stock's "Over 90 days" and not before.
    static func staleDate(_ item: Item) -> Date {
        let cal = Calendar.book
        return cal.date(byAdding: .day, value: staleDays + 1, to: cal.startOfDay(for: item.boughtOn))!
    }

    /// Stock about to become old, a day to an entry: a box of ten bought
    /// together is one notice, not ten.
    struct StaleDay: Equatable {
        let date: Date
        let items: [Item]
    }

    static func turningStale(_ data: AppData, after today: Date) -> [StaleDay] {
        let coming = forSale(data).filter { staleDate($0) > today }
        return Dictionary(grouping: coming, by: staleDate)
            .map { StaleDay(date: $0.key, items: $0.value) }
            .sorted { $0.date < $1.date }
    }

    /// Sales still on their way through the steps. They keep them when
    /// following is switched off, and Settings says how many.
    static func ordersInProgress(_ data: AppData) -> Int {
        data.items.filter { $0.sale.map { stage($0) != .done } ?? false }.count
    }

    /// A page of sold prices Buy advice can open: a web link with {item}
    /// where the name goes.
    static func isSoldSearchLink(_ text: String) -> Bool {
        guard text.contains("{item}"),
              let url = URL(string: text.replacingOccurrences(of: "{item}", with: "x")) else { return false }
        return (url.scheme == "https" || url.scheme == "http") && url.host?.isEmpty == false
    }
}

extension Finance.BusinessResult {
    /// The two costs every sale has, on one line wherever the result is drawn.
    var feesAndPostage: Int { fees + postage }
    /// Nothing sold and nothing spent on selling: a zero here is not a result.
    var isEmpty: Bool { sold == 0 && expenses == 0 && refunds == 0 }
}
