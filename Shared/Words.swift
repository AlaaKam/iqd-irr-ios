import Foundation

/// A toman amount in Arabic words with English digits, e.g. "179 ألف و612 تومان", "2 مليون و345 ألف تومان".
enum Words {
    static func toman(_ amount: Double) -> String {
        let n = Int64(amount.rounded())
        guard n > 0 else { return "" }
        let parts: [(Int64, String?)] = [
            (n / 1_000_000_000, "مليار"), ((n / 1_000_000) % 1000, "مليون"),
            ((n / 1000) % 1000, "ألف"), (n % 1000, nil)]
        var out = ""
        for (v, unit) in parts where v > 0 {
            if !out.isEmpty { out += " و" }
            out += String(v)
            if let u = unit { out += " " + u }
        }
        return out + " تومان"
    }
}
