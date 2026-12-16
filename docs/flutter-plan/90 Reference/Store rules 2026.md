---
tags: [reference, stores]
updated: 2026-12-16
---
# Store rules (checked 2026-12-16)

| Store | Rule | What we do |
|---|---|---|
| Google Play | Target Android 16 (API 36) | Flutter 3.50 default |
| Google Play | New personal accounts: closed test, 12 testers, 14 days in a row, before production | Start the closed test early. Production is about 2 weeks after. |
| Google Play | Background location: declaration form, 30 s video, in-app notice before the prompt | Partner app only. Notice screen exists. |
| Google Play | Data safety form, privacy policy URL, account deletion (in app + web link) | Phase S |
| Google Play | Developer verification | PH not in the 2026 list. Play apps auto-registered. |
| App Store | Build with Xcode 26 / iOS 26 SDK. Min iOS 13. | Needs Mac or cloud Mac CI |
| App Store | Account deletion in the app (5.1.1 v) | In Profile |
| App Store | Physical goods: no Apple in-app purchase (3.1.3 e). Cash is OK. | OK |
| App Store | Demo account and live backend for review (2.1). New age rating answers. | At submit |
| App Store | Third-party login needs an equal private option (4.8) | We use own login only (D18) |

Sources: support.google.com/googleplay/android-developer/answer/11926878, /14151465, /9799150; developer.apple.com/news/upcoming-requirements; developer.apple.com/app-store/review/guidelines
