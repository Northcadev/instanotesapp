import SwiftUI
import WebKit
import UIKit

/// Keeps one web view per board alive, so closing and reopening the viewer
/// doesn't reset the reel or the carousel slide you were on.
final class WebViewHolder {
    private var webView: WKWebView?
    private var loadedURL: URL?

    func webView(for url: URL) -> WKWebView {
        if let webView, loadedURL == url { return webView }
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .systemBackground
        view.scrollView.backgroundColor = .systemBackground
        view.load(URLRequest(url: url))
        webView = view
        loadedURL = url
        return view
    }
}

/// Watch the reel or swipe the carousel while you take notes.
/// Sits at half height so the board stays usable above it.
struct ReelViewer: View {
    let source: ReelSource
    let holder: WebViewHolder

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            EmbedWebView(webView: holder.webView(for: LinkParser.viewerURL(for: source)), isLoading: $isLoading)
                .ignoresSafeArea(.container, edges: .bottom)
                .overlay {
                    if isLoading { ProgressView() }
                }
                .navigationTitle(source.author ?? (source.kind == .link ? (source.url.host ?? "Link") : "Instagram"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            openURL(source.url)
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                        }
                        .accessibilityLabel(source.kind == .link ? "Open in Safari" : "Open in Instagram")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .presentationContentInteraction(.scrolls)
    }
}

struct EmbedWebView: UIViewRepresentable {
    let webView: WKWebView
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading)
    }

    func makeUIView(context: Context) -> WKWebView {
        webView.navigationDelegate = context.coordinator
        if !webView.isLoading {
            DispatchQueue.main.async { isLoading = false }
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        var isLoading: Binding<Bool>

        init(isLoading: Binding<Bool>) {
            self.isLoading = isLoading
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            isLoading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            isLoading.wrappedValue = false
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Links tapped inside the embed ("View on Instagram", profiles…) open in the Instagram app.
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
