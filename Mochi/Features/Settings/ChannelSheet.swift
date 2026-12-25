import SwiftUI

// MARK: - A place you sell

/// What a place takes, said on a round figure: a rate and a flat fee
/// together are hard to picture, and a slip of a digit shows at once.
struct ChannelFeeLine: View {
    let channel: SalesChannel
    @Environment(Store.self) private var store

    var body: some View {
        if !Finance.isValidChannelRate(channel.rate, isPoints: channel.isPoints) {
            HelpText("A fee has to leave something of the price: under 100%.", tone: .warning)
        } else if channel.isPoints {
            HelpText("Pays the price and \(channel.rate.formatted())% more, in points. No account moves.")
        } else {
            HelpText("Keeps \(store.format(Finance.channelFee(10_000, channel))) of a \(store.format(10_000)) sale.")
        }
    }
}

struct ChannelEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let channel: SalesChannel

    @State private var name = ""
    @State private var rate = ""
    @State private var fixedFee = 0
    @State private var link = ""
    @State private var isPoints = false
    @State private var confirmingDelete = false
    @State private var baseline = FormBaseline()
    private var draft: [AnyHashable] { [name, rate, fixedFee, link, isPoints] }

    private var rateIsValid: Bool { Finance.isValidChannelRate(Finance.parseRate(rate) ?? 0, isPoints: isPoints) }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var nameTaken: Bool { store.isChannelNameTaken(name, except: channel.id) }

    private var trimmedLink: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkIsValid: Bool { trimmedLink.isEmpty || Finance.isSoldSearchLink(trimmedLink) }
    private var edited: SalesChannel {
        var copy = channel
        copy.name = trimmedName
        copy.rate = Finance.parseRate(rate) ?? 0
        copy.isPoints = isPoints
        copy.fixedFee = isPoints || fixedFee == 0 ? nil : fixedFee
        copy.searchURL = trimmedLink.isEmpty ? nil : trimmedLink
        return copy
    }

    private var itemsUsing: Int {
        store.data.items.filter { $0.plannedChannel == channel.name && !$0.isSold }.count
    }

    var body: some View {
        SheetScaffold(title: "Edit place", isDirty: baseline.isDirty(draft)) {
            FormField("Name", text: $name)
            HStack(spacing: 8) {
                FormField(isPoints ? "Bonus %" : "Fee %", text: $rate, decimal: true)
                if !isPoints { MoneyField("Fixed fee", value: $fixedFee) }
            }
            // Both choices in sight: a chip that relabels itself hides the
            // other one. Once something sold here there is no choice: a sale
            // is read by how its place pays, so past profit would change.
            let sales = store.sales(through: channel)
            if sales == 0 {
                ChipPicker(options: ["cash", "points"], selection: isPoints ? "points" : "cash",
                           display: { $0 == "points" ? Text("Pays in points") : Text("Pays in money") }) { isPoints = $0 == "points" }
            } else {
                HelpText(isPoints ? "Pays in points. It stays that way, because \(sales) sales here are counted by it."
                                  : "Pays in money. It stays that way, because \(sales) sales here are counted by it.")
            }
            if nameTaken {
                HelpText("There is already a place called \(trimmedName).", tone: .warning)
            }
            ChannelFeeLine(channel: edited)
            // Buy advice asks what a thing sells for in money, so it never
            // looks at a place that pays in points.
            if !isPoints {
                FormField("Link to sold prices", text: $link, capitalises: false)
                if linkIsValid {
                    HelpText("Buy advice opens it in Safari. Search this place for anything sold, copy the link, and put {item} where the name was.")
                } else {
                    HelpText("It needs to be a web link with {item} where the name goes.", tone: .warning)
                }
            }

            PrimaryButton(title: "Save") {
                guard !trimmedName.isEmpty, !nameTaken, rateIsValid, linkIsValid else { return }
                guard store.updateChannel(edited, oldName: channel.name) else { return }
                dismiss()
            }
            .disabled(trimmedName.isEmpty || nameTaken || !rateIsValid || !linkIsValid)
            let paidInPoints = store.pointsSales(through: channel)
            if paidInPoints > 0 {
                // Its sales find their points rate here; gone, they would read as cash profit.
                HelpText("Sales here paid in points: \(paidInPoints). This place stays, because without it their points would count as money.")
                    .padding(.top, 4)
            } else {
                DeleteButton(title: "Delete place") { confirmingDelete = true }
                    .padding(.top, 4)
            }
        }
        .onAppear {
            name = channel.name; rate = channel.rate.formatted(.number.grouping(.never))
            fixedFee = channel.fixedFee ?? 0; link = channel.searchURL ?? ""
            isPoints = channel.isPoints
            baseline.mark(draft)
        }
        .shortSheet()
        .alert("Delete \(channel.name)?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { store.deleteChannel(channel); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(itemsUsing > 0
                 ? "In stock and planned for here: \(itemsUsing). Until you pick another place, what they would bring has no fee or postage taken off."
                 : "This cannot be undone.")
        }
    }
}
