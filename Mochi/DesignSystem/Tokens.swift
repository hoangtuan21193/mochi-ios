import SwiftUI

// Mochi design system — tokens. The single place a colour, font, radius or
// spacing value is allowed to be written as a number. Views use the names.
// See design.md for the rules; CLAUDE.md for what a change here must go through.
//
// The namespace is still called `Organic` so no view had to change its calls
// when the look did: a neutral ground, white cards with a thin border, ink
// text and one warm accent. Every colour has a light and a dark value and
// resolves against the trait of whatever draws it.

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// One colour for light and one for dark, resolved by the system.
    static func dynamic(_ light: String, _ dark: String) -> Color {
        Color(uiColor: UIColor.dynamic(light, dark))
    }
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if s.count == 6 { s += "ff" }
        let v = UInt32(s, radix: 16) ?? 0
        self.init(red: CGFloat((v >> 24) & 0xff) / 255,
                  green: CGFloat((v >> 16) & 0xff) / 255,
                  blue: CGFloat((v >> 8) & 0xff) / 255,
                  alpha: CGFloat(v & 0xff) / 255)
    }

    static func dynamic(_ light: String, _ dark: String) -> UIColor {
        let l = UIColor(hex: light), d = UIColor(hex: dark)
        return UIColor { $0.userInterfaceStyle == .dark ? d : l }
    }
}

enum Organic {

    // MARK: Colour roles

    /// The page.
    static let bg = Color.dynamic("F4F3F0", "111113")
    /// A block inside a card, a segmented track.
    static let surface = Color.dynamic("F0EEEA", "2A2A2F")
    /// Ink.
    static let text = Color.dynamic("18181B", "F2F1EE")
    /// The one primary action, the active tab, links.
    static let accent = Color.dynamic("C2461A", "F08A5D")
    /// The accent as a fill under white text: the same in both themes,
    /// because the lighter dark-mode accent is too pale for white on it.
    static let accentFill = Color.dynamic("C2461A", "C2461A")
    /// The chosen segment of a `SegmentedTabs`, raised above its track: white
    /// on light, a lighter grey on dark. `n100` read darker than the track in
    /// dark mode, so the choice looked inverted.
    static let raised = Color.dynamic("FFFFFF", "3A3A40")
    /// Information and stock: blue.
    static let accent2 = Color.dynamic("2361C9", "7AA7FF")

    // MARK: Neutral ramp — card to ink

    /// Cards.
    static let n100 = Color.dynamic("FFFFFF", "1C1C1F")
    /// Quiet fills: an unselected chip, a thumbnail, a track.
    static let n200 = Color.dynamic("F0EEEA", "2A2A2F")
    /// Card borders, hairlines.
    static let n300 = Color.dynamic("E4E2DD", "2C2C31")
    /// Field borders.
    static let n400 = Color.dynamic("D7D4CC", "3A3A40")
    /// Chevrons, disabled.
    static let n500 = Color.dynamic("9A98A0", "6E6C75")
    /// Secondary text.
    static let n600 = Color.dynamic("5F5E66", "A3A1AA")
    static let n700 = Color.dynamic("46454C", "C9C7CF")
    static let n800 = Color.dynamic("2E2D33", "E0DEE3")
    /// Ink, and the selected chip's fill.
    static let n900 = Color.dynamic("18181B", "F2F1EE")

    // MARK: Warm ramp — debt, money going out, destructive, the accent

    static let a100 = Color.dynamic("FBE9E1", "3A2118")
    static let a200 = Color.dynamic("F8D8C8", "4A2A1D")
    static let a300 = Color.dynamic("F0A988", "C97556")
    static let a400 = Color.dynamic("E57E55", "E08A66")
    static let a500 = Color.dynamic("D25E2E", "EE8B62")
    static let a600 = Color.dynamic("C2461A", "F08A5D")
    /// Owed, due, short: the red a figure is printed in.
    static let a700 = Color.dynamic("B3261E", "FF7A6E")
    static let a800 = Color.dynamic("8E1F18", "FF9A90")
    static let a900 = Color.dynamic("5C1510", "FFC5BE")

    // MARK: Green ramp — money in, settled, "cash covers it"

    static let s100 = Color.dynamic("E3F2E9", "16301F")
    static let s200 = Color.dynamic("C8E6D3", "1F4029")
    static let s300 = Color.dynamic("8FD1A9", "5FD394")
    static let s400 = Color.dynamic("5DB283", "5FD394")
    static let s500 = Color.dynamic("3A9464", "5FD394")
    static let s600 = Color.dynamic("2A8456", "5FD394")
    static let s700 = Color.dynamic("1E7A4A", "5FD394")
    static let s800 = Color.dynamic("14502F", "8BE3B0")
    static let s900 = Color.dynamic("0B3A20", "C2F0D5")

    // MARK: Information and caution

    /// Listed, goods bought ("not an expense"), a place you have been.
    static let info = Color.dynamic("2361C9", "7AA7FF")
    static let infoSoft = Color.dynamic("E6EEFB", "17243D")
    /// Text on `infoSoft`: darker than `info` so a whole sentence reads.
    static let infoInk = Color.dynamic("1D3A6E", "B9C8E6")
    /// A field the scan was not sure of; something to look at.
    static let warn = Color.dynamic("9A6400", "E9B64A")
    static let warnSoft = Color.dynamic("FFF4D6", "3A2E10")
    static let warnInk = Color.dynamic("5C3D00", "F2CF7E")
    /// Something that fails unless you act: a debit an account cannot pay.
    static let alertSoft = Color.dynamic("FBE4E1", "3A1A17")
    static let alertInk = Color.dynamic("8A1C14", "FFB4AB")

    /// Chart colours, in order. Each differs in lightness as well as hue, so
    /// two neighbours can be told apart without colour vision.
    static let chart: [Color] = [
        .dynamic("2F6FDB", "5B8DEF"), .dynamic("E0A21B", "E0A21B"), .dynamic("1F9E8F", "2BB8A6"),
        .dynamic("D9577E", "E77A9B"), .dynamic("3F8F3A", "5DB257"), .dynamic("7B61D6", "9B85EA"),
        .dynamic("B8B5AE", "7A7880"), .dynamic("8C6A43", "B99368"), .dynamic("0E7490", "38A3C4"),
    ]
    /// A month's gain in Profit's columns, and the part of it points paid —
    /// lighter in light mode, deeper in dark, so the two differ in lightness
    /// in both (the s-scale is one green in dark).
    static let chartGain = Color.dynamic("2A8456", "5FD394")
    static let chartGainPoints = Color.dynamic("8FD1A9", "2B6B47")
    static func chartColor(_ index: Int) -> Color { chart[((index % chart.count) + chart.count) % chart.count] }

    /// The receipt camera. Always dark, whatever the phone is set to: it sits
    /// over a live picture, and a white tray there would glare and hide the
    /// paper's edges.
    enum Camera {
        static let bg = Color(hex: "111113")
        /// The tray at the bottom: what was found, and the shutter.
        static let tray = Color(hex: "1C1C1F")
        /// Round buttons and the pill over the picture.
        static let control = Color.white.opacity(0.14)
        /// A found chip, a text button in the tray.
        static let chip = Color.white.opacity(0.10)
        static let ink = Color.white
        static let quiet = Color(hex: "B9B8BF")
        /// The tick on a field that has been read.
        static let found = Color(hex: "7FD4A3")
        /// The viewfinder corners and the outline round each line read.
        static let frame = Color(hex: "F0874F")
        static let trayRadius: CGFloat = 22
        /// The tray as a column beside the picture at regular width.
        static let trayWidth: CGFloat = 380
        static let controlSize: CGFloat = 44
        static let shutterSize: CGFloat = 72
    }

    // MARK: Type scale
    //
    // The system face throughout: it has every kana, kanji and Vietnamese tone
    // mark, and figures that line up (`monospacedDigit`). `.font(.system(size:))`
    // is not written outside this file.
    //
    // Every size follows the phone's text size (Dynamic Type, decision D3):
    // the figure below is the size at the default ("Large") and each token
    // grows and shrinks with the text style named beside it. The app root caps
    // it at `maxTextSize`, past which the hero figures and two-column rows no
    // longer fit a phone; the accessibility sizes above it read as that one.

    /// The largest text size the app draws at. Set once, at the root of the
    /// app and of the share sheet.
    static let maxTextSize = DynamicTypeSize.accessibility1

    /// A system-face font of `size` at the default text size that scales like
    /// `style`. SwiftUI has no `Font.system(size:relativeTo:)`, so the system
    /// face is asked for by the family name UIKit gives it, and `relativeTo:`
    /// scales it with the environment's `dynamicTypeSize` — so the cap above
    /// applies. A made-up name was tried: it scales too, but falls back to a
    /// face a few points narrower that ignores the weight.
    /// `DynamicTypeTests` holds that this draws exactly what `Font.system` did.
    static func scaled(_ size: CGFloat, _ weight: Font.Weight = .regular,
                       relativeTo style: Font.TextStyle) -> Font {
        Font.custom(systemFamily, size: size, relativeTo: style).weight(weight)
    }
    private static let systemFamily = UIFont.systemFont(ofSize: 12).familyName

    /// The one number a screen is about. At most one per screen.
    static let hero = scaled(36, .bold, relativeTo: .largeTitle).monospacedDigit()
    /// Screen titles.
    static let screenTitle = scaled(28, .bold, relativeTo: .title)
    /// Card titles, section headers, sheet headings.
    static let title = scaled(15, .semibold, relativeTo: .headline)
    /// A figure in a tile.
    static let statValue = scaled(20, .semibold, relativeTo: .title3).monospacedDigit()
    /// A glyph standing on its own at a screen's head or on a big tile
    /// button (Home's gear, Scan receipt): the size of a tile's figure.
    static let icon = scaled(20, relativeTo: .title3)
    /// Paragraph text, field text.
    static let body = scaled(14, relativeTo: .body)
    /// A list row's label.
    static let row = scaled(14, .medium, relativeTo: .body)
    /// A list row's figure; also every button label.
    static let rowValue = scaled(14, .semibold, relativeTo: .body).monospacedDigit()
    /// Secondary figures and chip text.
    static let value = scaled(13, relativeTo: .subheadline)
    static let valueStrong = scaled(13, .semibold, relativeTo: .subheadline)
    /// Help text, sublines.
    static let caption = scaled(12, relativeTo: .caption)
    static let captionStrong = scaled(12, .semibold, relativeTo: .caption)
    /// Labels over a value, notes, dates.
    static let meta = scaled(11, relativeTo: .caption2)
    static let metaStrong = scaled(11, .semibold, relativeTo: .caption2)
    /// Uppercase tags: SOLD, MAY SELL.
    static let badge = scaled(10, .bold, relativeTo: .caption2)
    /// Small symbols inside controls (chevrons, arrows).
    static let glyph = scaled(10, .semibold, relativeTo: .caption2)
    /// Receipt text and column examples — data that has to line up.
    static let mono = scaled(12, relativeTo: .caption).monospaced()

    /// A UIKit font that follows the text size the same way, for the one
    /// UIKit-backed field (`MoneyField`). It is scaled for the size SwiftUI
    /// hands the view (`context.environment.dynamicTypeSize`, already capped),
    /// not the phone's, so it never outgrows the SwiftUI text beside it.
    struct UIType {
        let base: UIFont
        let style: UIFont.TextStyle

        func font(for size: DynamicTypeSize) -> UIFont {
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
            return UIFontMetrics(forTextStyle: style).scaledFont(for: base, compatibleWith: traits)
        }
    }

    /// UIKit twins of `body` and `title`. Same sizes, same weights, same text
    /// styles; a mismatch would show as a field that sits a hair off its
    /// neighbours.
    static let bodyUI = UIType(base: .systemFont(ofSize: 14, weight: .regular), style: .body)
    static let titleUI = UIType(base: .systemFont(ofSize: 15, weight: .semibold), style: .headline)
    /// The hero figure typed in place (`MoneyField(style: .hero)`): the same
    /// size and weight as `hero`, figures lined up.
    static let heroUI: UIType = {
        let base = UIFont.systemFont(ofSize: 36, weight: .bold)
        let digits = base.fontDescriptor.addingAttributes([.featureSettings: [[
            UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
            UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]])
        return UIType(base: UIFont(descriptor: digits, size: 36), style: .largeTitle)
    }()

    /// The operator row `MoneyField` puts above the number pad. It is drawn
    /// as one more keyboard panel — the keyboard's greys, the keyboard's key
    /// shape — so the eye reads it as keys, not as app chrome. Colours are
    /// dynamic: they resolve against the keyboard's own light or dark trait.
    enum Keypad {
        static let keyHeight: CGFloat = 46
        static let keyRadius: CGFloat = 10
        static let gap: CGFloat = 6
        static let margin: CGFloat = 6
        /// All four corners: the row is its own panel, floating above the keyboard.
        static let panelRadius: CGFloat = 22
        /// Space between the row and the keyboard proper.
        static let lift: CGFloat = 8
        static let keyFont = UIFont.systemFont(ofSize: 22, weight: .regular)
        /// The widest the operator row runs over a phone's number pad: about
        /// the pad's own width, which the system keeps narrow and centred on a
        /// wide screen (a foldable's inner screen).
        static let rowMaxWidth: CGFloat = 500

        /// The system keyboard's panel and key greys, light and dark. UIKit
        /// does not expose them, so they are copied here.
        static let panel = UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 0.17, green: 0.17, blue: 0.18, alpha: 1)
            : UIColor(red: 0.87, green: 0.875, blue: 0.895, alpha: 1) }
        static let key = UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 0.42, green: 0.42, blue: 0.43, alpha: 1)
            : .white }
        static let keyPressed = UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 0.28, green: 0.28, blue: 0.29, alpha: 1)
            : UIColor(red: 0.72, green: 0.73, blue: 0.76, alpha: 1) }
    }

    /// Big numbers on sheets and cards. Kept as a function so the call sites
    /// that asked for "display at this size" still read that way; the face is
    /// the system's, bold, with figures that line up, scaling like `hero`.
    static func display(_ size: CGFloat) -> Font {
        scaled(size, .bold, relativeTo: .largeTitle).monospacedDigit()
    }

    // MARK: Radii

    /// Cards.
    static let rCard: CGFloat = 16
    /// Tiles, buttons, blocks inside a card.
    static let rInner: CGFloat = 14
    /// Fields, callout strips.
    static let rSmall: CGFloat = 10

    // MARK: Spacing
    //
    // 16 is the screen gutter and the gap between cards is 12; inside a card,
    // 8 between controls, 10 for a row.

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 6
        static let m: CGFloat = 8
        static let row: CGFloat = 10
        static let l: CGFloat = 12
        static let card: CGFloat = 16
        static let gutter: CGFloat = 16
        /// Added above and below a small control's drawing as hit area only
        /// (taken back with negative padding), so a 25-pt pill still answers
        /// a 44-pt finger without moving anything around it.
        static let tapSlop: CGFloat = 10
    }

    // MARK: Chrome

    /// Card and field borders.
    static let stroke: CGFloat = 1
    /// A selected chip's border.
    static let strokeStrong: CGFloat = 1.5
    /// The smallest a tap target may be, drawn or not (Apple's 44 pt).
    static let minTap: CGFloat = 44
    /// Tallest touch target the app draws: primary buttons.
    static let buttonHeight: CGFloat = 52

    // MARK: Layout

    /// The narrowest a screen may be and still hold a list and the row it
    /// opened side by side (`ListDetail`, decision #41 as amended 2026-12-25).
    /// A foldable's inner screen held upright is about 670 pt: halved, a shop's
    /// name wrapped to three lines and the chips were cut, so there the list
    /// is one column and a row pushes its page. An iPad upright (744 pt and
    /// up) and the inner screen sideways keep both.
    static let listDetailFrom: CGFloat = 720

    /// The narrowest a page's content may measure, inside its gutters, and
    /// still be drawn as two columns (`AdaptiveColumns`, `TwoColumnsByWidth`;
    /// decision #41 as amended 2026-12-25, D6 of the inner-screen plan). A
    /// foldable's inner screen held upright measures about 640 pt there: two
    /// columns of 310 pt were narrower than its outer screen's one, so it
    /// gets one. An iPad upright (712 pt and up) and the inner screen
    /// sideways keep two; a 680 pt `readableWidth` column just does.
    static let twoColumnsFrom: CGFloat = 680

    /// The width a chart's height is drawn for: about a phone's card, so no
    /// phone sees a change. Wider (a foldable's inner screen, an iPad) the
    /// height grows in step with the width, up to `chartGrowthCap` times its
    /// own: at a fixed height a chart stretched across a wide screen read as
    /// a flat strip.
    static let chartBaseWidth: CGFloat = 380
    static let chartGrowthCap: CGFloat = 1.6

    /// A chart's height at `width`, from the height it has on a phone.
    static func chartHeight(_ base: CGFloat, width: CGFloat?) -> CGFloat {
        guard let width, width > chartBaseWidth else { return base }
        return (base * min(width / chartBaseWidth, chartGrowthCap)).rounded()
    }

    /// A day cell on the Recurring calendar as wide as this or wider says the
    /// day's net amount under its dots; narrower (a phone) the dots and the
    /// income figure are all that fit.
    static let calendarAmountsFrom: CGFloat = 60
    /// The same at regular width, where the calendar sits in a column of a
    /// split screen: a foldable's inner screen sideways gives a cell about
    /// 54 pt, which holds "−¥10K" with room, and D5 of the inner-screen plan
    /// chose the amounts there. A phone (compact, 47–54 pt) keeps its dots.
    static let calendarAmountsFromRegular: CGFloat = 48

    // MARK: UIKit bridging

    /// Titles in the navigation bar follow the page: transparent at rest,
    /// the page colour once anything has scrolled beneath it.
    static func applyNavigationBarAppearance() {
        let atRest = UINavigationBarAppearance()
        atRest.configureWithTransparentBackground()
        let scrolled = UINavigationBarAppearance()
        scrolled.configureWithOpaqueBackground()
        scrolled.backgroundColor = UIColor.dynamic("F4F3F0", "111113")
        scrolled.shadowColor = .clear
        let ink = UIColor.dynamic("18181B", "F2F1EE")
        for appearance in [atRest, scrolled] {
            appearance.largeTitleTextAttributes = [.font: barFont(30, .bold, .largeTitle), .foregroundColor: ink]
            appearance.titleTextAttributes = [.font: barFont(17, .semibold, .headline), .foregroundColor: ink]
        }
        UINavigationBar.appearance().standardAppearance = scrolled
        UINavigationBar.appearance().compactAppearance = scrolled
        UINavigationBar.appearance().scrollEdgeAppearance = atRest
        UINavigationBar.appearance().tintColor = UIColor.dynamic("C2461A", "E0602F")
    }

    /// A bar title at the phone's text size when the app starts, no larger
    /// than at `maxTextSize`. An appearance proxy is read once, so a size
    /// changed while the app runs reaches the bar at the next launch.
    private static func barFont(_ size: CGFloat, _ weight: UIFont.Weight, _ style: UIFont.TextStyle) -> UIFont {
        let metrics = UIFontMetrics(forTextStyle: style)
        let cap = metrics.scaledValue(for: size, compatibleWith:
            UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(maxTextSize)))
        return metrics.scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: cap)
    }
}

/// Joins the parts that have something in them with the app's " · ". A blank
/// field must take its separator with it — a row reading "· Mercari" looks like
/// a bug, and after an import half the items have no card at all.
func metaLine(_ parts: String...) -> String {
    parts.map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
}

/// "1st", "22nd" — a day of the month as the reader's language writes it.
/// "\(day)th" read "1th" and "22th", and only English has that suffix at all.
/// Japanese and Vietnamese name a day as 5日 / ngày 5: their catalogue lines
/// carry the 日 or ngày, and their ordinals (第5, thứ 5) read wrong beside it,
/// so they get the bare number.
func ordinal(_ n: Int) -> String {
    let language = Bundle.main.preferredLocalizations.first ?? "en"
    if language.hasPrefix("ja") || language.hasPrefix("vi") { return "\(n)" }
    let f = NumberFormatter(); f.numberStyle = .ordinal
    return f.string(from: n as NSNumber) ?? "\(n)"
}

/// The day of the month a field holds, or nil when it is blank or outside
/// 1–31. Forms say so under the field rather than quietly clamping 32 to 31
/// or reading 0 as the 1st.
func dayOfMonth(_ typed: String) -> Int? {
    dayOfMonth(Int(typed.filter(\.isNumber)))
}

/// The same for a `NumberField`'s value, which is already a number.
func dayOfMonth(_ n: Int?) -> Int? {
    guard let n, (1...31).contains(n) else { return nil }
    return n
}
