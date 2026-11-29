import Foundation

enum FetchError: Error { case http(Int), notFound }

enum Net {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 25
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    static func data(_ url: String, headers: [String: String] = [:]) async throws -> Data {
        var r = URLRequest(url: URL(string: url)!)
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: r)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 { throw FetchError.http(h.statusCode) }
        return data
    }

    static func json(_ url: String) async throws -> [String: Any] {
        let d = try await data(url, headers: ["Accept": "application/json", "User-Agent": "IQD-IRR-iOS/1.0"])
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw FetchError.notFound }
        return o
    }
}

/// Toman per $1 from arzdigital.com's toman→dollar converter page.
enum RateFetcher {
    static let pageURL = "https://arzdigital.com/convert/ir-toman/united-states-dollar/?amount=29340000"
    static let minRate = 10_000.0, maxRate = 10_000_000.0

    static func fetch() async throws -> Double {
        let d = try await Net.data(pageURL, headers: [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            "Accept": "text/html,application/xhtml+xml,*/*;q=0.8",
            "Accept-Language": "fa-IR,fa;q=0.9,en;q=0.8"])
        let r = parse(String(decoding: d, as: UTF8.self))
        guard r > 0 else { throw FetchError.notFound }
        return r
    }

    private struct Q { let start: Int, end: Int, value: Double, toman: Bool }

    private static let num = "(\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?|\\d+(?:\\.\\d+)?)"
    private static let tomanRe = try! NSRegularExpression(pattern: num + "\\s*(?:تومان|تومن|toman|irt)(?![a-z])", options: .caseInsensitive)
    private static let dollarAfterRe = try! NSRegularExpression(pattern: num + "\\s*(?:دلار|usd|us\\s*dollars?|dollars?|\\$)", options: .caseInsensitive)
    private static let dollarBeforeRe = try! NSRegularExpression(pattern: "(?:\\$|usd)\\s*" + num, options: .caseInsensitive)

    /// Pairs each dollar amount with the toman amount it belongs to; the biggest group of agreeing
    /// rates wins (same method as the Android app). Returns 0 if nothing believable is found.
    static func parse(_ page: String) -> Double {
        var s = Num.latinDigits(page)
        s = s.replacingOccurrences(of: "(?is)<(script|style|noscript)[^>]*>.*?</\\1>", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?s)<[^>]+>", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&#160;", with: " ")
            .replacingOccurrences(of: "\u{200C}", with: " ").replacingOccurrences(of: "&#36;", with: "$")
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let ns = s as NSString

        var qs: [Q] = []
        func collect(_ re: NSRegularExpression, _ toman: Bool) {
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                let g = ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: "")
                if let v = Double(g) { qs.append(Q(start: m.range.location, end: m.range.location + m.range.length, value: v, toman: toman)) }
            }
        }
        collect(tomanRe, true)
        collect(dollarAfterRe, false)
        collect(dollarBeforeRe, false)
        qs.sort { $0.start < $1.start }

        func overlaps(_ a: Q, _ b: Q) -> Bool { a.start < b.end && b.start < a.end }
        func score(_ a: Q, _ b: Q) -> Int {
            let first = a.start < b.start ? a : b, second = a.start < b.start ? b : a
            let lo = min(first.end, second.start)
            let between = ns.substring(with: NSRange(location: lo, length: max(0, second.start - lo)))
            var sc = between.count
            if between.contains("=") || between.contains("معادل") || between.contains("برابر") { sc -= 40 }
            if between.contains("|") { sc += 40 }
            return sc
        }

        var rates: [(rate: Double, dollars: Double)] = []
        for (i, d) in qs.enumerated() where !d.toman && d.value > 0 {
            var best: Q? = nil, bestScore = Int.max
            for j in [i - 1, i + 1] where j >= 0 && j < qs.count {
                let t = qs[j]
                if !t.toman || overlaps(t, d) { continue }
                let sc = score(t, d)
                if sc < bestScore { bestScore = sc; best = t }
            }
            guard let t = best, bestScore <= 80 else { continue }
            let r = t.value / d.value
            if r >= minRate && r <= maxRate { rates.append((r, d.value)) }
        }
        if rates.isEmpty { return 0 }
        var group: [(rate: Double, dollars: Double)] = []
        for c in rates {
            let g = rates.filter { abs($0.rate - c.rate) <= c.rate * 0.006 }
            if g.count > group.count { group = g }
        }
        if let exact = group.first(where: { abs($0.dollars - 1) < 1e-9 }) { return exact.rate.rounded() }
        return (group.max(by: { $0.dollars < $1.dollars })?.rate ?? 0).rounded()
    }
}

/// Baghdad street dollar rate and gold 21K from IQWealth's free JSON feeds (iraqsm.com).
enum IraqFetcher {
    static func dollar() async throws -> Double {
        let o = try await Net.json("https://iraqsm.com/data/fx.json")
        guard let p = o["parallel"] as? [String: Any] else { throw FetchError.notFound }
        var v = (p["sell"] as? NSNumber)?.doubleValue ?? 0
        if v <= 0 { v = (p["buy"] as? NSNumber)?.doubleValue ?? 0 }
        guard v >= 500 && v <= 20000 else { throw FetchError.notFound }
        return v
    }

    static func gold21() async throws -> Double {
        let o = try await Net.json("https://iraqsm.com/data/gold.json")
        guard let arr = o["gramByCarat"] as? [[String: Any]] else { throw FetchError.notFound }
        for k in arr where (k["karat"] as? NSNumber)?.intValue == 21 {
            var v = (k["mithqalIqd"] as? NSNumber)?.doubleValue ?? 0
            if v <= 0 { v = ((k["iqd"] as? NSNumber)?.doubleValue ?? 0) * 5 }
            if v > 10000 { return v }
        }
        throw FetchError.notFound
    }
}

enum RateKey: String, CaseIterable {
    case iqd, toman = "rate", gold = "gold21"
}

/// Saved rates with the previous value of each (for the ▲/▼ arrows).
enum Rates {
    static var defaults: UserDefaults { .standard }

    static func get(_ k: RateKey) -> Double { defaults.double(forKey: k.rawValue) }

    /// Saves a rate; returns true if it differs from the one before.
    @discardableResult
    static func put(_ k: RateKey, _ v: Double) -> Bool {
        let old = get(k)
        let changed = old.rounded() != v.rounded()
        if changed && old > 0 { defaults.set(old, forKey: k.rawValue + "_prev") }
        defaults.set(v, forKey: k.rawValue)
        return changed
    }

    static func trend(_ k: RateKey) -> Int {
        let prev = defaults.double(forKey: k.rawValue + "_prev"), now = get(k)
        if prev <= 0 || now <= 0 || prev.rounded() == now.rounded() { return 0 }
        return now > prev ? 1 : -1
    }

    static var time: Date? {
        let t = defaults.double(forKey: "time")
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    static func touch() { defaults.set(Date().timeIntervalSince1970, forKey: "time") }

    static func show(_ k: RateKey, _ l: Lang) -> String {
        let v = get(k)
        return v > 0 ? l.num(Num.whole(v)) : "—"
    }

    static func arrow(_ t: Int) -> String { t > 0 ? "▲" : t < 0 ? "▼" : "" }
}
