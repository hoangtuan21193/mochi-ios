import SwiftUI

/// Share › Mochi: a thing bought on Mercari (or any shop page) into the book
/// in three taps. Canvas: ShareItem, ShareItemReading, ShareItemFailed.
struct ShareSheetView: View {
    @Bindable var model: ShareModel
    let close: () -> Void

    var body: some View {
        SheetScaffold(title: "Add to Mochi", leading: ("Close", close)) {
            switch model.phase {
            case .noBook:
                Banner(text: "Open Mochi once first", symbol: "exclamationmark.triangle", tone: .warn,
                       detail: "There is no book on your device yet for this to go into.")
            case .unread(let foreign):
                if let foreign {
                    Banner(text: "This page is in \(foreign)", symbol: "exclamationmark.triangle", tone: .warn,
                           detail: "Type what you paid in yours.")
                } else {
                    Banner(text: "Couldn’t read the page", symbol: "exclamationmark.triangle", tone: .warn,
                           detail: "No connection, or the page has no price on it. Type what you paid.")
                }
            default:
                EmptyView()
            }
            if let known = model.known {
                Banner(text: "Already in your book: \(known.name), bought \(known.date.formatted(date: .abbreviated, time: .omitted))",
                       symbol: "info.circle", tone: .info)
            }
            if model.snapshot != nil { form }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: Organic.Space.row) {
            Card {
                // Each field has its FieldLabel above it already.
                VStack(alignment: .leading, spacing: Organic.Space.l) {
                    HStack(alignment: .bottom, spacing: Organic.Space.l) {
                        thumbnail
                        VStack(alignment: .leading, spacing: Organic.Space.xs) {
                            FieldLabel("Name")
                            FormField("What it is", text: $model.name)
                        }
                    }
                    ChipPicker(label: "What is it for?", options: SharedEntry.Purpose.allCases.map(\.rawValue),
                               selection: model.purpose.rawValue, display: Self.purposeName) {
                        model.purpose = SharedEntry.Purpose(rawValue: $0) ?? .sell
                    }
                    HStack(alignment: .bottom, spacing: Organic.Space.m) {
                        VStack(alignment: .leading, spacing: Organic.Space.xs) {
                            FieldLabel("Paid")
                            MoneyField("0", value: $model.price)
                        }
                        VStack(alignment: .leading, spacing: Organic.Space.xs) {
                            FieldLabel("Bought at")
                            FormField("Shop", text: $model.shop)
                        }
                    }
                    priceNote
                    if model.accounts.count > 1 {
                        MenuField(label: String(localized: "Paid with"),
                                  value: model.account.isEmpty ? Text("Choose a card or account") : Text(verbatim: model.accountWithOwner)) {
                            accountItems
                        }
                        if model.accountIsRemembered {
                            HelpText("What you paid \(model.shop) with last time.")
                        }
                    } else if let only = model.accounts.first {
                        HelpText("Paid with \(only), the only account in your book.")
                    }
                }
                .floatingLabelHidden()
            }
            Text(model.preview).font(Organic.meta).foregroundStyle(Organic.n600)
                .padding(.horizontal, Organic.Space.xs)
            PrimaryButton(title: model.known == nil ? "Save" : "Add again") { if model.save() { close() } }
                .disabled(!model.canSave)
            if model.saveFailed {
                HelpText("Couldn’t save. Open Mochi once, then share the page again.", tone: .warning)
            }
            HelpText(footnote).padding(.horizontal, Organic.Space.xs)
        }
    }

    /// Every account under whose it is, as in Buy.
    private var accountItems: some View {
        ForEach(Array(model.people.enumerated()), id: \.offset) { _, person in
            Section {
                ForEach(person.accounts, id: \.self) { name in
                    Button { model.account = name } label: {
                        if name == model.account {
                            Label { Text(verbatim: name) } icon: { Image(systemName: "checkmark") }
                        } else {
                            Text(verbatim: name)
                        }
                    }
                }
            } header: {
                if model.people.count > 1 {
                    if let name = person.name { Text(verbatim: name) } else { Text("No owner") }
                }
            }
        }
    }

    @ViewBuilder private var priceNote: some View {
        switch model.phase {
        case .reading:
            HStack(spacing: Organic.Space.s) {
                ProgressView().controlSize(.mini)
                HelpText("Reading the page for its name and price…")
            }
        case .ready:
            if let listed = model.listed {
                HelpText("Listed at \(model.currency.format(listed)). Change it if a coupon or points paid part of it.")
            }
        default:
            EmptyView()
        }
    }

    private var footnote: LocalizedStringKey {
        switch model.phase {
        case .off: "Reading links is off in Mochi › Settings › Your data, so nothing was opened."
        case .reading: "The page is read once on your device, for its name and price. Nothing from your book is sent."
        case .ready: "The page was read once on your device, for its name and price. Nothing from your book was sent."
        default: "Nothing from your book was sent."
        }
    }

    private var thumbnail: some View {
        AsyncImage(url: model.image) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: "photo").font(Organic.title).foregroundStyle(Organic.n600)
        }
        .frame(width: 64, height: 64)
        .background(Organic.surface)
        .clipShape(RoundedRectangle(cornerRadius: Organic.rSmall, style: .continuous))
        .accessibilityHidden(true)
    }

    private static func purposeName(_ raw: String) -> Text {
        switch SharedEntry.Purpose(rawValue: raw) {
        case .sell: Text("To sell")
        case .use: Text("For myself")
        case .spend: Text("An expense")
        case nil: Text(verbatim: raw)
        }
    }
}
