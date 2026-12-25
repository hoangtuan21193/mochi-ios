import SwiftUI

/// What a book file would change, part by part, before anything is written.
/// Opened by Your data › Import and by a `.mochi` file opened from outside
/// (share sheet, AirDrop, Files). Only the parts that differ from the book
/// start switched on, so "take the file" never quietly rewrites the rest.
struct BookImportView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let url: URL
    /// Told what happened, for the line under Import in Your data.
    var onDone: ((String) -> Void)? = nil

    @State private var file: AppData?
    @State private var unreadable = false
    @State private var groups: Set<BookGroup> = []
    @State private var mode: BookImportMode = .replace
    @State private var confirming = false
    /// The parts that would change the book, per mode (`BookTransfer.changing`),
    /// worked out once per file: a part the book already holds all of adds
    /// nothing under Merge.
    @State private var changing: [BookImportMode: Set<BookGroup>] = [:]
    /// The parts switched on at first, per mode (`BookTransfer.startsOn`): a
    /// part the file has none of starts off under Replace.
    @State private var startsOn: [BookImportMode: Set<BookGroup>] = [:]

    var body: some View {
        SheetScaffold(title: "Import book") {
            if let file {
                content(file)
            } else if unreadable {
                Card {
                    CardHeader(title: "This is not a Mochi book",
                               subtitle: "Nothing was changed. Export from Mochi gives a file ending in .mochi; a book exported before that ends in .json.")
                }
            }
        }
        // Switching to Merge switches off the parts it would not change, and
        // back to Replace on the ones that differ: the count on the button is
        // what happens.
        .onChange(of: mode) { _, m in groups = startsOn[m] ?? groups }
        .onDisappear { store.dropInboxCopy(url) }
        // Keyed by the file: a second file opened while this sheet is up must
        // not show the first one's parts.
        .task(id: url) {
            file = nil; unreadable = false
            if let read = store.readBookFile(url) {
                file = read
                changing = Dictionary(uniqueKeysWithValues: BookImportMode.allCases.map {
                    ($0, BookTransfer.changing(read, book: store.data, mode: $0))
                })
                startsOn = Dictionary(uniqueKeysWithValues: BookImportMode.allCases.map {
                    ($0, BookTransfer.startsOn(read, book: store.data, mode: $0))
                })
                groups = startsOn[mode] ?? []
            } else {
                unreadable = true
            }
        }
    }

    @ViewBuilder private func content(_ file: AppData) -> some View {
        let inFile = Set(BookTransfer.groups(in: file))
        Card {
            Text(verbatim: url.lastPathComponent).font(Organic.title)
            HelpText("Parts left off stay as they are in this book.")
        }
        ListHeading(title: "From the file")
        Card(padding: .list) {
            ForEach(Array(BookGroup.allCases.enumerated()), id: \.element) { i, g in
                if i > 0 { Hairline() }
                ToggleRow(title: Text(verbatim: g.title), detail: detail(g, file: file, inFile: inFile.contains(g)),
                          isOn: binding(g), enabled: inFile.contains(g))
            }
        }
        if groups.contains(where: \.canMerge) || mode == .merge {
            SegmentedTabs(options: BookImportMode.allCases, selection: $mode) { m in
                m == .replace ? "Replace" : "Merge"
            }
            // Merge with nothing mergeable left on is a replace of Settings:
            // the help says that rather than promising that nothing goes.
            HelpText(mode == .replace
                     ? "Each part becomes exactly what the file has. What only this book has in it goes."
                     : effectiveMode == .replace
                     ? "Only settings change: they are always replaced."
                     : "Adds what only the file has and takes the file’s copy of anything in both. Nothing in this book goes. Settings are always replaced.")
        }
        Text(verbatim: preview(file)).font(Organic.meta).foregroundStyle(Organic.n600)
        PrimaryButton(title: buttonTitle, icon: "square.and.arrow.down") { confirming = true }
            .disabled(taking.isEmpty)
        .alert(alertTitle, isPresented: $confirming) {
            Button(effectiveMode == .replace ? "Replace" : "Merge", role: .destructive) {
                store.importBook(file, groups: groups, mode: effectiveMode)
                onDone?(String(AttributedString(localized: "Took ^[\(taking.count) part](inflect: true) from \(url.lastPathComponent).").characters))
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let also = BookTransfer.preview(file, to: store.data, groups: groups, mode: effectiveMode).filter { !$0.picked }
            if also.isEmpty {
                Text("The book as it is now is kept as a timed copy under Earlier copies first, so this can be undone.")
            } else {
                Text("\(also.map(\.group.title).formatted(.list(type: .and))) change too: what pointed at items that will not be in the book is let go. The book as it is now is kept as a timed copy under Earlier copies first, so this can be undone.")
            }
        }
    }

    private func binding(_ g: BookGroup) -> Binding<Bool> {
        Binding(get: { groups.contains(g) }, set: { if $0 { groups.insert(g) } else { groups.remove(g) } })
    }

    private func detail(_ g: BookGroup, file: AppData, inFile: Bool) -> Text {
        guard inFile else { return Text("Not in this file") }
        guard BookTransfer.differs(g, book: store.data, file: file) else { return Text("Same as this book") }
        // By the mode on screen, not the one in force: with Merge picked and
        // every mergeable part off, those parts still add nothing, and
        // "Book 9 · file 0" would read as the book being emptied.
        if mode == .merge, g.canMerge, changing[.merge]?.contains(g) == false { return Text("Nothing to add") }
        // Off to start with: replacing with nothing would empty the part.
        if BookTransfer.isEmpty(g, in: file) { return Text("The file has none") }
        guard let mine = BookTransfer.count(g, in: store.data), let theirs = BookTransfer.count(g, in: file) else {
            return Text("Differs from this book")
        }
        // Equal counts with different content is a change all the same;
        // "Book 21 · file 21" read as nothing to bring in.
        if mine == theirs { return Text("\(mine) each, some changed") }
        return Text("Book \(mine) · file \(theirs)")
    }

    /// What the import will do. With only Settings left on there is nothing
    /// to merge and the Merge/Replace choice is hidden, so the button, the
    /// alert and the preview all say Replace whatever `mode` was left at.
    private var effectiveMode: BookImportMode {
        mode == .merge && groups.contains(where: \.canMerge) ? .merge : .replace
    }

    /// The parts switched on that change the book under the mode in force:
    /// what the button, the alert and the toast count.
    private var taking: Set<BookGroup> {
        groups.intersection(changing[effectiveMode] ?? groups)
    }

    private var buttonTitle: LocalizedStringKey {
        // Merge picked, only Settings on: say what is replaced, not a count.
        if mode == .merge, effectiveMode == .replace, taking == [.settings] { return "Replace settings…" }
        return effectiveMode == .replace ? "Replace ^[\(taking.count) part](inflect: true)…" : "Merge ^[\(taking.count) part](inflect: true)…"
    }

    private var alertTitle: LocalizedStringKey {
        effectiveMode == .replace ? "Replace ^[\(taking.count) part](inflect: true) of the book?" : "Merge ^[\(taking.count) part](inflect: true) into the book?"
    }

    /// "Transactions 459 → 644", a line a part: what each holds after.
    private func preview(_ file: AppData) -> String {
        guard !groups.isEmpty else { return String(localized: "Pick at least one part.") }
        return BookTransfer.preview(file, to: store.data, groups: groups, mode: effectiveMode).map { c in
            let line: String
            if let before = c.before, let after = c.after {
                if before == after {
                    line = c.changes ? String(localized: "\(c.group.title) \(before), some changed") : String(localized: "\(c.group.title) unchanged")
                } else {
                    line = "\(c.group.title) \(before) → \(after)"
                }
            } else {
                line = String(localized: "\(c.group.title) replaced")
            }
            // A part left off that changes anyway: links to belongings that go.
            return c.picked ? line : String(localized: "Also: \(line)")
        }.joined(separator: "\n")
    }
}
