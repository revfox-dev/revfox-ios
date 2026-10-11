# RevFox Example

A minimal SwiftUI harness for exercising the SDK against a Revfox backend
running on the development machine. It consumes the package from `../..`, so
any local SDK change is picked up on the next build.

## Run the backend

From the [revfox](https://github.com/RevenueFox/revfox) checkout:

```bash
cd backend
go run ./cmd/revfox -target ingest -ingest-addr :8081 -config ../conf/revfox.ini
```

The first start creates and seeds `backend/data/revfox.db`. The seeded apps have
no API key, so give the App Store app one:

```bash
sqlite3 backend/data/revfox.db "UPDATE apps SET api_key='rf_ios_dev_local' WHERE id='app1';"
```

That key is what the example app sends as `Authorization: Bearer …`.

## Run the app

Open `RevFoxExample.xcodeproj` and run it on a simulator, or from the command
line:

```bash
xcodebuild -project RevFoxExample.xcodeproj -scheme RevFoxExample \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

Fill in the base URL, API key and (optionally) a customer ID, then tap
**Initialize**. The Status and Customer sections show what the SDK resolved and
what the backend returned. `initialize(_:)` runs once per process, so use
**Reset local state** plus a relaunch to replay a first launch.

The app talks to the backend over plain http, which `Info.plist` allows through
`NSAllowsLocalNetworking`, and which the SDK requires `allowInsecure: true` for.

## Products

`Products.storekit` declares the two subscriptions the seeded `pro` package maps
to — `example_pro_monthly` ($9.99/month, one week free) and `example_pro_weekly`
($7.99/week) — so products are purchasable without an App Store Connect app.

Xcode applies it from the scheme (Run → Options → StoreKit Configuration) and
syncs it to the simulator itself, so **products only load when the app is run
from Xcode**. Launching the same build with `simctl` leaves StoreKit pointed at
the real App Store, and `fetchPackage(id:)` comes back with zero products. The
path in the scheme is resolved relative to `RevFoxExample.xcodeproj/xcshareddata`
— if it does not resolve, Xcode ignores it silently rather than warning.

## Driving it from the command line

Launch environment variables let the flows be replayed without tapping:

| Variable | Effect |
| --- | --- |
| `REVFOX_BASE_URL` | Overrides the base URL field |
| `REVFOX_API_KEY` | Overrides the API key field |
| `REVFOX_CUSTOMER_ID` | Initializes as this customer instead of anonymously |
| `REVFOX_RESET` | Clears stored SDK state before initializing |
| `REVFOX_AUTO_INITIALIZE` | Initializes on launch |

```bash
SIMCTL_CHILD_REVFOX_RESET=1 \
SIMCTL_CHILD_REVFOX_AUTO_INITIALIZE=1 \
xcrun simctl launch booted com.revfox.example
```

Customer updates are logged under the `com.revfox.example` subsystem, and SDK
requests, raw response bodies, and failures under `com.revfox.sdk`:

```bash
xcrun simctl spawn booted log show --last 2m --style compact \
  --predicate 'subsystem == "com.revfox.example" OR subsystem == "com.revfox.sdk"'
```
