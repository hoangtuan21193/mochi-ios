import Foundation

extension Store {
    var lookUpRates: Bool { data.lookUpRates ?? true }

    func setLookUpRates(_ on: Bool) {
        data.lookUpRates = on
        save()
        if on { Task { await refreshRates() } }
    }

    /// Looks the rates up when they are due (`Finance.ratesDue`), or now with
    /// `force`. Typed rates for a currency the source has are replaced: a
    /// typed rate stays on the spend it was typed for. False when off or
    /// offline; the rates already kept stay as they were.
    /// On the main actor: the request suspends, and the rates are written
    /// and saved where every other change to the book is made.
    @discardableResult
    @MainActor
    func refreshRates(force: Bool = false, timeout: TimeInterval = 60) async -> Bool {
        guard lookUpRates, force || Finance.ratesDue(data, now: .now) else { return false }
        let base = currency.code
        let request = URLRequest(url: ExchangeRates.url(base: base), timeoutInterval: timeout)
        guard let (body, _) = try? await URLSession.shared.data(for: request),
              let fetched = ExchangeRates.parse(body, base: base) else { return false }
        // The book may have changed currency while the request was out.
        guard currency.code == base else { return false }
        data.rates = (data.rates ?? [:]).merging(fetched) { _, new in new }
        data.ratesFetched = .now
        save()
        return true
    }

    /// The rate for `code`, looked up first when the book has none yet.
    @MainActor
    func rate(for code: String, timeout: TimeInterval = 60) async -> Double? {
        if let r = data.rates?[code] { return r }
        await refreshRates(force: true, timeout: timeout)
        return data.rates?[code]
    }
}
