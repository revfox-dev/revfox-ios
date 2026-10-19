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
- **Managed or observer mode** — let RevFox drive the purchase, or keep your own StoreKit code and hand it the result.
- **Works offline** — entitlements are served from cache, and unreported purchases are retried from Apple's own unfinished-transaction list.
- **Anonymous customers** — someone can buy before they ever sign up, and their purchases follow them into the account they create.
- **Self-hosted** — `baseURL` is part of the public configuration, not a build-time secret.

## Requirements

- iOS 16.0+
- Swift 6.0 / Xcode 16+
- A running [RevFox backend](https://github.com/RevenueFox/revfox)

## Installation

### Swift Package Manager

Add the package in Xcode via **File → Add Package Dependencies**, or declare it directly:

```swift
dependencies: [
    .package(url: "https://github.com/RevenueFox/revfox-ios.git", from: "0.1.0")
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

## Documentation

A documentation site covering configuration, observer mode, identity, restoring purchases
and the backend API is on the way. Until it lands, the [backend
repository](https://github.com/RevenueFox/revfox) is the reference for the server side.

Questions and bug reports are welcome in [GitHub issues](https://github.com/RevenueFox/revfox-ios/issues).

## License

MIT. See [LICENSE](LICENSE).
