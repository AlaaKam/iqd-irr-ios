import Foundation

/// Number helpers: Persian/Arabic digits, thousands separators, dates.
enum Num {
    static func latinDigits(_ s: String) -> String {
        var out = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x06F0...0x06F9: out.append(Character(UnicodeScalar(u.value - 0x06F0 + 48)!))
            case 0x0660...0x0669: out.append(Character(UnicodeScalar(u.value - 0x0660 + 48)!))
            case 0x066C: out.append(",")
            case 0x066B: out.append(".")
            default: out.append(Character(u))
            }
        }
        return out
    }

    /// "1,250,000" or "۱۲۵۰" → number; nil when empty or invalid.
    static func parse(_ s: String) -> Double? {
        let t = latinDigits(s).replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        if t.isEmpty || t == "." { return nil }
        return Double(t)
    }

    private static func formatter(_ decimals: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = decimals
        return f
    }
    private static let wholeF = formatter(0)
    private static let moneyF = formatter(2)

    static func whole(_ v: Double) -> String { wholeF.string(from: NSNumber(value: v.rounded())) ?? "" }
    static func money(_ v: Double) -> String { moneyF.string(from: NSNumber(value: v)) ?? "" }

    /// Re-groups what the user is typing, keeping a trailing "." and up to maxDecimals digits.
    static func groupTyping(_ raw: String, maxDecimals: Int) -> String {
        let t = latinDigits(raw).replacingOccurrences(of: ",", with: "")
        var clean = "", dot = false
        for ch in t {
            if ch.isASCII, ch.isNumber { clean.append(ch) }
            else if ch == ".", !dot, maxDecimals > 0 { clean.append("."); dot = true }
        }
        if clean.isEmpty { return "" }
        var intPart = clean, frac: String? = nil
        if let d = clean.firstIndex(of: ".") {
            intPart = String(clean[..<d])
            frac = String(clean[clean.index(after: d)...].prefix(maxDecimals))
        }
        while intPart.count > 1 && intPart.hasPrefix("0") { intPart.removeFirst() }
        if intPart.isEmpty { intPart = "0" }
        var g = ""
        let chars = Array(intPart)
        for (i, ch) in chars.enumerated() {
            g.append(ch)
            let left = chars.count - 1 - i
            if left > 0 && left % 3 == 0 { g.append(",") }
        }
        if let f = frac { g += "." + f }
        return g
    }

    static func when(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm · d/M/yyyy"
        return f.string(from: date)
    }
}
