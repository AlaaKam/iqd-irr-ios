import SwiftUI
import UIKit
import WebKit
import WidgetKit

// MARK: - Look (same colors as the Android app)

enum Theme {
    static let bgTop = Color(hex: 0x0A2352), bg = Color(hex: 0x061430)
    static let card = Color(hex: 0x0D2147), cardStroke = Color(hex: 0x1D3C73)
    static let field = Color(hex: 0x081A3A), fieldStroke = Color(hex: 0x21417A)
    static let muted = Color(hex: 0x9DB4DA), faint = Color(hex: 0x5F7BA8)
    static let green = Color(hex: 0x34E0A1), teal = Color(hex: 0x14B8A6)
    static let gold = Color(hex: 0xF5C451), red = Color(hex: 0xFF5C6C), blue = Color(hex: 0x4DA3FF)
    static let glass = Color(hex: 0x12295A), glassStroke = Color(hex: 0x2D5BA8)
    static let rateCard = LinearGradient(colors: [Color(hex: 0x0F3A86), Color(hex: 0x0B2453)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let screen = LinearGradient(colors: [bgTop, bg], startPoint: .top, endPoint: .bottom)
    static let greenButton = LinearGradient(colors: [green, teal], startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Hooj for English and Arabic; Persian keeps the iPhone's own font.
func appFont(_ size: CGFloat, _ l: Lang, bold: Bool = false) -> Font {
    l == .fa ? .system(size: size, weight: bold ? .semibold : .regular) : .custom("F37HoojArabicTrial-Demi", size: size)
}

struct RoundButton<Content: View>: View {
    var size: CGFloat = 42
    var filled = false
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            content()
                .frame(width: size, height: size)
                .background(
                    Circle().fill(filled ? AnyShapeStyle(Theme.greenButton) : AnyShapeStyle(Theme.glass))
                        .overlay(Circle().stroke(filled ? Color.clear : Theme.glassStroke, lineWidth: 1)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Main screen

/// Height of the rates card, so the converter card can match it.
struct CardHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

enum Field: Int { case usd = 0, iqd, toman }

struct MainView: View {
    @AppStorage("lang") private var langRaw = 0
    @Environment(\.scenePhase) private var phase
    private var l: Lang { Lang(rawValue: langRaw) ?? .en }

    @State private var tick = 0                 // bump to redraw saved rates
    @State private var loading = false
    @State private var usd = ""
    @State private var iqd = ""
    @State private var toman = ""
    @State private var lastEdited: Field = .usd
    @State private var toast: String?
    @State private var manualKey: RateKey?
    @State private var manualText = ""
    @State private var rateCardHeight: CGFloat = 0
    @State private var chartTab: Int?
    @State private var showSettings = false
    @FocusState private var focused: Field?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    rateCard
                        .background(GeometryReader { g in
                            Color.clear.preference(key: CardHeightKey.self, value: g.size.height)
                        })
                    converter
                    thousandBox
                    Text("Designed and programmed by AK")
                        .font(appFont(12, .en))
                        .kerning(0.8)
                        .foregroundStyle(LinearGradient(colors: [Theme.green, Color(hex: 0x22D3EE), Theme.gold],
                                                        startPoint: .leading, endPoint: .trailing))
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, 4)
                        .onTapGesture { focused = nil }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                // Tapping the empty space between cards closes the keyboard.
                .background(Color.clear.contentShape(Rectangle()).onTapGesture { focused = nil })
                .id(tick)
            }
            .onPreferenceChange(CardHeightKey.self) { rateCardHeight = $0 }
            .scrollDismissesKeyboard(.immediately)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(S.done(l)) { focused = nil }.font(.system(size: 17, weight: .semibold))
                }
            }
            .background(Theme.screen.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(get: { chartTab != nil }, set: { if !$0 { chartTab = nil } })) {
                ChartScreen(tab: chartTab ?? 0)
            }
            .navigationDestination(isPresented: $showSettings) { SettingsScreen() }
        }
        .environment(\.layoutDirection, l.rtl ? .rightToLeft : .leftToRight)
        .preferredColorScheme(.dark)
        .overlay(alignment: .bottom) { toastView }
        .alert(manualKey == .iqd ? S.manualIqd(l) : S.manualToman(l),
               isPresented: Binding(get: { manualKey != nil }, set: { if !$0 { manualKey = nil } })) {
            TextField(manualKey == .iqd ? "1,665" : "267,400", text: $manualText).keyboardType(.numberPad)
            Button(S.save(l)) { saveManual() }
            Button(S.cancel(l), role: .cancel) {}
        }
        .onAppear {
            Notifier.requestPermission()
            if Date().timeIntervalSince(Rates.time ?? .distantPast) > 5 * 60 { refresh(userAsked: false) }
            if !Backfill.done { Task { await Backfill.run() } }
        }
        .onChange(of: phase) { p in
            if p == .active { tick += 1 }
            if p == .background { Background.schedule() }
        }
        .onChange(of: langRaw) { _ in reformatFields() }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 7) {
            VStack(alignment: .leading, spacing: 2) {
                Text(S.title(l)).font(appFont(19, l, bold: true)).foregroundColor(.white).lineLimit(2)
                Text(loading ? S.updating(l) : (Rates.time.map { String(format: S.updated(l), l.num(Num.when($0))) } ?? S.tapRefresh(l)))
                    .font(appFont(12, l)).foregroundColor(Theme.muted).lineLimit(2)
            }
            Spacer(minLength: 4)
            RoundButton(action: { showSettings = true }) {
                Image(systemName: "gearshape.fill").foregroundColor(.white)
            }
            ShareLink(item: ShareText.make(l)) {
                Image(systemName: "square.and.arrow.up").foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Theme.glass).overlay(Circle().stroke(Theme.glassStroke)))
            }
            RoundButton(filled: true, action: { refresh(userAsked: true) }) {
                Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                    .rotationEffect(.degrees(loading ? 360 : 0))
                    .animation(loading ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: loading)
            }
        }
    }

    // MARK: rates card

    private var rateCard: some View {
        VStack(spacing: 0) {
            rateRow(.iqd, label: "🇮🇶  " + S.oneUsd(l), unit: S.iqd(l), color: .white, tab: 0, manual: true)
            Divider().overlay(Theme.glassStroke.opacity(0.3))
            rateRow(.toman, label: "🇮🇷  " + S.oneUsd(l), unit: S.toman(l), color: .white, tab: 1, manual: true)
            Divider().overlay(Theme.glassStroke.opacity(0.3))
            rateRow(.gold, label: "🥇  " + S.gold21(l), unit: S.iqd(l), color: Theme.gold, tab: 2, manual: false)
            Divider().overlay(Theme.glassStroke.opacity(0.3))
            Button { chartTab = 0 } label: {
                Text(S.viewChart(l)).font(appFont(15, l)).foregroundColor(Theme.green)
                    .frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 24).fill(Theme.rateCard)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.glassStroke, lineWidth: 1)))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
    }

    private func rateRow(_ k: RateKey, label: String, unit: String, color: Color, tab: Int, manual: Bool) -> some View {
        let t = Rates.trend(k)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).font(appFont(15, l)).foregroundColor(Theme.muted)
            Spacer(minLength: 6)
            Text(Rates.show(k, l)).font(appFont(22, l, bold: true)).foregroundColor(color)
            if t != 0 {
                Text(Rates.arrow(t)).font(.system(size: 12)).foregroundColor(t > 0 ? Theme.green : Theme.red)
            }
            Text(unit).font(appFont(13, l)).foregroundColor(Theme.muted)
        }
        .frame(minHeight: 58)
        .contentShape(Rectangle())
        .onTapGesture { chartTab = tab }
        .onLongPressGesture {
            guard manual else { return }
            manualText = Rates.get(k) > 0 ? l.num(Num.whole(Rates.get(k))) : ""
            manualKey = k
        }
    }

    // MARK: converter

    private var converter: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("🇺🇸  " + S.usdLabel(l)).font(appFont(13, l)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture { focused = nil }
                Spacer()
                RoundButton(size: 32, action: shareScreenshot) {
                    Image(systemName: "camera.fill").font(.system(size: 13)).foregroundColor(Theme.green)
                }
            }
            field(.usd, text: $usd, unit: "$")
            Text("🇮🇶  " + S.iqdLabel(l)).font(appFont(13, l)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture { focused = nil }
            field(.iqd, text: $iqd, unit: S.iqdUnit(l))
            Text("🇮🇷  " + S.tomanLabel(l)).font(appFont(13, l)).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture { focused = nil }
            field(.toman, text: $toman, unit: S.toman(l))
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: rateCardHeight)
        .background(RoundedRectangle(cornerRadius: 24).fill(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.cardStroke, lineWidth: 1)))
    }

    private func field(_ f: Field, text: Binding<String>, unit: String) -> some View {
        let bound = Binding<String>(
            get: { text.wrappedValue },
            set: { new in
                text.wrappedValue = l.num(Num.groupTyping(new, maxDecimals: f == .usd ? 2 : 0))
                lastEdited = f
                convert()
            })
        return HStack {
            TextField(l.num("0"), text: bound)
                .keyboardType(f == .usd ? .decimalPad : .numberPad)
                .font(appFont(18, l, bold: true))
                .foregroundColor(.white)
                .focused($focused, equals: f)
            Text(unit).font(appFont(14, l)).foregroundColor(Theme.muted)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(Capsule().fill(Theme.field)
            .overlay(Capsule().stroke(focused == f ? Theme.green : Theme.fieldStroke, lineWidth: focused == f ? 1.5 : 1)))
        .padding(.bottom, 4)
    }

    /// Fixed box: what 1,000 Iraqi dinars are worth in toman, with the amount in Arabic words.
    private var thousandBox: some View {
        let ir = Rates.get(.iqd), tr = Rates.get(.toman)
        let toman = ir > 0 && tr > 0 ? 1000 / ir * tr : 0
        return VStack(spacing: 3) {
            Text("\(S.per1000(l)) \(toman > 0 ? l.num(Num.whole(toman)) : "—") \(S.toman(l))")
                .font(appFont(17, l, bold: true)).foregroundColor(.white).multilineTextAlignment(.center)
            if toman > 0 {
                Text(Words.toman(toman)).font(appFont(14, .ar)).foregroundColor(Theme.gold)
                    .environment(\.layoutDirection, .rightToLeft)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12).padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.cardStroke, lineWidth: 1)))
        .contentShape(Rectangle())
        .onTapGesture { focused = nil }
    }

    private func convert() {
        let tr = Rates.get(.toman), ir = Rates.get(.iqd)
        let src = lastEdited == .usd ? usd : lastEdited == .iqd ? iqd : toman
        var dollars: Double? = nil
        if let v = Num.parse(src) {
            switch lastEdited {
            case .usd: dollars = v
            case .iqd: dollars = ir > 0 ? v / ir : nil
            case .toman: dollars = tr > 0 ? v / tr : nil
            }
        }
        if lastEdited != .usd { usd = dollars.map { l.num(Num.money($0)) } ?? "" }
        if lastEdited != .iqd { iqd = (dollars != nil && ir > 0) ? l.num(Num.whole(dollars! * ir)) : "" }
        if lastEdited != .toman { toman = (dollars != nil && tr > 0) ? l.num(Num.whole(dollars! * tr)) : "" }
    }

    private func reformatFields() {
        if !usd.isEmpty { usd = l.num(Num.groupTyping(usd, maxDecimals: 2)) }
        if !iqd.isEmpty { iqd = l.num(Num.groupTyping(iqd, maxDecimals: 0)) }
        if !toman.isEmpty { toman = l.num(Num.groupTyping(toman, maxDecimals: 0)) }
        tick += 1
    }

    // MARK: actions

    private func refresh(userAsked: Bool) {
        guard !loading else { return }
        loading = true
        Task { @MainActor in
            var r = await Updater.run()
            if !r.toman, let v = await WebRate.fetch() {
                if Rates.put(.toman, v) { r.changed = true }
                History.shared.add(.toman, Date(), v)
                Rates.touch()
                r.toman = true
            }
            loading = false
            WidgetCenter.shared.reloadAllTimelines()
            convert()
            tick += 1
            guard userAsked else { return }
            if r.toman && r.iqd && r.gold { show(S.ratesUpdated(l)) }
            else if !r.any { show(S.noConnection(l)) }
            else {
                var m = S.couldnt(l)
                if !r.toman { m += " " + S.toman(l) }
                if !r.iqd { m += " " + S.iqd(l) }
                if !r.gold { m += " " + S.goldWord(l) }
                show(m)
            }
        }
    }

    private func saveManual() {
        guard let k = manualKey, let v = Num.parse(manualText) else { return }
        let ok = k == .iqd ? (v >= 500 && v <= 20000) : (v >= RateFetcher.minRate && v <= RateFetcher.maxRate)
        if ok {
            Rates.put(k, v.rounded())
            History.shared.add(k, Date(), v.rounded())
            Rates.touch()
            WidgetCenter.shared.reloadAllTimelines()
            convert()
            tick += 1
        } else {
            show(S.badRate(l))
        }
    }

    private func show(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { withAnimation { toast = nil } }
    }

    @ViewBuilder private var toastView: some View {
        if let t = toast {
            Text(t).font(appFont(14, l)).foregroundColor(.white)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(Capsule().fill(Color.black.opacity(0.85)))
                .padding(.bottom, 40)
                .transition(.opacity)
        }
    }

    /// Picture of the rates and the converter with the amount typed in (no buttons), shared via iOS.
    private func shareScreenshot() {
        guard [usd, iqd, toman].contains(where: { Num.parse($0) != nil }) else {
            show(S.enterAmount(l))
            focused = .usd
            return
        }
        focused = nil
        let card = SnapshotCard(l: l, usd: usd, iqd: iqd, toman: toman)
            .environment(\.layoutDirection, l.rtl ? .rightToLeft : .leftToRight)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let image = renderer.uiImage else { return }
        let vc = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var top = root
        while let p = top?.presentedViewController { top = p }
        vc.popoverPresentationController?.sourceView = top?.view
        top?.present(vc, animated: true)
    }
}

/// What the screenshot shows: title, time, the three rates and the converter values.
struct SnapshotCard: View {
    let l: Lang, usd: String, iqd: String, toman: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(S.title(l)).font(appFont(20, l, bold: true)).foregroundColor(.white)
                if let t = Rates.time {
                    Text(String(format: S.updated(l), l.num(Num.when(t)))).font(appFont(12, l)).foregroundColor(Theme.muted)
                }
            }
            VStack(spacing: 0) {
                row("🇮🇶  " + S.oneUsd(l), Rates.show(.iqd, l), Rates.trend(.iqd), S.iqd(l), .white)
                row("🇮🇷  " + S.oneUsd(l), Rates.show(.toman, l), Rates.trend(.toman), S.toman(l), .white)
                row("🥇  " + S.gold21(l), Rates.show(.gold, l), Rates.trend(.gold), S.iqd(l), Theme.gold)
            }
            .padding(.horizontal, 18).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 22).fill(Theme.rateCard))
            VStack(alignment: .leading, spacing: 8) {
                box("🇺🇸  " + S.usdLabel(l), usd, "$")
                box("🇮🇶  " + S.iqdLabel(l), iqd, S.iqdUnit(l))
                box("🇮🇷  " + S.tomanLabel(l), toman, S.toman(l))
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22).fill(Theme.card))
            Text("Designed and programmed by AK").font(appFont(11, .en))
                .foregroundStyle(LinearGradient(colors: [Theme.green, Color(hex: 0x22D3EE), Theme.gold],
                                                startPoint: .leading, endPoint: .trailing))
                .frame(maxWidth: .infinity)
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(20)
        .frame(width: 390)
        .background(Theme.screen)
    }

    private func row(_ label: String, _ value: String, _ t: Int, _ unit: String, _ c: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).font(appFont(14, l)).foregroundColor(Theme.muted)
            Spacer()
            Text(value).font(appFont(20, l, bold: true)).foregroundColor(c)
            if t != 0 { Text(Rates.arrow(t)).font(.system(size: 11)).foregroundColor(t > 0 ? Theme.green : Theme.red) }
            Text(unit).font(appFont(12, l)).foregroundColor(Theme.muted)
        }
        .frame(minHeight: 48)
    }

    private func box(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(appFont(13, l)).foregroundColor(Theme.muted)
            HStack {
                Text(value.isEmpty ? l.num("0") : value).font(appFont(20, l, bold: true)).foregroundColor(.white)
                Spacer()
                Text(unit).font(appFont(14, l)).foregroundColor(Theme.muted)
            }
            .padding(.horizontal, 14).frame(height: 50)
            .background(Capsule().fill(Theme.field).overlay(Capsule().stroke(Theme.fieldStroke)))
        }
    }
}

// MARK: - Backup for the toman rate: load arzdigital in an invisible browser and read the page text

@MainActor
final class WebRate: NSObject, WKNavigationDelegate {
    private var web: WKWebView?
    private var cont: CheckedContinuation<Double?, Never>?
    private static var current: WebRate?

    static func fetch() async -> Double? {
        let w = WebRate()
        current = w
        let v = await w.run()
        current = nil
        return v
    }

    private func run() async -> Double? {
        await withCheckedContinuation { (c: CheckedContinuation<Double?, Never>) in
            cont = c
            let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            wv.navigationDelegate = self
            web = wv
            wv.load(URLRequest(url: URL(string: RateFetcher.pageURL)!))
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in self?.finish(nil) }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            for delay in [1.5, 4.0] {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                let text = try? await webView.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String
                let v = RateFetcher.parse(text ?? "")
                if v > 0 { finish(v); return }
            }
        }
    }

    private func finish(_ v: Double?) {
        guard let c = cont else { return }
        cont = nil
        web?.stopLoading()
        web = nil
        c.resume(returning: v)
    }
}
