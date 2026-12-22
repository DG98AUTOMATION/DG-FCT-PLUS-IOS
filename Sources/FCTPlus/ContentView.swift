import SwiftUI
import WebKit

struct ContentView: View {
    @StateObject private var model = WebContainerModel()

    var body: some View {
        ZStack {
            WebView(model: model)
                .ignoresSafeArea(edges: .bottom)

            if model.isLoading {
                ProgressView()
                    .controlSize(.large)
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            }

            if let message = model.errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "wifi.exclamationmark").font(.largeTitle)
                    Text("Không thể tải FCT PLUS").font(.headline)
                    Text(message).font(.caption).multilineTextAlignment(.center)
                    Button("Thử lại") { model.reload() }
                        .buttonStyle(.borderedProminent)
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .padding()
            }
        }
        .statusBarHidden(false)
    }
}

@MainActor
final class WebContainerModel: ObservableObject {
    @Published var isLoading = true
    @Published var errorMessage: String?
    weak var webView: WKWebView?

    private var pageIsReady = false
    private var pendingEvents: [(name: String, payload: [String: Any])] = []
    private var notificationObservers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        notificationObservers.append(center.addObserver(forName: .fctAPNsToken, object: nil, queue: .main) { [weak self] note in
            guard let token = note.object as? String else { return }
            Task { @MainActor in self?.sendToWeb("fctAPNsToken", payload: ["token": token]) }
        })
        notificationObservers.append(center.addObserver(forName: .fctAPNsError, object: nil, queue: .main) { [weak self] note in
            let message = note.object as? String ?? "APNs registration failed"
            Task { @MainActor in self?.sendToWeb("fctAPNsError", payload: ["error": message]) }
        })
        notificationObservers.append(center.addObserver(forName: .fctNotificationOpened, object: nil, queue: .main) { [weak self] note in
            let raw = note.object as? [AnyHashable: Any] ?? [:]
            let payload = raw.reduce(into: [String: Any]()) { result, item in
                if let key = item.key as? String { result[key] = item.value }
            }
            Task { @MainActor in self?.sendToWeb("fctNotificationOpened", payload: payload) }
        })
    }

    deinit {
        notificationObservers.forEach(NotificationCenter.default.removeObserver)
    }

    func setPageReady(_ ready: Bool) {
        pageIsReady = ready
        if ready {
            let queued = pendingEvents
            pendingEvents.removeAll()
            queued.forEach { dispatchToWeb($0.name, payload: $0.payload) }
        }
    }

    func reload() {
        errorMessage = nil
        isLoading = true
        setPageReady(false)
        webView?.load(URLRequest(url: URL(string: AppConfig.websiteURL)!))
    }

    func sendToWeb(_ name: String, payload: [String: Any]) {
        guard pageIsReady, webView != nil else {
            pendingEvents.append((name, payload))
            return
        }
        dispatchToWeb(name, payload: payload)
    }

    private func dispatchToWeb(_ name: String, payload: [String: Any]) {
        guard let webView,
              JSONSerialization.isValidJSONObject(payload),
              let payloadData = try? JSONSerialization.data(withJSONObject: payload),
              let payloadJSON = String(data: payloadData, encoding: .utf8),
              let nameData = try? JSONEncoder().encode(name),
              let nameJSON = String(data: nameData, encoding: .utf8) else { return }
        let script = "window.dispatchEvent(new CustomEvent(\(nameJSON), { detail: \(payloadJSON) }));"
        webView.evaluateJavaScript(script)
    }
}

enum AppConfig {
    static let websiteURL = "https://fctplus.lovable.app"
}
