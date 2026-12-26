import Foundation
import Testing
@testable import Mochi

/// The String Catalog: English counts read "1 card", not "1 cards", and the
/// two declared languages are not left half done — a key with no Vietnamese
/// or Japanese shows English in the middle of a translated screen.
struct LocalisationTests {
    /// The catalogue as it sits in the repository, read beside this file: the
    /// compiled bundle only has what one language resolved to, not which keys
    /// were left out.
    static let catalog: [String: Any] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Mochi/Localizable.xcstrings")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = json["strings"] as? [String: Any] else { return [:] }
        return strings
    }()

    @Test func englishCountsHaveASingular() {
        #expect(String(localized: "\(1) values you typed") == "1 value you typed")
        #expect(String(localized: "\(3) values you typed") == "3 values you typed")
        #expect(String(localized: "\(1) cards · \(1) accounts") == "1 card · 1 account")
        #expect(String(localized: "\(2) cards · \(1) accounts") == "2 cards · 1 account")
        #expect(String(localized: "\(1) items · \("Sheet")") == "1 item · Sheet")
        #expect(String(localized: "\(1) accounts · from their transactions") == "1 account · from their transactions")
    }

    /// Every category a fresh book starts with is written in the phone's
    /// language; its name in the book stays the English one, and a name the
    /// user typed is left alone.
    @Test func builtInCategoriesAreTranslated() throws {
        try #require(!Self.catalog.isEmpty)
        for c in SpendingCategory.defaults {
            #expect(SpendingCategory.shown(c.name) == c.name)
            let key = c.name == "Household" ? "category.household" : c.name
            #expect(Self.catalog[key] != nil, "\(c.name) has no translation")
        }
        #expect(SpendingCategory.shown("Kamera") == "Kamera")
    }

    @Test func aMonthInsideAVietnameseSentenceIsLowercase() throws {
        let day = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 15)))
        #expect(day.monthInSentence(locale: Locale(identifier: "vi")) == "tháng 12")
        #expect(day.monthInSentence(locale: Locale(identifier: "en")) == "December")
    }

    @Test func everyKeyInUseHasVietnameseAndJapanese() throws {
        try #require(!Self.catalog.isEmpty)
        var missing: [String] = []
        for (key, value) in Self.catalog {
            guard let entry = value as? [String: Any],
                  entry["extractionState"] as? String != "stale",
                  entry["shouldTranslate"] as? Bool != false else { continue }
            let locs = entry["localizations"] as? [String: Any] ?? [:]
            if locs["vi"] == nil || locs["ja"] == nil { missing.append(key) }
        }
        #expect(missing.isEmpty, "No vi or ja for: \(missing.sorted().prefix(20))")
    }

    /// A translation that drops or retypes a placeholder crashes or prints the
    /// wrong figure, so each one carries the key's arguments: in order, or
    /// numbered when the sentence turns round.
    @Test func translationsKeepTheirPlaceholders() throws {
        try #require(!Self.catalog.isEmpty)
        let spec = try NSRegularExpression(pattern: #"%(?:(\d+)\$)?(lld|ld|d|@|f|\.\d+f)"#)
        func args(_ s: String) -> [(Int?, String)] {
            spec.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in
                let pos = Range(m.range(at: 1), in: s).flatMap { Int(s[$0]) }
                return (pos, String(s[Range(m.range(at: 2), in: s)!]))
            }
        }
        var wrong: [String] = []
        for (key, value) in Self.catalog {
            guard let locs = (value as? [String: Any])?["localizations"] as? [String: Any] else { continue }
            let types = args(key).map(\.1)
            for lang in ["vi", "ja"] {
                guard let unit = (locs[lang] as? [String: Any])?["stringUnit"] as? [String: Any],
                      let text = unit["value"] as? String else { continue }
                let found = args(text)
                let ok: Bool
                if found.contains(where: { $0.0 != nil }) {
                    ok = found.allSatisfy { p, t in
                        guard let p, p >= 1, p <= types.count else { return false }
                        return types[p - 1] == t
                    } && Set(found.compactMap(\.0)).count == types.count
                } else {
                    ok = found.map(\.1) == types
                }
                if !ok { wrong.append("\(lang): \(key)") }
            }
        }
        #expect(wrong.isEmpty, "Placeholders differ: \(wrong.sorted().prefix(20))")
    }

    /// The app sells things now: what is owned is an item, in stock or Mine.
    /// A key with no English of its own is its English.
    @Test func noEnglishSaysBelonging() throws {
        try #require(!Self.catalog.isEmpty)
        func values(_ node: Any) -> [String] {
            guard let node = node as? [String: Any] else { return [] }
            return node.flatMap { key, value in key == "value" ? [value as? String ?? ""] : values(value) }
        }
        var wrong: [String] = []
        for (key, value) in Self.catalog {
            let locs = (value as? [String: Any])?["localizations"] as? [String: Any]
            let english = locs?["en"].map(values) ?? [key]
            if english.contains(where: { $0.localizedCaseInsensitiveContains("belonging") }) { wrong.append(key) }
        }
        #expect(wrong.isEmpty, "Still says belonging: \(wrong.sorted())")
    }

    /// Badges are keyed in sentence case and shouted by the view, so one word
    /// has one entry.
    @Test func noShoutedKeys() {
        let shouted = Self.catalog.keys.filter { $0.count > 1 && $0 == $0.uppercased() && $0.contains(where: \.isLetter) && $0.allSatisfy { $0.isASCII } }
        #expect(shouted.isEmpty, "Upper-case keys: \(shouted.sorted())")
    }
}
