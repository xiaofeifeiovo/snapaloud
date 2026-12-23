import AppKit
import SwiftUI

@MainActor
final class ReaderWindowController: NSObject, NSWindowDelegate {
    let model: ReaderModel
    private(set) var panel: NSPanel?

    init(store: ConfigStore) {
        model = ReaderModel(store: store)
    }

    func read(_ text: String, title: String) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.title = title
        model.read(text)
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    private func makePanel() -> NSPanel {
        // 不激活应用，读的时候不打断当前正在用的窗口。
        let panel = ReaderPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
                                styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = Theme.surface
        panel.contentView = NSHostingView(rootView: ReaderView(model: model))
        panel.setContentSize(NSSize(width: 560, height: 420))
        panel.delegate = self
        if !panel.setFrameUsingName("Reader") { panel.center() }
        panel.setFrameAutosaveName("Reader")
        return panel
    }

    func windowWillClose(_ notification: Notification) {
        model.close()
    }
}

private final class ReaderPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let isEscape = event.keyCode == 53
            let isCommandW = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
                && event.charactersIgnoringModifiers == "w"
            // 输入法正在选字时，Esc 留给输入法。
            let isComposing = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
            if isCommandW || (isEscape && !isComposing) {
                close()
                return
            }
        }
        super.sendEvent(event)
    }
}
