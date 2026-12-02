import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

/// Auto update, interval (15/30/60/180 min), notifications, sound, and iPhone's Background App Refresh.
struct SettingsScreen: View {
    @AppStorage("lang") private var langRaw = 0
    @AppStorage("auto") private var auto = true
    @AppStorage("notify") private var notify = true
    @AppStorage("sound") private var sound = true
    @AppStorage("minutes") private var minutes = 60
    @Environment(\.dismiss) private var dismiss
    @State private var refreshOn = UIApplication.shared.backgroundRefreshStatus == .available
    @State private var showAbout = false
    private var l: Lang { Lang(rawValue: langRaw) ?? .en }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    RoundButton(action: { dismiss() }) {
                        Image(systemName: l.rtl ? "chevron.right" : "chevron.left")
                            .font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                    }
                    Text(S.settings(l)).font(appFont(20, l, bold: true)).foregroundColor(.white)
                }

                card {
                    Text(S.language(l)).font(appFont(16, l)).foregroundColor(.white)
                    HStack(spacing: 8) {
                        ForEach(Lang.allCases) { lang in
                            let on = lang == l
                            Button { langRaw = lang.rawValue; WidgetCenter.shared.reloadAllTimelines() } label: {
                                Text(lang.name).font(appFont(14, lang))
                                    .foregroundColor(on ? Color(hex: 0x062A2A) : Theme.muted)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(Capsule().fill(on ? AnyShapeStyle(Theme.greenButton) : AnyShapeStyle(Theme.field))
                                        .overlay(Capsule().stroke(on ? Color.clear : Theme.fieldStroke)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                card {
                    toggle(S.auto(l), S.autoSub(l), $auto)
                    divider
                    VStack(alignment: .leading, spacing: 12) {
                        Text(S.every(l)).font(appFont(16, l)).foregroundColor(.white)
                        HStack(spacing: 8) {
                            ForEach(Prefs.minutesChoices.indices, id: \.self) { i in
                                let m = Prefs.minutesChoices[i], on = m == minutes
                                Button { minutes = m; Background.schedule() } label: {
                                    Text(S.intervals[i](l)).font(appFont(13, l)).lineLimit(1).minimumScaleFactor(0.8)
                                        .foregroundColor(on ? Color(hex: 0x062A2A) : Theme.muted)
                                        .frame(maxWidth: .infinity, minHeight: 40)
                                        .background(Capsule().fill(on ? AnyShapeStyle(Theme.greenButton) : AnyShapeStyle(Theme.field))
                                            .overlay(Capsule().stroke(on ? Color.clear : Theme.fieldStroke)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .disabled(!auto).opacity(auto ? 1 : 0.4)
                }

                card {
                    toggle(S.notify(l), S.notifySub(l), $notify).disabled(!auto).opacity(auto ? 1 : 0.4)
                    divider
                    toggle(S.sound(l), S.soundSub(l), $sound).disabled(!auto || !notify).opacity(auto && notify ? 1 : 0.4)
                }

                card {
                    Text(S.bgTitle(l)).font(appFont(16, l)).foregroundColor(.white)
                    Text(refreshOn ? S.bgOn(l) : S.bgOff(l)).font(appFont(13, l))
                        .foregroundColor(refreshOn ? Theme.green : Theme.gold)
                    Text(S.bgNote(l)).font(appFont(13, l)).foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    } label: {
                        Text(S.openSettings(l)).font(appFont(14, l)).foregroundColor(Theme.green)
                            .padding(.horizontal, 16).frame(height: 38)
                            .background(Capsule().fill(Theme.glass).overlay(Capsule().stroke(Theme.glassStroke)))
                    }
                    .buttonStyle(.plain)
                }

                Button { showAbout = true } label: {
                    Text("ⓘ  " + S.about(l)).font(appFont(14, l)).foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .background(Theme.screen.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.layoutDirection, l.rtl ? .rightToLeft : .leftToRight)
        .alert(S.about(l), isPresented: $showAbout) {
            Button(S.ok(l), role: .cancel) {}
        } message: { Text(S.aboutText(l)) }
        .onChange(of: auto) { _ in Background.schedule() }
        .onChange(of: notify) { on in if on { Notifier.requestPermission() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            refreshOn = UIApplication.shared.backgroundRefreshStatus == .available
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.glassStroke.opacity(0.3)).frame(height: 1).padding(.vertical, 4)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24).fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.cardStroke, lineWidth: 1)))
    }

    private func toggle(_ title: String, _ sub: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(appFont(16, l)).foregroundColor(.white)
                Text(sub).font(appFont(13, l)).foregroundColor(Theme.muted)
            }
        }
        .tint(Theme.green)
    }
}
