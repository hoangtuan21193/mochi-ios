import Foundation

// MARK: - Preferences

/// The money the book is kept in. Raw value is the symbol, because that is
/// what `AppData.currency` has always stored on disk.
enum Currency: String, CaseIterable, Identifiable {
    case jpy = "¥", vnd = "₫", usd = "$", eur = "€"

    var id: String { rawValue }
    var symbol: String { rawValue }
    var code: String {
        switch self {
        case .jpy: return "JPY"
        case .vnd: return "VND"
        case .usd: return "USD"
        case .eur: return "EUR"
        }
    }
    /// A `String.LocalizationValue`, not a `LocalizedStringKey`: the name is
    /// shown on its own *and* embedded in a sentence, and only this one can be
    /// resolved to a `String` to be embedded.
    var name: String.LocalizationValue {
        switch self {
        case .jpy: return "Japanese yen"
        case .vnd: return "Vietnamese đồng"
        case .usd: return "US dollar"
        case .eur: return "Euro"
        }
    }
    /// What it is called in passing: "It was in yen".
    var everyday: String.LocalizationValue {
        switch self {
        case .jpy: return "yen"
        case .vnd: return "đồng"
        case .usd: return "dollars"
        case .eur: return "euros"
        }
    }
    /// Đồng is written after the number ("5,000,000 ₫"); the others before.
    var symbolTrails: Bool { self == .vnd }

    /// Looks a currency up by its ISO code ("JPY"); loans store the code, not the symbol.
    init?(code: String) {
        guard let match = Currency.allCases.first(where: { $0.code == code }) else { return nil }
        self = match
    }

    /// Digits after the decimal mark in a currency's own amounts, by ISO
    /// code: 0 for JPY, VND, KRW; 2 for USD, EUR, TWD.
    static func fractionDigits(_ code: String) -> Int {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = code
        return f.maximumFractionDigits
    }

    /// "USD 12.50" / "VND 150,000" — a figure paid in a currency that is not
    /// the book's, by code, because the symbol alone ($) does not say which.
    static func foreign(_ amount: Double, code: String) -> String {
        let digits = fractionDigits(code)
        let whole = amount.rounded() == amount
        return "\(code) " + amount.formatted(.number.precision(.fractionLength(whole ? 0 : digits)))
    }

    /// "¥12,000" / "-12,000 ₫". Grouping follows the device locale, like every
    /// other figure in the app. `Store.format` is this for the book's currency.
    func format(_ amount: Int) -> String {
        // A true minus sign (U+2212), as the design prints it: a hyphen is
        // shorter than the plus beside it and reads as a dash.
        let sign = amount < 0 ? "−" : ""
        let n = abs(amount).formatted(.number.grouping(.automatic))
        return symbolTrails ? "\(sign)\(n) \(symbol)" : "\(sign)\(symbol)\(n)"
    }

    /// "$25.35" — a figure read with its cents; whole ones print as `format`.
    func format(exact amount: Double) -> String {
        guard amount.rounded() != amount, Currency.fractionDigits(code) > 0 else { return format(Int(amount.rounded())) }
        let n = amount.magnitude.formatted(.number.precision(.fractionLength(Currency.fractionDigits(code))))
        let sign = amount < 0 ? "−" : ""
        return symbolTrails ? "\(sign)\(n) \(symbol)" : "\(sign)\(symbol)\(n)"
    }

    /// "+¥123,456" / "-¥123,456" / "¥0" — for a figure whose direction is the
    /// point (a flow, a change), where a bare positive number would read as
    /// a balance.
    func signed(_ amount: Int) -> String {
        amount > 0 ? "+" + format(amount) : format(amount)
    }

    /// "85k", "1.2m" — a figure over a column, where the exact amount is in
    /// the list beside it and the full one would not fit.
    func short(_ amount: Int) -> String {
        let a = abs(amount), sign = amount < 0 ? "−" : ""
        switch a {
        case 1_000_000...: return sign + (Double(a) / 1_000_000).formatted(.number.precision(.fractionLength(0...1))) + "m"
        case 1_000...: return sign + "\(Int((Double(a) / 1_000).rounded()))k"
        default: return sign + "\(a)"
        }
    }

    /// About `count` round values between `low` and `high` for a chart's
    /// axis, each one `short` says exactly: a step of 1, 2 or 5 × 10ⁿ, never
    /// finer than 100,000 once the values reach a million (one decimal of
    /// "M") nor than 1,000 once they reach a thousand ("K").
    func axisValues(from low: Int, to high: Int, count: Int = 4) -> [Int] {
        guard high > low, count > 0 else { return [low] }
        let largest = max(abs(low), abs(high))
        let finest = largest >= 1_000_000 ? 100_000 : largest >= 1_000 ? 1_000 : 1
        var step = 1
        search: for power in 0... {
            let base = Int(pow(10.0, Double(power)))
            for m in [1, 2, 5] where m * base >= finest && (high - low) / (m * base) <= count {
                step = m * base; break search
            }
        }
        // Rounded up, so the first line falls inside the range, below zero too.
        let first = Int((Double(low) / Double(step)).rounded(.up)) * step
        return Array(stride(from: first, through: high, by: step))
    }

    /// "¥85K", "−¥1.2M", "85K ₫" — `short` with the book's own symbol, the
    /// sign before it, for a chart's axis.
    func shortWithSymbol(_ amount: Int) -> String {
        let sign = amount < 0 ? "−" : ""
        let n = short(abs(amount)).uppercased()
        return symbolTrails ? "\(sign)\(n) \(symbol)" : "\(sign)\(symbol)\(n)"
    }
}

/// UI language. Applied through `AppleLanguages`, the way iOS itself picks a
/// per-app language, so it takes effect on the next launch and reaches every
/// system-formatted date and number as well as the app's own strings.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, vi, ja

    var id: String { rawValue }
    /// Each language is named in itself — that is how a person finds their own
    /// in a list they cannot otherwise read — so only "Follow device" is copy.
    var name: String.LocalizationValue {
        switch self {
        case .system: return "Follow device"
        case .en: return "English"
        case .vi: return "Tiếng Việt"
        case .ja: return "日本語"
        }
    }
    /// The identifier handed to `AppleLanguages`; nil clears the override.
    var localeIdentifier: String? { self == .system ? nil : rawValue }
}

extension Calendar {
    /// The calendar every date in the book is reckoned in: Gregorian, in the
    /// phone's time zone, locale and first weekday. `Calendar.current`
    /// follows Settings › Calendar, and with 和暦 set it read "2026/12/24"
    /// as the year 4044 and handed era year 8 to the holiday table. Only
    /// what is printed follows the phone's calendar; nothing is counted in it.
    static var book: Calendar { gregorian(like: .current) }

    /// `phone` as a Gregorian calendar, keeping its zone, locale and week.
    static func gregorian(like phone: Calendar) -> Calendar {
        guard phone.identifier != .gregorian else { return phone }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = phone.timeZone
        c.locale = phone.locale
        c.firstWeekday = phone.firstWeekday
        c.minimumDaysInFirstWeek = phone.minimumDaysInFirstWeek
        return c
    }
}

extension Date {
    /// The month as it reads inside a sentence. Vietnamese keeps its month
    /// names capitalised for standing alone: "Lãi Tháng 12" where the
    /// sentence wants "Lãi tháng 12".
    func monthInSentence(year: Bool = false, locale: Locale = .current) -> String {
        let style = year ? Date.FormatStyle.dateTime.month(.wide).year() : .dateTime.month(.wide)
        let name = formatted(style.locale(locale))
        return locale.language.languageCode?.identifier == "vi" ? name.lowercased(with: locale) : name
    }
}
