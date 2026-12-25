import SwiftUI

/// Where the app is: which tab and which part of it, and what the ⊕, a row on
/// Home or a `mochi://` link asked to open. One instance in the environment,
/// so a to-do on Home can land the user on Stock filtered to what it counted.
@Observable
final class Router {
    enum Tab: Int, CaseIterable { case home, stock, money, reports }

    /// What the capture sheet opens on.
    enum Capture: Identifiable, Equatable {
        case scan
        case type
        /// Quick add at a place the book knows.
        case here(Finance.Place)
        var id: String {
            switch self {
            case .scan: return "scan"
            case .type: return "type"
            case .here(let p): return "here-\(p.merchant)"
            }
        }
        static func == (a: Capture, b: Capture) -> Bool { a.id == b.id }
    }

    /// What the ⊕ has open: its menu, or one of the two forms it leads to.
    /// Raised by the shell, so any screen that is not itself in a sheet opens
    /// a form by setting `add`.
    enum Add: Identifiable, Equatable {
        case menu
        case buy
        /// The thing sold, when the form is opened from it; nil asks which.
        case sell(String?)
        var id: String {
            switch self {
            case .menu: return "menu"
            case .buy: return "buy"
            case .sell(let item): return "sell-\(item ?? "")"
            }
        }
    }

    enum MoneyPart: String, CaseIterable { case accounts, transactions, cards, fixed }
    enum ReportsPart: String, CaseIterable { case profit, expenses }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        moneyPart = defaults.string(forKey: "money.part").flatMap(MoneyPart.init) ?? .accounts
        reportsPart = defaults.string(forKey: "reports.part").flatMap(ReportsPart.init) ?? .profit
    }
    @ObservationIgnored private let defaults: UserDefaults

    var tab: Tab = .home
    /// The window this router's tabs are drawn in, set by `RootTabView`. With
    /// two windows open on an iPad, asking the first connected scene what is
    /// presented could ask the other window, and the camera or a file then
    /// waited behind a sheet that was not in the way.
    @ObservationIgnored weak var window: UIWindow?

    /// The sheet or cover up in this router's own window, if any.
    var presented: UIViewController? { window?.rootViewController?.presentedViewController }
    var capture: Capture?
    var add: Add?
    /// The weekly check-in, opened from a notification or Home.
    var checkin = false
    /// A `.mochi` file opened from outside — share sheet, AirDrop, Files —
    /// waiting on the import sheet, which asks before anything is written.
    var bookFile: URL?

    /// The part of Money showing; remembered, because the cards are what most
    /// visits are for in the week a statement lands.
    var moneyPart: MoneyPart { didSet { defaults.set(moneyPart.rawValue, forKey: "money.part") } }
    var reportsPart: ReportsPart { didSet { defaults.set(reportsPart.rawValue, forKey: "reports.part") } }

    /// Counts the times a tab was asked for from elsewhere. The tab closes the
    /// page it had open when this changes: a card's page left open on Money
    /// would otherwise cover the list a to-do on Home asked for.
    private(set) var moneyVisit = 0
    private(set) var reportsVisit = 0
    /// Any day of the period Expenses should show; taken once.
    var reportsDate: Date?

    /// A request for a list to show a filter, taken once and cleared: kept as
    /// standing state, every revisit of the tab copied it back, so To review
    /// stuck for the session. The id makes a second request for the same
    /// filter a change too.
    struct StockRoute: Equatable {
        var filter: Finance.StockFilter = .inStock
        let id = UUID()
    }
    struct TransactionsRoute: Equatable {
        var filter: Finance.TransactionFilter = .all
        let id = UUID()
    }
    var stockRoute: StockRoute?
    var transactionsRoute: TransactionsRoute?
    /// Stock pushes Buy advice: from the widget, the shortcut, or its own menu.
    var buyAdvice = false

    /// The tab as it was left.
    func open(_ tab: Tab) { self.tab = tab }

    func openStock(filter: Finance.StockFilter = .inStock) {
        buyAdvice = false
        stockRoute = StockRoute(filter: filter)
        tab = .stock
    }

    func openBuyAdvice() {
        tab = .stock
        buyAdvice = true
    }

    func openMoney(part: MoneyPart) {
        moneyPart = part
        moneyVisit += 1
        tab = .money
    }

    func openTransactions(filter: Finance.TransactionFilter = .all) {
        transactionsRoute = TransactionsRoute(filter: filter)
        openMoney(part: .transactions)
    }

    /// What waits in To review.
    func review() { openTransactions(filter: .review) }

    func openReports(part: ReportsPart, containing date: Date? = nil) {
        reportsPart = part
        reportsDate = date
        reportsVisit += 1
        tab = .reports
    }
}
