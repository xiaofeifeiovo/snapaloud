import SwiftUI
import WebKit

struct MarkdownWebView: NSViewRepresentable {
    let document: ReadingDocument

    static var pageURL: URL {
        (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("web/reader.html")
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.underPageBackgroundColor = Theme.surface
        view.loadFileURL(Self.pageURL, allowingReadAccessTo: Self.pageURL.deletingLastPathComponent())
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.show(document, in: view)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private var isLoaded = false
        private var shown: String?
        private var document: ReadingDocument?

        func show(_ document: ReadingDocument, in view: WKWebView) {
            self.document = document
            render(in: view)
        }

        private func render(in view: WKWebView) {
            guard isLoaded, let document, shown != document.source else { return }
            shown = document.source
            let maths = document.maths.map { ["latex": $0.latex, "display": $0.display] as [String: Any] }
            view.callAsyncJavaScript("return renderDocument(source, maths)",
                                     arguments: ["source": document.markdown, "maths": maths],
                                     in: nil, in: .page) { result in
                if case .failure(let error) = result { NSLog("渲染失败：%@", error.localizedDescription) }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            render(in: webView)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            isLoaded = false
            shown = nil
            webView.reload()
        }

        /// 只允许加载自带页面；点链接时交给浏览器打开。
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if action.navigationType == .linkActivated {
                if ["http", "https"].contains(url.scheme) { NSWorkspace.shared.open(url) }
                return .cancel
            }
            return url.isFileURL && url.lastPathComponent == "reader.html" ? .allow : .cancel
        }
    }
}
