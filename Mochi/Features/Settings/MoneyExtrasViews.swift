import SwiftUI
import UniformTypeIdentifiers

// MARK: - Warranties

/// Receipts and cover for the things you own, ending soonest first.
struct WarrantyView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let covered = store.unsold.filter { $0.warrantyUntil != nil }.sorted { $0.warrantyUntil! < $1.warrantyUntil! }
        let soon = covered.first { (0..<60).contains(days($0)) }
        // Ended or ending within 60 days, and the rest: two columns on a wide
        // screen (decision #41), one after the other on a phone.
        let ending = covered.filter { days($0) < 60 }
        let later = covered.filter { days($0) >= 60 }
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                if let soon {
                    Banner(text: "\(soon.name) cover ends in \(days(soon)) days — worth a check before then",
                           symbol: "checkmark.shield", tone: .warn)
                }
                if covered.isEmpty {
                    Card(padding: .list) { EmptyNote("No cover recorded. Add a warranty date on an item’s page.") }
                } else {
                    AdaptiveColumns {
                        ListHeading(title: "Ending soonest")
                        coverList(ending, none: "Nothing ends in the next 60 days.")
                    } trailing: {
                        ListHeading(title: "Covered for longer")
                        coverList(later, none: "No cover runs past 60 days.")
                    }
                }
            }
            .padding(Organic.Space.gutter)
        }
        .background(Organic.bg)
        .navigationTitle("Warranties")
        // Large, as Buy advice beside it in Stock's menu.
        .navigationBarTitleDisplayMode(.large)
        .pageHeader(Text("Warranties"))
    }

    private func coverList(_ items: [Item], none: LocalizedStringKey) -> some View {
        Card(padding: .list) {
            if items.isEmpty { EmptyNote(none) }
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                let d = days(item)
                NavigationLink { ItemDetailView(item: item) } label: {
                    ListRow(title: item.name,
                            sub: metaLine(item.warrantyNote, String(localized: "ends \(item.warrantyUntil!.formatted(date: .abbreviated, time: .omitted))")),
                            value: store.warrantyLeftLine(item),
                            valueColor: d < 60 ? Organic.warn : Organic.n600,
                            mark: LeadMark(glyph: .symbol("checkmark.shield"), tint: d < 60 ? Organic.warnSoft : Organic.s100,
                                           ink: d < 60 ? Organic.warn : Organic.s700))
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { Hairline() } }
            }
        }
    }

    private func days(_ item: Item) -> Int { store.warrantyDaysLeft(item) ?? 0 }
}

// MARK: - Your data

/// Export everything, bring it back, earlier copies. No Mochi account and no
/// Mochi server; the lookups that do ask the network are switched here.
/// What the book shares, and every way it leaves or comes back: export,
/// import and the daily copies are here and nowhere else in Settings
/// (decision D4 of .planboard/mochi-ux).
struct YourDataView: View {
    @Environment(Store.self) private var store
    @State private var shareURL: URL?
    @State private var exportingBook = false
    @State private var importing = false
    @State private var importURL: URL?
    @State private var importNote: String?
    @State private var pendingRestore: Store.BackupFile?
    @State private var restoreNote: (text: String, ok: Bool)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                Card {
                    HStack(spacing: Organic.Space.l) {
                        LeadMark(glyph: .symbol("lock.shield"), tint: Organic.s100, ink: Organic.s700, size: 44)
                        Text("No Mochi account, no Mochi server, no trackers. The CSV exports below open in any spreadsheet.")
                            .font(Organic.value)
                    }
                }
                ListHeading(title: "What leaves your device")
                Card {
                    Toggle(isOn: Binding(get: { store.lookUpPlaceNames }, set: { store.setLookUpPlaceNames($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Name new places and shops with Apple Maps").font(Organic.row)
                            Text("Sends a new spot, or a new shop’s printed phone and address, to Apple Maps for its name. Off: only places you saved are named.")
                                .font(Organic.caption).foregroundStyle(Organic.n600)
                        }
                    }
                    .tint(Organic.accent)
                }
                Card {
                    Toggle(isOn: Binding(get: { store.lookUpRates }, set: { store.setLookUpRates($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Look up exchange rates").font(Organic.row)
                            Text("Sends only the book’s currency code to \(ExchangeRates.source), at most twice a day. Off: a foreign spend waits in To review for a rate you type.")
                                .font(Organic.caption).foregroundStyle(Organic.n600)
                        }
                    }
                    .tint(Organic.accent)
                }
                Card {
                    Toggle(isOn: Binding(get: { store.lookUpListings }, set: { store.setLookUpListings($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Read links you share").font(Organic.row)
                            Text("When you share a page to Mochi from Mercari or another shop, that one page is opened once for its name and price, as Safari would. Nothing from your book is sent. Off: you type them.")
                                .font(Organic.caption).foregroundStyle(Organic.n600)
                        }
                    }
                    .tint(Organic.accent)
                }
                ListHeading(title: "Export")
                Card(padding: .list) {
                    exportRow("Whole book", String(localized: "Pick the parts · reopens in Mochi"), "doc") { exportingBook = true }
                    exportRow("Transactions", String(localized: "CSV · \(store.transactions.count) rows"), "list.bullet") { shareURL = store.exportTransactionsCSV() }
                    exportRow("Stock and sales", String(localized: "CSV · cost, price, what it sold for"), "shippingbox") { shareURL = store.exportBelongingsCSV() }
                    exportRow("Receipt photos", String(localized: "\(store.receiptFiles.count) photos"), "doc.viewfinder") { shareURL = store.exportReceiptsFolder() }
                }
                ListHeading(title: "Import")
                Card(padding: .list) {
                    exportRow("Book file", String(localized: ".mochi, or .json from an older Mochi"), "doc",
                              trailing: "square.and.arrow.down") { importing = true }
                }
                // The Files picker says nothing about what happens next; the
                // fear worth answering before it opens is "will this wipe my book".
                HelpText("Nothing is written until you have seen what the file changes and said yes.")
                if let importNote { HelpText(verbatim: importNote, tone: .positive) }
                backups
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .pageTitle("Your data")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareURL) { ShareSheet(items: [$0]) }
        .sheet(isPresented: $exportingBook) { BookExportView() }
        // A picked file is only read here; what it changes is shown, and
        // asked about, on the import sheet before anything is written.
        .fileImporter(isPresented: $importing, allowedContentTypes: [.mochiBook, .json]) { result in
            guard case .success(let url) = result else { return }
            importURL = url
        }
        .sheet(item: $importURL) { url in
            BookImportView(url: url) { importNote = $0 }
        }
        .alert("Go back to \(pendingRestore?.label ?? "")?",
               isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            Button("Restore", role: .destructive) {
                if let file = pendingRestore {
                    let ok = store.replaceBook(with: file.url)
                    restoreNote = ok ? (String(localized: "Restored the copy from \(file.label)."), true)
                                     : (String(localized: "That copy could not be read."), false)
                }
                pendingRestore = nil
            }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("The book as it is now is kept as a timed copy first, so this can be undone the same way.")
        }
    }

    /// The copy the app keeps by itself each day the book changes. The old
    /// iCloud toggle had no container behind it and never wrote a byte.
    private var backups: some View {
        Card {
            CardHeader(title: "Backups",
                       subtitle: "A copy is kept on your device each day the book changes; the last 30 are kept. Export a file now and then to keep one of your own.")
                .padding(.bottom, 8)
            let copies = store.backups
            if copies.isEmpty {
                HelpText("No daily copy yet — the first one is taken the next time the book changes.")
            } else {
                DropdownRow(label: "Earlier copies · \(copies.count)", value: Text("Restore…")) {
                    ForEach(copies) { file in
                        Button {
                            pendingRestore = file
                        } label: {
                            Text(file.label)
                            Text(ByteCountFormatter.string(fromByteCount: Int64(file.bytes), countStyle: .file))
                        }
                    }
                }
            }
            if let note = restoreNote {
                HelpText(verbatim: note.text, tone: note.ok ? .positive : .warning).padding(.top, 6)
            }
        }
    }

    private func exportRow(_ title: LocalizedStringKey, _ sub: String, _ symbol: String,
                           trailing: String = "square.and.arrow.up", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Organic.Space.l) {
                LeadMark(glyph: .symbol(symbol), tint: Organic.infoSoft, ink: Organic.info)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Organic.row)
                    Text(verbatim: sub).font(Organic.caption).foregroundStyle(Organic.n600)
                }
                Spacer()
                Image(systemName: trailing).foregroundStyle(Organic.accent)
            }
            .padding(.vertical, Organic.Space.row)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Hairline() }
    }
}

extension Store {
    /// Every transaction, one row each, in columns a spreadsheet reads.
    func exportTransactionsCSV() -> URL? {
        let df = ISO8601DateFormatter()
        func cell(_ s: String) -> String { s.contains(where: { ",\"\n".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s }
        var rows = ["date,amount,kind,account,to,merchant,category,note,currency,foreign_amount,rate,source,receipt,place"]
        for t in transactions.sorted(by: { $0.date < $1.date }) {
            rows.append([df.string(from: t.date), String(t.amount), t.kind.rawValue, t.account, t.toAccount ?? "", t.merchant, t.category, t.note,
                         t.currency ?? "", t.foreignAmount.map { $0.rounded() == $0 ? String(Int($0)) : String($0) } ?? "", t.rate.map { String($0) } ?? "", t.source.rawValue, t.receiptFile ?? "", t.placeName ?? ""]
                .map(cell).joined(separator: ","))
        }
        return writeTemp("mochi-transactions.csv", rows.joined(separator: "\n"))
    }

    func exportBelongingsCSV() -> URL? {
        writeTemp("mochi-stock.csv", exportText(format: .csv, scope: .all))
    }

    /// The receipts folder, copied out so the share sheet can hand it over.
    func exportReceiptsFolder() -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mochi-receipts", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for f in receiptFiles { try? FileManager.default.copyItem(at: f, to: dir.appendingPathComponent(f.lastPathComponent)) }
        return dir
    }

    private func writeTemp(_ name: String, _ text: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try text.write(to: url, atomically: true, encoding: .utf8) } catch { return nil }
        return url
    }
}
