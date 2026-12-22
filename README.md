# FCT PLUS iOS

**A thin native iOS wrapper for the existing FCT PLUS website.** This repository does not rebuild the FCT PLUS product as a separate native application.

## Product boundary

- The app opens the production site: https://fctplus.lovable.app
- All business screens, workflows, accounts, and records remain on the existing website and Supabase backend.
- The app uses WKWebView's persistent default website data store so website cookies and login sessions can be retained between launches.
- No website, Android app, Supabase schema, account, or production data is changed by this repository.
- Native Swift code is limited to the app container and optional device capabilities.

## Native capabilities scaffold

- WKWebView navigation, including same-window handling for `target="_blank"` and `window.open`.
- External web links open outside the app; `mailto:` and `tel:` links are handed to iOS.
- Native bridge contract for location, camera, document selection, file sharing, and push permission.
- APNs registration callbacks and notification-open forwarding.

The web page can request a native operation using:

```javascript
window.webkit.messageHandlers.fctNative.postMessage({ action: "requestLocation" });
```

Native results are dispatched as `fctNativeResult` CustomEvents. APNs token delivery to the existing backend still requires a secured server-side registration endpoint and correctly configured Apple push credentials. The app must not contain a Supabase service-role key.

## Build

Requires Xcode 16+ and XcodeGen:

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project FCTPlus.xcodeproj -scheme FCTPlus -destination 'generic/platform=iOS Simulator' build
```

GitHub Actions builds an unsigned Simulator app and an unsigned iOS-device build for compile validation. These artifacts are **not signed installable IPAs**. Installing on a physical iPhone and distributing through TestFlight/App Store require an Apple Developer team, signing certificate/profile, APNs configuration, and App Store Connect credentials. Those secrets must be configured in GitHub Actions before a signed archive/export workflow can be enabled.

## Repository scope

This is the standalone FCT PLUS iOS wrapper project. Do not place Android or website source changes in this repository.
