# IQD ⇄ IRR (iPhone)

The iPhone version of the IQD ⇄ IRR rates app: Iraqi dinar (Baghdad Al-Kifah street rate), Iranian toman
(arzdigital.com) and gold 21 (IQWealth / iraqsm.com), with a converter, charts, a home-screen widget,
notifications, and English / Arabic / Persian.

## Build

Every push to `main` builds an **unsigned IPA** on GitHub's Mac (see `.github/workflows/build-ipa.yml`).
Download it from the **Releases → latest** page, or from the workflow run's artifacts.

To build on a Mac instead: `brew install xcodegen && xcodegen generate`, then open `IQDIRR.xcodeproj`.

## Install with a signing app

1. Download `IQD-IRR-Rates.ipa` from Releases → latest on your iPhone.
2. Open it in your signing app and sign it. If there's an option to sign **extensions / plugins**, turn it on (that's the widget).
3. Install, then open the app once and allow notifications.
4. Widget: long-press the home screen → **+** → find **IQD ⇄ IRR**.

## Notes

- iPhone decides when background updates run (usually several times a day). The widget refreshes itself about every 15–30 minutes.
- The widget loads its own rates and follows the iPhone's language.
- The Hooj font is a trial font: fine for personal use; a license is needed before sharing the app publicly.
