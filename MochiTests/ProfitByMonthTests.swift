import Foundation
import Testing
@testable import Mochi

/// Reports: a year's selling month by month.
struct ProfitByMonthTests {
    let day = PointsProfitTests.day

    func sold(_ name: String, paid: Int, net: Int, points: Int = 0, on date: Date) -> Item {
        var i = Item(name: name, boughtOn: day(2026, 1, 1), buyPrice: paid, cardName: "",
                     pointsEarned: points, estimatedPrice: 0, plannedChannel: "")
        i.sale = SaleRecord(price: net, channel: "", net: net, date: date)
        return i
    }

    func book() -> AppData {
        var a = AppData()
        a.items = [
            sold("Lens", paid: 100_000, net: 120_000, points: 2_000, on: day(2026, 3, 10)),
            sold("Body", paid: 200_000, net: 190_000, points: 4_000, on: day(2026, 3, 20)),
            sold("Flash", paid: 10_000, net: 15_000, on: day(2026, 7, 2)),
            sold("Old", paid: 5_000, net: 9_000, on: day(2025, 12, 31)),
        ]
        var held = Item(name: "Held", boughtOn: day(2026, 2, 1), buyPrice: 50_000, cardName: "",
                        estimatedPrice: 60_000, plannedChannel: "")
        held.keep = false
        a.items.append(held)
        return a
    }

    @Test func aYearIsTwelveMonthsWithEmptyOnesAtZero() {
        let months = Finance.businessByMonth(book(), year: 2026)
        #expect(months.count == 12)
        #expect(months[2].result.profit == 10_000 && months[2].result.points == 6_000 && months[2].result.sold == 2)
        #expect(months[6].result.profit == 5_000)
        #expect(months[0].result == .init())
        // The months add up to the year, and New Year's Eve is last year's.
        #expect(months.reduce(0) { $0 + $1.result.profit } == Finance.businessResult(book(), for: .year(2026)).profit)
        #expect(Finance.businessByMonth(book(), year: 2025)[11].result.profit == 4_000)
    }
}
