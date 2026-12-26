import SwiftUI

@main
struct MochiApp: App {
    @State private var store = Store.shared

    init() {
        Organic.applyNavigationBarAppearance()
        #if DEBUG
        // `-demo 1` seeds the sample book on launch, for screenshots and for
        // checking that what is written actually survives a relaunch.
        if UserDefaults.standard.bool(forKey: "demo") { store.loadDemoData() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                // Text follows the phone's size up to the first accessibility
                // size; past it the hero figures and two-column rows no
                // longer fit (design.md, Type scale).
                .dynamicTypeSize(...Organic.maxTextSize)
                // Every token has a light and a dark value, so the app follows
                // the system setting.
        }
    }
}

struct RootTabView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    /// The phone's own light or dark, read here where nothing overrides it.
    @Environment(\.colorScheme) private var systemScheme
    @State private var router = Router()
    /// The launch route is applied; `onAppear` runs again after a cover.
    @State private var routed = false
    /// What was picked on the ⊕'s menu, done once the menu is off screen.
    @State private var picked: ((Router) -> Void)?

    /// Debug-only: `-tab 2` picks the starting tab so screens can be captured
    /// without driving the UI. Always home in release builds.
    static var initialTab: Router.Tab {
        #if DEBUG
        return Router.Tab(rawValue: UserDefaults.standard.integer(forKey: "tab")) ?? .home
        #else
        return .home
        #endif
    }

    /// On an iPad (iOS 18 and later) the four places are a sidebar; on a
    /// phone, and on an iPad in Split View, they stay the tab bar.
    @ViewBuilder private var tabs: some View {
        if #available(iOS 18, *) {
            TabView(selection: $router.tab) {
                Tab("Home", systemImage: "house", value: Router.Tab.home) { HomeView() }
                Tab("Stock", systemImage: "shippingbox", value: Router.Tab.stock) { StockView() }
                Tab("Money", systemImage: "wallet.bifold", value: Router.Tab.money) { MoneyView() }
                    .badge(store.reviewCount)
                Tab("Reports", systemImage: "chart.bar", value: Router.Tab.reports) { ReportsView() }
            }
            // iPadOS puts the tabs in a bar along the top, with the sidebar a
            // button away. Opening the sidebar by default was tried: in
            // portrait it covers half the screen it is meant to sit beside.
            .tabViewStyle(.sidebarAdaptable)
        } else {
            TabView(selection: $router.tab) {
                HomeView().tabItem { Label("Home", systemImage: "house") }.tag(Router.Tab.home)
                StockView().tabItem { Label("Stock", systemImage: "shippingbox") }.tag(Router.Tab.stock)
                MoneyView().tabItem { Label("Money", systemImage: "wallet.bifold") }.tag(Router.Tab.money)
                    .badge(store.reviewCount)
                ReportsView().tabItem { Label("Reports", systemImage: "chart.bar") }.tag(Router.Tab.reports)
            }
        }
    }

    /// A sheet cannot be shown over another one, and a file can arrive while
    /// any sheet is up (Export, a scan, a form), so whatever is up is put
    /// away first; nothing in it was saved, as with Close.
    /// The same holds for the camera and the forms opened from a widget,
    /// Control Center, the Action button or Siri: set while a form was up,
    /// they were refused and nothing opened.
    private func present(_ apply: @escaping () -> Void) {
        guard router.presented != nil else { apply(); return }
        router.capture = nil
        router.add = nil
        router.checkin = false
        router.buyAdvice = false
        router.bookFile = nil
        router.window?.rootViewController?.dismiss(animated: true) { apply() }
    }

    private func openBookFile(_ url: URL) { present { router.bookFile = url } }

    var body: some View {
        // Four places, each a screen. Buying, selling and scanning are not
        // places: they open over the one the user is on and hand them back.
        tabs
        .tint(Organic.accent)
        .background(Organic.bg)
        // Anything that does not name its own colour is ink, not the system
        // label colour.
        .foregroundStyle(Organic.text)
        .environment(router)
        // The camera takes the whole screen, a form is a sheet.
        .sheet(item: Binding(get: { router.capture == .scan ? nil : router.capture }, set: { router.capture = $0 })) { which in
            CaptureSheet(start: which, systemScheme: systemScheme).environment(store).environment(router)
        }
        .fullScreenCover(item: Binding(get: { router.capture == .scan ? router.capture : nil }, set: { router.capture = $0 })) { which in
            CaptureSheet(start: which, systemScheme: systemScheme).environment(store).environment(router)
        }
        .sheet(item: Binding(get: { router.add == .menu ? router.add : nil }, set: { router.add = $0 }),
               onDismiss: { picked?(router); picked = nil }) { _ in
            AddMenu { go in picked = go; router.add = nil }
        }
        .formCover(item: Binding(get: { router.add == .menu ? nil : router.add }, set: { router.add = $0 })) { which in
            Group {
                if case .sell(let item) = which { SellView(itemID: item) } else { ItemEditorView(item: nil) }
            }
            .environment(store).environment(router)
        }
        .sheet(isPresented: $router.checkin) {
            WeeklyCheckinView().environment(store).environment(router)
        }
        .sheet(item: $router.bookFile) { url in
            BookImportView(url: url).environment(store)
        }
        // Rates for receipts in another currency (decision #31).
        .task { await store.refreshRates() }
        // Purchases saved from Share › Mochi before this launch.
        .task { store.takeSharedEntries() }
        .onAppear {
            // Once a launch: closing the full-screen camera shows this view
            // again, and running it then put the user back on Home.
            guard !routed else { return }
            routed = true
            router.tab = Self.initialTab
            #if DEBUG
            // Debug-only: `-open buy` lands on a form or a page a tab alone
            // cannot reach, so design-check can capture it without taps.
            // `item`, `card`, `wallet` and `networth` are pushed by their tab.
            switch UserDefaults.standard.string(forKey: "open") {
            case "buy": router.add = .buy
            case "sell": router.add = .sell(nil)
            case "advice": router.openBuyAdvice()
            case "expenses": router.openReports(part: .expenses)
            case "item": router.tab = .stock
            case "card", "wallet", "networth": router.tab = .money
            default: break
            }
            // `-bookFile /path/to/x.mochi`: the import sheet as if the file had been opened from outside.
            if let path = UserDefaults.standard.string(forKey: "bookFile") { router.bookFile = URL(fileURLWithPath: path) }
            #endif
        }
        .onChange(of: phase) { _, now in
            if now == .active {
                // What was saved from Share › Mochi while the app was away.
                store.takeSharedEntries()
                Task { await store.syncWithCloud() }
                Task { await store.refreshRates() }
                if store.pendingCapture { store.pendingCapture = false; present { router.capture = .scan } }
                if store.pendingBuyAdvice { store.pendingBuyAdvice = false; present { router.openBuyAdvice() } }
            }
            // Notices carry the figures as they stand: rescheduled on coming
            // back and on leaving, after whatever was booked meanwhile.
            // Never asks for permission from here.
            if now == .active || now == .background {
                Task { await Notifier.schedule(for: store, ask: false) }
            }
        }
        // The Scan a receipt shortcut while the app is already in front:
        // the phase does not change, so the flag above would wait for the
        // next return from the background.
        .onChange(of: store.pendingCapture) { _, now in
            if now { store.pendingCapture = false; present { router.capture = .scan } }
        }
        // The Buy advice shortcut while the app is already in front.
        .onChange(of: store.pendingBuyAdvice) { _, now in
            if now { store.pendingBuyAdvice = false; present { router.openBuyAdvice() } }
        }
        // mochi://scan from the widget and the Control Center control.
        .onOpenURL { url in
            // A book file handed over by the share sheet, AirDrop or Files.
            if url.isFileURL { openBookFile(url); return }
            switch url.host {
            case "scan": present { router.capture = .scan }
            case "add": present { router.capture = .type }
            case "review": present { router.review() }
            // Buy advice, not the Buy form: widgets already placed point here.
            case "buy": present { router.openBuyAdvice() }
            case "sell": present { router.add = .sell(nil) }
            case "stock": present { router.openStock() }
            case "reports": present { router.openReports(part: .profit, containing: .now) }
            default: break
            }
        }
        // Which window this is, so `present` asks it and not another one.
        .background(WindowReader { router.window = $0 })
        // MoneyField reads the book's currency from here rather than from the
        // Store, so the share extension can draw it without a book. Last in
        // the chain, so every sheet above is inside it.
        .environment(\.bookCurrency, store.currency)
    }
}

/// Hands over the window a view is drawn in, each time it moves to one: a
/// scene's `RootTabView` keeps its own, for its `Router`. It also holds that
/// window to `Organic.maxTextSize`.
private struct WindowReader: UIViewRepresentable {
    let found: (UIWindow?) -> Void
    func makeUIView(context: Context) -> Probe { Probe(found: found) }
    func updateUIView(_ view: Probe, context: Context) { view.found = found }

    final class Probe: UIView {
        var found: (UIWindow?) -> Void
        init(found: @escaping (UIWindow?) -> Void) {
            self.found = found
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            found(window)
            guard let scene = window?.windowScene else { return }
            capTextSize(scene)
            scene.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { [weak self] (scene: UIWindowScene, _) in
                self?.capTextSize(scene)
            }
        }

        /// The cap on the scene's root view stops at a sheet, which reads the
        /// phone's own size again: at the largest one a form broke its words
        /// and the check-in ran off both edges. A sheet does take the window's
        /// (its `maximumContentSizeCategory`, though, it does not).
        private func capTextSize(_ scene: UIWindowScene) {
            let cap = UIContentSizeCategory(Organic.maxTextSize)
            if scene.traitCollection.preferredContentSizeCategory > cap {
                window?.traitOverrides.preferredContentSizeCategory = cap
            } else {
                window?.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
            }
        }
    }
}
