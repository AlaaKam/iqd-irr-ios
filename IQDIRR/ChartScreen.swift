import SwiftUI
import Charts

/// Rate history: Dinar / Toman / Gold tabs on top, Day / Week / Month / Year below the chart.
struct ChartScreen: View {
    @AppStorage("lang") private var langRaw = 0
    @AppStorage("chart_range") private var range = 1
    @Environment(\.dismiss) private var dismiss
    @State var tab: Int
    @State private var touched: Point?
    @State private var reload = 0
    private var l: Lang { Lang(rawValue: langRaw) ?? .en }

    private let keys: [RateKey] = [.iqd, .toman, .gold]
    private let colors: [Color] = [Theme.blue, Theme.green, Theme.gold]
    private let spans: [Double] = [86400, 7 * 86400, 30 * 86400, 365 * 86400]

    init(tab: Int) { _tab = State(initialValue: tab) }

    var body: some View {
        let data = points()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    RoundButton(action: { dismiss() }) {
                        Image(systemName: l.rtl ? "chevron.right" : "chevron.left")
                            .font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                    }
                    Text(S.chartTitle(l)).font(appFont(20, l, bold: true)).foregroundColor(.white)
                }
                chips(S.tabs.map { $0(l) }, selected: tab) { tab = $0; touched = nil }
                card(data)
                chips(S.ranges.map { $0(l) }, selected: range) { range = $0; touched = nil }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .id(reload)
        }
        .background(Theme.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.layoutDirection, l.rtl ? .rightToLeft : .leftToRight)
        .task {
            if !Backfill.done { await Backfill.run(); reload += 1 }
        }
    }

    private func points() -> [Point] {
        let key = keys[tab], now = Date(), from = now.addingTimeInterval(-spans[range])
        var pts: [Point] = []
        if range != 0, let start = History.shared.before(key, from) {
            pts.append(Point(k: key.rawValue, t: from.timeIntervalSince1970, v: start.v))
        }
        pts += History.shared.since(key, from)
        // At most ~300 points: the last value in each time slice.
        guard pts.count > 300 else { return pts }
        let slice = spans[range] / 300
        var out: [Point] = []
        var current = -1
        for p in pts {
            let b = Int((p.t - from.timeIntervalSince1970) / slice)
            if b == current, !out.isEmpty { out[out.count - 1] = p } else { out.append(p) }
            current = b
        }
        return out
    }

    private func chips(_ titles: [String], selected: Int, tap: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(titles.indices, id: \.self) { i in
                Button { tap(i) } label: {
                    Text(titles[i]).font(appFont(14, l))
                        .foregroundColor(i == selected ? Color(hex: 0x062A2A) : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(i == selected ? AnyShapeStyle(Theme.greenButton) : AnyShapeStyle(Theme.field))
                            .overlay(Capsule().stroke(i == selected ? Color.clear : Theme.fieldStroke)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func card(_ data: [Point]) -> some View {
        let key = keys[tab], color = colors[tab]
        let units = [S.perUsdIqd(l), S.perUsdToman(l), S.perMithqal(l)]
        var now = Rates.get(key)
        if now <= 0, let last = data.last { now = last.v }
        let first = data.first?.v ?? 0, last = data.last?.v ?? 0
        let diff = last - first, pct = first > 0 ? diff / first * 100 : 0
        let lo = data.map(\.v).min() ?? 0, hi = data.map(\.v).max() ?? 0
        let pad = max((hi - lo) * 0.12, max(1, hi * 0.002))

        return VStack(alignment: .leading, spacing: 4) {
            Text(units[tab]).font(appFont(13, l)).foregroundColor(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(now > 0 ? l.num(Num.whole(now)) : "—").font(appFont(32, l, bold: true)).foregroundColor(.white)
                if data.count >= 2 {
                    let sign = diff > 0 ? "+" : diff < 0 ? "−" : ""
                    Text(l.num("\(Rates.arrow(diff > 0 ? 1 : diff < 0 ? -1 : 0)) \(sign)\(Num.whole(abs(diff)))  (\(sign)\(String(format: "%.2f", abs(pct)))%)"))
                        .font(appFont(15, l))
                        .foregroundColor(diff > 0 ? Theme.green : diff < 0 ? Theme.red : Theme.muted)
                }
            }
            if data.count >= 2 {
                Text("\(S.high(l)) \(l.num(Num.whole(hi)))   ·   \(S.low(l)) \(l.num(Num.whole(lo)))")
                    .font(appFont(12, l)).foregroundColor(Theme.muted)
            }
            Group {
                if data.count < 2 {
                    Text(S.noData(l)).font(appFont(13, l)).foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    chart(data, color: color, yMin: lo - pad, yMax: hi + pad)
                }
            }
            .padding(.top, 10)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24).fill(Theme.rateCard)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.glassStroke, lineWidth: 1)))
    }

    private func chart(_ data: [Point], color: Color, yMin: Double, yMax: Double) -> some View {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = range == 0 ? "HH:mm" : range == 3 ? "M/yyyy" : "d/M"
        let detail = DateFormatter()
        detail.locale = Locale(identifier: "en_US_POSIX")
        detail.dateFormat = range == 0 ? "HH:mm" : range == 3 ? "d/M/yyyy" : "d/M HH:mm"

        return Chart {
            ForEach(data.indices, id: \.self) { i in
                let p = data[i], d = Date(timeIntervalSince1970: p.t)
                AreaMark(x: .value("t", d), yStart: .value("min", yMin), yEnd: .value("v", p.v))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("t", d), y: .value("v", p.v))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let p = touched ?? data.last {
                PointMark(x: .value("t", Date(timeIntervalSince1970: p.t)), y: .value("v", p.v))
                    .foregroundStyle(color).symbolSize(70)
            }
            if let p = touched {
                RuleMark(x: .value("t", Date(timeIntervalSince1970: p.t)))
                    .foregroundStyle(Theme.muted.opacity(0.5))
                    .annotation(position: .top, spacing: 4) {
                        Text(l.num(Num.whole(p.v) + "  ·  " + detail.string(from: Date(timeIntervalSince1970: p.t))))
                            .font(appFont(12, l)).foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.glass))
                    }
            }
        }
        .chartYScale(domain: yMin...yMax)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { v in
                AxisGridLine().foregroundStyle(Theme.glassStroke.opacity(0.25))
                AxisValueLabel {
                    if let d = v.as(Date.self) { Text(l.num(fmt.string(from: d))).font(appFont(10, l)).foregroundColor(Theme.muted) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
                AxisGridLine().foregroundStyle(Theme.glassStroke.opacity(0.25))
                AxisValueLabel {
                    if let n = v.as(Double.self) { Text(l.num(Num.whole(n))).font(appFont(10, l)).foregroundColor(Theme.muted) }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(Color.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let origin = geo[proxy.plotAreaFrame].origin
                            guard let date: Date = proxy.value(atX: g.location.x - origin.x) else { return }
                            let t = date.timeIntervalSince1970
                            touched = data.min(by: { abs($0.t - t) < abs($1.t - t) })
                        }
                        .onEnded { _ in touched = nil })
            }
        }
        .frame(height: 260)
        .environment(\.layoutDirection, .leftToRight)   // time always runs left → right
    }
}
