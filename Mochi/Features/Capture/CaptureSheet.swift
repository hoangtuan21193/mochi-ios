import SwiftUI

/// The + button. Scan opens the receipt camera, which reads while the
/// receipt is held up; the photo is read once more on the phone and lands in
/// a review with every field filled. Type opens the form; a place card on
/// Home opens the quick add for where the user is.
struct CaptureSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let start: Router.Capture
    /// What the screens after the camera go back to. `preferredColorScheme(nil)`
    /// does not undo an earlier `.dark` inside a full-screen cover, so the
    /// phone's own setting is handed in.
    let systemScheme: ColorScheme?

    @State private var stage: Stage

    /// The stage is set before the first frame, not in `onAppear`: one frame
    /// of `.scan` applies `.dark`, and a sheet opened for typing stayed dark
    /// on a light phone because nothing undid it.
    init(start: Router.Capture, systemScheme: ColorScheme? = nil) {
        self.start = start
        self.systemScheme = systemScheme
        _stage = State(initialValue: Self.stage(for: start))
    }

    private static func stage(for start: Router.Capture) -> Stage {
        switch start {
        case .scan: .scan
        case .type: .type
        case .here(let p): .quick(p)
        }
    }
    @State private var nearby = NearbyPlace()
    /// Owned here, not by the camera screen: a photo still on its way when
    /// the screen goes has to land somewhere.
    @State private var camera = ScanCamera()
    @State private var reading = false
    /// The shutter's photo is on its way to disk. Nothing is read from it:
    /// saving only waits so the spend is not kept without its receipt.
    @State private var photoPending = false
    /// Which shot a reading belongs to. A retake starts a new one, and a
    /// reading of the old shot that arrives late is thrown away.
    @State private var shot = UUID()
    /// The part of a long receipt already read, while the rest is scanned:
    /// the next shot is joined to it rather than starting over.
    @State private var earlier: Store.CaptureGuess?

    enum Stage { case scan, review(Store.CaptureGuess), type, quick(Finance.Place) }

    var body: some View {
        Group {
            switch stage {
            case .scan:
                ScanView(camera: camera, continuing: earlier != nil, shutter: shoot,
                         picked: { review(photo: $0, live: ReceiptDraft()) },
                         typeInstead: { earlier = nil; stage = .type },
                         close: { if let e = earlier { earlier = nil; stage = .review(e) } else { dismiss() } })
            case .review(let g):
                // A new shot id on the way out, so a photo still being read
                // is thrown away with its file instead of landing later.
                CaptureReview(guess: g, reading: reading, photoPending: photoPending, done: { dismiss() }, again: { shot = UUID(); photoPending = false; reading = false; earlier = nil; stage = .scan },
                              cancel: { shot = UUID(); photoPending = false; reading = false; dismiss() },
                              scanRest: { earlier = g; stage = .scan })
            case .type: TransactionEditor(prefill: prefillHere())
            case .quick(let p): QuickAddView(place: p, latitude: nearby.location?.coordinate.latitude,
                                             longitude: nearby.location?.coordinate.longitude)
            }
        }
        // The camera is dark (status bar, Photos picker); what follows it
        // goes back to the phone's own setting.
        .preferredColorScheme(isScanning ? .dark : systemScheme)
        .onAppear {
            nearby.look(in: store)
            ReceiptReader.languages = store.receiptLanguages
        }
        .onDisappear { camera.stop() }
    }

    private var isScanning: Bool { if case .scan = stage { return true } else { return false } }

    /// The shutter leaves the camera at once, for a review filled from what
    /// was read while aiming — and that reading is the answer. The photo is
    /// kept as the receipt, never read again: a second pass cost a second
    /// wait and could come back with a different total from the one the
    /// tray had just shown, which read as the app changing its mind.
    private func shoot() {
        let live = camera.draft
        let before = earlier
        let this = UUID()
        shot = this
        earlier = nil
        photoPending = true
        // A picked photo still being read belongs to the shot just replaced;
        // its reading returns early and would leave the flag up for good.
        reading = false
        let draft = before.map { $0.draft.joined(with: live) } ?? live
        stage = .review(before.map { guess(draft, file: $0.transaction.receiptFile) } ?? guess(draft, file: nil))
        camera.takePhoto { image in
            guard shot == this else { return }
            guard let image else { photoPending = false; return }
            let old = before?.transaction.receiptFile
            Task {
                let file = await store.saveReceipt(image, joining: old, earlierAbove: before?.draft.goesAbove(live) ?? true)
                // Retaken or left while the photo was being kept: it goes.
                guard shot == this else { if let file { store.deleteReceipt(file) }; return }
                if let old, file != nil { store.deleteReceipt(old) }
                // Only the file is new; fields the user already changed stay theirs.
                if case .review = stage { stage = .review(guess(draft, file: file)) }
                photoPending = false
            }
        }
    }

    /// A photo from the library: straight to the review, filled as it is read.
    /// Here the photo is the only reading there is, so it is read in full.
    private func review(photo image: UIImage, live: ReceiptDraft) {
        let before = earlier
        let this = UUID()
        shot = this
        earlier = nil
        // A shutter photo still being kept belongs to a shot just replaced;
        // its save returns early and would leave the flag up.
        photoPending = false
        reading = true
        stage = .review(before.map { guess($0.draft, file: $0.transaction.receiptFile) } ?? guess(live, file: nil))
        refine(image, live: live, joining: before, shot: this)
    }

    /// A picked photo is read in full. The review takes the reading into the
    /// fields not touched yet. The on-device model, slower, comes last and
    /// may only add the lines and a category.
    /// `joining`: the part of the same receipt read before. The two
    /// readings are joined and the two photos stacked the way the paper
    /// runs, into one receipt photo.
    private func refine(_ image: UIImage, live: ReceiptDraft, joining before: Store.CaptureGuess? = nil, shot this: UUID) {
        Task {
            // Read carefully: the receipt straightened and read again, the
            // better reading kept with the picture it came from.
            let careful = await ReceiptReader.read(image)
            let lines = careful.lines
            let part = ReceiptParser.parse(lines).filled(from: live)
            guard shot == this else { return }
            var draft = before.map { $0.draft.joined(with: part) } ?? part
            let old = before?.transaction.receiptFile
            let file = await store.saveReceipt(careful.image, joining: old, earlierAbove: before?.draft.goesAbove(part) ?? true)
            guard shot == this else { if let file { store.deleteReceipt(file) }; return }
            if let old, file != nil { store.deleteReceipt(old) }
            stage = .review(guess(draft, file: file))
            reading = false

            guard ReceiptReader.modelAvailable,
                  let smart = await ReceiptReader.understand(lines, categories: store.spendingCategories.map(\.name)),
                  shot == this, case .review = stage else { return }
            if draft.lines.isEmpty { draft.lines = smart.items }
            var g = guess(draft, file: file)
            if g.transaction.category.isEmpty, let cat = smart.category {
                g.transaction.category = cat
                g.categoryReason = String(localized: "Suggested on your device")
            }
            stage = .review(g)
        }
    }

    private func guess(_ draft: ReceiptDraft, file: String?) -> Store.CaptureGuess {
        store.guess(from: draft, receiptFile: file,
                    latitude: nearby.location?.coordinate.latitude, longitude: nearby.location?.coordinate.longitude)
    }

    private func prefillHere() -> Transaction? {
        guard let loc = nearby.location else { return nil }
        var t = Transaction(date: .now, amount: 0, kind: .spend, account: store.data.wallets.first?.name ?? "")
        t.latitude = loc.coordinate.latitude
        t.longitude = loc.coordinate.longitude
        return t
    }
}

/// Check and save: the amount, every field filled with where it came from,
/// and the way to put a line, or the whole receipt, into stock instead of
/// spending — offered ready-made when one line is costly.
struct CaptureReview: View {
    @Environment(Store.self) private var store
    let guess: Store.CaptureGuess
    /// A picked photo is still being read: fields may fill in, and saving
    /// waits, so the transaction does not go without its receipt.
    let reading: Bool
    /// The shutter's photo is still being kept: saving waits, nothing changes.
    var photoPending = false
    let done: () -> Void
    /// Back to the camera: after a retake, or to scan the next receipt.
    let again: () -> Void
    /// Leave without saving: the photo is deleted, nothing is written.
    let cancel: () -> Void
    /// Back to the camera for the rest of a receipt too long for one photo.
    let scanRest: () -> Void
    @State private var t = Transaction(date: .now, amount: 0, kind: .spend, account: "")
    @State private var amount = 0
    @State private var keepPhoto = true
    @State private var asBelonging = false
    @State private var belongingName = ""
    @State private var worth = 0
    @State private var points = 0
    /// A thing bought is to sell on unless it is said to be kept.
    @State private var forMyself = false
    /// Picked by hand from "I bought this to sell" rather than offered: then
    /// `pickedLine` is the line chosen, nil for the whole receipt.
    @State private var picked = false
    @State private var pickedLine: ReceiptDraft.Line?
    /// The reading the fields were last filled from, to tell a field the
    /// user changed (kept) from one still as read (updated).
    @State private var applied: Store.CaptureGuess?
    @State private var placeSource: Finance.PlaceNameSource?
    @State private var lookingUpPlace = false
    /// Where the shop's name came from when Apple Maps gave it; nil while the
    /// receipt's (or the book's) own reading stands.
    @State private var shopFromMaps: String?
    /// The name Apple Maps wrote into the shop field, so it is not taken
    /// for one the user typed.
    @State private var mapsName: String?
    @State private var lookingUpShop = false
    /// A receipt in another currency: what it says, and the rate to the book's.
    @State private var foreignAmount = 0.0
    @State private var rateText = ""
    /// Looking the rate up, for a currency the book has none for yet.
    @State private var fetchingRate = false
    @State private var editingShop = false
    @State private var editingDate = false
    /// The receipt photo shown full screen, to check the figures against.
    @State private var viewing: UIImage?
    /// The receipt photo, read once per file and made small on the way: big
    /// enough to zoom into and to stand beside the fields, and a thumbnail.
    @State private var photo: UIImage?
    @State private var thumbnail: UIImage?
    /// The sheet's width: Check and save puts the photo beside the fields
    /// when there is room for both.
    @State private var width: CGFloat = 0
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The photo goes beside the fields: an iPad's sheet wide enough for
    /// two columns, and a photo to show.
    private var photoBeside: Bool {
        sizeClass == .regular && width >= 720 && guess.transaction.receiptFile != nil
    }

    @ViewBuilder private var fields: some View {
            Card {
                HStack(alignment: .top, spacing: Organic.Space.l) {
                    if !photoBeside, let img = thumbnail {
                        // The paper, big enough to check the figures against.
                        Button { viewing = photo ?? img } label: {
                            Image(uiImage: img).resizable().scaledToFill().frame(width: 64, height: 86)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(Organic.glyph)
                                        .padding(4).background(.ultraThinMaterial, in: Circle()).padding(3)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Show the receipt photo"))
                    } else if !photoBeside, reading || photoPending || guess.transaction.receiptFile != nil {
                        ProgressView().frame(width: 64, height: 86)
                            .background(Organic.surface, in: RoundedRectangle(cornerRadius: 6))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(foreignMoney == nil ? "Amount" : "Paid").font(Organic.caption).foregroundStyle(Organic.n600)
                        if let money = foreignMoney {
                            MoneyField("Paid", value: $foreignAmount, unit: .currency(money), fractionDigits: Currency.fractionDigits(money.code), style: .hero)
                        } else {
                            MoneyField("Amount", value: $amount, style: .hero)
                        }
                        Text(verbatim: reading ? String(localized: "Reading the photo…") : totalNote)
                            .font(Organic.caption)
                            .foregroundStyle(reading ? Organic.n600 : guess.draft.total == nil ? Organic.warn : Organic.s700)
                        if foreignMoney != nil {
                            Button {
                                // Read wrongly: the figures are the book's own money after all.
                                amount = Int(foreignAmount.rounded())
                                t.currency = nil; t.foreignAmount = nil; t.rate = nil
                            } label: { LinkLabel("It was in \(String(localized: store.currency.everyday))", chevron: false) }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            // Only a missing total asks for another photo. A photo of just
            // the total is a normal way to use this; the shop's field says
            // when its name was not in the picture.
            // Not while the photo is still being kept: the next shot is
            // joined to this one's file, which does not exist yet.
            if !reading, !photoPending, guess.draft.missingBottom {
                Button(action: scanRest) {
                    Banner(text: "No total found: the bottom of the receipt may be cut off",
                           action: "Scan the rest", symbol: "doc.viewfinder", tone: .warn)
                }
                .buttonStyle(.plain)
            }
            Card(padding: .list) {
                editable("Shop", value: t.merchant.isEmpty ? String(localized: "Unnamed") : t.merchant,
                         note: lookingUpShop ? String(localized: "Asking Apple Maps by the number on the receipt") : (shopFromMaps ?? guess.shopReason),
                         warn: t.merchant.isEmpty, editing: $editingShop) {
                    FormField("Shop", text: $t.merchant)
                }
                editable("When", value: t.date.formatted(date: .abbreviated, time: .shortened),
                         note: guess.draft.date == nil ? String(localized: "No date on the receipt · today") : nil,
                         warn: guess.draft.date == nil, editing: $editingDate) {
                    DatePicker("When", selection: $t.date, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden().font(Organic.body)
                }
                VStack(alignment: .leading, spacing: 6) {
                    ChoiceOrText(label: "Paid with", options: store.accountNames, selection: t.account) { t.account = $0 }
                    if store.accountNames.isEmpty {
                        // Nothing to book it on: it is kept, but no balance can move.
                        HelpText("No account in the book yet: this waits in To review until one is added in Money.", tone: .warning)
                    } else if !guess.accountReason.isEmpty {
                        Text(verbatim: guess.accountReason).font(Organic.caption).foregroundStyle(Organic.n600)
                    }
                }
                .padding(.vertical, Organic.Space.row).overlay(alignment: .top) { Hairline() }
                if t.latitude != nil {
                    field("Where", value: t.placeName ?? (lookingUpPlace ? String(localized: "Looking up where this is…")
                                                                           : String(localized: "Where you were when you scanned")),
                          note: placeNote)
                }
                // Where the receipt says the shop is, which is not always
                // where the phone was when it was scanned.
                if let address = guess.draft.address {
                    field("Address", value: address, note: nil)
                }
            }
            if !asBelonging || splitsReceipt {
                // Inline like Paid with: the label beside the dropdown, why
                // it was picked under it.
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        ChipPicker(label: asBelonging ? "Category of the rest" : "Category",
                                   options: store.spendingCategories.map(\.name), selection: t.category,
                                   display: { Text(verbatim: SpendingCategory.shown($0)) }) { t.category = $0 }
                        if !guess.categoryReason.isEmpty {
                            Text(verbatim: guess.categoryReason).font(Organic.caption).foregroundStyle(Organic.n600)
                        }
                    }
                }
            }
            // No list of the lines read: the total is what is saved, and
            // many photos are of the total alone. The lines still feed the
            // stock suggestion and the check below the amount.
            // Offered ready-made when a line is over the large-spend figure;
            // otherwise one line at the end, so any receipt can still go
            // into stock whatever Notifications says (decision #50).
            if picked || guess.belongingLine != nil {
                Card(fill: Organic.infoSoft) {
                    Toggle(isOn: $asBelonging) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(forMyself ? "Keep under Mine" : "Add to stock").font(Organic.row)
                            Text(verbatim: String(localized: "\(belongingTitle) · \(store.format(belongingLine?.price ?? bookAmount)) — not an expense"))
                                .font(Organic.caption).foregroundStyle(Organic.infoInk)
                        }
                    }
                    .tint(Organic.info)
                    if asBelonging, !guess.lines.isEmpty {
                        Menu { belongingChoices } label: { LinkLabel("Change") }
                            .padding(.top, 6)
                    }
                    if asBelonging {
                        FormField("Name", text: $belongingName, capitalises: false).padding(.top, 8)
                        HStack(spacing: 8) {
                            MoneyField(forMyself ? "Worth now" : "Expected selling price", value: $worth)
                            MoneyField("Points earned", value: $points, unit: .suffix("pt"))
                        }
                        .padding(.top, 8)
                        ToggleRow(title: Text("Keep it for myself"),
                                  detail: Text("Goes under Mine. Never in stock or in your profit."), isOn: $forMyself)
                    }
                }
            } else if guess.lines.isEmpty {
                Button { choose(nil) } label: { LinkLabel("I bought this to sell", chevron: false) }
                    .buttonStyle(.plain)
            } else {
                Menu { belongingChoices } label: { LinkLabel("I bought this to sell") }
            }
            // In a card like every other control on the page, not loose on its background.
            Card {
                Toggle("Keep the receipt photo", isOn: $keepPhoto).font(Organic.body).tint(Organic.accent)
            }
            HelpText(verbatim: preview)
            // A pile of receipts is the usual case at the end of a day.
            HStack(spacing: Organic.Space.m) {
                SecondaryButton(title: "Save and scan next", style: .outlined, height: Organic.buttonHeight) { save(); again() }
                PrimaryButton(title: "Save") { save(); done() }
            }
            .disabled(!canSave)
            }

    var body: some View {
        SheetScaffold(title: "Check and save", leading: ("Close", { discard(); cancel() }),
                      trailing: ("Retake", { discard(); again() }), maxWidth: 1100, isDirty: changedByUser) {
            // An iPad: the paper on the left at a size the figures can be
            // read from, the fields on the right (decision #41). A phone
            // keeps the thumbnail beside the amount.
            if photoBeside {
                HStack(alignment: .top, spacing: Organic.Space.card) {
                    Group {
                        if let photo {
                            Button { viewing = photo } label: {
                                Image(uiImage: photo).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: Organic.rSmall))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Show the receipt photo"))
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 240)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    VStack(alignment: .leading, spacing: Organic.Space.row) { fields }
                        .frame(maxWidth: .infinity, alignment: .top)
                }
            } else {
                fields
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { apply(guess) }
        .onChange(of: guess.id) { apply(guess) }
        // Switched off after picking by hand: back to the one line.
        .onChange(of: asBelonging) { _, on in if !on && picked { picked = false } }
        .fullScreenCover(item: Binding(get: { viewing.map(PhotoItem.init) }, set: { viewing = $0?.image })) { item in
            ReceiptPhotoView(image: item.image)
        }
        // The spot is known once the location arrives, which may be after
        // the first reading; name it then, once.
        .task(id: t.latitude.map { "\($0),\(t.longitude ?? 0)" }) { await namePlace() }
        // The shop by its printed phone number or address, when the name
        // line could not say it surely. Once per reading.
        .task(id: guess.id) { await nameShop() }
        // A currency the book has no rate for yet: today's is looked up.
        .task(id: t.currency) { await fetchRate() }
        .task(id: guess.transaction.receiptFile) { await loadPhoto() }
    }

    private func loadPhoto() async {
        guard let file = guess.transaction.receiptFile else { photo = nil; thumbnail = nil; return }
        // 3× the 64-point thumbnail's long side; the larger one is enough to
        // read the figures at the full-screen view's zoom.
        let small = await store.receiptImage(file, maxPixels: 300)
        let large = await store.receiptImage(file, maxPixels: 2_800)
        guard guess.transaction.receiptFile == file else { return }
        thumbnail = small
        photo = large
    }

    /// Takes a reading into the form. A field still holding what the last
    /// reading said takes the new one; a field the user changed keeps theirs.
    private func apply(_ g: Store.CaptureGuess) {
        let was = applied
        let new = g.transaction
        func same<T: Equatable>(_ now: T, _ then: T?) -> Bool { then == nil || now == then! }
        if same(amount, was.map { abs($0.transaction.amount) }) { amount = abs(new.amount) }
        if same(t.merchant, was?.transaction.merchant) { t.merchant = new.merchant }
        if same(t.date, was?.transaction.date) { t.date = new.date }
        if same(t.account, was?.transaction.account) { t.account = new.account }
        if same(t.category, was?.transaction.category) { t.category = new.category }
        if same(belongingName, was?.belongingLine?.name ?? (was == nil ? nil : "")), let l = g.belongingLine { belongingName = l.name }
        if same(worth, was?.belongingLine?.price ?? (was == nil ? nil : 0)), let l = g.belongingLine { worth = l.price }
        if new.latitude != t.latitude || new.longitude != t.longitude { t.placeName = nil; placeSource = nil }
        if same(t.currency, was?.transaction.currency) { t.currency = new.currency }
        if same(foreignAmount, was.map { $0.transaction.foreignAmount ?? 0 }) { foreignAmount = new.foreignAmount ?? 0 }
        if rateText.isEmpty, let r = new.rate { rateText = r.formatted(.number.grouping(.never)) }
        // Not the user's to type: always the latest.
        t.kind = new.kind
        t.source = new.source
        t.registration = new.registration
        t.receiptFile = new.receiptFile
        t.latitude = new.latitude
        t.longitude = new.longitude
        applied = g
    }

    /// The receipt's money when it is not the book's.
    private var foreignMoney: Currency? { t.currency.flatMap(Currency.init(code:)) }

    private var rate: Double? { Finance.parseRate(rateText).flatMap { $0 > 0 ? $0 : nil } }

    /// What leaves the account, in the book's money.
    private var bookAmount: Int {
        guard foreignMoney != nil else { return amount }
        return rate.map { Finance.convert(foreignAmount, rate: $0) } ?? 0
    }

    /// With no rate (offline, or looking rates up is off) it still saves,
    /// into To review, and counts once a rate is typed there; so does a
    /// spend with no total. A thing bought needs its price.
    private var canSave: Bool { !reading && !photoPending && !fetchingRate && !(asBelonging && bookAmount == 0) }

    /// The thing bought and the rest of the receipt, when the receipt paid for
    /// more than the line it is.
    private var belongingShare: (item: Int, rest: Int) {
        Finance.receiptSplit(total: bookAmount, line: belongingLine?.price)
    }

    private var splitsReceipt: Bool { asBelonging && belongingShare.rest > 0 }

    /// The line that is the thing bought: the one picked by hand, else the
    /// one offered. nil is the whole receipt.
    private var belongingLine: ReceiptDraft.Line? { picked ? pickedLine : guess.belongingLine }

    private var belongingTitle: String {
        if let l = belongingLine { return l.name }
        return t.merchant.isEmpty ? String(localized: "The whole receipt") : t.merchant
    }

    /// The whole receipt, then each priced line read.
    @ViewBuilder private var belongingChoices: some View {
        Button("The whole receipt") { choose(nil) }
        ForEach(Array(guess.lines.enumerated()), id: \.offset) { _, l in
            Button { choose(l) } label: { Text(verbatim: "\(l.name) · \(store.format(l.price))") }
        }
    }

    private func choose(_ line: ReceiptDraft.Line?) {
        picked = true
        pickedLine = line
        asBelonging = true
        belongingName = line?.name ?? t.merchant
        worth = line?.price ?? bookAmount
    }

    private func fetchRate() async {
        guard let code = t.currency, rate == nil else { return }
        fetchingRate = true
        if let r = await store.rate(for: code), t.currency == code { rateText = String(r) }
        fetchingRate = false
    }

    private func nameShop() async {
        let before = t.merchant
        lookingUpShop = store.asksMapsForShop(guess)
        let found = await store.shopFromMaps(guess)
        lookingUpShop = false
        // A name the user typed meanwhile stays theirs.
        guard let found, t.merchant == before else { return }
        t.merchant = found.name
        mapsName = found.name
        shopFromMaps = found.byPhone ? String(localized: "From Apple Maps · matched by the phone number on the receipt")
                                     : String(localized: "From Apple Maps · at the address on the receipt")
    }

    private func namePlace() async {
        guard let lat = t.latitude, let lon = t.longitude, t.placeName == nil else { return }
        lookingUpPlace = true
        let found = await store.placeName(latitude: lat, longitude: lon)
        lookingUpPlace = false
        guard t.latitude == lat, t.longitude == lon else { return }
        t.placeName = found?.name
        placeSource = found?.source
    }

    /// What the total was checked against. 合計 on a Japanese receipt is
    /// the word printed there; anywhere else it is just the total.
    private var totalNote: String {
        let d = guess.draft
        if d.total == nil { return String(localized: "No total found — type it") }
        let read = d.totalMatchesLines
            ? (d.japanese ? String(localized: "Read from 合計 · the lines add up to it") : String(localized: "Read from the total · the lines add up to it"))
            : (d.japanese ? String(localized: "Read from 合計") : String(localized: "Read from the total"))
        guard let money = foreignMoney else { return read }
        return read + " · " + String(localized: "in \(money.symbol) on the paper")
    }

    /// Where the name came from, so a name from the network says so.
    private var placeNote: String {
        switch placeSource {
        case .saved: return String(localized: "A place you have saved here before")
        case .nearShop: return String(localized: "Near where you have paid before")
        case .maps: return String(localized: "From Apple Maps · kept with this spend")
        case nil:
            if lookingUpPlace { return String(localized: "Asking Apple Maps") }
            return store.lookUpPlaceNames ? String(localized: "No name found · the spot is still saved")
                                          : String(localized: "Naming new places is off in Your data")
        }
    }

    /// A field read from the receipt that the user may correct: the value
    /// with a small pencil, and a tap opens the control in its place.
    private func editable<Editor: View>(_ label: LocalizedStringKey, value: String, note: String?, warn: Bool,
                                        editing: Binding<Bool>, @ViewBuilder editor: () -> Editor) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { editing.wrappedValue.toggle() } label: {
                HStack(alignment: .top, spacing: Organic.Space.l) {
                    Text(label).font(Organic.value).foregroundStyle(Organic.n600).frame(width: 80, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: value).font(Organic.row)
                        // A field read plainly off the receipt says nothing: only a guess or a gap has a note.
                        if let note, !note.isEmpty {
                            Text(verbatim: note).font(Organic.caption).foregroundStyle(warn ? Organic.warn : Organic.n600)
                        }
                    }
                    Spacer()
                    Image(systemName: editing.wrappedValue ? "checkmark" : "pencil")
                        .font(Organic.valueStrong).foregroundStyle(Organic.n500)
                        .accessibilityLabel(Text(editing.wrappedValue ? "Done" : "Edit"))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if editing.wrappedValue { editor() }
        }
        .padding(.vertical, Organic.Space.row)
        .overlay(alignment: .top) { Hairline() }
    }

    private func field(_ label: LocalizedStringKey, value: String, note: String?, warn: Bool = false) -> some View {
        HStack(alignment: .top, spacing: Organic.Space.l) {
            Text(label).font(Organic.value).foregroundStyle(Organic.n600).frame(width: 80, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: value).font(Organic.row)
                if let note, !note.isEmpty {
                    Text(verbatim: note).font(Organic.caption).foregroundStyle(warn ? Organic.warn : Organic.n600)
                }
            }
            Spacer()
        }
        .padding(.vertical, Organic.Space.row)
        .overlay(alignment: .top) { Hairline() }
    }

    private var preview: String {
        if let money = foreignMoney {
            if fetchingRate { return String(localized: "Getting today’s \(money.code) rate…") }
            guard rate != nil else {
                return String(localized: "No \(money.code) rate yet · it waits in To review, and counts once a rate is typed there")
            }
            guard bookAmount > 0 else { return emptyTotalLine }
            let paid = money.format(exact: foreignAmount)
            let moves = t.account.isEmpty
                ? String(localized: "\(store.format(bookAmount)) waits in To review for the account")
                : store.data.cards.contains { $0.name == t.account }
                ? String(localized: "\(store.format(bookAmount)) goes on \(t.account)")
                : String(localized: "\(store.format(bookAmount)) leaves \(t.account)")
            return withCategory(moves + " · " + String(localized: "\(paid) and today’s rate are kept with the spend"))
        }
        guard bookAmount > 0 else { return emptyTotalLine }
        let line: String
        if t.account.isEmpty {
            // Booked on no account it would count as spending and move no
            // balance; it waits for one instead.
            line = String(localized: "\(store.format(bookAmount)) waits in To review for the account")
        } else if let card = store.data.cards.first(where: { $0.name == t.account }) {
            let c = store.cycle(for: card)
            line = String(localized: "\(store.format(bookAmount)) goes on \(card.name) · on the statement closing \(c.nextClosing.formatted(.dateTime.day().month(.abbreviated))) · paid \(c.unbilledDue.formatted(.dateTime.day().month(.abbreviated)))")
        } else {
            line = String(localized: "\(store.format(bookAmount)) leaves \(t.account)")
        }
        if asBelonging {
            let share = belongingShare
            return share.rest > 0
                ? line + " · " + String(localized: "\(store.format(share.item)) is the item, the other \(store.format(share.rest)) stays a spend")
                : line + " · " + (forMyself ? String(localized: "kept under Mine") : String(localized: "goes into stock"))
        }
        return withCategory(line)
    }

    /// The outcome line, with what a spend still waits for. One with no
    /// account already says it waits, and stock needs no category.
    private func withCategory(_ line: String) -> String {
        t.category.isEmpty && !t.account.isEmpty && !asBelonging
            ? line + " · " + String(localized: "waits in To review for a category") : line
    }

    /// No total read and none typed: a spend still saves, into To review at
    /// nothing, as an Apple Pay tap with no amount does (decision #42).
    private var emptyTotalLine: String {
        asBelonging ? String(localized: "Type the total the receipt shows.")
                    : String(localized: "Saved to To review until you type the total.")
    }

    /// A field the user changed from what the reading (or Apple Maps) put
    /// there. Fields the app fills while the sheet is open — the place, the
    /// rate, a later reading — are not the user's, and leaving without them
    /// loses nothing that cannot be scanned again.
    private var changedByUser: Bool {
        guard let read = applied?.transaction else { return false }
        return amount != abs(read.amount)
            || (t.merchant != read.merchant && t.merchant != mapsName)
            || t.date != read.date || t.account != read.account || t.category != read.category
            || t.currency != read.currency || foreignAmount != (read.foreignAmount ?? 0)
            || asBelonging || belongingName != (applied?.belongingLine?.name ?? "")
            || worth != (applied?.belongingLine?.price ?? 0) || points != 0 || forMyself || !keepPhoto
    }

    private func discard() {
        if let f = guess.transaction.receiptFile { store.deleteReceipt(f) }
    }

    private func save() {
        var out = t
        out.amount = -abs(bookAmount)
        // A rule fills what was left empty first, so a category it gives is
        // not sent to To review as missing.
        store.fill(&out)
        // A spend with no figure or no category is kept, waiting in To review.
        out.needsReview = bookAmount == 0 || out.category.isEmpty || out.account.isEmpty
        if foreignMoney != nil {
            out.foreignAmount = foreignAmount
            out.rate = rate
            // No rate to turn it into the book's money: kept, waiting for one.
            if rate == nil { out.amount = 0; out.needsReview = true }
        }
        if !keepPhoto, let f = out.receiptFile { store.deleteReceipt(f); out.receiptFile = nil }
        if asBelonging {
            out.needsReview = out.amount == 0 || out.account.isEmpty
            _ = store.makeBelonging(from: out, name: belongingName.isEmpty ? out.merchant : belongingName,
                                    worth: worth > 0 ? worth : belongingShare.item, points: points, toResell: !forMyself, linePrice: belongingLine?.price)
        } else {
            store.addTransaction(out, applyRules: false)
        }
    }
}

/// Quick add where you are: the place, its usual amount, its category and
/// the wallet used there, one tap to save.
struct QuickAddView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let place: Finance.Place
    let latitude: Double?
    let longitude: Double?
    @State private var amount = 0
    @State private var t = Transaction(date: .now, amount: 0, kind: .spend, account: "")
    @State private var baseline = FormBaseline()

    var body: some View {
        SheetScaffold(title: "Add a spend", isDirty: baseline.isDirty([amount, t])) {
            Card {
                ListRow(title: place.merchant, sub: String(localized: "You’re here now · saved here \(place.visits) times"),
                        mark: LeadMark(glyph: .symbol("mappin"), tint: Organic.infoSoft, ink: Organic.info))
            }
            Card {
                MoneyField("Amount", value: $amount, prominent: true)
                FlowRow(spacing: 8) {
                    ForEach(usual, id: \.self) { a in
                        Button { amount = a } label: { Chip(label: Text(verbatim: store.format(a)), selected: amount == a) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
                ChipPicker(label: "Category", options: store.spendingCategories.map(\.name), selection: t.category,
                                   display: { Text(verbatim: SpendingCategory.shown($0)) }) { t.category = $0 }
                    .padding(.top, 8)
                ChoiceOrText(label: "Paid with", options: store.accountNames, selection: t.account) { t.account = $0 }
                    .padding(.top, 8)
            }
            HelpText("Places are learned from your own saves. Your location stays on your device.")
            HelpText(verbatim: preview)
            // A ¥0 spend saved as done would sit among the usual amounts here
            // and count nowhere; Save waits for an amount and an account.
            PrimaryButton(title: "Save \(store.format(amount))") {
                var out = t
                out.amount = -abs(amount)
                store.addTransaction(out)
                dismiss()
            }
            .disabled(!canSave)
        }
        .onAppear {
            t = store.quickAddAt(place, latitude: latitude, longitude: longitude)
            amount = place.usualAmount
            baseline.mark([amount, t])
        }
    }

    private var canSave: Bool { amount > 0 && !t.account.isEmpty }

    private var preview: String {
        switch (amount > 0, !t.account.isEmpty) {
        case (false, false): return String(localized: "Type the amount and pick where it was paid from.")
        case (false, true): return String(localized: "Type the amount.")
        case (true, false): return String(localized: "Pick where it was paid from.")
        case (true, true):
            let moves = store.isCard(t.account)
                ? String(localized: "\(store.format(amount)) goes on \(t.account)")
                : String(localized: "\(store.format(amount)) leaves \(t.account)")
            return metaLine(moves, SpendingCategory.shown(t.category))
        }
    }

    /// The amounts saved here most often, most usual first.
    private var usual: [Int] {
        let here = store.transactions.filter { $0.merchant == place.merchant && $0.kind == .spend }.map { -$0.amount }
        let counts = Dictionary(grouping: here, by: { $0 }).mapValues(\.count)
        return Array(counts.sorted { $0.value > $1.value }.map(\.key).prefix(3))
    }
}

private struct PhotoItem: Identifiable {
    let image: UIImage
    var id: ObjectIdentifier { ObjectIdentifier(image) }
}

/// The receipt photo full screen: pinch to zoom, drag to move, double tap
/// to go back to the whole paper. For checking the total against the paper
/// before saving.
struct ReceiptPhotoView: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Organic.Camera.bg.ignoresSafeArea()
            Image(uiImage: image).resizable().scaledToFit()
                .scaleEffect(scale).offset(offset)
                .gesture(
                    MagnifyGesture()
                        .onChanged { scale = min(max(lastScale * $0.magnification, 1), 6) }
                        .onEnded { _ in lastScale = scale; if scale == 1 { offset = .zero; lastOffset = .zero } }
                        .simultaneously(with: DragGesture()
                            .onChanged { g in
                                guard scale > 1 else { return }
                                offset = CGSize(width: lastOffset.width + g.translation.width, height: lastOffset.height + g.translation.height)
                            }
                            .onEnded { _ in lastOffset = offset })
                )
                .onTapGesture(count: 2) {
                    withAnimation(.easeOut(duration: 0.2)) {
                        if scale > 1 { scale = 1; offset = .zero } else { scale = 2.5 }
                        lastScale = scale; lastOffset = offset
                    }
                }
                .accessibilityLabel(Text("Receipt photo"))
            // On a dark disc: the paper behind it is white.
            CameraRoundButton(symbol: "xmark", label: "Close") { dismiss() }
                .background(Organic.Camera.bg.opacity(0.75), in: Circle())
                .padding(Organic.Space.gutter)
        }
        .preferredColorScheme(.dark)
    }
}
