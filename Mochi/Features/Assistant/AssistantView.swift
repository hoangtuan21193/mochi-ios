import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Ask Mochi. Answers come from the book's own figures, worked out by
/// `Finance` — the on-device model only chooses which figure is being asked
/// for and puts it in a sentence, so it cannot invent a number. Without Apple
/// Intelligence the same questions are offered as buttons and answered the
/// same way.
struct AssistantView: View {
    @Environment(Store.self) private var store
    @State private var messages: [Message] = []
    @State private var draft = ""
    @State private var thinking = false

    struct Message: Identifiable {
        let id = UUID()
        let mine: Bool
        let text: String
        var source: String? = nil
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Organic.Space.l) {
                    Label(ReceiptReader.modelAvailable ? "On your device · reads your book, never changes it"
                                                       : "Reads your book, never changes it", systemImage: "lock")
                        .font(Organic.caption).foregroundStyle(Organic.n600)
                    ForEach(messages) { m in bubble(m) }
                    if thinking { ProgressView().padding(.leading, 8) }
                    FlowRow(spacing: 8) {
                        ForEach(Question.allCases, id: \.self) { q in
                            Button { ask(q.text, as: q) } label: { Chip(label: Text(verbatim: q.text), selected: false) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .padding(Organic.Space.gutter)
                .readableWidth()
            }
            HStack(spacing: 8) {
                // A question, not a name: the keyboard may correct it, and
                // what is typed is the field's own label, so none floats.
                FormField {
                    TextField("Ask about your sales and money", text: $draft)
                        .submitLabel(.send)
                        .onSubmit { send() }
                }
                Button { send() } label: {
                    Image(systemName: "arrow.up").font(Organic.rowValue).frame(width: 44, height: 44)
                        .background(Organic.accentFill, in: Circle()).foregroundStyle(.white)
                }
                .accessibilityLabel("Send")
            }
            .padding(Organic.Space.gutter)
            .background(Organic.bg)
            .overlay(alignment: .top) { Hairline() }
        }
        .background(Organic.bg)
        .pageTitle("Ask Mochi")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bubble(_ m: Message) -> some View {
        HStack {
            if m.mine { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: m.text).font(Organic.body)
                if let s = m.source { Text(verbatim: s).font(Organic.meta).foregroundStyle(m.mine ? .white.opacity(0.7) : Organic.n600) }
            }
            .padding(12)
            .background(m.mine ? Organic.n900 : Organic.n100, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(m.mine ? .clear : Organic.n300, lineWidth: Organic.stroke))
            .foregroundStyle(m.mine ? Organic.bg : Organic.text)
            if !m.mine { Spacer(minLength: 40) }
        }
    }

    private func send() {
        let q = draft.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        draft = ""
        ask(q, as: nil)
    }

    private func ask(_ text: String, as known: Question?) {
        messages.append(Message(mine: true, text: text))
        thinking = true
        Task {
            var q = known
            if q == nil { q = await Question.classify(text) }
            let question = q ?? Question.guess(text)
            let (answer, source) = question.answer(store, question: text)
            thinking = false
            messages.append(Message(mine: false, text: answer, source: source))
        }
    }

    /// The questions the book can answer exactly. The model only picks one.
    enum Question: String, CaseIterable {
        case profit, channel, toDo, stock, stale, have, nextPayment, spentThisMonth, netWorth

        var text: String {
            switch self {
            case .profit: return String(localized: "Did I make money this month?")
            case .channel: return String(localized: "Where do I sell best?")
            case .toDo: return String(localized: "What is there to do?")
            case .stock: return String(localized: "What is in stock?")
            case .stale: return String(localized: "What has sat too long?")
            case .have: return String(localized: "How much do I have?")
            case .nextPayment: return String(localized: "What do I pay next?")
            case .spentThisMonth: return String(localized: "What did I spend this month?")
            case .netWorth: return String(localized: "What am I worth?")
            }
        }

        /// Words that point at a question, for phones without the model.
        /// A keyword matches at the start of a word, never inside one:
        /// "internet" is not "net", and "spend" still finds "spending".
        /// Spending is tried before worth, so "net spend" asks about spending.
        static func guess(_ text: String) -> Question {
            let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
            let padded = " " + words.joined(separator: " ")
            let t = text.lowercased()
            /// Latin and Vietnamese keywords by word start; Japanese has no
            /// spaces, so its keywords are found anywhere.
            func has(_ keys: [String]) -> Bool {
                keys.contains { k in
                    k.unicodeScalars.contains { $0.properties.isIdeographic || (0x3040...0x30FF).contains($0.value) }
                        ? t.contains(k) : padded.contains(" " + k)
                }
            }
            if has(["pay next", "due", "trả", "支払"]) { return .nextPayment }
            if has(["to do", "ship", "việc", "発送", "やること"]) { return .toDo }
            if has(["too long", "old", "lâu", "売れ残"]) { return .stale }
            if has(["where", "channel", "ở đâu", "kênh", "どこ"]) { return .channel }
            if has(["spend", "spent", "expense", "tiêu", "chi phí", "使", "経費"]) { return .spentThisMonth }
            if has(["profit", "make", "made", "earn", "sell", "sold", "lãi", "lợi nhuận", "bán", "利益", "儲", "売"]) { return .profit }
            if has(["stock", "inventory", "tồn", "trong kho", "在庫"]) { return .stock }
            if has(["worth", "net", "tài sản", "資産"]) { return .netWorth }
            return .have
        }

        static func classify(_ text: String) async -> Question? {
            #if canImport(FoundationModels)
            if #available(iOS 26, *), ReceiptReader.modelAvailable {
                let names = Question.allCases.map(\.rawValue).joined(separator: ", ")
                let session = LanguageModelSession(instructions: "Pick the one question id that matches the user's question. Answer with the id only, from: \(names).")
                if let r = try? await session.respond(to: text) {
                    return Question(rawValue: r.content.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            #endif
            return nil
        }

        func answer(_ store: Store, question: String) -> (String, String) {
            switch self {
            case .profit:
                return (store.profitAnswer, String(localized: "From Reports"))
            case .channel:
                let list = store.channelResults(for: .year(Calendar.book.component(.year, from: .now)))
                return (list.isEmpty ? String(localized: "Nothing sold yet this year.")
                            : String(localized: "Profit this year, before general expenses:") + " "
                                + list.prefix(3).map { String(localized: "\($0.channel) \(store.signed($0.result.tradeProfit)) from \($0.result.sold) sold") }.joined(separator: " · "),
                        String(localized: "From Reports · by channel"))
            case .toDo:
                let t = store.sellerToDo
                let parts = [(t.toShip, String(localized: "\(t.toShip) to ship")),
                             (t.toConfirm, String(localized: "\(t.toConfirm) to confirm")),
                             (t.toReview, String(localized: "\(t.toReview) to review")),
                             (t.unlisted, String(localized: "\(t.unlisted) not listed yet")),
                             (t.stale, String(localized: "\(t.stale) over \(Finance.staleDays) days in stock"))]
                    .filter { $0.0 > 0 }.map(\.1)
                return (parts.isEmpty ? String(localized: "Nothing is waiting for you.") : parts.joined(separator: " · "),
                        String(localized: "From Home · To do"))
            case .stock:
                let s = store.stockSummary
                return (s.units == 0 ? String(localized: "Nothing in stock right now.")
                            : String(localized: "\(s.units) in stock. They cost \(store.format(s.cost)); selling them would bring \(store.format(s.wouldBring)) after fees and postage."),
                        String(localized: "From Stock"))
            case .stale:
                let old = store.stock(.stale, sort: .oldest)
                return (old.isEmpty ? String(localized: "Nothing has been in stock over \(Finance.staleDays) days.")
                            : old.prefix(5).map { String(localized: "\($0.name): \(store.daysInStock($0)) days") }.joined(separator: " · "),
                        String(localized: "From Stock · Over \(Finance.staleDays) days"))
            case .have:
                let total = store.holdings.total
                let line = store.cardsDue > 0
                    ? String(localized: "\(store.format(total)); the cards due take \(store.format(store.cardsDue)), leaving \(store.format(store.leftAfterCards)) of cash.")
                    : String(localized: "\(store.format(total)), with no card due this round.")
                return (line, String(localized: "From Home · Money you have"))
            case .spentThisMonth:
                let now = store.spending(in: store.thisMonth), last = store.spending(in: store.lastMonth)
                return (String(localized: "\(store.format(now)) so far this month, business and personal; last month was \(store.format(last)). Stock you bought is not in it."),
                        String(localized: "From Reports · Expenses"))
            case .nextPayment:
                let d = store.paymentsDue.first { $0.amount < 0 }
                let next = d.map(store.nextPaymentLine)
                            ?? String(localized: "Nothing is due before the cards' next debit.")
                // What Home warns about is said here too, with the move.
                return ([next, store.cardRoundLine].compactMap { $0 }.joined(separator: " "),
                        String(localized: "From your cards and Money › Fixed costs"))
            case .netWorth:
                let w = store.netWorth
                return (String(localized: "\(store.format(w.total)): \(store.format(w.assets)) you have less \(store.format(w.liabilities)) you owe."),
                        String(localized: "From Net worth"))
            }
        }
    }
}

// MARK: - Household

/// Share the book with a partner through iCloud. The sharing itself needs the
/// app's iCloud container, which is tied to the developer team; until that is
/// switched on, this screen keeps the choices and says so.
struct HouseholdView: View {
    @Environment(Store.self) private var store
    @State private var h = Household()
    @FocusState private var nameFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                Text("One book on two devices, through iCloud").font(Organic.caption).foregroundStyle(Organic.n600)
                if !CloudSync.isEnabled {
                    Banner(text: "Sharing with a partner is not available in this version yet. The choices here are kept for when it is.",
                           symbol: "icloud.slash", tone: .warn)
                }
                Card {
                    // Saved when the name is done, not on each letter: a save
                    // writes the whole book.
                    FormField("Partner’s name", text: $h.partnerName)
                        .focused($nameFocused)
                        .onSubmit { store.setHousehold(h) }
                    Text(h.partnerState.isEmpty ? String(localized: "Not invited yet") : h.partnerStatus)
                        .font(Organic.caption).foregroundStyle(Organic.n600).padding(.top, 4)
                }
                ListHeading(title: "What they see")
                Card(padding: .list) {
                    ForEach(Array(store.accountNames.enumerated()), id: \.element) { i, name in
                        ToggleRow(title: Text(verbatim: name),
                                  isOn: Binding(get: { h.sharedAccounts.contains(name) },
                                                set: { on in if on { h.sharedAccounts.append(name) } else { h.sharedAccounts.removeAll { $0 == name } } }))
                            .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    }
                    ToggleRow(title: Text("Salary and bills in Money › Fixed costs"), isOn: $h.shareBills)
                        .overlay(alignment: .top) { if !store.accountNames.isEmpty { Hairline() } }
                }
                if CloudSync.isEnabled {
                    HelpText("Shared through your own iCloud. Each transaction says who added it.")
                }
                // Every choice above is kept as it is made, as on the other
                // Settings pages; the one button left is the invitation.
                if CloudSync.isEnabled {
                    PrimaryButton(title: "Invite by message") {
                        if !h.partnerName.isEmpty && h.partnerState.isEmpty { h.partnerState = "invited" }
                        store.setHousehold(h)
                    }
                }
            }
            .padding(Organic.Space.gutter)
            .readableWidth()
        }
        .background(Organic.bg)
        .pageTitle("Household")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { h = store.household }
        // A switch is kept the moment it moves; the name when its field is left.
        .onChange(of: h) { old, new in
            if old.partnerName == new.partnerName, new != store.household { store.setHousehold(new) }
        }
        .onChange(of: nameFocused) { _, focused in
            if !focused, h != store.household { store.setHousehold(h) }
        }
        .onDisappear { if h != store.household { store.setHousehold(h) } }
    }
}

extension Household {
    /// The stored state is a key ("invited"), kept as written so old books
    /// decode; this is what it says on screen.
    var partnerStatus: String {
        switch partnerState {
        case "invited": String(localized: "Invited · waiting for them to accept")
        case "joined": String(localized: "Sharing the book")
        default: partnerState
        }
    }
}
