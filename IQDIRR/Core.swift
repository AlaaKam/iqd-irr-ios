import Foundation
import BackgroundTasks
import UserNotifications
import WidgetKit

// MARK: - Settings

enum Prefs {
    static let minutesChoices = [15, 30, 60, 180]
    private static var d: UserDefaults { .standard }

    static var autoUpdate: Bool {
        get { d.object(forKey: "auto") as? Bool ?? true }
        set { d.set(newValue, forKey: "auto") }
    }
    static var notify: Bool {
        get { d.object(forKey: "notify") as? Bool ?? true }
        set { d.set(newValue, forKey: "notify") }
    }
    static var sound: Bool {
        get { d.object(forKey: "sound") as? Bool ?? true }
        set { d.set(newValue, forKey: "sound") }
    }
    static var minutes: Int {
        get { let m = d.integer(forKey: "minutes"); return m > 0 ? m : 60 }
        set { d.set(newValue, forKey: "minutes") }
    }
}

// MARK: - History (kept on the phone; charts never need the internet)

struct Point: Codable {
    let k: String
    let t: Double   // seconds since 1970
    let v: Double
}

/// Every rate the app gets. The last 40 days keep every point; older days keep their last point.
final class History {
    static let shared = History()
    private let lock = NSLock()
    private var points: [Point] = []
    private let url: URL

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("history.json")
        if let data = try? Data(contentsOf: url), let p = try? JSONDecoder().decode([Point].self, from: data) {
            points = p
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(points) { try? data.write(to: url, options: .atomic) }
    }

    private static func day(_ t: Double) -> Int {
        Int((t + Double(TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: t)))) / 86400)
    }

    func add(_ k: RateKey, _ date: Date, _ v: Double) {
        guard v > 0 else { return }
        lock.lock(); defer { lock.unlock() }
        let t = date.timeIntervalSince1970
        points.removeAll { $0.k == k.rawValue && $0.t == t }
        points.append(Point(k: k.rawValue, t: t, v: v))
        points.sort { $0.t < $1.t }
        prune()
        save()
    }

    /// Past daily rates from a history feed: only for days with no data of the app's own.
    func addDaily(_ k: RateKey, _ items: [(Date, Double)]) {
        lock.lock(); defer { lock.unlock() }
        var days = Set(points.filter { $0.k == k.rawValue }.map { History.day($0.t) })
        for (date, v) in items where v > 0 {
            let t = date.timeIntervalSince1970, dd = History.day(t)
            if days.contains(dd) { continue }
            days.insert(dd)
            points.append(Point(k: k.rawValue, t: t, v: v))
        }
        points.sort { $0.t < $1.t }
        save()
    }

    func since(_ k: RateKey, _ from: Date) -> [Point] {
        lock.lock(); defer { lock.unlock() }
        let f = from.timeIntervalSince1970
        return points.filter { $0.k == k.rawValue && $0.t >= f }
    }

    func before(_ k: RateKey, _ date: Date) -> Point? {
        lock.lock(); defer { lock.unlock() }
        let f = date.timeIntervalSince1970
        return points.last { $0.k == k.rawValue && $0.t < f }
    }

    private func prune() {
        let cutoff = Date().timeIntervalSince1970 - 40 * 86400
        var lastOfDay: [String: Double] = [:]
        for p in points where p.t < cutoff {
            let key = p.k + "|" + String(History.day(p.t))
            lastOfDay[key] = max(lastOfDay[key] ?? 0, p.t)
        }
        points.removeAll { p in
            p.t < cutoff && lastOfDay[p.k + "|" + String(History.day(p.t))] != p.t
        }
    }
}

// MARK: - One-time load of past rates

enum Backfill {
    private static var d: UserDefaults { .standard }
    static var done: Bool { d.bool(forKey: "bf_toman") && d.bool(forKey: "bf_iqd") && d.bool(forKey: "bf_gold") }

    private static func noon(_ ymd: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: String(ymd.prefix(10)).replacingOccurrences(of: "/", with: "-") + " 12:00")
    }

    static func run() async {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        let from = f.string(from: Date().addingTimeInterval(-370 * 86400))

        if !d.bool(forKey: "bf_toman"), let o = try? await Net.json("https://api.priceto.day/v1/history/irr/usd?from=" + from),
           let rows = o["result"] as? [[String: Any]] {
            // priceto.day: tgju free-market dollar in rials, one row per day.
            History.shared.addDaily(.toman, rows.compactMap { r in
                guard let t = r["time"] as? String, let date = noon(t),
                      let p = (r["price"] as? NSNumber)?.doubleValue else { return nil }
                return (date, (p / 10).rounded())
            })
            d.set(true, forKey: "bf_toman")
        }
        if !d.bool(forKey: "bf_iqd"), let o = try? await Net.json("https://iraqsm.com/data/fx-history.json?from=" + from),
           let rows = (o["parallel"] as? [String: Any])?["rows"] as? [[String: Any]] {
            History.shared.addDaily(.iqd, rows.compactMap { r in
                guard let s = r["date"] as? String, let date = noon(s) else { return nil }
                var v = (r["sell"] as? NSNumber)?.doubleValue ?? 0
                if v <= 0 { v = (r["close"] as? NSNumber)?.doubleValue ?? 0 }
                return (date, v)
            })
            d.set(true, forKey: "bf_iqd")
        }
        if !d.bool(forKey: "bf_gold"), let o = try? await Net.json("https://iraqsm.com/data/gold.json"),
           let rows = o["history"] as? [[String: Any]] {
            History.shared.addDaily(.gold, rows.compactMap { r in
                guard let s = r["date"] as? String, let date = noon(s),
                      let m = r["mithqal"] as? [String: Any], let v = (m["21"] as? NSNumber)?.doubleValue else { return nil }
                return (date, v)
            })
            d.set(true, forKey: "bf_gold")
        }
    }
}

// MARK: - Updating

struct UpdateResult {
    var toman = false, iqd = false, gold = false, changed = false
    var any: Bool { toman || iqd || gold }
}

enum Updater {
    /// Fetches the three rates at the same time; each one that arrives is saved and added to history.
    static func run() async -> UpdateResult {
        let now = Date()
        async let t = try? RateFetcher.fetch()
        async let i = try? IraqFetcher.dollar()
        async let g = try? IraqFetcher.gold21()
        let (tv, iv, gv) = await (t, i, g)
        var r = UpdateResult()
        for (key, value) in [(RateKey.toman, tv), (.iqd, iv), (.gold, gv)] {
            guard let v = value else { continue }
            if Rates.put(key, v) { r.changed = true }
            History.shared.add(key, now, v)
            switch key {
            case .toman: r.toman = true
            case .iqd: r.iqd = true
            case .gold: r.gold = true
            }
        }
        if r.any { Rates.touch() }
        return r
    }
}

// MARK: - Background refresh (iOS decides the exact time; we ask for the interval from Settings)

enum Background {
    static let taskId = "com.tomanusd.rate.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            schedule()
            let work = Task {
                let r = await Updater.run()
                if r.any { WidgetCenter.shared.reloadAllTimelines() }
                if r.changed { Notifier.show() }
                if !Backfill.done { await Backfill.run() }
                task.setTaskCompleted(success: r.any)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskId)
        guard Prefs.autoUpdate else { return }
        let req = BGAppRefreshTaskRequest(identifier: taskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: Double(Prefs.minutes) * 60)
        try? BGTaskScheduler.shared.submit(req)
    }
}

// MARK: - Notifications

enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func show() {
        guard Prefs.notify else { return }
        let l = Lang.current
        let one = S.oneUsd(l)
        let c = UNMutableNotificationContent()
        c.title = S.notifTitle(l)
        c.body = "🇮🇶 \(one) \(Rates.show(.iqd, l)) \(S.iqd(l)) \(Rates.arrow(Rates.trend(.iqd)))\n"
            + "🇮🇷 \(one) \(Rates.show(.toman, l)) \(S.toman(l)) \(Rates.arrow(Rates.trend(.toman)))\n"
            + "🥇 \(S.goldShort(l)) = \(Rates.show(.gold, l)) \(S.perMithqal(l)) \(Rates.arrow(Rates.trend(.gold)))"
        c.sound = Prefs.sound ? UNNotificationSound(named: UNNotificationSoundName("notify.caf")) : nil
        // Same id each time: a new alert replaces the previous one.
        let req = UNNotificationRequest(identifier: "rates", content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}

// MARK: - Share text

enum ShareText {
    static func make(_ l: Lang) -> String {
        func tag(_ k: RateKey) -> String { let t = Rates.trend(k); return t > 0 ? " 🔺" : t < 0 ? " 🔻" : "" }
        let one = S.oneUsd(l)
        var s = S.shareHead(l)
        if let t = Rates.time { s += " · " + l.num(Num.when(t)) }
        s += "\n🇮🇶 \(one) \(Rates.show(.iqd, l)) \(S.iqd(l))\(tag(.iqd))"
        s += "\n🇮🇷 \(one) \(Rates.show(.toman, l)) \(S.toman(l))\(tag(.toman))"
        s += "\n🥇 \(S.goldShort(l)) = \(Rates.show(.gold, l)) \(S.perMithqal(l))\(tag(.gold))"
        return s
    }
}
