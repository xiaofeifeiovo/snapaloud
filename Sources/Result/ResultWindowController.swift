import AppKit

@MainActor
final class ResultWindowController {
    let model = ResultModel()
    var onCopy: (() -> Void)?
    private(set) var panel: NSPanel?

    /// 窗口开着时，新结果会替换正在看的内容，要能用 ⌘Z 找回。
    func update(_ text: String, format: OCRFormat) {
        model.replace(with: text, format: format, isUndoable: panel?.isVisible == true)
    }

    func open() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    private func makePanel() -> NSPanel {
        let view = ResultView(model: model) { [weak self] in self?.copyAndClose() }
        let panel = FloatingPanel(name: "Result", size: NSSize(width: 860, height: 480), content: view)
        panel.title = "识别结果"
        return panel
    }

    private func copyAndClose() {
        model.copy()
        panel?.close()
        onCopy?()
    }
}
