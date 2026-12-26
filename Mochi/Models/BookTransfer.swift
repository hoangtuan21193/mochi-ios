import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A book file: JSON underneath, its own extension so the share sheet
    /// offers Mochi for it and for nobody else's JSON. Declared in Info.plist.
    static let mochiBook = UTType(exportedAs: "com.hoangtuan.mochi.book", conformingTo: .json)
}

/// The parts a book is moved in and out by. Six, one per place the user
/// looks, so nothing that has to travel together can be split: a card and the
/// plan it pays go in the same group, or the debt they add up to goes wrong.
enum BookGroup: String, CaseIterable, Codable, Identifiable {
    case belongings, money, transactions, plan, history, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .belongings: String(localized: "Stock and sales")
        case .money: String(localized: "Accounts, cards and debts")
        case .transactions: String(localized: "Transactions")
        case .plan: String(localized: "Fixed costs")
        case .history: String(localized: "Net worth history")
        case .settings: String(localized: "Settings")
        }
    }

    /// Settings are single values, so there is nothing to add them to.
    var canMerge: Bool { self != .settings }
}

/// Replace makes a group equal to the file's; merge keeps what only the book
/// has, adds what only the file has, and takes the file's copy of anything in
/// both (matched by id).
enum BookImportMode: String, CaseIterable, Identifiable {
    case replace, merge
    var id: String { rawValue }
}

/// Pure: a book in, a book out. `Store` does the files, the backup and the save.
enum BookTransfer {
    /// The book with only `groups` in it, and a note of which they are, so an
    /// import can tell a group left out from a group that was empty.
    static func export(_ book: AppData, groups: Set<BookGroup>) -> AppData {
        var out = AppData()
        out.schemaVersion = book.schemaVersion
        out.ledgerStart = book.ledgerStart
        out.postedThrough = book.postedThrough
        for g in groups { copy(g, from: book, into: &out) }
        out.exportedGroups = BookGroup.allCases.filter(groups.contains).map(\.rawValue)
        return out
    }

    /// The groups a file carries. A file from before groups existed is a
    /// whole book.
    static func groups(in file: AppData) -> [BookGroup] {
        guard let names = file.exportedGroups else { return BookGroup.allCases }
        return BookGroup.allCases.filter { names.contains($0.rawValue) }
    }

    /// How many things a group holds, for "book 459 → file 644". nil for
    /// Settings, which is values, not things.
    static func count(_ group: BookGroup, in d: AppData) -> Int? {
        switch group {
        case .belongings: d.items.count
        case .money: d.wallets.count + d.pointWallets.count + d.cards.count + (d.installments?.count ?? 0)
            + d.loans.count + (d.investments?.count ?? 0)
        case .transactions: d.transactions?.count ?? 0
        case .plan: (d.recurring?.count ?? 0) + (d.budgets?.count ?? 0) + (d.goals?.count ?? 0)
        case .history: d.snapshots?.count ?? 0
        case .settings: nil
        }
    }

    /// Whether importing the group would change anything. Compared as encoded
    /// JSON, so a group equal in count but different in content still counts.
    static func differs(_ group: BookGroup, book: AppData, file: AppData) -> Bool {
        slice(group, of: book) != slice(group, of: file)
    }

    /// The parts of the file that would change this book when taken under
    /// `mode`. Under Replace a part changes when it differs; under Merge a part
    /// whose file side the book already holds adds nothing, and is left out —
    /// the switches start on these, and the button counts only these.
    static func changing(_ file: AppData, book: AppData, mode: BookImportMode) -> Set<BookGroup> {
        Set(groups(in: file).filter { g in
            mode == .merge && g.canMerge
                ? slice(g, of: book) != slice(g, of: apply(file, to: book, groups: [g], mode: .merge))
                : differs(g, book: book, file: file)
        })
    }

    /// Whether the file has nothing in the group: no belongings, no
    /// transactions. Settings, being values, is never empty.
    static func isEmpty(_ group: BookGroup, in file: AppData) -> Bool {
        count(group, in: file) == 0
    }

    /// The parts switched on when the import screen opens: the ones that
    /// change the book, less, under Replace, a part the file has none of
    /// (decision #37, amended). Replacing with nothing empties the part, and
    /// one Replace and one confirm wiped every belonging when a file came
    /// without them. The part can still be switched on by hand, and then
    /// counts on the button like any other (`changing` still has it).
    static func startsOn(_ file: AppData, book: AppData, mode: BookImportMode) -> Set<BookGroup> {
        changing(file, book: book, mode: mode).filter { g in
            !(mode == .replace && isEmpty(g, in: file))
        }
    }

    /// What each group would hold after the import, beside what it holds
    /// now — the line said before the button.
    /// `changes` says whether the part's content moves at all: "Plan 18 → 18"
    /// alone read as nothing happening while a figure in it was overwritten.
    /// `picked` false is a part left off that changes all the same: a
    /// belonging replaced away takes its purchases out of Transactions and
    /// its link off a plan (`apply`), and the line before the button has to
    /// say so.
    struct Change: Equatable {
        let group: BookGroup; let before: Int?; let after: Int?; var changes = true; var picked = true
    }
    static func preview(_ file: AppData, to book: AppData, groups: Set<BookGroup>, mode: BookImportMode) -> [Change] {
        let result = apply(file, to: book, groups: groups, mode: mode)
        return BookGroup.allCases.compactMap { g in
            let changes = slice(g, of: book) != slice(g, of: result)
            guard groups.contains(g) || changes else { return nil }
            return Change(group: g, before: count(g, in: book), after: count(g, in: result),
                          changes: changes, picked: groups.contains(g))
        }
    }

    /// `book` with `groups` taken from `file`. A link into a group that no
    /// longer has its target is dropped; a transaction whose belonging did
    /// not come along is treated as deleting the item treats it
    /// (`Transaction.unlinking`): a purchase typed with it goes, a scanned
    /// one is a spend in To review again, the plan stays without the link.
    static func apply(_ file: AppData, to book: AppData, groups: Set<BookGroup>, mode: BookImportMode) -> AppData {
        var out = book
        // A merge gives the file's card or plan the book's id when the names
        // match (`sameNames`), so its posted statements and debits have to
        // follow, or To confirm offered them again and booked them twice. The
        // map is built from both books up front, so it holds whichever
        // groups are picked.
        // Replacing only one side of the pair does the same: transactions
        // from the file land on this book's cards and plans, or this book's
        // transactions stay on cards and plans that now carry the file's ids.
        var file = file
        let oneSide = mode == .replace && groups.contains(.money) != groups.contains(.transactions)
        if mode == .merge || (oneSide && groups.contains(.transactions)) {
            file.transactions = remapped(file.transactions, renamedIDs(file, as: book))
        }
        // A merge keeps this book's spelling of a name the file writes
        // otherwise ("Smbc" for "SMBC"): balances, payments and categories
        // are read by name, so the file's references follow it there.
        if mode == .merge { file = respelled(file, as: book) }
        for g in groups {
            if mode == .merge && g.canMerge { merge(g, from: file, into: &out) } else { copy(g, from: file, into: &out) }
        }
        if oneSide && groups.contains(.money) {
            out.transactions = remapped(out.transactions, renamedIDs(book, as: file))
        }
        // A whole book replaced is the file's book, down to when it started
        // keeping transactions; anything less keeps this book's clock.
        if mode == .replace && groups == Set(BookGroup.allCases) {
            out.schemaVersion = max(file.schemaVersion, book.schemaVersion)
            out.ledgerStart = file.ledgerStart
            out.postedThrough = file.postedThrough
        } else if mode == .replace, groups.isSuperset(of: [.transactions, .money]), let start = file.ledgerStart {
            // The clock belongs to the transactions and the openings they sit
            // on: with both from the file, this book's later start would count
            // a card-paid bill from the list *and* from its posted transaction
            // for the days between the two starts. A merge keeps this book's
            // clock: its openings were typed against it.
            out.schemaVersion = max(file.schemaVersion, book.schemaVersion)
            out.ledgerStart = start
            out.postedThrough = file.postedThrough
        }
        // A file from before the book was a seller's has no category marked
        // either way, and none for the costs of selling. Only replacing takes
        // this book's away; a merge keeps the list it had.
        if mode == .replace, groups.contains(.transactions), var list = out.spendingCategories, !list.contains(where: { $0.business != nil }) {
            list.insert(contentsOf: SpendingCategory.missingSelling(from: list), at: 0)
            out.spendingCategories = list
        }
        out.exportedGroups = nil
        let itemIDs = Set(out.items.map(\.id))
        out.installments = out.installments?.map { var p = $0; if let id = p.itemID, !itemIDs.contains(id) { p.itemID = nil }; return p }
        if let list = out.transactions {
            let gone = Set(list.compactMap(\.itemID)).subtracting(itemIDs)
            out.transactions = Transaction.unlinking(list, gone: gone)
        }
        out.importBatches = out.importBatches?.compactMap { b in
            var b = b
            b.itemIDs = b.itemIDs.filter(itemIDs.contains)
            return b.itemIDs.isEmpty && (b.updatedItems ?? []).isEmpty ? nil : b
        }
        return out
    }

    // MARK: - Per group

    private static func copy(_ g: BookGroup, from s: AppData, into d: inout AppData) {
        switch g {
        case .belongings:
            d.items = s.items; d.categories = s.categories; d.channels = s.channels; d.importBatches = s.importBatches
        case .money:
            d.wallets = s.wallets; d.pointWallets = s.pointWallets; d.cards = s.cards
            d.installments = s.installments; d.loans = s.loans; d.investments = s.investments; d.owners = s.owners
        case .transactions:
            d.transactions = s.transactions; d.spendingCategories = s.spendingCategories; d.rules = s.rules; d.ledger = s.ledger
        case .plan:
            d.recurring = s.recurring; d.budgets = s.budgets; d.goals = s.goals
        case .history:
            d.snapshots = s.snapshots
        case .settings:
            d.currency = s.currency; d.language = s.language
            d.defaultTransferFee = s.defaultTransferFee; d.defaultShippingFee = s.defaultShippingFee
            d.safetyBuffer = s.safetyBuffer; d.horizon = s.horizon; d.holdingSources = s.holdingSources
            d.household = s.household; d.notifications = s.notifications; d.targetProfit = s.targetProfit
            d.lookUpRates = s.lookUpRates; d.lookUpPrices = s.lookUpPrices; d.lookUpPlaceNames = s.lookUpPlaceNames
            d.lookUpListings = s.lookUpListings; d.tracksOrders = s.tracksOrders
            d.rates = s.rates; d.ratesFetched = s.ratesFetched; d.lastCheckin = s.lastCheckin
        }
    }

    private static func merge(_ g: BookGroup, from s: AppData, into d: inout AppData) {
        switch g {
        case .belongings:
            let sides = wholePurchases(d.items, s.items)
            d.items = byID(sides.book, sides.file)
            d.categories = byID(d.categories, sameNames(s.categories, as: d.categories))
            d.channels = byID(d.channels, sameNames(s.channels, as: d.channels))
            d.importBatches = byID(d.importBatches, s.importBatches)
        case .money:
            d.wallets = byID(d.wallets, sameNames(s.wallets, as: d.wallets))
            d.pointWallets = byID(d.pointWallets, sameNames(s.pointWallets, as: d.pointWallets))
            d.cards = byID(d.cards, sameNames(s.cards, as: d.cards))
            d.installments = byID(d.installments, s.installments.map { sameNames($0, as: d.installments ?? []) })
            d.loans = byID(d.loans, s.loans); d.investments = byID(d.investments, s.investments)
            d.owners = byID(d.owners, s.owners)
        case .transactions:
            d.transactions = byID(d.transactions, keepingMarks(s.transactions, of: d.transactions))
            let categories = s.spendingCategories.map { sameNames($0, as: d.spendingCategories ?? []) }
            d.spendingCategories = byID(d.spendingCategories, keepingMarks(categories, of: d.spendingCategories))
            d.rules = byID(d.rules, s.rules); d.ledger = byID(d.ledger, s.ledger)
        case .plan:
            d.recurring = byID(d.recurring, keepingMarks(s.recurring, of: d.recurring)); d.budgets = byID(d.budgets, s.budgets); d.goals = byID(d.goals, s.goals)
        case .history:
            // One snapshot a month: the file's reading of a month wins.
            let cal = Calendar.book
            let key = { (x: CashSnapshot) in cal.dateComponents([.year, .month], from: x.date) }
            var all = (d.snapshots ?? []).filter { mine in !(s.snapshots ?? []).contains { key($0) == key(mine) } }
            all += s.snapshots ?? []
            d.snapshots = all.sorted { $0.date < $1.date }
        case .settings:
            copy(g, from: s, into: &d)
        }
    }

    /// Both sides with every purchase held whole by one of them. The parts of
    /// one that sold in pieces have ids of their own, so an older file's one
    /// row laid over what is left, beside the part that sold, made three
    /// things four. The side that split it further is the later one; where
    /// that does not tell them apart, the book's stands. Rows both sides hold
    /// under the same ids are laid over each other as everything else is.
    private static func wholePurchases(_ book: [Item], _ file: [Item]) -> (book: [Item], file: [Item]) {
        let lot = { (i: Item) in i.lotID ?? i.id }
        let mine = Dictionary(grouping: book, by: lot), theirs = Dictionary(grouping: file, by: lot)
        var fromBook = Set<String>(), fromFile = Set<String>()
        for (id, parts) in mine {
            guard let other = theirs[id], Set(parts.map(\.id)) != Set(other.map(\.id)) else { continue }
            let isSplit = { (p: [Item]) in p.contains { $0.lotID != nil } }
            let filesIsLater = isSplit(other) == isSplit(parts) ? other.count > parts.count : isSplit(other)
            if filesIsLater { fromFile.insert(id) } else { fromBook.insert(id) }
        }
        let filed = Set(file.map(\.id))
        return (book.filter { !fromFile.contains(lot($0)) || filed.contains($0.id) }, file.filter { !fromBook.contains(lot($0)) })
    }

    /// The file's entries with the book's business or personal mark where the
    /// file has none: one written before marks existed says nothing about
    /// them, and laid over the book it turned a month's costs into profit.
    private static func keepingMarks<T: BusinessMarked>(_ file: [T]?, of book: [T]?) -> [T]? {
        let said = Dictionary((book ?? []).map { ($0.id, $0.business) }, uniquingKeysWith: { a, _ in a })
        return file?.map { var f = $0; f.business = f.business ?? said[f.id] ?? nil; return f }
    }

    /// The file's entries, each one the book knows by name taking the book's
    /// id. Ids are made fresh in every book, so two phones that each added
    /// "SMBC" — or seeded the default categories — hold one account under two
    /// ids; kept apart, both would be listed, and since a balance is read by
    /// name, each would count every transaction. Named alike, they are one.
    private static func sameNames<T: Named>(_ file: [T], as book: [T]) -> [T] {
        let key = { (s: String) in
            s.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
        }
        let ids = Set(book.map(\.id))
        var mine: [String: String] = [:]
        for b in book where mine[key(b.name)] == nil { mine[key(b.name)] = b.id }
        var spelling: [String: String] = [:]
        for b in book where spelling[b.id] == nil { spelling[b.id] = b.name }
        return file.map { f in
            guard !ids.contains(f.id), let id = mine[key(f.name)] else { return f }
            var f = f
            f.id = id
            // The book's spelling, or laying the file's copy over it renames
            // the account and leaves its transactions on no account.
            if let name = spelling[id] { f.name = name }
            return f
        }
    }

    /// The file's spelling → the book's, for every entry `sameNames` matches
    /// under a different spelling.
    private static func spellings<T: Named>(_ file: [T], as book: [T]) -> [String: String] {
        var map: [String: String] = [:]
        for (f, m) in zip(file, sameNames(file, as: book)) where f.name != m.name { map[f.name] = m.name }
        return map
    }

    /// The file with every name it refers to written the way this book
    /// writes it: accounts on transactions, payments, bills, belongings and
    /// rules; channels and categories on belongings; spending categories on
    /// transactions, budgets and rules.
    private static func respelled(_ file: AppData, as book: AppData) -> AppData {
        var accounts = spellings(file.wallets, as: book.wallets)
        accounts.merge(spellings(file.pointWallets, as: book.pointWallets)) { a, _ in a }
        accounts.merge(spellings(file.cards, as: book.cards)) { a, _ in a }
        accounts.merge(spellings(file.installments ?? [], as: book.installments ?? [])) { a, _ in a }
        let channels = spellings(file.channels, as: book.channels)
        let categories = spellings(file.categories, as: book.categories)
        let spending = spellings(file.spendingCategories ?? [], as: book.spendingCategories ?? [])
        guard !accounts.isEmpty || !channels.isEmpty || !categories.isEmpty || !spending.isEmpty else { return file }
        let acc = { (n: String) in accounts[n] ?? n }
        var f = file
        f.transactions = f.transactions?.map { t in
            var t = t
            t.account = acc(t.account)
            t.toAccount = t.toAccount.map(acc)
            t.category = spending[t.category] ?? t.category
            return t
        }
        f.wallets = f.wallets.map { var w = $0; w.payoutTo = w.payoutTo.map(acc); return w }
        f.cards = f.cards.map { var c = $0; c.payFrom = c.payFrom.map(acc); return c }
        f.installments = f.installments?.map { var p = $0; p.payFrom = p.payFrom.map(acc); return p }
        f.recurring = f.recurring?.map { var r = $0; r.paidBy = acc(r.paidBy); return r }
        f.investments = f.investments?.map { var i = $0; i.paidBy = acc(i.paidBy); return i }
        f.items = f.items.map { i in
            var i = i
            i.cardName = acc(i.cardName)
            i.categoryName = categories[i.categoryName] ?? i.categoryName
            i.plannedChannel = channels[i.plannedChannel] ?? i.plannedChannel
            let sale = { (s: SaleRecord) in
                var s = s
                s.channel = channels[s.channel] ?? s.channel
                s.payInto = s.payInto.map(acc)
                return s
            }
            i.sale = i.sale.map(sale)
            i.pastSales = i.pastSales?.map(sale)
            return i
        }
        f.budgets = f.budgets?.map { var b = $0; b.category = spending[b.category] ?? b.category; return b }
        f.rules = f.rules?.map { r in
            var r = r
            r.account = r.account.map(acc)
            r.category = spending[r.category] ?? r.category
            return r
        }
        return f
    }

    /// Transactions with their posted schedules moved onto the ids in `map`.
    private static func remapped(_ list: [Transaction]?, _ map: [String: String]) -> [Transaction]? {
        guard !map.isEmpty else { return list }
        return list?.map { t in
            var t = t
            if let id = t.scheduleID, let new = map[id] { t.scheduleID = new }
            return t
        }
    }

    /// The file's id → the book's, for every account, card and plan
    /// `sameNames` would match by name.
    private static func renamedIDs(_ s: AppData, as d: AppData) -> [String: String] {
        var map: [String: String] = [:]
        func add<T: Named>(_ file: [T], _ book: [T]) {
            for (f, m) in zip(file, sameNames(file, as: book)) where f.id != m.id { map[f.id] = m.id }
        }
        add(s.wallets, d.wallets)
        add(s.pointWallets, d.pointWallets)
        add(s.cards, d.cards)
        add(s.installments ?? [], d.installments ?? [])
        return map
    }

    /// The book's list with the file's copy of each shared id laid over it in
    /// place, and what only the file has added after.
    private static func byID<T: Identifiable>(_ book: [T], _ file: [T]) -> [T] where T.ID: Hashable {
        let incoming = Dictionary(file.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let mine = Set(book.map(\.id))
        return book.map { incoming[$0.id] ?? $0 } + file.filter { !mine.contains($0.id) }
    }

    private static func byID<T: Identifiable>(_ book: [T]?, _ file: [T]?) -> [T]? where T.ID: Hashable {
        guard book != nil || file != nil else { return nil }
        return byID(book ?? [], file ?? [])
    }

    private static func slice(_ g: BookGroup, of book: AppData) -> Data? {
        var only = AppData()
        copy(g, from: book, into: &only)
        let enc = JSONEncoder()
        enc.outputFormatting = .sortedKeys
        return try? enc.encode(only)
    }
}

/// What can be said to be the business's or the household's.
private protocol BusinessMarked {
    var id: String { get }
    var business: Bool? { get set }
}
extension Transaction: BusinessMarked {}
extension SpendingCategory: BusinessMarked {}
extension Recurring: BusinessMarked {}

/// What `BookTransfer` can match by name when ids differ.
protocol Named {
    var id: String { get set }
    var name: String { get set }
}

extension Wallet: Named {}
extension PointWallet: Named {}
extension CreditCard: Named {}
extension Installment: Named {}
extension SalesChannel: Named {}
extension Category: Named {}
extension SpendingCategory: Named {}
