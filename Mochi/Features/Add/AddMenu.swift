import SwiftUI

/// The ⊕ over the four tabs. Buying and selling are what the app is for, so
/// they are one tap from anywhere; an expense and a receipt sit under them.
struct FloatingAddButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(Organic.icon)
                .frame(width: 56, height: 56)
                .background(Organic.accentFill, in: Circle())
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Buy or sell")
    }
}

extension View {
    /// Floats the ⊕ at the foot of a tab's root and leaves room under its
    /// content. Put on the root inside its `NavigationStack`, so a pushed page
    /// does not have it, and never on a sheet.
    func addButton(_ place: AddButtonPlace = .screen) -> some View { modifier(AddButtonOverlay(place: place)) }
}

/// Where the ⊕ stands. On a wide screen a thing or a transaction open in the
/// right column is a page like any pushed one: the button moves over to the
/// list, or it sat on the page's figures and its Done.
enum AddButtonPlace: Equatable {
    case screen
    /// At the end of a `ListDetail` list this wide.
    case list(CGFloat)
    case hidden
}

private struct AddButtonOverlay: ViewModifier {
    let place: AddButtonPlace
    @Environment(Router.self) private var router
    @State private var typing = false
    private var listWidth: CGFloat? { if case .list(let w) = place { w } else { nil } }
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // The inset rides up on the keyboard, where the button would
                // sit over the field being typed in.
                if !typing, place != .hidden {
                    FloatingAddButton { router.add = .menu }
                        .padding(.horizontal, Organic.Space.gutter)
                        .padding(.vertical, Organic.Space.m)
                        .frame(maxWidth: listWidth ?? .infinity, alignment: .trailing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}

/// What the ⊕ opens: two big ways in, then two quiet ones.
struct AddMenu: View {
    /// Closes this sheet, then does the thing: what follows is a sheet or the
    /// camera, and one cannot be raised while this one is going away.
    let choose: (@escaping (Router) -> Void) -> Void
    @ScaledMetric(relativeTo: .body) private var iconHeight: CGFloat = 28

    var body: some View {
        // Scrolls only when it must: at the largest text the four ways in are
        // taller than the sheet opens.
        ScrollView {
            VStack(alignment: .leading, spacing: Organic.Space.l) {
                HStack(spacing: Organic.Space.m) {
                    big("Buy", "Something you bought to sell", "cart") { $0.add = .buy }
                    big("Sell", "Something from your stock", "tag") { $0.add = .sell(nil) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Card(padding: .list) {
                    quiet(String(localized: "Add an expense"), "pencil") { $0.capture = .type }
                    quiet(String(localized: "Scan a receipt"), "text.viewfinder") { $0.capture = .scan }
                        .overlay(alignment: .top) { Hairline() }
                }
            }
            .padding(Organic.Space.gutter)
            .padding(.top, Organic.Space.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Organic.bg)
        .presentationDetents([.height(300), .medium])
        .presentationDragIndicator(.visible)
    }

    private func big(_ title: LocalizedStringKey, _ sub: LocalizedStringKey, _ symbol: String,
                     _ go: @escaping (Router) -> Void) -> some View {
        Button { choose(go) } label: {
            Card {
                VStack(alignment: .leading, spacing: 6) {
                    // One height for both: the cart is taller than the tag, and
                    // "Sell" sat lower than "Buy" beside it.
                    Image(systemName: symbol).font(Organic.icon).foregroundStyle(Organic.accent)
                        .frame(height: iconHeight)
                    Text(title).font(Organic.title)
                    Text(sub).font(Organic.caption).foregroundStyle(Organic.n600).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private func quiet(_ title: String, _ symbol: String, _ go: @escaping (Router) -> Void) -> some View {
        Button { choose(go) } label: {
            ListRow(title: title, mark: LeadMark(glyph: .symbol(symbol), tint: Organic.n200, ink: Organic.n700), chevron: true)
        }
        .buttonStyle(.plain)
    }
}
