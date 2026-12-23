import AppKit
import SwiftUI

/// 朗读窗口和识别结果窗口共用：浮在最前，不激活应用，不打断当前正在用的窗口。Esc 和 ⌘W 关闭。
final class FloatingPanel: NSPanel {
    /// name 用来记住窗口的位置和大小。
    convenience init(name: String, size: NSSize, content: some View) {
        self.init(contentRect: NSRect(origin: .zero, size: size),
                  styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                  backing: .buffered, defer: false)
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        titlebarAppearsTransparent = true
        backgroundColor = Theme.surface
        contentView = NSHostingView(rootView: content)
        setContentSize(size)
        if !setFrameUsingName(name) { center() }
        setFrameAutosaveName(name)
    }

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
