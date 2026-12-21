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

    func reload() {
        errorMessage = nil
        isLoading = true
        webView?.load(URLRequest(url: URL(string: AppConfig.websiteURL)!))
    }

    func sendToWeb(_ name: String, payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        let script = "window.dispatchEvent(new CustomEvent('(name)', {detail: (json)}));"
        webView?.evaluateJavaScript(script)
    }
}

enum AppConfig {
    static let websiteURL = "https://fctplus.lovable.app"
}
