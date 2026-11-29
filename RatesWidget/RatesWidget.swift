import WidgetKit
import SwiftUI
import AppIntents

// The widget fetches the rates itself (signing apps usually can't share storage between the app
// and its widget), keeps its own previous values for the arrows, and follows the iPhone's language.

enum WidgetFetch {
    static func run() async {
        async let t = try? RateFetcher.fetch()
        async let i = try? IraqFetcher.dollar()
        async let g = try? IraqFetcher.gold21()
        let (tv, iv, gv) = await (t, i, g)
        if let v = tv { Rates.put(.toman, v) }
        if let v = iv { Rates.put(.iqd, v) }
        if let v = gv { Rates.put(.gold, v) }
        if tv != nil || iv != nil || gv != nil { Rates.touch() }
    }
}

@available(iOS 17.0, *)
struct RefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh rates"
    func perform() async throws -> some IntentResult {
        await WidgetFetch.run()
        return .result()
    }
}

struct RateEntry: TimelineEntry {
    let date: Date
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> RateEntry { RateEntry(date: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (RateEntry) -> Void) {
        completion(RateEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RateEntry>) -> Void) {
        Task {
            await WidgetFetch.run()
            let next = Date().addingTimeInterval(15 * 60)
            completion(Timeline(entries: [RateEntry(date: Date())], policy: .after(next)))
        }
    }
}

private let bgGradient = LinearGradient(colors: [Color(red: 0.06, green: 0.23, blue: 0.53), Color(red: 0.03, green: 0.10, blue: 0.24)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
private let muted = Color(red: 0.73, green: 0.80, blue: 0.92)
private let green = Color(red: 0.20, green: 0.88, blue: 0.63)
private let red = Color(red: 1.0, green: 0.36, blue: 0.42)
private let goldColor = Color(red: 0.96, green: 0.77, blue: 0.32)

extension View {
    @ViewBuilder func widgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            self.containerBackground(for: .widget) { bgGradient }
        } else {
            self.padding().background(bgGradient)
        }
    }
}

struct RatesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RateEntry
    private let l = Lang.device

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            HStack {
                Text(Rates.time.map { l.num(Num.when($0)) } ?? "—")
                    .font(.system(size: 11)).foregroundColor(muted).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                refreshButton
            }
            row("🇮🇶", .iqd, S.iqd(l), .white)
            row("🇮🇷", .toman, S.toman(l), .white)
            row("🥇", .gold, family == .systemSmall ? "" : S.iqd(l), goldColor)
        }
        .environment(\.layoutDirection, l.rtl ? .rightToLeft : .leftToRight)
        .widgetBackground()
    }

    @ViewBuilder private var refreshButton: some View {
        let icon = Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
            .frame(width: 26, height: 26).background(Circle().fill(green))
        if #available(iOSApplicationExtension 17.0, *) {
            Button(intent: RefreshIntent()) { icon }.buttonStyle(.plain)
        } else {
            icon
        }
    }

    private func row(_ flag: String, _ k: RateKey, _ unit: String, _ color: Color) -> some View {
        let t = Rates.trend(k)
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(family == .systemSmall ? flag : flag + " " + S.oneUsd(l)).font(.system(size: 13)).foregroundColor(muted)
            Spacer(minLength: 2)
            Text(Rates.show(k, l)).font(.system(size: family == .systemSmall ? 15 : 17, weight: .semibold))
                .foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
            if t != 0 { Text(Rates.arrow(t)).font(.system(size: 9)).foregroundColor(t > 0 ? green : red) }
            if !unit.isEmpty { Text(unit).font(.system(size: 12)).foregroundColor(muted) }
        }
    }
}

@main
struct RatesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RatesWidget", provider: Provider()) { entry in
            RatesWidgetView(entry: entry)
        }
        .configurationDisplayName(S.widgetName(Lang.device))
        .description("IQD · Toman · Gold 21")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
