import Foundation
import Testing
@testable import Mochi

/// A one-digit model number is a whole number, not a digit inside a focal
/// length; and an address alone never renames the shop a receipt printed.
struct ModelNumberAndShopNameTests {
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.book.date(from: DateComponents(year: y, month: m, day: d))!
    }

    @Test func aBodyIsNotLikeALens() {
        let lens = Finance.searchKey("Nikon Z 70-200mm f/2.8 VR S")
        #expect(!Finance.matches(nameKey: lens, query: Finance.searchKey("Nikon Z8")))
        #expect(!Finance.matches(nameKey: lens, query: Finance.searchKey("Z7")))
        #expect(Finance.matches(nameKey: lens, query: Finance.searchKey("200")))
        #expect(Finance.matches(nameKey: lens, query: Finance.searchKey("200mmf2.8")))
        #expect(Finance.matches(nameKey: Finance.searchKey("Nikon Z8 body"), query: Finance.searchKey("Nikon Z8")))
        #expect(Finance.matches(nameKey: Finance.searchKey("Sony α7C II"), query: Finance.searchKey("a7c")))
    }

    @Test func buyAdviceOffersNoLensSaleForABody() {
        var a = AppData()
        var lens = Item(name: "Nikon Z 70-200mm f/2.8 VR S", boughtOn: Self.day(2025, 11, 1), buyPrice: 200_000,
                        cardName: "", estimatedPrice: 0, plannedChannel: "Mercari")
        lens.sale = SaleRecord(price: 238_000, channel: "Mercari", net: 212_700, date: Self.day(2026, 3, 1))
        a.items = [lens]
        #expect(Finance.similarSales("Nikon Z8", a).isEmpty)
        #expect(Finance.similarSales("70-200 f2.8", a).count == 1)
    }

    @Test func anAddressNamesAShopOnlyByTheNameRead() {
        let there = ["着物レンタル 新宿店"]
        #expect(NearbyPlace.shop(at: there, partialName: "ローソン 新宿三丁目店") == nil)
        #expect(NearbyPlace.shop(at: there, partialName: "") == nil)
        #expect(NearbyPlace.shop(at: ["着物レンタル 新宿店", "ローソン 新宿三丁目店"], partialName: "ローソン") == "ローソン 新宿三丁目店")
    }
}
