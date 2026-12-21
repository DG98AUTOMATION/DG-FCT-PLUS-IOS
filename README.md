# FCT PLUS iOS

Native iOS shell for the existing FCT PLUS web application.

- Swift + SwiftUI
- WKWebView loading https://fctplus.lovable.app
- Native bridge for location, camera, document picking and file sharing
- APNs device registration scaffold
- XcodeGen project definition and GitHub Actions CI

## Build locally

Install Xcode 16+ and XcodeGen:

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project FCTPlus.xcodeproj -scheme FCTPlus -destination 'generic/platform=iOS Simulator' build
```

## GitHub Actions

The workflow builds an unsigned simulator app on every push and pull request to main, and can be run manually. A signed device archive/TestFlight upload requires Apple Developer signing assets and App Store Connect credentials stored as GitHub Actions secrets. No signing credentials belong in source control.

## Native bridge contract

The page can call `window.webkit.messageHandlers.fctNative.postMessage({ action: "..." })`.
Supported actions: `requestLocation`, `openCamera`, `pickFile`, `shareFile`, and `requestPushPermission`.

Native results are dispatched to the page as `fctNativeResult` CustomEvents with a JSON detail object. Backend integration for storing APNs tokens must be configured separately using a secured server endpoint; this app never embeds a Supabase service-role key.

## Website and data

The app loads the existing production website and does not modify the website, Android app, Supabase schema, accounts, or records.
