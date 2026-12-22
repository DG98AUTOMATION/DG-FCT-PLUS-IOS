import SwiftUI
import WebKit
import CoreLocation
import UniformTypeIdentifiers
import UserNotifications

struct WebView: UIViewRepresentable {
    @ObservedObject var model: WebContainerModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "fctNative")

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        // Use the persistent website data store so the existing web login session survives app launches.
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        model.webView = webView
        webView.load(URLRequest(url: URL(string: AppConfig.websiteURL)!))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate, CLLocationManagerDelegate, UIDocumentPickerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let model: WebContainerModel
        private let locationManager = CLLocationManager()
        private weak var activeWebView: WKWebView?

        init(model: WebContainerModel) {
            self.model = model
            self.locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let action = body["action"] as? String,
                  let webView = message.webView else { return }
            activeWebView = webView
            switch action {
            case "requestLocation":
                locationManager.delegate = self
                guard CLLocationManager.locationServicesEnabled() else {
                    send(action: "requestLocation", data: ["error": "Location Services are disabled"])
                    return
                }
                switch locationManager.authorizationStatus {
                case .authorizedAlways, .authorizedWhenInUse:
                    locationManager.requestLocation()
                case .notDetermined:
                    locationManager.requestWhenInUseAuthorization()
                case .denied, .restricted:
                    send(action: "requestLocation", data: ["error": "Location permission was denied"])
                @unknown default:
                    send(action: "requestLocation", data: ["error": "Unknown location authorization status"])
                }
            case "openCamera":
                openCamera()
            case "pickFile":
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
                picker.delegate = self
                picker.allowsMultipleSelection = false
                present(picker)
            case "shareFile":
                shareFile(from: body)
            case "requestPushPermission":
                requestPushPermission()
            default:
                send(action: action, data: ["ok": false, "error": "Unsupported native action"])
            }
        }

        private func send(action: String, data: [String: Any]) {
            var payload = data
            payload["action"] = action
            model.sendToWeb("fctNativeResult", payload: payload)
        }

        private func requestPushPermission() {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { [weak self] granted, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted { UIApplication.shared.registerForRemoteNotifications() }
                    self.send(action: "requestPushPermission", data: ["granted": granted, "error": error?.localizedDescription ?? ""])
                }
            }
        }

        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
                manager.requestLocation()
            } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
                send(action: "requestLocation", data: ["error": "Location permission was denied"])
            }
        }

        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            guard let location = locations.last else { return }
            send(action: "requestLocation", data: [
                "latitude": location.coordinate.latitude,
                "longitude": location.coordinate.longitude,
                "accuracy": location.horizontalAccuracy,
                "timestamp": ISO8601DateFormatter().string(from: location.timestamp)
            ])
        }

        func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
            send(action: "requestLocation", data: ["error": error.localizedDescription])
        }

        private func openCamera() {
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                send(action: "openCamera", data: ["error": "Camera is unavailable on this device"])
                return
            }
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.delegate = self
            present(picker)
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            picker.dismiss(animated: true)
            guard let image = info[.originalImage] as? UIImage,
                  let data = image.jpegData(compressionQuality: 0.78) else { return }
            send(action: "openCamera", data: ["mimeType": "image/jpeg", "base64": data.base64EncodedString()])
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
            send(action: "openCamera", data: ["cancelled": true])
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            do {
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                send(action: "pickFile", data: [
                    "name": url.lastPathComponent,
                    "mimeType": UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream",
                    "base64": data.base64EncodedString()
                ])
            } catch {
                send(action: "pickFile", data: ["error": error.localizedDescription])
            }
        }

        private func shareFile(from body: [String: Any]) {
            if let encoded = body["base64"] as? String, let data = Data(base64Encoded: encoded) {
                let fileName = (body["fileName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "FCT-PLUS-export"
                let safeName = URL(fileURLWithPath: fileName).lastPathComponent
                let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
                do {
                    try data.write(to: fileURL, options: .atomic)
                    presentShareSheet(items: [fileURL])
                } catch {
                    send(action: "shareFile", data: ["error": error.localizedDescription])
                }
            } else if let text = body["text"] as? String {
                presentShareSheet(items: [text])
            } else {
                send(action: "shareFile", data: ["error": "Missing file data or text"])
            }
        }

        private func presentShareSheet(items: [Any]) {
            let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let popover = activity.popoverPresentationController {
                popover.sourceView = activeWebView
                popover.sourceRect = activeWebView?.bounds ?? .zero
            }
            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
                var top = root
                while let presented = top.presentedViewController { top = presented }
                top.present(activity, animated: true)
            }
        }

        private func present(_ viewController: UIViewController) {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            var top = root
            while let presented = top.presentedViewController { top = presented }
            top.present(viewController, animated: true)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            model.isLoading = true
            model.errorMessage = nil
            model.setPageReady(false)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            model.isLoading = false
            model.errorMessage = nil
            model.setPageReady(true)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            model.isLoading = false
            model.errorMessage = error.localizedDescription
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            model.isLoading = false
            model.errorMessage = error.localizedDescription
        }

        // Handle links using target="_blank" and window.open inside the same WebView.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            guard navigationAction.targetFrame == nil, let url = navigationAction.request.url else { return nil }
            if url.host == URL(string: AppConfig.websiteURL)?.host {
                webView.load(URLRequest(url: url))
            } else if ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") {
                UIApplication.shared.open(url)
            }
            return nil
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            if url.scheme == "https" || url.scheme == "http" {
                if url.host == URL(string: AppConfig.websiteURL)?.host {
                    decisionHandler(.allow)
                } else {
                    UIApplication.shared.open(url)
                    decisionHandler(.cancel)
                }
            } else if ["mailto", "tel"].contains(url.scheme?.lowercased() ?? "") {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.cancel)
            }
        }
    }
}
