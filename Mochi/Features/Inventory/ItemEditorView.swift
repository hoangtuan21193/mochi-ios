import PhotosUI
import SwiftUI

/// Buy: record something bought to sell on, or edit a thing already in the
/// book. What every purchase has comes first and fits a phone; the rest waits
/// under More details. Picking a category loads that category's attribute
/// checklist, keeping any values already filled in for matching names.
struct ItemEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let item: Item?
    /// A new item's fields filled in already (from Buy advice). Saved as a
    /// new item, never over an existing one.
    var draft: Item? = nil
    @State private var screenshotNote: OrderFill.Note?
    @State private var detailsOpen = false
    @State private var keep = false
    @State private var name = ""
    @State private var category = ""
    @State private var buy = 0
    @State private var quantity = 1
    @State private var costs = 0
    @State private var estimate = 0
    @State private var points = 0
    @State private var cardName = ""
    /// Paid with was chosen, so the shop no longer proposes one.
    @State private var payerPicked = false
    @State private var addingCard = false
    @State private var newCard = NewCardDraft()
    @State private var channel = ""
    @State private var boughtFrom = ""
    @State private var boughtOn = Date.now
    @State private var place = ""
    @State private var link = ""
    @State private var accessories = ""
    @State private var condition = ""
    @State private var hasCover = false
    @State private var coverUntil = Date.now
    @State private var coverNote = ""
    /// The photo is on disk from the moment it is picked; one that no saved
    /// item points at is dropped with the other unused receipts.
    @State private var receiptFile: String?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var keepingPhoto = false
    @State private var thumbnail: UIImage?
    @State private var attributes: [AttributeRow] = []
    // Paid on shopping credit instead of a card. The plan is created with the
    // item; afterwards it is edited in Money like any other plan.
    @State private var onPlan = false
    @State private var planLender = ""
    @State private var planMonths: Int?
    @State private var planFirst = 0
    @State private var planMonthly = 0
    @State private var planStartYear = Calendar.book.component(.year, from: .now)
    @State private var planStartMonth = Calendar.book.component(.month, from: .now)
    @State private var planDay: Int?
    @State private var baseline = FormBaseline()
    private var typed: [AnyHashable] {
        let main: [AnyHashable] = [name, buy, boughtOn, boughtFrom, cardName, newCard]
        let details: [AnyHashable] = [keep, quantity, costs, points, category, estimate, channel, place, receiptFile, link,
                                      condition, accessories, attributes.map { [$0.name, $0.value] },
                                      hasCover, coverUntil, coverNote]
        let plan: [AnyHashable] = [onPlan, planLender, planMonths, planFirst, planMonthly, planStartYear, planStartMonth, planDay]
        return main + details + plan
    }

    struct AttributeRow: Identifiable {
        let id = UUID()
        var name: String
        var value: String
        var kind: AttributeKind
        var options: [String] = []
        var unit: String = ""
    }

    /// An existing item already on a plan keeps it; the plan lives in Money.
    private var existingPlan: Installment? { item.flatMap { store.installment(for: $0) } }
    /// The plan as the lender's confirmation prints it, so this form and the
    /// Money one build a plan the same way.
    private var planSchedule: InstallmentSchedule {
        InstallmentSchedule(months: planMonths ?? 0, firstAmount: planFirst,
                            monthly: planMonthly, startYear: planStartYear, startMonth: planStartMonth,
                            payDay: planDay ?? 0)
    }

    var body: some View {
        SheetScaffold(title: item == nil ? "Buy" : "Edit item", maxWidth: 1100,
                      isDirty: baseline.isDirty(typed)) {
            // A wide sheet: the purchase on the left with its button, the
            // details open beside it (decision #41). A phone keeps them
            // folded away between the two.
            AdaptiveColumns(spacing: Organic.Space.l) {
                if item == nil { ReadScreenshotButton(selling: false, note: $screenshotNote, fill: take) }
                purchase
                finish.onlyWhen(twoColumns: true)
            } trailing: {
                detailsHeader.onlyWhen(twoColumns: false)
                if detailsOpen { details } else { details.onlyWhen(twoColumns: true) }
                finish.onlyWhen(twoColumns: false)
            }
        }
        .measuresPaneWidth()
        .onAppear { seed(); baseline.mark(typed) }
        // The shop says which card it usually is, until one is chosen.
        .onChange(of: boughtFrom) { _, shop in
            if item == nil, !payerPicked, !onPlan { cardName = store.usualPurchaseAccount(shop: shop, owner: "me") }
        }
        .onChange(of: pickedPhoto) { _, picked in keepPhoto(picked) }
        .task(id: receiptFile) {
            thumbnail = nil
            if let receiptFile { thumbnail = await store.receiptImage(receiptFile, maxPixels: 300) }
        }
    }

    // MARK: - The purchase

    /// What every purchase has.
    @ViewBuilder private var purchase: some View {
        FormField("What it is", text: $name, capitalises: false)
        // Side by side until the text is too large for half a phone.
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Organic.Space.m))
                                               : AnyLayout(HStackLayout(alignment: .top, spacing: Organic.Space.m))
        row {
            VStack(alignment: .leading, spacing: Organic.Space.xs) {
                FieldLabel("Price")
                MoneyField("0", value: $buy)
            }
            VStack(alignment: .leading, spacing: Organic.Space.xs) {
                FieldLabel("Bought on")
                FormField {
                    DatePicker("Bought on", selection: $boughtOn, displayedComponents: .date).labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .floatingLabelHidden()
        FormField("Bought from (shop or seller)", text: $boughtFrom)
        if let existingPlan {
            VStack(alignment: .leading, spacing: 5) {
                FieldLabel("Paid with")
                // Stated, not a chip: there is nothing to pick while
                // the item has a plan (rule 8).
                Text("Instalments").font(Organic.body).foregroundStyle(Organic.n900)
                Text("On a \(existingPlan.months)-month plan · \(store.format(existingPlan.remaining())) still owed. Edit the plan in Money.")
                    .font(Organic.meta).foregroundStyle(Organic.n600)
            }
        } else {
            payerField
            if onPlan { planFields }
        }
    }

    /// What saving will do, then the one button.
    @ViewBuilder private var finish: some View {
        HelpText(verbatim: outcome)
        PrimaryButton(title: item != nil ? "Save changes" : keep ? "Add to Mine" : "Add to stock") { save() }
            .disabled(!canSave)
    }

    // MARK: - More details

    private var detailsHeader: some View {
        Button {
            KeyboardDismiss.now()
            withAnimation(.easeOut(duration: 0.2)) { detailsOpen.toggle() }
        } label: {
            Card {
                HStack {
                    Text("More details").font(Organic.title)
                    Spacer()
                    Image(systemName: detailsOpen ? "chevron.up" : "chevron.down")
                        .font(Organic.glyph).foregroundStyle(Organic.n500)
                }
                Text(verbatim: detailsSummary).font(Organic.caption).foregroundStyle(Organic.n600)
                    .multilineTextAlignment(.leading).padding(.top, 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(detailsOpen ? Text("Open") : Text("Closed"))
    }

    /// What is filled in under it, so nothing a screenshot or Buy advice
    /// brought is out of sight; what could be, while nothing is.
    private var detailsSummary: String {
        var parts: [String] = []
        if quantity > 1 { parts.append(String(localized: "\(quantity) bought together")) }
        if costs > 0 { parts.append(String(localized: "\(store.format(costs)) other costs")) }
        if points > 0 { parts.append("\(points.formatted()) pt") }
        parts.append(category)
        if estimate > 0, !keep { parts.append(String(localized: "sell for \(store.format(estimate))")) }
        parts.append(place)
        if receiptFile != nil { parts.append(String(localized: "photo")) }
        if keep { parts.append(String(localized: "for myself")) }
        parts.removeAll(where: \.isEmpty)
        return parts.isEmpty ? String(localized: "How many (1), postage, points, category, selling price, place, photo")
                             : parts.joined(separator: " · ")
    }

    @ViewBuilder private var details: some View {
        FormField {
            Stepper(value: $quantity, in: 1...max(999, quantity)) {
                HStack {
                    Text("How many").foregroundStyle(Organic.n600)
                    Spacer()
                    Text(verbatim: quantity.formatted()).font(Organic.rowValue)
                }
            }
        }
        if quantity > 1 { HelpText("The price is for all \(quantity). Sell them together or a few at a time.") }
        HStack(alignment: .top, spacing: Organic.Space.m) {
            MoneyField("Other costs", value: $costs, label: "Postage, other costs")
            // Points a purchase pays back are not cash and never touch a
            // wallet, but on a campaign they can be a tenth of the price —
            // enough to turn a losing trade into a good one.
            MoneyField("Points earned", value: $points, unit: .suffix("pt"))
        }
        if points > 0 {
            HelpText("Kept with this item only; add them to your points in Money yourself.")
        }
        ChipPicker(label: "Category", options: categoryOptions, selection: category) { applyCategory($0) }
        if isLooseCategory {
            Button {
                store.addCategory(Category(name: category, attributes: []))
            } label: {
                LinkLabel("Add \"\(category)\" as a category", chevron: false)
            }
            .buttonStyle(.plain)
        }
        if keep {
            MoneyField("Worth now", value: $estimate)
        } else {
            MoneyField("Expected selling price", value: $estimate)
            // Said rather than left to be found out: stock is counted at it.
            if estimate == 0 { HelpText("Left blank, it is taken to sell for what you paid.") }
            ChoiceOrText(label: "Sell on", options: store.data.channels.map(\.name),
                         selection: channel) { channel = $0 }
        }
        FormField("Where you keep it (shelf A2)", text: $place)
        photoField
        FormField("Link to the listing", text: $link, capitalises: false).keyboardType(.URL)
        FormField("Condition notes", text: $condition)
        FormField("Accessories, box, extras", text: $accessories)
        attributeBlock
        Card(padding: .list) {
            ToggleRow(title: Text("Under warranty"), isOn: $hasCover)
            if hasCover {
                DateRow("Until", selection: $coverUntil)
                FormField("Cover (AppleCare+, maker, shop 5-year)", text: $coverNote)
                    .padding(.bottom, Organic.Space.row)
            }
            // A sold thing is on neither list.
            if item?.isSold != true {
                Hairline()
                ToggleRow(title: Text("Keep it for myself"),
                          detail: Text("Goes under Mine. Never in stock or in your profit."), isOn: $keep)
            }
        }
    }

    @ViewBuilder private var photoField: some View {
        if receiptFile != nil {
            HStack(spacing: Organic.Space.l) {
                Group {
                    if let thumbnail { Image(uiImage: thumbnail).resizable().scaledToFill() } else { ProgressView() }
                }
                .frame(width: 64, height: 64)
                .background(Organic.surface)
                .clipShape(RoundedRectangle(cornerRadius: Organic.rSmall, style: .continuous))
                .accessibilityHidden(true)
                Text("Photo kept on your device").font(Organic.caption).foregroundStyle(Organic.n600)
                Spacer()
                RemoveButton(label: String(localized: "Remove the photo")) { receiptFile = nil }
            }
        }
        PhotosPicker(selection: $pickedPhoto, matching: .images) {
            LinkLabel(receiptFile == nil ? "Add a photo or the receipt" : "Choose another photo", chevron: false)
                .frame(minHeight: Organic.minTap).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(keepingPhoto)
    }

    private func keepPhoto(_ picked: PhotosPickerItem?) {
        guard let picked else { return }
        pickedPhoto = nil
        keepingPhoto = true
        Task {
            if let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data),
               let file = await store.saveReceipt(image, joining: nil, earlierAbove: true) { receiptFile = file }
            keepingPhoto = false
        }
    }

    /// A plan whose lines are not all filled in would be dropped on save, and
    /// with it the only record of what pays for the item.
    private var canSave: Bool {
        !trimmedName.isEmpty && !keepingPhoto
            && !(onPlan && existingPlan == nil && planSchedule.plan(name: trimmedName) == nil)
            && !newPlanNameTaken
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    /// A new plan takes the item's name, and a plan's debits are booked into
    /// that name, so it cannot be another account's.
    private var newPlanNameTaken: Bool {
        onPlan && existingPlan == nil && store.isAccountNameTaken(name)
    }

    /// Said before the button: where it goes, and what leaves which account.
    private var outcome: String {
        if trimmedName.isEmpty { return String(localized: "Say what it is to save it.") }
        if onPlan && existingPlan == nil {
            guard planSchedule.plan(name: trimmedName) != nil else {
                return String(localized: "Fill in the plan’s lines to save it.")
            }
            if let problem = store.accountNameProblem(name) { return problem }
        }
        let money = store.purchaseOutcome(of: edited, was: item, onPlan: onPlan || existingPlan != nil)
        guard item == nil else { return money }
        let list = keep ? String(localized: "Goes under Mine.") : String(localized: "Goes into stock, not listed yet.")
        return list + " " + money
    }

    /// The lines the lender's confirmation prints: payments, first payment, the
    /// amount every month after it, the month it starts and the debit day. The
    /// total borrowed is their sum — it is not always the purchase price, since
    /// a deposit can be paid at the till.
    private var planFields: some View {
        InnerBlock(fill: Organic.n100) {
            HStack(spacing: 8) {
                FormField("Lender (Orico, Jaccs…)", text: $planLender)
                NumberField("Payments", value: $planMonths, count: 3).frame(width: 120)
            }
            HStack(spacing: 8) {
                MoneyField("First payment", value: $planFirst)
                MoneyField("Then each month", value: $planMonthly)
            }
            HStack(spacing: 8) {
                FormField { MonthPicker(label: "Starts", year: $planStartYear, month: $planStartMonth) }
                NumberField("Payment day", value: $planDay).frame(width: 120)
            }
            Text(verbatim: planLine).font(Organic.meta).foregroundStyle(Organic.n600)
        }
    }

    /// What the typed schedule comes to, before the item is saved.
    private var planLine: String {
        guard let plan = planSchedule.plan(name: trimmedName) else { return planSchedule.missingHint ?? "" }
        return String(localized: "0% over \(plan.months) months: \(store.format(plan.principal)) in all, last payment \(plan.endDate.formatted(.dateTime.month(.abbreviated).year())). No card debt is added.")
    }

    /// Every wallet and card in the book, each under whose it is, so a card
    /// is never hidden behind an owner picked somewhere else. A card not in
    /// the book yet is added here, without leaving a half-filled form.
    @ViewBuilder private var payerField: some View {
        MenuField(label: String(localized: "Paid with"), value: payerValue) {
            AccountMenuItems(selection: cardName, pick: pay)
            // An account the book no longer has (deleted, or typed on an
            // imported sheet) stays visible, or editing would look like it
            // lost what paid.
            if !cardName.isEmpty, !store.accountNames.contains(cardName) {
                Section {
                    Button { pay(with: cardName) } label: { Label { Text(verbatim: cardName) } icon: { Image(systemName: "checkmark") } }
                }
            }
            Section {
                Button { KeyboardDismiss.now(); onPlan = true; cardName = ""; addingCard = false } label: {
                    Label("Instalments", systemImage: onPlan ? "checkmark" : "calendar")
                }
                // The keyboard goes first, or the form opens behind it.
                Button { KeyboardDismiss.now(); addingCard = true } label: { Label("New credit card…", systemImage: "plus") }
            }
        }
        if addingCard {
            NewCardForm(draft: $newCard, onAdd: { name in
                pay(with: name); newCard = NewCardDraft()
            }, onCancel: { addingCard = false; newCard = NewCardDraft() })
        }
    }

    private func pay(with name: String) {
        cardName = name; onPlan = false; addingCard = false
        payerPicked = true
    }

    private var payerValue: Text {
        if onPlan { return Text("Instalments") }
        return cardName.isEmpty ? Text("Choose a card or account") : Text(verbatim: store.accountWithOwner(cardName))
    }

    private var attributeBlock: some View {
        InnerBlock(fill: Organic.n100) {
            HStack {
                Text("Details").font(Organic.rowValue)
                Spacer()
                MiniButton(title: "+ Add detail") {
                    attributes.append(AttributeRow(name: "", value: "", kind: .text))
                }
            }
            if attributes.isEmpty {
                Text(category.isEmpty ? "Pick a category to see what it asks."
                                      : "This category asks no questions.")
                    .font(Organic.meta).foregroundStyle(Organic.n600)
            }
            ForEach($attributes) { $row in
                switch row.kind {
                case .text:
                    // Model and mount names: proper nouns, so no autocorrect.
                    HStack(spacing: 6) {
                        FormField("Name", text: $row.name).frame(width: 120)
                        FormField("Value", text: $row.value)
                        RemoveButton(label: String(localized: "Remove \(row.name)")) { attributes.removeAll { $0.id == row.id } }
                    }
                case .number:
                    HStack(spacing: 8) {
                        Text(row.name).font(Organic.valueStrong)
                            .frame(width: 100, alignment: .leading)
                        FormField("0", text: $row.value, numeric: true)
                            .frame(maxWidth: 130)
                        if !row.unit.isEmpty {
                            Text(row.unit).font(Organic.caption).foregroundStyle(Organic.n600)
                        }
                        Spacer()
                        RemoveButton(label: String(localized: "Remove \(row.name)")) { attributes.removeAll { $0.id == row.id } }
                    }
                case .bool, .options:
                    HStack(spacing: 8) {
                        Text(row.name).font(Organic.valueStrong).frame(width: 100, alignment: .leading)
                        // "Yes" / "No" are stored as written, so only their
                        // label is translated; a category's options are the user's.
                        ChipPicker(options: row.kind == .bool ? ["Yes", "No"] : row.options, selection: row.value,
                                   display: { v in row.kind == .bool ? (v == "Yes" ? Text("Yes") : Text("No")) : Text(verbatim: v) }) {
                            row.value = $0
                        }
                        Spacer()
                        RemoveButton(label: String(localized: "Remove \(row.name)")) { attributes.removeAll { $0.id == row.id } }
                    }
                }
            }
        }
    }

    /// Categories this book defines, plus whatever this item already says —
    /// an imported label has to stay visible, or editing looks like it lost it.
    private var categoryOptions: [String] {
        var options = store.data.categories.map(\.name)
        if !category.isEmpty, !options.contains(category) { options.append(category) }
        // A book can have its own "Other"; two chips of one id would be one.
        return options.contains("Other") ? options : options + ["Other"]
    }

    private var isLooseCategory: Bool {
        !category.isEmpty && category != "Other"
            && !store.data.categories.contains { $0.name == category }
    }

    // MARK: - Behaviour

    /// What a read order page says goes over what is there: the user has just
    /// asked for it. A field the page did not say keeps what it had.
    private func take(_ order: OrderFill) {
        if let v = order.name { name = v }
        if let v = order.price { buy = v }
        if let v = order.postage { costs = v }
        if let v = order.date { boughtOn = v }
        if let v = order.channel { boughtFrom = v }
    }

    private func seed() {
        guard let item = item ?? draft else {
            cardName = store.usualPurchaseAccount(shop: "", owner: "me")
            channel = store.data.channels.first?.name ?? ""
            return
        }
        // Editing is as often about these as about the price.
        detailsOpen = self.item != nil
        keep = item.keep
        name = item.name; category = item.categoryName
        quantity = item.units; costs = item.purchaseCosts ?? 0
        buy = item.buyPrice; estimate = item.estimatedPrice; points = item.pointsEarned
        boughtFrom = item.boughtFrom; boughtOn = item.boughtOn
        cardName = item.cardName.isEmpty && self.item == nil
            ? store.usualPurchaseAccount(shop: item.boughtFrom, owner: "me") : item.cardName
        channel = item.plannedChannel
        // With one channel there is nothing to pick, and the form states it as
        // the plan; set it before the baseline, so opening is not an edit.
        if channel.isEmpty, store.data.channels.count == 1 { channel = store.data.channels[0].name }
        place = item.place ?? ""; link = item.link ?? ""; receiptFile = item.receiptFile
        hasCover = item.warrantyUntil != nil; coverUntil = item.warrantyUntil ?? .now; coverNote = item.warrantyNote
        accessories = item.accessories; condition = item.condition
        // Rows are stored as name/value pairs, so the kind comes back from the
        // category — otherwise a number would reopen as a free-text field.
        let specs = store.data.categories.first { $0.name == item.categoryName }?.attributes ?? []
        attributes = item.attributes.map { pair in
            let name = pair.first ?? ""
            let spec = specs.first { $0.name == name }
            return AttributeRow(name: name, value: pair.count > 1 ? pair[1] : "",
                                kind: spec?.kind ?? .text, options: spec?.options ?? [],
                                unit: spec?.unit ?? "")
        }
    }

    /// Loading a category preserves values the user already typed for
    /// same-named attributes, and keeps any free-text rows they added.
    private func applyCategory(_ name: String) {
        category = name
        let previous = Dictionary(attributes.map { ($0.name, $0.value) }, uniquingKeysWith: { a, _ in a })
        let manual = attributes.filter { $0.kind == .text }
        guard let cat = store.data.categories.first(where: { $0.name == name }) else {
            attributes = manual; return
        }
        let seeded = cat.attributes.map { spec -> AttributeRow in
            let carried = previous[spec.name] ?? ""
            let fallback = spec.kind == .bool ? "No" : (spec.kind == .options ? (spec.options.first ?? "") : "")
            return AttributeRow(name: spec.name, value: carried.isEmpty ? fallback : carried,
                                kind: spec.kind, options: spec.options, unit: spec.unit)
        }
        let seededNames = Set(seeded.map(\.name))
        attributes = seeded + manual.filter { !seededNames.contains($0.name) }
    }

    /// The item as the form has it: what is saved, and what the line before
    /// the button speaks of.
    private var edited: Item {
        var i = item ?? draft ?? Item(name: "", boughtOn: boughtOn, buyPrice: 0, cardName: "", estimatedPrice: 0, plannedChannel: "")
        i.name = trimmedName; i.categoryName = category; i.keep = keep
        i.buyPrice = buy; i.quantity = quantity > 1 ? quantity : nil; i.purchaseCosts = costs > 0 ? costs : nil
        // A blank estimate means "about what I paid", not zero.
        i.estimatedPrice = estimate > 0 ? estimate : buy
        i.pointsEarned = points
        // On a plan the plan is the debt, so no account paid at the till.
        i.cardName = onPlan ? "" : cardName
        i.boughtFrom = boughtFrom; i.boughtOn = boughtOn
        i.place = place.isEmpty ? nil : place; i.link = link.isEmpty ? nil : link; i.receiptFile = receiptFile
        i.warrantyUntil = hasCover ? coverUntil : nil; i.warrantyNote = coverNote
        i.accessories = accessories; i.condition = condition
        i.attributes = attributes.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { [$0.name, $0.kind == .number ? $0.value.filter(\.isNumber) : $0.value] }
        i.plannedChannel = channel
        if item == nil {
            i.boughtToResell = !keep
            // A thing kept to use has no sell plan.
            if keep { i.plannedChannel = "" }
        }
        return i
    }

    private func save() {
        let saved = edited
        let plan = onPlan && existingPlan == nil
            ? planSchedule.plan(name: trimmedName, lender: planLender, itemID: saved.id) : nil
        if item == nil {
            store.addItem(saved)
            if let plan { store.addInstallment(plan) }
        } else {
            if let plan { store.addInstallment(plan) }
            store.update(saved)
        }
        dismiss()
    }
}
