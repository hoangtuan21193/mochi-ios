import SwiftUI

/// Before buying something to sell on: the most to pay and still make the
/// target. Pushed from Stock's menu, and opened by the Buy
/// advice widget and shortcut. The sale price is the user's guess —
/// the sold searches open in Safari and nothing is read from them.
struct BuyAdviceView: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var name = ""
    @State private var sellFor = 0
    @State private var shop = ""
    @State private var channel = ""
    @State private var postage = 0
    @State private var asked = 0
    @State private var editingTarget = false
    @State private var target = 0
    @State private var adding: Item?
    @State private var guessFocused = false
    /// Worked out once when the screen opens: what has sold, with its search
    /// keys, and each shop's points rate. Searching the book afresh on every
    /// keystroke is what made typing here lag.
    @State private var index: Finance.SoldIndex?
    @State private var shopRates: [(shop: String, rate: Double)] = []
    /// The on-device model has offered names for what is in the field.
    @State private var modelNamed = false
    /// The answer card is on screen: the dock along the bottom would print
    /// the same figure a second time (decision #51), so it steps aside.
    @State private var resultOnScreen = false

    private static let guessID = "guess"

    private var advice: Finance.BuyAdvice {
        store.buyAdvice(sellFor: sellFor, channel: channel, postage: postage, shop: shop)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Organic.Space.l) {
                    Text("Before you buy: the most to pay and still make what you want")
                        .font(Organic.value).foregroundStyle(Organic.n600)
                    // Wide screens: what it is and what it sells for on the
                    // left; where it goes on the right, over the answer, so
                    // that column is not empty until there is a guess.
                    AdaptiveColumns {
                        inputs
                        places.onlyWhen(twoColumns: false)
                    } trailing: {
                        places.onlyWhen(twoColumns: true)
                        if sellFor > 0 {
                            // Worked out once per drawing, not once per card that shows it.
                            let a = advice
                            result(a)
                                .reportsVisibility($resultOnScreen)
                            seller(a)
                        }
                        PrimaryButton(title: "Bought it, add to stock") { adding = draft }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        if name.trimmingCharacters(in: .whitespaces).isEmpty {
                            HelpText("Type what it is at the top to add it.")
                        }
                    }
                }
                .padding(.horizontal, Organic.Space.gutter).padding(.bottom, Organic.Space.gutter)
            }
            .background(Organic.bg)
            // Dragging the page puts the keypad away and ends the edit, so the
            // operator row goes with it instead of staying docked on the tab bar.
            .scrollDismissesKeyboard(.interactively)
            // The answer sits under three cards to type into, out of sight while
            // a guess is typed in the shop (decision D1): the one figure rides
            // along the bottom as soon as there is a guess. At regular width the
            // answer is the column beside the questions and needs no copy.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if sellFor > 0, sizeClass != .regular, !resultOnScreen {
                    let a = advice
                    if a.reachable {
                        AnswerDock(label: "Pay at most", value: store.format(a.maxPrice),
                                   note: String(localized: "to make \(store.format(a.target)) with points"))
                    } else {
                        AnswerDock(label: "No price makes \(store.format(a.target)) at this sale",
                                   value: store.signed(a.net), note: String(localized: "What you keep even at \(store.format(0))"),
                                   valueColor: a.net < 0 ? Organic.a700 : Organic.text)
                    }
                }
            }
            .animation(.easeOut(duration: 0.2), value: resultOnScreen)
            // The dock arrives with the first digit of the guess and would
            // cover the field being typed in. The field is lifted when it takes
            // focus, before any digit: scrolling under a keystroke loses it.
            .onChange(of: guessFocused) { _, focused in
                if focused, sellFor == 0 {
                    withAnimation { proxy.scrollTo(Self.guessID, anchor: UnitPoint(x: 0.5, y: 0.25)) }
                }
            }
        }
        .navigationTitle("Buy advice")
        .navigationBarTitleDisplayMode(.large)
        .pageHeader(Text("Buy advice"))
        .formCover(item: $adding) { ItemEditorView(item: nil, draft: $0) }
        .onAppear(perform: seed)
    }

    // MARK: - What is it, and where it goes

    /// Three questions, a card each, in the order they are answered in the
    /// shop: what it is, what it will sell for, where it is bought and sold.
    /// The shop's own price is a separate question after the answer, so the
    /// sale price is never typed into the wrong box.
    @ViewBuilder private var inputs: some View {
        Card {
            CardHeader(title: "1. What are you buying?", subtitle: "The name as you would list it")
            NameField(name: $name, sellFor: $sellFor, modelNamed: $modelNamed, index: index)
                .padding(.top, Organic.Space.s)
        }
        Card {
            CardHeader(title: "2. What will it sell for?",
                       subtitle: "Second-hand, once it is yours. Not the shop’s price: that is asked after")
            // What like things sold for and when: a list, one sale a line,
            // because the figure is what gets compared.
            let sold = index?.similar(name) ?? []
            if sold.isEmpty, name.trimmingCharacters(in: .whitespaces).count >= 3 {
                // The clause about suggested names only when the model has offered some.
                HelpText(modelNamed ? "Nothing like it sold yet: check what it sells for below. Names suggested on your device are names only."
                                    : "Nothing like it sold yet: check what it sells for below.")
                    .padding(.top, Organic.Space.s)
            }
            if !sold.isEmpty {
                InnerBlock(fill: Organic.surface, padding: Organic.Space.row) {
                    VStack(alignment: .leading, spacing: 0) {
                        // Gross, as a listing is priced: Stock › Sold shows what each one made.
                        Text("You sold \(sold.count) like it · sale prices before fees").font(Organic.caption).foregroundStyle(Organic.n600)
                            .padding(.bottom, 2)
                        // Named, because the match forgives: "Nikon" finds a
                        // body and a lens, and only the name tells them apart.
                        ForEach(Array(sold.prefix(5).enumerated()), id: \.element.id) { i, item in
                            ListRow(title: item.name,
                                    sub: metaLine(item.sale?.date.formatted(.dateTime.day().month(.abbreviated).year()) ?? "",
                                                  item.sale?.channel ?? ""),
                                    value: store.format(item.sale?.price ?? 0))
                                .overlay(alignment: .top) { if i > 0 { Hairline() } }
                        }
                    }
                }
                .padding(.top, Organic.Space.m)
            }
            VStack(alignment: .leading, spacing: Organic.Space.s) {
                FieldLabel("Your guess")
                MoneyField("0", value: $sellFor)
            }
            .floatingLabelHidden()
            .padding(.top, Organic.Space.m)
            .id(Self.guessID)
            .onPreferenceChange(MoneyFieldFocusKey.self) { guessFocused = $0 }
            let sites = store.data.channels.compactMap { ch in searchURL(ch).map { (ch.name, $0) } }
            if !sites.isEmpty {
                VStack(alignment: .leading, spacing: Organic.Space.s) {
                    FieldLabel("Check what it sold for")
                    FlowRow(spacing: Organic.Space.m) {
                        ForEach(sites, id: \.0) { ExternalLinkButton(title: $0.0, url: $0.1) }
                    }
                }
                .padding(.top, Organic.Space.m)
            }
        }
    }

    private var places: some View {
        Card {
            CardHeader(title: "3. Where you buy it and sell it",
                       subtitle: "The shop’s points and the market’s fee come from here")
            HStack(alignment: .top, spacing: Organic.Space.m) {
                VStack(alignment: .leading, spacing: Organic.Space.s) {
                    FieldLabel("Buy at")
                    MenuField(value: Text(verbatim: shop.isEmpty ? String(localized: "Somewhere else") : shopName(shop))) {
                        ForEach(shopRates, id: \.shop) { s in
                            Button { shop = s.shop } label: { Text(verbatim: shopName(s.shop)) }
                        }
                        Button("Somewhere else") { shop = "" }
                    }
                }
                VStack(alignment: .leading, spacing: Organic.Space.s) {
                    FieldLabel("Sell on")
                    MenuField(value: Text(verbatim: store.cashChannels.first { $0.name == channel }.map(channelName) ?? channel)) {
                        ForEach(store.cashChannels) { ch in
                            Button { channel = ch.name } label: { Text(verbatim: channelName(ch)) }
                        }
                    }
                }
            }
            .padding(.top, Organic.Space.s)
            VStack(alignment: .leading, spacing: Organic.Space.s) {
                FieldLabel("Postage")
                MoneyField("0", value: $postage)
            }
            .floatingLabelHidden()
            .padding(.top, Organic.Space.s)
        }
    }

    // MARK: - The answer

    private func result(_ a: Finance.BuyAdvice) -> some View {
        let atMax = a.result(at: a.maxPrice)
        return Card {
            if a.reachable {
                FieldLabel("Pay at most")
                Text(verbatim: store.format(a.maxPrice)).font(Organic.hero)
            } else {
                // A price of ¥0 printed as the answer would read as advice.
                Verdict(text: "No price makes \(store.format(a.target)) at this sale", positive: false)
                Text("Even at \(store.format(0)) you keep \(store.signed(a.net))")
                    .font(Organic.caption).foregroundStyle(Organic.n600)
            }
            if editingTarget {
                HStack(spacing: Organic.Space.m) {
                    MoneyField("Profit you want", value: $target)
                    MiniButton(title: "Save", style: .accent) {
                        store.setTargetProfit(target)
                        editingTarget = false
                    }
                }
            } else {
                HStack(spacing: 4) {
                    if a.reachable {
                        Text("to make \(store.format(a.target)) with points ·").font(Organic.caption).foregroundStyle(Organic.n600)
                    }
                    Button { target = store.targetProfit; editingTarget = true } label: {
                        Text("change the target").font(Organic.caption).foregroundStyle(Organic.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(spacing: 0) {
                line("Sells for", store.format(a.sellsFor), Organic.text)
                // The price itself is a line of the sum, or the rows do not
                // add up to what you keep.
                if a.reachable {
                    line(String(localized: "You pay"), store.signed(-a.maxPrice), Organic.a700)
                }
                if a.fee > 0 {
                    line(String(localized: "\(a.channel) fee \(percent(a.feeRate))"), store.signed(-a.fee), Organic.a700)
                }
                if a.postage + a.payoutFee > 0 {
                    line(a.payoutFee > 0 ? String(localized: "Postage and withdrawal") : String(localized: "Postage"),
                         store.signed(-(a.postage + a.payoutFee)), Organic.a700,
                         sub: a.payoutFee > 0
                            ? String(localized: "\(store.format(a.postage)) + \(store.format(a.payoutFee)) to \(a.payoutTo ?? "")")
                            : nil)
                }
                if atMax.points > 0 {
                    line(String(localized: "Points from \(a.shop)"), store.signed(atMax.points), Organic.s700,
                         sub: String(localized: "\(percent(a.pointRate)) of \(store.format(a.maxPrice))"))
                }
                line(String(localized: "You keep"), store.signed(atMax.total), atMax.total < 0 ? Organic.a700 : Organic.s700, strong: true, last: true)
            }
            .padding(.top, Organic.Space.m)
        }
    }

    private func seller(_ a: Finance.BuyAdvice) -> some View {
        return Card {
            VStack(alignment: .leading, spacing: Organic.Space.s) {
                CardHeader(title: "Is the shop’s price worth it?")
                // The card's heading already names it; a floating label would say it twice.
                MoneyField("Their price", value: $asked)
                    .floatingLabelHidden()
                    .padding(.top, Organic.Space.s)
            }
            if asked > 0 {
                let r = a.result(at: asked)
                let over = a.over(asked)
                Spacer().frame(height: Organic.Space.s)
                if over > 0 {
                    Verdict(text: r.total < 0
                            ? "\(store.format(over)) over · you would lose \(store.format(-r.total))"
                            : "\(store.format(over)) over · you would make \(store.format(r.total))",
                            positive: false)
                } else {
                    Verdict(text: "\(store.format(-over)) under · you would make \(store.format(r.total))")
                }
                Text("Cash \(store.signed(r.cash)) · points +\(r.points.formatted()) pt")
                    .font(Organic.caption).foregroundStyle(Organic.n600)
            }
        }
    }

    // MARK: - Helpers

    /// One line of the sum, as a list row with the hairline under it.
    private func line(_ title: String, _ value: String, _ colour: Color, sub: String? = nil,
                      strong: Bool = false, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            ListRow(title: title, sub: sub, value: value, valueColor: colour, strong: strong)
            if !last { Hairline() }
        }
    }

    private func percent(_ v: Double) -> String { "\(v.formatted(.number.precision(.fractionLength(0...1))))%" }
    private func shopName(_ s: String) -> String {
        let r = shopRates.first { $0.shop == s }?.rate ?? 0
        return r > 0 ? String(localized: "\(s) · \(percent(r)) points") : s
    }
    private func channelName(_ ch: SalesChannel) -> String { "\(ch.name) · \(percent(ch.rate))" }

    private func searchURL(_ ch: SalesChannel) -> URL? {
        guard let template = ch.searchURL, !template.isEmpty else { return nil }
        let q = name.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: template.replacingOccurrences(of: "{item}", with: q))
    }

    private var draft: Item {
        let price = asked > 0 ? asked : advice.maxPrice
        return Item(name: name, boughtOn: .now, buyPrice: price, boughtFrom: shop, cardName: "",
                    pointsEarned: advice.result(at: price).points, estimatedPrice: sellFor, plannedChannel: channel,
                    shippingFee: postage, boughtToResell: true)
    }

    private func seed() {
        if index == nil { index = Finance.SoldIndex(store.data) }
        if shopRates.isEmpty { shopRates = store.shops.map { ($0, store.pointRate(atShop: $0)) } }
        if channel.isEmpty { channel = store.cashChannels.first?.name ?? "" }
        if shop.isEmpty { shop = store.shops.first ?? "" }
        if postage == 0 { postage = store.data.defaultShippingFee }
    }
}

/// The name, and the names sold before under it while it is typed in. Its
/// own view so that the field gaining focus redraws only this, not the whole
/// screen: tapping into it used to wait on every card being drawn again
/// before the keyboard came up.
private struct NameField: View {
    @Environment(Store.self) private var store
    @Binding var name: String
    @Binding var sellFor: Int
    @Binding var modelNamed: Bool
    let index: Finance.SoldIndex?
    @FocusState private var focused: Bool
    /// Names the on-device model offers when the book has sold nothing like
    /// what is typed; for the text they were asked for.
    @State private var modelNames: (typed: String, names: [String]) = ("", [])

    var body: some View {
        let picks = index?.suggestions(name) ?? []
        VStack(alignment: .leading, spacing: Organic.Space.s) {
            FormField {
                TextField("Nikon Z 70-200mm f/2.8", text: $name)
                    .autocorrectionDisabled()
                    // A product's name, typed as written: "iPhone", not "IPhone".
                    .textInputAutocapitalization(.never)
                    .focused($focused)
            }
            if focused, !picks.isEmpty {
                suggestions(picks)
            } else if focused, modelNames.typed == name, !modelNames.names.isEmpty {
                modelSuggestions(modelNames.names)
            }
        }
        .onChange(of: modelNames.typed == name && !modelNames.names.isEmpty, initial: true) { _, shown in
            modelNamed = shown
        }
        // Asked only once typing pauses, and only when the book has nothing:
        // what you sold before is always the better answer.
        .task(id: focused ? name : "") {
            guard focused, picks.isEmpty, ProductNamer.available, name.count >= 3,
                  !modelNames.names.contains(name) else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let typed = name
            let names = await ProductNamer.names(for: typed)
            if !Task.isCancelled { modelNames = (typed, names) }
        }
    }

    /// Names the model suggests: a name only, never a price.
    private func modelSuggestions(_ names: [String]) -> some View {
        SuggestionBox {
            ForEach(Array(names.enumerated()), id: \.element) { i, n in
                Button {
                    name = n
                    modelNames = (n, names)
                    focused = false
                } label: {
                    ListRow(title: n, sub: String(localized: "Suggested on your device · not sold before"))
                        .padding(.horizontal, Organic.Space.l)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { Hairline() } }
            }
        }
    }

    /// Names sold before, under the field while it is being typed in. Picking
    /// one fills the name, and the last price it sold for if none is typed.
    private func suggestions(_ picks: [Finance.SoldIndex.Name]) -> some View {
        SuggestionBox {
            ForEach(Array(picks.enumerated()), id: \.element.id) { i, n in
                Button {
                    name = n.name
                    // A sale is a price to start from; what was paid is not.
                    if sellFor == 0, n.sold { sellFor = n.lastPrice }
                    focused = false
                } label: {
                    ListRow(title: n.name,
                            sub: !n.sold ? String(localized: "You have one · not sold yet")
                                : n.times == 1 ? String(localized: "Sold once") : String(localized: "Sold \(n.times) times"),
                            value: n.sold ? store.format(n.lastPrice) : String(localized: "paid \(store.format(n.lastPrice))"),
                            valueSub: n.lastDate.formatted(.dateTime.day().month(.abbreviated).year()))
                        .padding(.horizontal, Organic.Space.l)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { Hairline() } }
            }
        }
    }
}

private extension View {
    /// Whether most of the view is inside its scroll view's visible part.
    /// iOS 17 has no way to ask, so there it stays false and the dock shows
    /// as it did.
    @ViewBuilder func reportsVisibility(_ onScreen: Binding<Bool>) -> some View {
        if #available(iOS 18.0, *) {
            onScrollVisibilityChange(threshold: 0.5) { onScreen.wrappedValue = $0 }
        } else {
            self
        }
    }
}
