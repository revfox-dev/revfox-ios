# RevFox

Open-source in-app purchase and subscription infrastructure for iOS.

RevFox wraps StoreKit 2, reports transactions to a RevFox backend **you** run, and
tells you what each customer is entitled to. There is no vendor in the middle: you
point the SDK at your own server with one URL, and the data stays yours.

It is headless by design — no paywall UI, no view controllers. You get products,
entitlements and a stream of customer updates, and you build whatever screen you want
on top.

## Highlights

- **StoreKit 2 only** — async/await throughout, signed transactions, no legacy receipt parsing.
- **Every App Store offer and sheet** — intro eligibility, promotional offers signed by your RevFox server, win-back offers, offer codes, subscription management, refund requests, purchases started from the App Store, and StoreKit messages on your schedule.
- **Managed or observer mode** — let RevFox drive the purchase, or keep your own StoreKit code and hand it the result.
- **Works offline** — entitlements come from the cached snapshot and StoreKit's current entitlements, expire on time, and are there on a first launch too; unreported purchases are retried from Apple's own unfinished-transaction list.
- **Anonymous customers** — someone can buy before they ever sign up, and their purchases follow them into the account they create.
- **Self-hosted** — `baseURL` is part of the public configuration, not a build-time secret.

## Requirements

- iOS 15.0+
- Swift 6.0 / Xcode 16+
- A running [RevFox backend](https://github.com/revfox-dev/revfox)

## Installation

### Swift Package Manager

Add the package in Xcode via **File → Add Package Dependencies**, or declare it directly:

```swift
dependencies: [
    .package(url: "https://github.com/revfox-dev/revfox-ios.git", from: "0.1.0")
]
```

### CocoaPods

```ruby
pod 'RevFox', '~> 0.1'
```

## Quick start

Configure once, as early in launch as you can:

```swift
import RevFox

#if DEBUG
RevFox.logLevel = .debug  // log every request and response; default is .info
#endif

try RevFox.shared.initialize(
    RevFoxConfiguration(
        apiKey: "your-api-key",
        baseURL: URL(string: "https://revfox.your-domain.com")!
    )
)
```

Fetch what you sell, and sell it:

```swift
let products = try await RevFox.shared.fetchProducts(ids: ["pro_monthly"])
let result = try await RevFox.shared.purchase(products[0])
```

React to what the customer is entitled to, from anywhere:

```swift
for await customer in RevFox.shared.customerUpdates {
    isPro = customer.benefits.contains("pro")
}
```

And when they sign in, carry their purchases over:

```swift
try await RevFox.shared.setCustomer(id: "user_123")
```

Describe the customer on the dashboard. Device, app version, locale and storefront are
reported automatically; anything personal is only sent when you set it:

```swift
RevFox.shared.setEmail("ada@example.com")
RevFox.shared.setPushToken(deviceToken)
RevFox.shared.setAttributes(["plan": "team"])
```

To see which Apple Search Ads campaign, ad group and keyword brought each customer, turn on
AdServices attribution at launch and enable Apple Search Ads under Integrations on the
dashboard. It needs no App Tracking Transparency consent:

```swift
RevFox.shared.enableAdServicesAttributionTokenCollection()
```

## Privacy

The SDK ships a privacy manifest (`PrivacyInfo.xcprivacy`) for what it collects on its own: purchase
history, not linked to the user's identity and not used for tracking, under a customer ID the SDK
generates at random. Xcode adds it to your app's privacy report.

Data you hand over is yours to declare in App Store Connect:

| Call | App Store privacy category |
|---|---|
| `initialize` with a `customerId`, or `setCustomer(id:)`, with your own user IDs | Identifiers → User ID, and mark Purchase History as linked to the user |
| `collectDeviceIdentifiers()` | Identifiers → Device ID (IDFV), plus the IP address and device model. If your app links AdSupport and the user allows tracking, it also sends the IDFA: declare Device ID used for tracking |
| An attribution tool's install ID (`setAdjustID`, `setAppsflyerID`, `setFirebaseAppInstanceID`, …) | Also collects the device identifiers above, unless `automaticDeviceIdentifierCollectionEnabled` is `false` |
| `setEmail` | Contact Info → Email Address |
| `setDisplayName` | Contact Info → Name |
| `setPhoneNumber` | Contact Info → Phone Number |
| `setPushToken` | Identifiers → Device ID |
| `setAdvertisingIdentifier` (IDFA) | Identifiers → Device ID; collected only after App Tracking Transparency consent |
| `setMediaSource`, `setCampaign`, `setAdGroup`, `setAd`, `setKeyword`, `setCreative`, `enableAdServicesAttributionTokenCollection` | Usage Data → Advertising Data |
| Integration IDs (`setAdjustID`, `setAppsflyerID`, `setAmplitudeUserID`, …) | Identifiers → User ID or Device ID; tracking if you use them to link your users with other companies' data for advertising |
| `setAttributes` | whatever the custom values are |

`collectDeviceIdentifiers()` also has the backend record the IP address the app connects from, and
the SDK send the device model and OS version; without it, neither is collected.

## Documentation

The full guide, covering configuration, purchases, identity, restoring, observer mode,
attributes and errors, is at [revfox.dev/docs-ios.html](https://revfox.dev/docs-ios.html). The
[RevFox docs](https://revfox.dev/docs.html) cover the server, webhooks and the server API.

Questions and bug reports are welcome in [GitHub issues](https://github.com/revfox-dev/revfox-ios/issues).

## License

MIT, copyright (c) 2026 The RevFox Authors, listed in [AUTHORS](AUTHORS). See [LICENSE](LICENSE).

Contributions are welcome under the MIT license; see [CONTRIBUTING.md](CONTRIBUTING.md).
