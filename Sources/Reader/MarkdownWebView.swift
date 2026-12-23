import SwiftUI
import WebKit

struct MarkdownWebView: NSViewRepresentable {
    let document: ReadingDocument
    /// 校对时一边改一边刷新，版本不变就保持滚动位置。朗读时每次都回到顶部。
    var version = 0

    static var pageURL: URL {
        (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("web/reader.html")
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        // 不要设 underPageBackgroundColor：它不随深浅色变化，切换后拉过头会露出另一种颜色。默认就跟随页面背景。
        view.loadFileURL(Self.pageURL, allowingReadAccessTo: Self.pageURL.deletingLastPathComponent())
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.show(document, version: version, in: view)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private var isLoaded = false
        private var shown: (source: String, version: Int)?
        private var document: ReadingDocument?
        private var version = 0

        func show(_ document: ReadingDocument, version: Int, in view: WKWebView) {
            self.document = document
            self.version = version
            render(in: view)
        }

        private func render(in view: WKWebView) {
            guard isLoaded, let document, shown == nil || shown! != (document.source, version) else { return }
            let isProofreading = document.purpose != .reading
            let keepsPosition = isProofreading && shown?.version == version
            shown = (document.source, version)
            let maths = document.maths.map { ["latex": $0.latex, "display": $0.display] as [String: Any] }
            view.callAsyncJavaScript("return renderDocument(source, maths, options)",
                                     arguments: ["source": document.markdown, "maths": maths,
                                                 "options": ["marksErrors": isProofreading, "keepsPosition": keepsPosition]],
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
