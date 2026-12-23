import AppKit

@MainActor
final class ReaderWindowController: NSObject, NSWindowDelegate {
    let model: ReaderModel
    private(set) var panel: NSPanel?
    /// 这次朗读没有窗口可看，状态要靠屏幕提示。
    private(set) var isWindowless = false

    init(store: ConfigStore) {
        model = ReaderModel(store: store)
    }

    /// 没有窗口，并且正在合成或播放。
    var isReadingWindowless: Bool {
        isWindowless && [.loading, .playing, .paused].contains(model.player.state)
    }

    /// 不弹窗口时，如果窗口正好开着，仍然在里面显示，只是不抢键盘焦点。
    func read(_ text: String, title: String, opensWindow: Bool) {
        isWindowless = !opensWindow && panel?.isVisible != true
        guard !isWindowless else { return model.read(text) }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.title = title
        model.read(text)
        panel.orderFrontRegardless()
        if opensWindow { panel.makeKey() }
    }

    private func makePanel() -> NSPanel {
        let panel = FloatingPanel(name: "Reader", size: NSSize(width: 560, height: 420), content: ReaderView(model: model))
        panel.delegate = self
        return panel
    }

    func windowWillClose(_ notification: Notification) {
        model.close()
    }
}
