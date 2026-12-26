import SwiftUI

// Organic design system — the shared components, one file per family:
// Containers, Buttons, Selection, Fields, DataDisplay, Layout. Every screen is
// built from these; a view file does not draw its own capsule, field, tag,
// divider or label-over-value pair. If a screen needs a variant, the variant is
// added here with a name, not inlined there. See design.md.

// MARK: - Containers

/// White card with a thin border (raised grey in dark). Every list block in the app sits in one of these.
struct Card<Content: View>: View {
    /// Standard for prose and forms; `.list` trims the vertical padding because
    /// rows carry their own.
    enum Padding { case standard, list, none }

    var fill: Color = Organic.n100
    var padding: Padding = .standard
    @ViewBuilder var content: Content

    private var insets: EdgeInsets {
        switch padding {
        case .standard: return EdgeInsets(top: Organic.Space.card, leading: Organic.Space.card, bottom: Organic.Space.card, trailing: Organic.Space.card)
        case .list: return EdgeInsets(top: 0, leading: Organic.Space.card, bottom: 0, trailing: Organic.Space.card)
        case .none: return EdgeInsets()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(insets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: Organic.rCard, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Organic.rCard, style: .continuous)
                .stroke(fill == Organic.n100 ? Organic.n300 : .clear, lineWidth: Organic.stroke))
    }
}

/// A block inside a card: a form group, a nested list, a callout.
struct InnerBlock<Content: View>: View {
    var fill: Color = Organic.surface
    var padding: CGFloat = Organic.Space.l
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: Organic.Space.m) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: Organic.rInner, style: .continuous))
    }
}

/// Whether the form in a `ListDetail`'s right column holds a change the book
/// does not, as its `SheetScaffold(isDirty:)` says. Picking another row
/// replaces the form, so a list reads this with `.onPreferenceChange` and
/// asks "Discard changes?" before opening the next row.
struct PaneDirtyKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Wraps a form in the app's sheet chrome: Close on the left, a Done
/// above the keyboard so number pads cannot trap it open. `leading` puts a
/// different way out in Close's place where closing is not what the user
/// wants next; `trailing` adds a second way out on the right ("Retake"
/// beside Close on a scanned receipt), and asks first like Close does.
///
/// `isDirty` is true once the form holds something the book does not
/// (`FormBaseline`). Then a swipe down no longer throws it away, and Close,
/// the swipe, `leading` and `trailing` ask "Discard changes?" first: a half-typed
/// item or card used to vanish with a brush of the thumb.
struct SheetScaffold<Content: View>: View {
    private let title: Text
    private var leading: (title: LocalizedStringKey, action: () -> Void)?
    private var trailing: (title: LocalizedStringKey, action: () -> Void)?
    /// How wide the form may grow on an iPad. A form with a picture beside
    /// its fields (Check and save) asks for more than one column's width.
    private var maxWidth: CGFloat = 680
    private var isDirty = false
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closePane) private var closePane
    /// A focused `MoneyField` brings its own keyboard row, ending in `=`, which
    /// does what Done does. Two dismiss buttons on one row would be a puzzle.
    @State private var moneyFieldFocused = false
    /// The way out the user took, held while "Discard changes?" is up.
    @State private var leaving: Leaving?
    /// The sheet's own width: a page-size sheet on a foldable's inner screen
    /// reports compact, so `readableWidth` alone would let the form run 900 pt.
    @State private var sheetWidth: CGFloat?

    private struct Leaving: Identifiable {
        let id = UUID()
        let go: () -> Void
    }

    /// A sheet the app named: "New wallet", "Card details".
    init(title: LocalizedStringKey, leading: (LocalizedStringKey, () -> Void)? = nil,
         trailing: (LocalizedStringKey, () -> Void)? = nil, maxWidth: CGFloat = 680,
         isDirty: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = Text(title)
        self.maxWidth = maxWidth
        self.isDirty = isDirty
        self.leading = leading.map { (title: $0.0, action: $0.1) }
        self.trailing = trailing.map { (title: $0.0, action: $0.1) }
        self.content = content()
    }
    /// A sheet named after the thing it edits — a wallet, a person, a month.
    /// That name is the user's or the calendar's, so it is shown as written.
    init(verbatimTitle: String, isDirty: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = Text(verbatim: verbatimTitle); self.isDirty = isDirty; self.content = content()
    }

    var body: some View {
        Group {
            if let closePane { pane(close: closePane) } else { sheet }
        }
        .interactiveDismissDisabled(isDirty)
        // In a `ListDetail` pane the list can replace the form without
        // passing Close; it reads this to ask "Discard changes?" first.
        .preference(key: PaneDirtyKey.self, value: closePane != nil && isDirty)
    }

    /// Every way out of the form passes here: straight out when nothing was
    /// changed, through the question when something was.
    private func leave(_ go: @escaping () -> Void) {
        if isDirty { leaving = Leaving(go: go) } else { go() }
    }

    /// The question hangs off the way out, so on a wide screen it points at
    /// Close, whichever way the user tried to leave.
    private func closeButton(_ close: @escaping () -> Void) -> some View {
        Group {
            if let leading { Button(leading.title) { leave(leading.action) } } else { Button("Close") { leave(close) } }
        }
        .confirmationDialog("Discard changes?",
                            isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
                            titleVisibility: .visible, presenting: leaving) { way in
            Button("Discard", role: .destructive) { way.go() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    /// The same form in a wide screen's right column (`ListDetail`): no
    /// navigation bar of its own, so its title and Close sit on a row of
    /// their own above the form. The row stays put while the form scrolls,
    /// as a sheet's bar does: inside the scroll view a long editor scrolled
    /// its only way out off the top.
    private func pane(close: @escaping () -> Void) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.row) { content }
                .padding(.horizontal, Organic.Space.gutter)
                .padding(.bottom, Organic.Space.gutter)
                .readableWidth(maxWidth)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ZStack {
                title.font(Organic.title).lineLimit(1)
                HStack {
                    closeButton(close)
                    Spacer()
                    if let trailing { Button(trailing.title) { leave(trailing.action) } }
                }
                .font(Organic.body).foregroundStyle(Organic.accent)
            }
            .padding(Organic.Space.gutter)
            .readableWidth(maxWidth)
            .background(Organic.bg)
        }
        .background(Organic.bg)
        .scrollDismissesKeyboard(.interactively)
    }

    private var sheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Organic.Space.row) { content }
                    .padding(Organic.Space.gutter)
                .readableWidth(maxWidth)
                .modifier(CapsWideSheet(sheetWidth: sheetWidth, maxWidth: maxWidth))
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sheetWidth = $0 }
            // Behind the keyboard too: its rounded corners and the strip over
            // it showed the system's white under the form's grey.
            .background { Organic.bg.ignoresSafeArea(.all) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .onPreferenceChange(MoneyFieldFocusKey.self) { moneyFieldFocused = $0 }
            .background(DismissAttempt(isActive: isDirty) { leave { dismiss() } })
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { closeButton { dismiss() } }
                if let trailing {
                    ToolbarItem(placement: .topBarTrailing) { Button(trailing.title) { leave(trailing.action) } }
                }
                if !moneyFieldFocused {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { KeyboardDismiss.now() }
                    }
                }
            }
        }
    }
}

/// A sheet measured wider than its form's cap holds the form to the cap,
/// centred, whatever size class it reports. Narrower sheets are untouched.
private struct CapsWideSheet: ViewModifier {
    let sheetWidth: CGFloat?
    let maxWidth: CGFloat
    func body(content: Content) -> some View {
        if let sheetWidth, sheetWidth > maxWidth {
            content.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

/// What a form held once it was filled in, so it can tell whether anything
/// was changed since — `SheetScaffold(isDirty:)`. A change typed back to what
/// it was is no change. Nothing is dirty before `mark` runs.
struct FormBaseline: Equatable {
    private var start: [AnyHashable]?

    /// Takes the form's values as they stand, after it was filled in.
    mutating func mark(_ values: [AnyHashable]) { start = values }

    /// Whether `values` differ from what was marked.
    func isDirty(_ values: [AnyHashable]) -> Bool {
        guard let start else { return false }
        return start != values
    }
}

/// Hears a swipe down that `interactiveDismissDisabled` refused. SwiftUI keeps
/// the swipe from closing a sheet but says nothing about it, so the sheet's
/// own delegate is wrapped: every call still reaches it, and the refused one
/// also reaches `onAttempt`, which asks "Discard changes?".
private struct DismissAttempt: UIViewControllerRepresentable {
    var isActive: Bool
    var onAttempt: () -> Void

    func makeCoordinator() -> Proxy { Proxy() }
    func makeUIViewController(context: Context) -> UIViewController { Probe(proxy: context.coordinator) }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        context.coordinator.onAttempt = isActive ? onAttempt : nil
        if isActive { (controller as? Probe)?.install() }
    }

    final class Probe: UIViewController {
        let proxy: Proxy
        init(proxy: Proxy) { self.proxy = proxy; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { nil }

        /// The sheet's presentation controller, read off the controller that
        /// was presented. Asked of a controller inside it, UIKit makes that
        /// controller a new one of its own, which no swipe ever reaches.
        func install() {
            var top: UIViewController = self
            while let parent = top.parent { top = parent }
            guard top.presentingViewController != nil,
                  let presentation = top.presentationController,
                  presentation.delegate !== proxy else { return }
            proxy.original = presentation.delegate
            presentation.delegate = proxy
        }
    }

    final class Proxy: NSObject, UIAdaptivePresentationControllerDelegate {
        weak var original: UIAdaptivePresentationControllerDelegate?
        var onAttempt: (() -> Void)?
        private var keyboardUp = false
        private var keyboardLeft = Date.distantPast

        override init() {
            super.init()
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(keyboardShows), name: UIResponder.keyboardWillShowNotification, object: nil)
            center.addObserver(self, selector: #selector(keyboardHides), name: UIResponder.keyboardWillHideNotification, object: nil)
        }
        @objc private func keyboardShows() { keyboardUp = true }
        @objc private func keyboardHides() { keyboardUp = false; keyboardLeft = .now }

        override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || (original?.responds(to: selector) ?? false)
        }
        override func forwardingTarget(for selector: Selector!) -> Any? {
            (original?.responds(to: selector) ?? false) ? original : nil
        }
        func presentationControllerShouldDismiss(_ presentation: UIPresentationController) -> Bool {
            return onAttempt == nil && (original?.presentationControllerShouldDismiss?(presentation) ?? true)
        }
        func presentationControllerDidAttemptToDismiss(_ presentation: UIPresentationController) {
            original?.presentationControllerDidAttemptToDismiss?(presentation)
            // At the top of a form the pull that puts the keyboard away is
            // also a pull on the sheet. It meant the keyboard; the next one,
            // with nothing up, asks. The keyboard may have gone a moment
            // before the sheet hears of the pull.
            if keyboardUp || Date.now.timeIntervalSince(keyboardLeft) < 0.7 { KeyboardDismiss.now(); return }
            onAttempt?()
        }
    }
}

/// Bubbles "a MoneyField has the keyboard" up to whatever draws the Done
/// button, so the two keyboard rows never appear together.
struct MoneyFieldFocusKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

enum KeyboardDismiss {
    #if SHARE_EXTENSION
    /// An extension has no `UIApplication.shared`; the share sheet's controller
    /// sets this to end editing on its own view.
    @MainActor static var endEditing: () -> Void = {}
    @MainActor static func now() { endEditing() }
    #else
    static func now() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }
    #endif
}

// MARK: - Headers

/// Section header outside a card, with the round + that opens an inline form.
struct SectionHeader: View {
    /// nil where the page is already named after its one list ("Places you
    /// sell" in Settings): the line and the + are all there is to say.
    var title: LocalizedStringKey? = nil
    var subtitle: LocalizedStringKey? = nil
    /// A subtitle already formatted (dates, figures), shown as written.
    var detail: String? = nil
    var isOpen: Bool = false
    var onAdd: (() -> Void)? = nil
    var body: some View {
        // The + stands beside both lines, so the subtitle sits right under
        // its title instead of under the button's height.
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                if let title { Text(title).font(Organic.title) }
                if let subtitle {
                    Text(subtitle).font(Organic.caption).foregroundStyle(Organic.n600)
                } else if let detail {
                    Text(verbatim: detail).font(Organic.caption).foregroundStyle(Organic.n600)
                }
            }
            Spacer()
            if let onAdd { AddButton(isOpen: isOpen, action: onAdd) }
        }
        .padding(.horizontal, 2)
    }
}

/// Title and help line at the top of a *form* card (Backup, General, Selling).
/// It never carries a +: anything you can add to is a list section, and a
/// list section's header is a `SectionHeader` outside the card, so every list
/// in the app has its title and its + in the same place.
struct CardHeader: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Organic.title)
            if let subtitle {
                Text(subtitle).font(Organic.caption).foregroundStyle(Organic.n600)
            }
        }
    }
}
