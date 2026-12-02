# NOTES — IQD ⇄ IRR (iPhone)

Working notes for continuing this project in a new chat. Keep the **Changelog** at the bottom updated after every change.
The Android version lives in a separate repository: [AlaaKam/iqd-irr-android](https://github.com/AlaaKam/iqd-irr-android) (its own `NOTES.md`, which has the full feature history).

> Never put signing certificates, passwords, tokens or any other secret in this repository or in this file.

## What the app does

The iPhone port of the Android app, with the same features:

- **Rates card**: 🇮🇶 1 $ = X IQD · 🇮🇷 1 $ = X Toman · 🥇 Gold 21 (IQD per mithqal), with green ▲ / red ▼ for the last change. Tap a rate → its chart; long-press dinar or toman → type it by hand.
- **Converter**: USD → IQD → Toman; typing in any box fills the other two.
- **Fixed box** under the converter: "1,000 IQD = X Toman" with the amount in Arabic words (e.g. "179 ألف و612 تومان"). The converter card matches the rates card's height.
- **Price Index** page (مؤشر الأسعار, formerly "Charts"): Dinar / Toman / Gold tabs, Day / Week / Month / Year below the chart, change %, high/low, drag to read values (Swift Charts). Offline from saved history.
- **Sharing**: share button (top) = text; 📷 next to "US Dollar" = picture of rates + converter (rendered with `ImageRenderer`).
- **Languages**: chosen in **Settings** (no longer on the home screen), instant right-to-left; Persian digits for Persian. About is at the bottom of Settings.
- **Keyboard**: a **Done** button above the number keyboard; tapping labels/empty space or scrolling also closes it.
- **Font**: Hooj (trial) for English and Arabic; Persian uses the system font.
- **Settings**: language, auto update, interval 15 min / 30 min / 1 hour / 3 hours, notifications, sound, and Background App Refresh status with a button to iPhone Settings.
- **Notifications**: custom sound (`notify.caf`), only when a rate changes; each replaces the previous.
- No in-app update on iPhone (agreed): new builds are installed again through the signing app.
- **Widget** (small + medium): the three rates with arrows, update time, and a working ↻ button on iOS 17+.
- Credit line: "Designed and programmed by AK".

## Project structure

| Path | What it is |
|---|---|
| `project.yml` | XcodeGen description of the Xcode project: app target `IQDIRR` (bundle id `com.tomanusd.rate`) + widget extension `RatesWidget` (`com.tomanusd.rate.widget`), Info.plist keys (fonts, background fetch, task id) |
| `.github/workflows/build-ipa.yml` | GitHub Actions: builds the unsigned IPA on a Mac and publishes it |
| `IQDIRR/App.swift` | App entry; registers and schedules the background refresh task |
| `IQDIRR/MainView.swift` | Home screen, theme colors, buttons, converter, share/screenshot, toast, `WebRate` (hidden WKWebView fallback for the toman rate) |
| `IQDIRR/ChartScreen.swift` | Charts page (Swift Charts) |
| `IQDIRR/SettingsScreen.swift` | Settings page |
| `IQDIRR/Core.swift` | `Prefs`, `History` (JSON file in Application Support), `Backfill`, `Updater`, `Background` (BGTaskScheduler), `Notifier`, `ShareText` |
| `IQDIRR/Resources/` | `hooj.otf` (font), `notify.caf` (sound, converted from the Android mp3) |
| `IQDIRR/Assets.xcassets/` | App icon (1024 px, same artwork as Android) |
| `Shared/` | Code used by both the app and the widget: `Lang.swift` (all texts EN/AR/FA, RTL, digits), `Num.swift`, `Words.swift` (Arabic number words), `Fetchers.swift` (network, toman parser, iraqsm fetchers, saved rates + arrows) |
| `RatesWidget/RatesWidget.swift` | WidgetKit widget, its own fetching, refresh intent (iOS 17+) |
| `README.md` | Short build/install overview |

`IQDIRR.xcodeproj` is generated (git-ignored): run `xcodegen generate` to create it.

## How to build

- **Automatic**: every push to `main` runs **Build IPA** (`.github/workflows/build-ipa.yml`) on GitHub's `macos-15` runner:
  1. `brew install xcodegen` → `xcodegen generate`
  2. `xcodebuild … archive` with code signing disabled
  3. zips `Payload/IQDIRR.app` (with `PlugIns/RatesWidget.appex`) into `IQD-IRR-Rates.ipa`
  4. uploads it as a run artifact and replaces the GitHub release **`latest`**
- **Download link (always the newest build)**: https://github.com/AlaaKam/iqd-irr-ios/releases/download/latest/IQD-IRR-Rates.ipa
- Also manually runnable from the Actions tab (**Run workflow**).
- If the build fails, the step prints the `error:` lines from `build.log`; the job log can be read through the GitHub API (public repo).
- **Install**: the IPA is **unsigned**. The user signs it with a third-party signing app on the iPhone (turn on signing of extensions/plugins so the widget is kept), installs, opens once, allows notifications.
- On a Mac: `brew install xcodegen && xcodegen generate`, open `IQDIRR.xcodeproj`.

## Where the rates come from

Same sources as Android:

| Rate | Source |
|---|---|
| Toman per $1 | arzdigital.com converter page (HTML, parsed by `RateFetcher.parse`; hidden WKWebView fallback in the app) |
| IQD per $1 (Baghdad Al-Kifah street rate) | `https://iraqsm.com/data/fx.json` → `parallel.sell` (IQWealth, free, attribution in About) |
| Gold 21K per mithqal | `https://iraqsm.com/data/gold.json` → `gramByCarat[21].mithqalIqd` |
| One-time chart history | priceto.day (toman, tgju), iraqsm `fx-history.json` (dinar), `gold.json` history (gold, 7 days) |

**Update frequency**: the chosen interval (15/30/60/180 min) is the *earliest* time iOS may run the background task — **iOS decides the actual time** (usually several times a day, more often for frequently used apps; Low Power Mode pauses it). Also on opening the app (if older than 5 min) and on refresh. The widget asks for a new timeline every 15 min (iOS budgets this, typically 15–60 min).

## Minimum iOS version and why

- **iOS 16.0**: Swift Charts, `ImageRenderer` (screenshot), `NavigationStack`, `ShareLink`, text fields inside alerts.
- **iOS 17+** adds the widget's interactive ↻ button (`AppIntent` buttons) and the new widget background API; on iOS 16 the widget still works, without the button.

## Problems we hit and how we fixed them

- **No Mac in the build environment** → XcodeGen + GitHub Actions macOS runner building an unsigned IPA.
- **First build failed**: `@State private var usd = "", iqd = "", toman = ""` — a property wrapper can't apply to several variables → split into three `@State` lines.
- **App and widget can't share storage after re-signing** (signing apps usually drop App Group entitlements) → the widget fetches rates itself, keeps its own previous values for arrows, and follows the iPhone's language instead of the in-app choice.
- **Notification sounds must be caf/aiff/wav on iOS** → the mp3 was converted to `notify.caf` (16-bit PCM, 2.4 s).
- Background timing cannot be forced on iOS → explained in Settings with the Background App Refresh status.

## Known issues / not yet verified

- **Notifications arrive on some days and not others** (reported by the user): expected with iOS background refresh — it doesn't run after the app is swiped away, in Low Power Mode, or when iOS gives the app little time. The only reliable fix is server push (APNs), which needs the paid Apple Developer account — **the user decided not to pay; notifications on iPhone stay best-effort.**
- Tested by the user and working (Dec 2026). Still worth re-checking after changes: check rates loading (toman especially), languages/RTL, chart drag, screenshot/text share, notification + sound, and that the signing app keeps the widget.
- Manual rates typed in the app don't appear in the widget (separate storage, see above).
- The widget's language is the iPhone's language, not the in-app choice.
- Toman chart history (tgju) and live toman (arzdigital) may differ → visible step in the chart.
- Hooj is a **trial** font: personal use only; license needed before publishing.
- Unsigned IPA depends on the third-party signing service; if its certificate is revoked the app stops opening until re-signed.

## Ideas for future improvements

- **Mac**: try iPhone widgets on Mac (macOS 14+, "Use iPhone Widgets"); otherwise add a macOS target with a menu-bar rate + widget (a clean widget likely needs a paid Apple Developer account).
- TestFlight distribution ($99/year Apple Developer Program) for official signing, App Groups (shared app↔widget data) and fewer background limits.
- Rate alerts, more cities (paid iraqsm plan), second toman source.

## Changelog

- **2026-12-02 · 1.1 (build 2)** — "Charts" renamed **Price Index**; fixed **1,000 IQD → toman** box with Arabic words; smaller converter matching the rates card; language + About moved to Settings; **keyboard fix** (Done button, tap outside / scroll to close).
- **2026-11-29** — Added NOTES.md.
- **2026-11-29** — Fixed first build error (`@State` declarations); first successful unsigned IPA build and `latest` release.
- **2026-11-29** — Initial iPhone version: app, widget, charts, settings, languages, sharing, GitHub Actions IPA build.
