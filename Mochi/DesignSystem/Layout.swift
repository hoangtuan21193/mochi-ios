import SwiftUI
import UIKit

// MARK: - Layout

/// Wrapping row of chips.
struct FlowRow: Layout {
    var spacing: CGFloat = 5
    /// Bounds arrive rounded to the pixel, so a row measured exactly as wide
    /// as its chips can come back a hair narrower and drop the last chip
    /// (the last one fell to a second row whenever a wider one was picked).
    static let slack: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxWidth + Self.slack { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += s.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, s.height)
        }
        // Asked for its ideal width (`.fixedSize()`), it is one row as wide as
        // its chips; an infinite width here crashes the placement.
        return CGSize(width: maxWidth.isFinite ? maxWidth : widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX + Self.slack { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
    }
}

/// Wraps a list row so it reads as tappable and carries its separator.
struct RowButton<Label: View>: View {
    var first: Bool = false
    /// Tinted cards (the point wallets' a100) need a tinted separator.
    var hairline: Color = Organic.n200
    /// Off for a `ListRow`, which carries its own padding: twice over, a
    /// one-line row stood 84 pt tall.
    var padded = true
    let action: () -> Void
    @ViewBuilder var label: Label
    var body: some View {
        Button(action: action) {
            label
                .padding(.vertical, padded ? Organic.Space.row : 0)
                .overlay(alignment: .top) { if !first { Hairline(color: hairline) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Organic.text)
    }
}

// MARK: - Swiping a row

extension View {
    /// One action a row can be swiped right for, when it is the only thing
    /// the row could need: To review's "Looks right", which takes a guess as
    /// it stands. The row slides over a soft green strip that names the
    /// action, and lets go of it past `SwipeAction.reach`; short of that it
    /// springs back and nothing happens. `enabled: false` leaves the row as
    /// it was, so a row with a gap in it cannot be swiped through. VoiceOver
    /// reads it as one of the row's actions. Rows live in cards in a
    /// `ScrollView`, not a `List`, so `swipeActions` does not reach them.
    func swipeAction(_ label: LocalizedStringKey, symbol: String, enabled: Bool = true,
                     perform action: @escaping () -> Void) -> some View {
        modifier(SwipeAction(label: label, symbol: symbol, enabled: enabled, action: action))
    }
}

struct SwipeAction: ViewModifier {
    let label: LocalizedStringKey
    let symbol: String
    let enabled: Bool
    let action: () -> Void
    /// How far the row has to travel before letting go does the action.
    static let reach: CGFloat = 110
    @State private var offset: CGFloat = 0

    private var armed: Bool { offset >= Self.reach }

    func body(content: Content) -> some View {
        if enabled {
            content
                .background(Organic.n100)
                .offset(x: offset)
                .background(alignment: .leading) {
                    if offset > 0 {
                        Label { Text(label) } icon: { Image(systemName: symbol) }
                            .font(Organic.row)
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(armed ? Organic.s800 : Organic.n600)
                            .padding(.leading, Organic.Space.l)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .background(armed ? Organic.s200 : Organic.n200)
                    }
                }
                .clipped()
                .sensoryFeedback(.impact(weight: .light), trigger: armed) { _, now in now }
                .modifier(SidewaysDrag(moved: { offset = max(0, $0) }, ended: { finished in
                    let doIt = finished && armed
                    withAnimation(.snappy(duration: 0.25)) { offset = 0 }
                    if doIt { action() }
                }))
                .accessibilityAction(named: Text(label), action)
        } else {
            content
        }
    }
}

/// A rightward drag that never takes a vertical one from the page. On iOS 18
/// a UIKit pan that only begins when the finger moves sideways, which also
/// cancels the row's tap; a SwiftUI `DragGesture` on a button in a scroll
/// view was cut off part-way and then let the tap through. iOS 17 keeps the
/// `DragGesture`, judged sideways on its first movement.
private struct SidewaysDrag: ViewModifier {
    let moved: (CGFloat) -> Void
    let ended: (Bool) -> Void
    @State private var sideways: Bool?

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(SidewaysPan(moved: moved, ended: ended))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { v in
                        if sideways == nil { sideways = v.translation.width > abs(v.translation.height) * 1.5 }
                        if sideways == true { moved(v.translation.width) }
                    }
                    .onEnded { _ in
                        let was = sideways == true
                        sideways = nil
                        if was { ended(true) }
                    }
            )
        }
    }
}

@available(iOS 18.0, *)
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let moved: (CGFloat) -> Void
    let ended: (Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .changed: moved(pan.translation(in: pan.view).x)
        case .ended: ended(true)
        case .cancelled, .failed: ended(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Rightward and mostly sideways, or the page scrolls instead.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return v.x > 0 && v.x > abs(v.y) * 1.5
        }
    }
}

// MARK: - Wide screens

/// Two columns where the page is wide enough for them (an iPad, the inner
/// screen of a foldable held sideways), one where it is not. The width the
/// columns measure decides (`Organic.twoColumnsFrom`), with the size class
/// as a gate and as the stand-in before the first measure — never the
/// device: an iPad in Split View is compact again and gets the phone's
/// column, and a foldable's inner screen upright, regular but about 640 pt,
/// gets one column too (D6). Where a parent measured the width
/// (`\.paneWidth`: a `ListDetail` column, a measured sheet) that width
/// decides alone, because a page-size sheet on a foldable's inner screen
/// reports compact while it is 900 pt wide. The leading column is what
/// needs doing now; the trailing one is what comes next and the overview.
struct AdaptiveColumns<Leading: View, Trailing: View>: View {
    var spacing: CGFloat = Organic.Space.l
    /// How wide the leading column is where there are two; nil is half. Money
    /// gives it its list's width, so its switch stands still between parts.
    var leadingWidth: CGFloat? = nil
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        TwoColumnsByWidth {
            // Each column at its own natural height: without it a box that
            // fills its row (a boxed `Metric`) grew to the taller column's
            // height, and rows in the other were squeezed to one line.
            HStack(alignment: .top, spacing: Organic.Space.card) {
                VStack(alignment: .leading, spacing: spacing) { leading }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: leadingWidth, maxWidth: leadingWidth ?? .infinity, alignment: .top)
                VStack(alignment: .leading, spacing: spacing) { trailing }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
            .environment(\.inTwoColumns, true)
        } narrow: {
            VStack(alignment: .leading, spacing: spacing) {
                leading
                trailing
            }
            .environment(\.inTwoColumns, false)
        }
    }
}

/// `wide` where the space this is given measures two columns' worth, `narrow`
/// where it does not: the one rule `AdaptiveColumns` follows, for a screen
/// whose narrow form is not just its columns stacked (only `AdaptiveColumns` uses it now). The width is what the parent
/// offers, so the choice never feeds back into it.
struct TwoColumnsByWidth<Wide: View, Narrow: View>: View {
    @ViewBuilder var wide: Wide
    @ViewBuilder var narrow: Narrow
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.paneWidth) private var paneWidth
    @Environment(\.twoColumnsFrom) private var paneFrom
    @State private var width: CGFloat?

    var body: some View {
        Group {
            if Self.splits(sizeClass, paneWidth: paneWidth, paneFrom: paneFrom, width: width) { wide } else { narrow }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// In a `ListDetail`'s right column the screen is regular but the column
    /// may be a phone's width and a half; two columns start at 720 there, and
    /// at 600 in a measured sheet (`twoColumnsFrom`). Elsewhere the size class
    /// must say regular and the columns' own width reach
    /// `Organic.twoColumnsFrom`; before it is measured the size class stands in.
    static func splits(_ sizeClass: UserInterfaceSizeClass?, paneWidth: CGFloat?, paneFrom: CGFloat, width: CGFloat?) -> Bool {
        if let paneWidth { return paneWidth >= paneFrom }
        return sizeClass == .regular && (width ?? Organic.twoColumnsFrom) >= Organic.twoColumnsFrom
    }
}

private struct InTwoColumnsKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Whether the nearest `AdaptiveColumns` is showing two columns; false
    /// outside one.
    var inTwoColumns: Bool {
        get { self[InTwoColumnsKey.self] }
        set { self[InTwoColumnsKey.self] = newValue }
    }
}

extension View {
    /// A part of an `AdaptiveColumns` that sits in one column when it splits
    /// and somewhere else when it does not: written in both places, it is
    /// drawn in the one that matches. Read top to bottom the phone's order
    /// stays as it was, and the split screen moves the part across to even
    /// the columns out — Home's capture buttons under the tiles, Spending's
    /// list beside its chart. Without it the trailing column ended half way
    /// down while the leading one ran on.
    func onlyWhen(twoColumns: Bool) -> some View { modifier(OnlyWhenColumns(two: twoColumns)) }
}

private struct OnlyWhenColumns: ViewModifier {
    let two: Bool
    @Environment(\.inTwoColumns) private var inTwoColumns
    func body(content: Content) -> some View {
        if inTwoColumns == two { content }
    }
}

extension View {
    /// A list or a form on a wide screen: no wider than reads well, centred.
    /// A line of figures stretched across an iPad puts the amount a hand's
    /// width from its label. Nothing changes on a phone.
    func readableWidth(_ width: CGFloat = 680) -> some View {
        modifier(ReadableWidth(width: width))
    }
}

private struct ReadableWidth: ViewModifier {
    let width: CGFloat
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.paneWidth) private var paneWidth
    func body(content: Content) -> some View {
        // A measured sheet wider than the cap is capped even where it reports
        // compact (a page-size sheet on a foldable's inner screen).
        if sizeClass == .regular || (paneWidth ?? 0) > width {
            content.frame(maxWidth: width).frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

// MARK: - List and detail

private struct ClosePaneKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }
private struct PaneWidthKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
private struct TwoColumnsFromKey: EnvironmentKey { static let defaultValue: CGFloat = 720 }

extension EnvironmentValues {
    /// How the form in a `ListDetail`'s right column closes. nil in a sheet,
    /// where the sheet's own dismiss does it; a form that ends itself (Save,
    /// Delete) asks this first.
    var closePane: (() -> Void)? {
        get { self[ClosePaneKey.self] }
        set { self[ClosePaneKey.self] = newValue }
    }
    /// The width of the `ListDetail` column a view is in; nil outside one.
    var paneWidth: CGFloat? {
        get { self[PaneWidthKey.self] }
        set { self[PaneWidthKey.self] = newValue }
    }
    /// The measured width at which `AdaptiveColumns` turns into two columns:
    /// 720 in a `ListDetail` column, where the list beside it already gives
    /// the screen two; 600 in a measured sheet (`measuresPaneWidth`), which is
    /// the only column on screen. A page-size sheet on a foldable's inner
    /// screen is about 650 pt wide and stayed one column at 720, a phone's
    /// form stretched across a screen built for two (decision #41).
    var twoColumnsFrom: CGFloat {
        get { self[TwoColumnsFromKey.self] }
        set { self[TwoColumnsFromKey.self] = newValue }
    }
}

/// A wide screen's list and the row it opened, side by side (decision #41):
/// the list keeps its place while rows are looked at one after another, as
/// in Mail. Each column scrolls on its own. Only where `ListDetail.splits`
/// says so: regular width that measures `Organic.listDetailFrom` or more.
/// Narrower (a phone, a foldable's inner screen upright) the row opens as a
/// sheet or a push, from the same selection, so folding, unfolding or turning
/// the screen keeps what was open.
struct ListDetail<List: View, Detail: View>: View {
    @ViewBuilder var list: List
    @ViewBuilder var detail: Detail

    var body: some View {
        GeometryReader { g in
            let listWidth = Self.listWidth(for: g.size.width)
            HStack(spacing: 0) {
                list.frame(width: listWidth)
                    .environment(\.paneWidth, listWidth)
                    .environment(\.twoColumnsFrom, 720)
                Rectangle().fill(Organic.n200).frame(width: Organic.stroke)
                detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .environment(\.paneWidth, g.size.width - listWidth - Organic.stroke)
                    .environment(\.twoColumnsFrom, 720)
            }
        }
    }
}

extension ListDetail {
    /// Whether a screen `width` wide shows the list and the row side by side.
    /// The size class alone said yes on a foldable's inner screen upright,
    /// where each column was narrower than the phone's one; the width the
    /// screen measures decides, never the model. Before the first measure the
    /// size class stands in.
    static func splits(_ sizeClass: UserInterfaceSizeClass?, width: CGFloat?) -> Bool {
        sizeClass == .regular && (width ?? Organic.listDetailFrom) >= Organic.listDetailFrom
    }

    /// The list's share of the width. At 460 pt a row with a trailing figure
    /// wrapped its name and the chips were cut, so the list was narrower than
    /// the phone's own; it now runs to 540 pt. Under 1000 pt (a foldable's
    /// inner screen upright, an iPad upright) the detail can never reach the
    /// 720 pt of two columns, so the list takes up to 58% — half a screen
    /// still wrapped shop names at 924 pt — and leaves the detail 380 pt, never
    /// less than half. Wider, the detail keeps the 720 pt it needs wherever a
    /// 460 pt list left it that, so an iPad's detail does not fall to one column.
    /// The line between the two comes out of the list, not out of the 720.
    static func listWidth(for width: CGFloat) -> CGFloat {
        let share = width < 1000 ? max(width * 0.5, min(width * 0.58, width - 380)) : width * 0.42
        let list = min(max(share, 360), 540)
        let line = Organic.stroke
        if width - line - list < 720, width - 460 >= 720 { return width - line - 720 }
        return list
    }
}

/// A `ListDetail` screen's name, drawn as the first row of its list column,
/// with the screen's own buttons at its end (`actions`: Transactions' scan,
/// search and statement; Stock's menu). The bar is hidden
/// there (`listDetailTitle`), as on Home: on a foldable's inner screen its
/// items stood in the system's strip at the far right edge, a screen's width
/// from the list they act on, and under one bar the large title followed
/// the detail's scroll view. Here both scroll with the list alone.
struct ListDetailHeading<Actions: View>: View {
    let title: LocalizedStringKey
    let actions: Actions
    init(_ title: LocalizedStringKey, @ViewBuilder actions: () -> Actions) {
        self.title = title; self.actions = actions()
    }
    var body: some View {
        HStack(alignment: .center, spacing: Organic.Space.s) {
            Text(title).font(Organic.screenTitle).foregroundStyle(Organic.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            actions
        }
        // As tall as its buttons where it has none too: Money's switch under
        // it stays where it was from one part to the next.
        .frame(minHeight: 44)
        .padding(.horizontal, Organic.Space.gutter)
        .padding(.top, Organic.Space.s)
        .padding(.bottom, Organic.Space.l)
    }
}

extension ListDetailHeading where Actions == EmptyView {
    init(_ title: LocalizedStringKey) { self.init(title) { EmptyView() } }
}

extension View {
    /// The bar of a screen whose `ListDetail` is showing: hidden, as Home's
    /// is, for `ListDetailHeading` draws the name and the buttons at the head
    /// of the list. Elsewhere (a phone, the screen's other tab) the bar is
    /// left as it is, its buttons in the toolbar.
    func listDetailTitle(_ active: Bool) -> some View { modifier(ListDetailTitle(active: active)) }
}

private struct ListDetailTitle: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        // One view either way, never an `if` around the content: folding and
        // unfolding change `active`, and a second branch started the screen
        // over, closing the transaction that was open in it.
        content
            .toolbar(active ? .hidden : .automatic, for: .navigationBar)
            // With no bar nothing covers the status bar (an iPad's top
            // edge), and the list scrolled under the clock: a zero-height
            // inset whose background fills the safe area above it, as Home.
            .safeAreaInset(edge: .top, spacing: 0) {
                if active {
                    Color.clear.frame(maxWidth: .infinity).frame(height: 0).background(Organic.bg)
                }
            }
    }
}

extension View {
    /// A pushed page's own header at regular width: a back circle, the
    /// page's name and its buttons in one row held above the page, in place
    /// of the bar. On a foldable's inner screen the bar's back chevron and
    /// buttons stood in the system's strip at the far right edge, away from
    /// the page; here they sit where the page starts, as on Home. On a phone,
    /// and in a `ListDetail` column, the page keeps the bar (its own
    /// `navigationTitle` and toolbar), so set those as well.
    func pageHeader<Actions: View>(_ title: Text, @ViewBuilder actions: () -> Actions) -> some View {
        modifier(PageHeader(title: title, actions: actions()))
    }

    func pageHeader(_ title: Text) -> some View { pageHeader(title) { EmptyView() } }
}

private struct PageHeader<Actions: View>: ViewModifier {
    let title: Text
    let actions: Actions
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.paneWidth) private var paneWidth
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        if sizeClass == .regular, paneWidth == nil {
            content
                .toolbar(.hidden, for: .navigationBar)
                // A gap under the row: a page's subtitle sits 8 pt up into
                // where a large title ends (Card, Account), and here it was
                // cut by the row's background.
                .safeAreaInset(edge: .top, spacing: Organic.Space.m) {
                    HStack(alignment: .center, spacing: Organic.Space.s) {
                        IconButton(symbol: "chevron.left", label: "Back") { dismiss() }
                        title.font(Organic.screenTitle).foregroundStyle(Organic.text)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        actions
                    }
                    .padding(.horizontal, Organic.Space.gutter)
                    .padding(.vertical, Organic.Space.s)
                    .background(Organic.bg)
                }
        } else {
            content
        }
    }
}

/// The name of the page open in a `ListDetail`'s right column, on a row of
/// its own above the page, held there while the page scrolls. The bar above
/// both columns keeps the screen's name (Settings), so the page says its own
/// name here; it reads as the pane rows of a form (`SheetScaffold`) and a
/// belonging do, without their buttons.
struct PaneTitle: View {
    let title: LocalizedStringKey
    var body: some View {
        Text(title).font(Organic.title).foregroundStyle(Organic.text).lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(Organic.Space.gutter)
            .background(Organic.bg)
    }
}

extension View {
    /// A page's name in the navigation bar where it has the bar to itself
    /// (pushed on a phone), and nowhere in a `ListDetail` column: there the
    /// bar is the whole screen's, and a page's title set on it renamed the
    /// screen above the list beside it. The column shows `PaneTitle` instead.
    func pageTitle(_ title: LocalizedStringKey) -> some View { modifier(PageTitle(title: title)) }
}

private struct PageTitle: ViewModifier {
    let title: LocalizedStringKey
    @Environment(\.paneWidth) private var paneWidth
    func body(content: Content) -> some View {
        if paneWidth == nil { content.navigationTitle(title) } else { content }
    }
}

extension View {
    /// A row in a `ListDetail` list that is open in the right column.
    func openInDetail(_ open: Bool) -> some View {
        background {
            if open {
                RoundedRectangle(cornerRadius: Organic.rSmall).fill(Organic.n200)
                    .padding(.horizontal, -Organic.Space.m)
            }
        }
    }
}

extension View {
    /// A sheet whose form has two columns on an iPad (Check and save, a
    /// belonging, an import): the page size instead of the narrow form
    /// sheet, from iOS 18. On a phone it keeps its grabber: a long form
    /// that fills the screen still has to look like something to pull down.
    @ViewBuilder func wideSheet() -> some View {
        if #available(iOS 18, *) {
            outsidePane().presentationSizing(.page).presentationDragIndicator(.visible)
        } else {
            outsidePane().presentationDragIndicator(.visible)
        }
    }

    /// A one-column sheet that starts short and may grow past a screen
    /// (Import a statement: a file, then its rows). Where the presenter is
    /// wide (`wide`: its size class is regular) it opens half height and
    /// pulls up: a foldable's inner screen opened it full height with one
    /// small card at the top, and its sheets ignore a form-sheet size. On a
    /// phone it stays the full-height sheet; an iPad's form sheet ignores it.
    func formSheet(wide: Bool) -> some View {
        outsidePane().presentationDetents(wide ? [.medium, .large] : [.large])
    }

    /// A short form — a wallet, an owner, a channel — opens half height on a
    /// phone, so the screen it came from stays in sight, and pulls up to full
    /// height for the keyboard or a long list. An iPad's form sheet ignores it.
    func shortSheet() -> some View {
        outsidePane().presentationDetents([.medium, .large])
    }

    /// The content of a sheet: whatever presents it, it is not in a
    /// `ListDetail` column. A sheet inherits its presenter's environment, so a
    /// form opened from the right column took the pane's chrome (a red Close
    /// and no bar) and its Close shut the column under it as well. Every sheet
    /// raised from inside a pane goes through this; `wideSheet` and
    /// `shortSheet` already do.
    func outsidePane() -> some View {
        environment(\.closePane, nil).environment(\.paneWidth, nil)
    }
}

extension View {
    /// Tells the `AdaptiveColumns` inside how wide this is, for a sheet that
    /// may be a narrow form sheet or the page size: two columns only fit the
    /// latter, and start at 600 pt here (`twoColumnsFrom`).
    func measuresPaneWidth() -> some View { modifier(MeasuredPane()) }
}

private struct MeasuredPane: ViewModifier {
    @State private var width: CGFloat?
    func body(content: Content) -> some View {
        content
            .environment(\.paneWidth, width)
            .environment(\.twoColumnsFrom, 600)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}


extension View {
    /// A long two-column form (a belonging, Import belongings): the whole
    /// screen where the presenter is wide (regular width: an iPad, a
    /// foldable's inner screen), the usual sheet where it is not, so a phone
    /// and a foldable's outer screen are unchanged. The page-size sheet on
    /// the inner screen sideways left a third of it to the dimmed screen
    /// behind and squeezed the form's two columns into the rest; no sheet
    /// size asks for more (decision D4 of the inner-screen plan). The form
    /// keeps its Close, which asks before throwing anything away.
    func formCover<Item: Identifiable, Form: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Form) -> some View {
        modifier(FormCover(item: item, form: content))
    }

    func formCover<Form: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Form) -> some View {
        formCover(item: Binding(get: { isPresented.wrappedValue ? FormCoverToken() : nil },
                                set: { isPresented.wrappedValue = $0 != nil })) { _ in content() }
    }
}

private struct FormCoverToken: Identifiable { let id = 0 }

private struct FormCover<Item: Identifiable, Form: View>: ViewModifier {
    @Binding var item: Item?
    let form: (Item) -> Form
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// How the open form was presented, kept until it closes. Folding a
    /// foldable turns regular into compact: deciding afresh dismissed the
    /// cover and raised a new, empty form in a sheet, and what was typed was
    /// gone without a word (A1 of the inner-screen plan, rule 7).
    @State private var openedWide: Bool?
    func body(content: Content) -> some View {
        let wide = openedWide ?? (sizeClass == .regular)
        content
            .sheet(item: wide ? .constant(nil) : $item) { form($0).wideSheet() }
            .fullScreenCover(item: wide ? $item : .constant(nil)) { form($0).outsidePane() }
            .onChange(of: item == nil, initial: true) { _, closed in
                openedWide = closed ? nil : (openedWide ?? (sizeClass == .regular))
            }
    }
}
