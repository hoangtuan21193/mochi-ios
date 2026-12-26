import Foundation
import Testing
@testable import Mochi

/// What a to-do on Home, a link or the ⊕ asks for lands on the right tab,
/// part and filter.
struct RouterTests {
    /// Defaults of its own, so a test neither reads nor leaves a part behind.
    func defaults() -> UserDefaults { UserDefaults(suiteName: "RouterTests-\(UUID().uuidString)")! }

    @Test func aListRouteIsANewRequestEachTime() {
        let router = Router(defaults: defaults())
        router.review()
        #expect(router.tab == .money && router.moneyPart == .transactions)
        let first = router.transactionsRoute
        #expect(first?.filter == .review)
        router.review()
        #expect(router.transactionsRoute != first)
        router.openTransactions()
        #expect(router.transactionsRoute?.filter == .all)

        router.openStock(filter: .toShip)
        #expect(router.tab == .stock && router.stockRoute?.filter == .toShip)
        let stock = router.stockRoute
        router.openStock(filter: .toShip)
        #expect(router.stockRoute != stock)
    }

    /// The tab closes the page it had open when it is asked for from elsewhere.
    @Test func askingForAPartOfMoneyOrReportsCountsAsAVisit() {
        let router = Router(defaults: defaults())
        router.openMoney(part: .fixed)
        #expect(router.tab == .money && router.moneyPart == .fixed && router.moneyVisit == 1)
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        router.openReports(part: .expenses, containing: day)
        #expect(router.tab == .reports && router.reportsPart == .expenses)
        #expect(router.reportsDate == day && router.reportsVisit == 1)
        router.openReports(part: .profit)
        #expect(router.reportsDate == nil && router.reportsVisit == 2)
    }

    @Test func thePartLastLookedAtIsRemembered() {
        let d = defaults()
        let router = Router(defaults: d)
        #expect(router.moneyPart == .accounts && router.reportsPart == .profit)
        router.moneyPart = .cards
        router.reportsPart = .expenses
        let next = Router(defaults: d)
        #expect(next.moneyPart == .cards && next.reportsPart == .expenses)
    }

    @Test func buyAdviceOpensOnStockAndAFilterClosesIt() {
        let router = Router(defaults: defaults())
        router.openBuyAdvice()
        #expect(router.tab == .stock && router.buyAdvice)
        router.openStock()
        #expect(!router.buyAdvice && router.stockRoute?.filter == .inStock)
    }

    @Test func eachSaleFormIsItsOwnSheet() {
        #expect(Router.Add.sell("a").id != Router.Add.sell("b").id)
        #expect(Router.Add.sell(nil).id != Router.Add.buy.id)
    }
}
