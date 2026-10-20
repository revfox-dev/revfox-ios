# Documentation

This SDK is documented on the RevFox docs site, in the sibling `../revfox-landing` checkout: `docs-ios.html`, published at https://revfox.dev/docs-ios.html. The README covers the same ground in brief.

When you change the public API in `Sources/RevFox/Public`, or how the SDK behaves (configuration, defaults, purchase flow, identity, restore, attributes, errors, privacy), update `docs-ios.html` and the README in the same change. If the change alters what the SDK sends to the backend, also update `docs-sdk-protocol.html` there and `docs/sdk-events/README.md` in `../revfox`.

Document what the code does now, checked against the code. The site's own rules are in `../revfox-landing/AGENTS.md`.
